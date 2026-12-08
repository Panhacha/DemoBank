// Supabase Edge Function: interbank_gateway
// Bi-directional Interbank Bridge for DEMOBANK (Supabase) <-> Partner Banks (e.g. MYBANK Firebase).
//
// Supports TWO partner transport modes cleanly:
//   1. HTTPS Partner Gateway (`gateway_url` = "https://...") -> HTTP POST with x-bank-code & x-interbank-key
//   2. Direct Firestore REST Bridge (`gateway_url` = "firestore://<project_id>") -> uses
//      Supabase Secret `MYBANK_FIREBASE_SA_JSON` to read/credit MYBANK Firestore directly without
//      requiring Firebase Blaze Cloud Functions.
//
// Secrets required in Supabase Edge Functions:
//   INTERBANK_SHARED_SECRET   = 'BAKONG_DEMO_SECRET_2026'
//   MYBANK_FIREBASE_SA_JSON   = '<Service Account JSON from MYBANK>'

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.49.1';

interface FirebaseServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
  token_uri?: string;
}

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type, x-bank-code, x-interbank-key',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

function timingSafeEquals(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

// ============================================================================
// Google OAuth2 RS256 + Firestore REST Helpers
// ============================================================================
function base64UrlEncode(data: Uint8Array | string): string {
  const bytes = typeof data === 'string' ? new TextEncoder().encode(data) : data;
  let binary = '';
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const normalized = pem.replace(/\\n/g, '\n');
  const cleaned = normalized
    .replace(/-----BEGIN PRIVATE KEY-----/g, '')
    .replace(/-----END PRIVATE KEY-----/g, '')
    .replace(/\s+/g, '');
  const binary = atob(cleaned);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes.buffer;
}

async function getFirestoreAccessToken(sa: FirebaseServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claimSet = base64UrlEncode(
    JSON.stringify({
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/datastore',
      aud: sa.token_uri || 'https://oauth2.googleapis.com/token',
      iat: now,
      exp: now + 3600,
    }),
  );
  const unsigned = `${header}.${claimSet}`;

  const cryptoKey = await crypto.subtle.importKey(
    'pkcs8',
    pemToArrayBuffer(sa.private_key),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );

  const signature = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    cryptoKey,
    new TextEncoder().encode(unsigned),
  );
  const jwt = `${unsigned}.${base64UrlEncode(new Uint8Array(signature))}`;

  const tokenResp = await fetch(
    sa.token_uri || 'https://oauth2.googleapis.com/token',
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({
        grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
        assertion: jwt,
      }),
    },
  );
  if (!tokenResp.ok) {
    throw new Error(`FIRESTORE_OAUTH_ERROR_${tokenResp.status}`);
  }
  const tokenJson = await tokenResp.json();
  return String(tokenJson.access_token);
}

function readFsString(
  fields: Record<string, Record<string, unknown>> | undefined,
  key: string,
): string {
  const val = fields?.[key];
  if (!val) return '';
  if (typeof val.stringValue === 'string') return val.stringValue;
  return '';
}

function toFsNumericValue(minor: number): Record<string, unknown> {
  if (minor % 100 === 0) {
    return { integerValue: String(Math.trunc(minor / 100)) };
  }
  return { doubleValue: minor / 100.0 };
}

interface ResolvedFsAccount {
  docName: string;
  accountNo: string;
  userId: string;
  ownerName: string;
  currency: string;
  status: string;
  hasAccountsDoc: boolean;
}

async function resolveFirestoreAccount(
  accessToken: string,
  projectId: string,
  accountNo: string,
): Promise<ResolvedFsAccount | null> {
  const cleanNo = accountNo.replace(/\s+/g, '');
  const base = `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents`;

  // 1. Primary check: `accounts/{accountNo}` (matching MYBANK schema)
  const docResp = await fetch(`${base}/accounts/${encodeURIComponent(cleanNo)}`, {
    headers: { Authorization: `Bearer ${accessToken}` },
  });
  if (docResp.ok) {
    const doc = await docResp.json();
    const fields = doc.fields as Record<string, Record<string, unknown>> | undefined;
    return {
      docName: doc.name as string,
      accountNo: readFsString(fields, 'accountNo') || cleanNo,
      userId: readFsString(fields, 'userId'),
      ownerName: readFsString(fields, 'ownerName') || `MYBANK (${cleanNo})`,
      currency: (readFsString(fields, 'currency') || 'USD').toUpperCase(),
      status: (readFsString(fields, 'status') || 'active').toLowerCase(),
      hasAccountsDoc: true,
    };
  }

  // 2. Fallback query by `accountNo` field in `accounts`
  const queryAccResp = await fetch(`${base}:runQuery`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      structuredQuery: {
        from: [{ collectionId: 'accounts' }],
        where: {
          fieldFilter: {
            field: { fieldPath: 'accountNo' },
            op: 'EQUAL',
            value: { stringValue: cleanNo },
          },
        },
        limit: 1,
      },
    }),
  });
  if (queryAccResp.ok) {
    const rows = (await queryAccResp.json()) as Array<Record<string, unknown>>;
    const doc = rows.find((r) => r.document)?.document as
      | Record<string, unknown>
      | undefined;
    if (doc) {
      const fields = doc.fields as Record<string, Record<string, unknown>> | undefined;
      return {
        docName: doc.name as string,
        accountNo: readFsString(fields, 'accountNo') || cleanNo,
        userId: readFsString(fields, 'userId'),
        ownerName: readFsString(fields, 'ownerName') || `MYBANK (${cleanNo})`,
        currency: (readFsString(fields, 'currency') || 'USD').toUpperCase(),
        status: (readFsString(fields, 'status') || 'active').toLowerCase(),
        hasAccountsDoc: true,
      };
    }
  }

  // 3. Fallback query on `users` (`accountNumber` USD or `accountNumberKhr` KHR)
  for (const [fieldPath, fallbackCur] of [
    ['accountNumber', 'USD'],
    ['accountNumberKhr', 'KHR'],
  ] as const) {
    const uResp = await fetch(`${base}:runQuery`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${accessToken}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        structuredQuery: {
          from: [{ collectionId: 'users' }],
          where: {
            fieldFilter: {
              field: { fieldPath },
              op: 'EQUAL',
              value: { stringValue: cleanNo },
            },
          },
          limit: 1,
        },
      }),
    });
    if (uResp.ok) {
      const rows = (await uResp.json()) as Array<Record<string, unknown>>;
      const doc = rows.find((r) => r.document)?.document as
        | Record<string, unknown>
        | undefined;
      if (doc) {
        const fields = doc.fields as Record<string, Record<string, unknown>> | undefined;
        const uid = String(doc.name).split('/').pop() ?? '';
        return {
          docName: `${base}/accounts/${cleanNo}`,
          accountNo: cleanNo,
          userId: uid,
          ownerName: readFsString(fields, 'fullName') || `MYBANK (${cleanNo})`,
          currency: fallbackCur,
          status: 'active',
          hasAccountsDoc: false,
        };
      }
    }
  }

  return null;
}

async function firestoreLookup(
  sa: FirebaseServiceAccount,
  projectId: string,
  accountNo: string,
  requestedCurrency?: string,
): Promise<{ status: number; body: Record<string, unknown> }> {
  const token = await getFirestoreAccessToken(sa);
  const acc = await resolveFirestoreAccount(token, projectId, accountNo);
  if (!acc || acc.status !== 'active') {
    return {
      status: 404,
      body: { exists: false, error: 'ACCOUNT_NOT_FOUND' },
    };
  }
  if (
    requestedCurrency &&
    requestedCurrency.trim() !== '' &&
    requestedCurrency.trim().toUpperCase() !== acc.currency
  ) {
    return {
      status: 400,
      body: { exists: false, error: 'CURRENCY_MISMATCH' },
    };
  }
  return {
    status: 200,
    body: {
      exists: true,
      bankCode: 'MYBANK',
      accountNo: acc.accountNo,
      ownerName: acc.ownerName,
      currency: acc.currency,
    },
  };
}

async function firestoreCredit(
  sa: FirebaseServiceAccount,
  projectId: string,
  params: {
    idempotencyKey: string;
    fromAccountNo: string;
    fromOwnerName: string;
    toAccountNo: string;
    amountMinor: number;
    currency: string;
    note: string | null;
    reference: string;
  },
): Promise<{ ok: boolean; status: number; body: Record<string, unknown> }> {
  const token = await getFirestoreAccessToken(sa);
  const acc = await resolveFirestoreAccount(token, projectId, params.toAccountNo);
  if (!acc) {
    return { ok: false, status: 404, body: { error: 'ACCOUNT_NOT_FOUND' } };
  }
  if (acc.status !== 'active') {
    return { ok: false, status: 400, body: { error: 'RECIPIENT_FROZEN' } };
  }
  if (acc.currency !== params.currency.toUpperCase()) {
    return { ok: false, status: 400, body: { error: 'CURRENCY_MISMATCH' } };
  }

  const docRoot = `projects/${projectId}/databases/(default)/documents`;
  const txId = `ibk_${crypto.randomUUID().replace(/-/g, '').slice(0, 20)}`;
  const idemDocName = `${docRoot}/interbank_idempotency/${params.idempotencyKey}`;
  const txDocName = `${docRoot}/transactions/${txId}`;
  const accDocName = `${docRoot}/accounts/${acc.accountNo}`;

  const writes: Array<Record<string, unknown>> = [
    // 1. Precondition create on idempotency key so credit executes strictly once
    {
      currentDocument: { exists: false },
      update: {
        name: idemDocName,
        fields: {
          direction: { stringValue: 'inbound' },
          fromBankCode: { stringValue: 'DEMOBANK' },
          toBankCode: { stringValue: 'MYBANK' },
          transferId: { stringValue: txId },
          status: { stringValue: 'success' },
          amountMinor: { integerValue: String(params.amountMinor) },
          currency: { stringValue: acc.currency },
        },
      },
      updateTransforms: [
        { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
      ],
    },
    // 2. Atomic increment on MYBANK `accounts/{accountNo}`
    {
      transform: {
        document: accDocName,
        fieldTransforms: [
          {
            fieldPath: 'balanceMinor',
            increment: { integerValue: String(params.amountMinor) },
          },
          {
            fieldPath: 'availableBalanceMinor',
            increment: { integerValue: String(params.amountMinor) },
          },
          { fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' },
        ],
      },
    },
    // 3. Create incoming transaction row visible in MYBANK transaction history
    {
      update: {
        name: txDocName,
        fields: {
          type: { stringValue: 'transfer_in' },
          direction: { stringValue: 'interbank' },
          provider: { stringValue: 'DEMOBANK' },
          fromBankCode: { stringValue: 'DEMOBANK' },
          toBankCode: { stringValue: 'MYBANK' },
          senderAccount: { stringValue: params.fromAccountNo },
          senderName: { stringValue: params.fromOwnerName },
          receiverId: { stringValue: acc.userId },
          receiverAccount: { stringValue: acc.accountNo },
          receiverName: { stringValue: acc.ownerName },
          counterpartyAccount: { stringValue: params.fromAccountNo },
          counterpartyName: { stringValue: params.fromOwnerName },
          amount: toFsNumericValue(params.amountMinor),
          amountMinor: { integerValue: String(params.amountMinor) },
          currency: { stringValue: acc.currency },
          reference: { stringValue: params.reference },
          note: {
            stringValue:
              params.note || `Received from ${params.fromOwnerName} (DEMOBANK)`,
          },
          status: { stringValue: 'success' },
          ...(acc.userId
            ? {
                participants: {
                  arrayValue: {
                    values: [{ stringValue: acc.userId }],
                  },
                },
              }
            : {}),
        },
      },
      updateTransforms: [
        { fieldPath: 'timestamp', setToServerValue: 'REQUEST_TIME' },
        { fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' },
      ],
    },
  ];

  // 4. Keep MYBANK `users/{userId}.balance` / `balanceKhr` in sync with `accounts`
  if (acc.userId) {
    writes.push({
      transform: {
        document: `${docRoot}/users/${acc.userId}`,
        fieldTransforms: [
          {
            fieldPath: acc.currency === 'KHR' ? 'balanceKhr' : 'balance',
            increment: toFsNumericValue(params.amountMinor),
          },
        ],
      },
    });
  }

  const commitResp = await fetch(
    `https://firestore.googleapis.com/v1/${docRoot}:commit`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ writes }),
    },
  );

  if (commitResp.status === 409) {
    return {
      ok: true,
      status: 200,
      body: { status: 'success', transactionId: txId, duplicate: true },
    };
  }
  if (!commitResp.ok) {
    const errText = await commitResp.text().catch(() => '');
    return {
      ok: false,
      status: commitResp.status,
      body: { error: `FIRESTORE_COMMIT_FAILED: ${errText}` },
    };
  }

  return {
    ok: true,
    status: 200,
    body: {
      status: 'success',
      transactionId: txId,
      recipientName: acc.ownerName,
    },
  };
}

// ============================================================================
// Main Edge Function Entry
// ============================================================================
Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }
  if (req.method !== 'POST') {
    return jsonResponse({ error: 'METHOD_NOT_ALLOWED' }, 405);
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
  const sharedSecret = (Deno.env.get('INTERBANK_SHARED_SECRET') ?? '').trim();

  if (!supabaseUrl || !serviceRoleKey || !anonKey) {
    return jsonResponse({ error: 'MISSING_SUPABASE_ENV' }, 500);
  }

  const adminClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false },
  });

  let payload: Record<string, unknown>;
  try {
    payload = await req.json();
  } catch {
    return jsonResponse({ error: 'INVALID_JSON' }, 400);
  }

  const action = String(payload.action ?? '').trim().toLowerCase();

  // ==========================================================================
  // A. INBOUND PARTNER CALLS: "lookup" | "credit"
  // ==========================================================================
  if (action === 'lookup' || action === 'credit') {
    if (!sharedSecret) {
      return jsonResponse({ error: 'INTERBANK_SECRET_NOT_CONFIGURED' }, 500);
    }

    const reqKey = (req.headers.get('x-interbank-key') ?? '').trim();
    const callerBank = (req.headers.get('x-bank-code') ?? '').trim().toUpperCase();

    if (!reqKey || !timingSafeEquals(reqKey, sharedSecret)) {
      return jsonResponse({ error: 'INVALID_INTERBANK_KEY' }, 401);
    }
    if (!callerBank) {
      return jsonResponse({ error: 'MISSING_BANK_CODE' }, 400);
    }

    const { data: bankRow } = await adminClient
      .from('banks')
      .select('code, is_active')
      .eq('code', callerBank)
      .eq('is_active', true)
      .maybeSingle();

    if (!bankRow) {
      return jsonResponse({ error: 'UNKNOWN_OR_INACTIVE_BANK' }, 403);
    }

    if (action === 'lookup') {
      const accountNo = String(payload.accountNo ?? '');
      const currency = payload.currency ? String(payload.currency) : null;
      const { data, error } = await adminClient.rpc('interbank_inbound_lookup', {
        p_account_no: accountNo,
        p_currency: currency,
      });
      if (error || !data) {
        return jsonResponse({ exists: false, error: 'LOOKUP_FAILED' }, 500);
      }
      const res = data as Record<string, unknown>;
      const status = Number(res.http_status ?? 200);
      delete res.http_status;
      return jsonResponse(res, status);
    }

    // action === 'credit'
    const { data, error } = await adminClient.rpc('interbank_inbound_credit', {
      p_idempotency_key: String(payload.idempotencyKey ?? ''),
      p_from_bank_code: String(payload.fromBankCode ?? callerBank),
      p_from_account_no: String(payload.fromAccountNo ?? ''),
      p_from_owner_name: String(payload.fromOwnerName ?? callerBank),
      p_to_account_no: String(payload.toAccountNo ?? ''),
      p_amount_minor: Number(payload.amountMinor ?? 0),
      p_currency: String(payload.currency ?? ''),
      p_note: payload.note != null ? String(payload.note) : null,
      p_reference: payload.reference != null ? String(payload.reference) : null,
    });

    if (error || !data) {
      return jsonResponse(
        { status: 'failed', error: error?.message ?? 'CREDIT_FAILED' },
        500,
      );
    }
    const res = data as Record<string, unknown>;
    const status = Number(res.http_status ?? 200);
    delete res.http_status;
    return jsonResponse(res, status);
  }

  // ==========================================================================
  // B. OUTBOUND AUTHENTICATED CUSTOMER CALLS: "outbound_lookup" | "outbound_transfer"
  // ==========================================================================
  if (action === 'outbound_lookup' || action === 'outbound_transfer') {
    const authHeader = req.headers.get('Authorization') ?? '';
    const jwt = authHeader.replace(/^Bearer\s+/i, '').trim();
    if (!jwt) {
      return jsonResponse({ error: 'UNAUTHORIZED' }, 401);
    }

    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: `Bearer ${jwt}` } },
      auth: { persistSession: false },
    });
    const { data: userData, error: userErr } = await userClient.auth.getUser(jwt);
    if (userErr || !userData?.user) {
      return jsonResponse({ error: 'UNAUTHORIZED' }, 401);
    }

    const bankCode = String(
      payload.toBankCode ?? payload.bankCode ?? '',
    ).trim().toUpperCase();
    if (!bankCode) {
      return jsonResponse({ error: 'BANK_CODE_REQUIRED' }, 400);
    }

    const { data: partner } = await adminClient
      .from('banks')
      .select('code, gateway_url, is_active')
      .eq('code', bankCode)
      .eq('is_active', true)
      .maybeSingle();

    const gatewayUrl = (partner?.gateway_url ?? '').trim();
    const mybankSaRaw = (Deno.env.get('MYBANK_FIREBASE_SA_JSON') ?? '').trim();
    const isFirestoreMode =
      gatewayUrl.startsWith('firestore://') ||
      (bankCode === 'MYBANK' && !gatewayUrl.startsWith('http') && mybankSaRaw !== '');

    let parsedSa: FirebaseServiceAccount | null = null;
    let firestoreProjectId = '';

    if (isFirestoreMode) {
      if (!mybankSaRaw) {
        return jsonResponse({ error: 'MYBANK_FIREBASE_SA_NOT_CONFIGURED' }, 500);
      }
      try {
        parsedSa = JSON.parse(mybankSaRaw) as FirebaseServiceAccount;
        firestoreProjectId = gatewayUrl.startsWith('firestore://')
          ? gatewayUrl.replace('firestore://', '').trim()
          : parsedSa.project_id;
      } catch {
        return jsonResponse({ error: 'INVALID_MYBANK_SA_JSON' }, 500);
      }
    } else if (!partner || !gatewayUrl || !gatewayUrl.startsWith('http')) {
      return jsonResponse({ error: 'PARTNER_GATEWAY_NOT_CONFIGURED' }, 400);
    } else if (!sharedSecret) {
      return jsonResponse({ error: 'INTERBANK_SECRET_NOT_CONFIGURED' }, 500);
    }

    if (action === 'outbound_lookup') {
      if (isFirestoreMode && parsedSa) {
        try {
          const fsRes = await firestoreLookup(
            parsedSa,
            firestoreProjectId,
            String(payload.accountNo ?? ''),
            payload.currency ? String(payload.currency) : undefined,
          );
          return jsonResponse(fsRes.body, fsRes.status);
        } catch (err) {
          return jsonResponse(
            { exists: false, error: 'PARTNER_UNREACHABLE', details: String(err) },
            502,
          );
        }
      }

      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), 12000);
      try {
        const resp = await fetch(gatewayUrl, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'x-bank-code': 'DEMOBANK',
            'x-interbank-key': sharedSecret,
          },
          body: JSON.stringify({
            action: 'lookup',
            accountNo: String(payload.accountNo ?? ''),
            currency: payload.currency ? String(payload.currency) : undefined,
          }),
          signal: controller.signal,
        });
        const body = await resp.json().catch(() => ({ exists: false }));
        return jsonResponse(body, resp.status);
      } catch (err) {
        return jsonResponse(
          { exists: false, error: 'PARTNER_UNREACHABLE', details: String(err) },
          502,
        );
      } finally {
        clearTimeout(timer);
      }
    }

    // action === 'outbound_transfer'
    const idempotencyKey = String(payload.idempotencyKey ?? crypto.randomUUID());
    const { data: prepData, error: prepErr } = await adminClient.rpc(
      'interbank_outbound_prepare',
      {
        p_user_id: userData.user.id,
        p_from_account_id: String(payload.fromAccountId ?? ''),
        p_to_bank_code: bankCode,
        p_to_account_no: String(payload.toAccountNo ?? ''),
        p_to_name: String(payload.toName ?? ''),
        p_amount_minor: Number(payload.amountMinor ?? 0),
        p_note: payload.note != null ? String(payload.note) : null,
        p_idempotency_key: idempotencyKey,
        p_pin: String(payload.pin ?? ''),
      },
    );

    if (prepErr || !prepData) {
      return jsonResponse(
        { status: 'failed', error: prepErr?.message ?? 'PREPARE_FAILED' },
        500,
      );
    }

    const prep = prepData as Record<string, unknown>;
    if (prep.ok !== true) {
      return jsonResponse(
        { status: 'failed', error: prep.error ?? 'TRANSFER_REJECTED' },
        Number(prep.http_status ?? 400),
      );
    }

    if (prep.alreadyCompleted === true) {
      return jsonResponse({
        status: 'success',
        transactionId: prep.transferId,
        duplicate: true,
      });
    }

    const transferId = String(prep.transferId);
    const txId = String(prep.transactionId);

    let partnerOk = false;
    let partnerBody: Record<string, unknown> = {};
    let failureReason = 'PARTNER_CREDIT_FAILED';

    if (isFirestoreMode && parsedSa) {
      try {
        const fsCredit = await firestoreCredit(parsedSa, firestoreProjectId, {
          idempotencyKey,
          fromAccountNo: String(prep.fromAccountNo ?? ''),
          fromOwnerName: String(prep.fromOwnerName ?? 'Demo Bank User'),
          toAccountNo: String(payload.toAccountNo ?? ''),
          amountMinor: Number(payload.amountMinor ?? 0),
          currency: String(prep.currency ?? 'USD'),
          note: payload.note != null ? String(payload.note) : null,
          reference: String(prep.reference ?? transferId),
        });
        partnerOk = fsCredit.ok;
        partnerBody = fsCredit.body;
        if (!fsCredit.ok) {
          failureReason = String(fsCredit.body.error ?? `HTTP_${fsCredit.status}`);
        }
      } catch (err) {
        failureReason = `FIRESTORE_ERROR: ${String(err)}`;
      }
    } else {
      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), 15000);
      try {
        const resp = await fetch(gatewayUrl, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'x-bank-code': 'DEMOBANK',
            'x-interbank-key': sharedSecret,
          },
          body: JSON.stringify({
            action: 'credit',
            idempotencyKey,
            fromBankCode: 'DEMOBANK',
            fromAccountNo: prep.fromAccountNo,
            fromOwnerName: prep.fromOwnerName,
            toAccountNo: String(payload.toAccountNo ?? ''),
            amountMinor: Number(payload.amountMinor ?? 0),
            currency: prep.currency,
            note: payload.note != null ? String(payload.note) : null,
            reference: prep.reference,
          }),
          signal: controller.signal,
        });
        partnerBody = await resp.json().catch(() => ({}));
        if (resp.ok && partnerBody.status === 'success') {
          partnerOk = true;
        } else {
          failureReason = String(partnerBody.error ?? `HTTP_${resp.status}`);
        }
      } catch (err) {
        failureReason = `NETWORK_TIMEOUT: ${String(err)}`;
      } finally {
        clearTimeout(timer);
      }
    }

    if (partnerOk) {
      await adminClient.rpc('interbank_outbound_finalize', {
        p_idempotency_key: idempotencyKey,
        p_transfer_id: transferId,
        p_transaction_id: txId,
        p_partner_tx_id: partnerBody.transactionId
          ? String(partnerBody.transactionId)
          : null,
      });
      return jsonResponse({
        status: 'success',
        transferId,
        transactionId: txId,
        reference: prep.reference,
        partnerTransactionId: partnerBody.transactionId ?? null,
      });
    }

    // Saga Compensating Refund when MYBANK fails or times out
    await adminClient.rpc('interbank_outbound_refund', {
      p_idempotency_key: idempotencyKey,
      p_transfer_id: transferId,
      p_transaction_id: txId,
      p_reason: failureReason,
    });

    return jsonResponse(
      {
        status: 'failed',
        error: failureReason,
        refunded: true,
      },
      502,
    );
  }

  return jsonResponse({ error: 'UNSUPPORTED_ACTION' }, 400);
});
