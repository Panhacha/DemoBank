// Supabase Edge Function: send_push
// Module 7 - Phase 2: Outbox push dispatcher using FCM HTTP v1 API.
//
// Security & privacy rules:
// - Uses Firebase Service Account stored ONLY in Supabase Secrets:
//     FCM_SERVICE_ACCOUNT_JSON = '{"project_id":"...","client_email":"...","private_key":"-----BEGIN PRIVATE KEY-----..."}'
// - Never includes full account numbers, balances, card PANs, OTPs, or PINs.
// - Never logs notification bodies containing financial data or FCM tokens.
// - Automatically deactivates UNREGISTERED / invalid FCM tokens.
// - Retries transient failures with exponential backoff (up to 5 attempts).

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.49.1';

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

interface DeviceTokenRow {
  id: string;
  device_id: string;
  fcm_token: string;
  platform: string;
}

interface QueuedDelivery {
  delivery_id: string;
  notification_id: string;
  user_id: string;
  type: string;
  category: string;
  priority: string;
  title_key: string;
  body_key: string;
  rendered_title: string;
  rendered_body: string;
  safe_params: Record<string, unknown>;
  related_entity_type: string | null;
  related_entity_id: string | null;
  show_amount_in_push: boolean;
  attempts: number;
  tokens: DeviceTokenRow[];
}

const MAX_ATTEMPTS = 5;
const BACKOFF_SECONDS = [30, 120, 600, 1800, 3600];

const CARD_PAN_REGEX = /\b(?:\d[ -]?){13,19}\b/;
const PIN_OTP_REGEX = /\b(?:pin|otp|cvv|passcode)\s*[:=]\s*\d{3,8}\b/i;

function androidChannelFor(category: string, priority: string): string {
  if (category === 'security' || priority === 'critical') {
    return 'demo_bank_security';
  }
  if (category === 'reminder') return 'demo_bank_reminders';
  if (category === 'promotion') return 'demo_bank_promotions';
  return 'demo_bank_transactions';
}

function iosCategoryFor(category: string): string {
  if (category === 'security') return 'SECURITY_CATEGORY';
  if (category === 'reminder') return 'REMINDER_CATEGORY';
  return 'TRANSACTION_CATEGORY';
}

function sanitizeLockScreenText(text: string, fallback: string): string {
  if (!text || CARD_PAN_REGEX.test(text) || PIN_OTP_REGEX.test(text)) {
    return fallback;
  }
  return text;
}

function base64UrlEncode(data: Uint8Array | string): string {
  const bytes = typeof data === 'string' ? new TextEncoder().encode(data) : data;
  let binary = '';
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const cleaned = pem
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

async function getGoogleAccessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claimSet = base64UrlEncode(
    JSON.stringify({
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: 'https://oauth2.googleapis.com/token',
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

  const tokenResp = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: jwt,
    }),
  });

  if (!tokenResp.ok) {
    throw new Error(`FCM_OAUTH_ERROR_${tokenResp.status}`);
  }
  const tokenJson = await tokenResp.json();
  return tokenJson.access_token as string;
}

async function sendFcmV1Message(params: {
  projectId: string;
  accessToken: string;
  fcmToken: string;
  delivery: QueuedDelivery;
}): Promise<{ ok: boolean; invalidToken: boolean; transient: boolean; errorCode?: string }> {
  const { projectId, accessToken, fcmToken, delivery } = params;
  const channelId = androidChannelFor(delivery.category, delivery.priority);
  const iosCat = iosCategoryFor(delivery.category);
  const isHighPriority =
    delivery.category === 'security' ||
    delivery.priority === 'critical' ||
    delivery.priority === 'high';

  const safeTitle = sanitizeLockScreenText(delivery.rendered_title, 'Demo Bank Alert');
  const safeBody = sanitizeLockScreenText(
    delivery.rendered_body,
    'Open Demo Bank to view details.',
  );

  const payload = {
    message: {
      token: fcmToken,
      notification: {
        title: safeTitle,
        body: safeBody,
      },
      data: {
        notification_id: delivery.notification_id,
        type: delivery.type,
        category: delivery.category,
        priority: delivery.priority,
        title_key: delivery.title_key,
        body_key: delivery.body_key,
        related_entity_type: delivery.related_entity_type ?? '',
        related_entity_id: delivery.related_entity_id ?? '',
        show_amount_in_push: delivery.show_amount_in_push ? 'true' : 'false',
        safe_params: JSON.stringify(delivery.safe_params ?? {}),
      },
      android: {
        // Always use HIGH priority so Android Doze wakes up immediately when locked/closed.
        priority: 'HIGH',
        notification: {
          channel_id: channelId,
          // Title & body are already sanitized per show_amount_in_push; PUBLIC shows on lock screen.
          visibility: 'PUBLIC',
          notification_priority: isHighPriority ? 'PRIORITY_MAX' : 'PRIORITY_HIGH',
          default_sound: true,
          default_vibrate_timings: true,
        },
      },
      apns: {
        headers: {
          'apns-priority': isHighPriority ? '10' : '5',
        },
        payload: {
          aps: {
            category: iosCat,
            sound: isHighPriority ? 'default' : undefined,
          },
        },
      },
    },
  };

  const resp = await fetch(
    `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${accessToken}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(payload),
    },
  );

  if (resp.ok) {
    return { ok: true, invalidToken: false, transient: false };
  }

  let errorCode = `HTTP_${resp.status}`;
  try {
    const errJson = await resp.json();
    const details = errJson?.error?.details;
    const fcmErr = Array.isArray(details)
      ? details.find((d: Record<string, unknown>) => typeof d.errorCode === 'string')?.errorCode
      : undefined;
    errorCode = fcmErr ?? errJson?.error?.status ?? errorCode;
  } catch {
    // Keep HTTP status code
  }

  const invalidToken =
    errorCode === 'UNREGISTERED' ||
    errorCode === 'INVALID_ARGUMENT' ||
    resp.status === 404;
  const transient =
    resp.status === 429 ||
    resp.status >= 500 ||
    errorCode === 'UNAVAILABLE' ||
    errorCode === 'INTERNAL' ||
    errorCode === 'QUOTA_EXCEEDED';

  return { ok: false, invalidToken, transient, errorCode };
}

Deno.serve(async (req: Request) => {
  if (req.method !== 'POST') {
    return new Response(JSON.stringify({ error: 'Method not allowed' }), {
      status: 405,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!supabaseUrl || !serviceRoleKey) {
    return new Response(JSON.stringify({ error: 'Missing Supabase service config' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Authorize caller: requires service_role bearer token or matching webhook secret
  const authHeader = req.headers.get('Authorization') ?? '';
  const webhookSecret = Deno.env.get('PUSH_DISPATCH_SECRET');
  const providedSecret = req.headers.get('x-push-secret');
  const isAuthorized =
    authHeader === `Bearer ${serviceRoleKey}` ||
    (webhookSecret && providedSecret === webhookSecret);
  if (!isAuthorized) {
    return new Response(JSON.stringify({ error: 'Unauthorized' }), {
      status: 401,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  let notificationId: string | null = null;
  let batchLimit = 50;
  try {
    const body = await req.json();
    if (typeof body?.notification_id === 'string' && body.notification_id.length > 0) {
      notificationId = body.notification_id;
    } else if (
      typeof body?.record?.notification_id === 'string' &&
      body.record.notification_id.length > 0
    ) {
      notificationId = body.record.notification_id;
    }
    if (typeof body?.limit === 'number' && body.limit > 0) {
      batchLimit = Math.min(body.limit, 200);
    }
  } catch {
    // Empty body = process all due outbox deliveries
  }

  const supabase = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false },
  });

  const saRaw = Deno.env.get('FCM_SERVICE_ACCOUNT_JSON');
  if (!saRaw) {
    return new Response(
      JSON.stringify({
        ok: true,
        mode: 'dry_run_missing_secret',
        message: 'Set FCM_SERVICE_ACCOUNT_JSON secret in Supabase to enable live FCM delivery.',
      }),
      { status: 200, headers: { 'Content-Type': 'application/json' } },
    );
  }

  const serviceAccount = JSON.parse(saRaw) as ServiceAccount;
  const { data: deliveries, error: claimErr } = await supabase.rpc(
    'claim_pending_push_deliveries',
    { p_notification_id: notificationId, p_limit: batchLimit },
  );

  if (claimErr) {
    return new Response(JSON.stringify({ error: 'Failed to claim deliveries' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const rows = (deliveries ?? []) as QueuedDelivery[];
  if (rows.length === 0) {
    return new Response(JSON.stringify({ ok: true, processed: 0 }), {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const accessToken = await getGoogleAccessToken(serviceAccount);
  let sentCount = 0;
  let skippedCount = 0;
  let retryCount = 0;
  let failedCount = 0;
  let deactivatedTokens = 0;

  for (const delivery of rows) {
    const tokens = Array.isArray(delivery.tokens) ? delivery.tokens : [];
    if (tokens.length === 0) {
      await supabase.rpc('record_push_delivery_result', {
        p_delivery_id: delivery.delivery_id,
        p_status: 'skipped',
        p_error: 'NO_ACTIVE_DEVICE_TOKENS',
      });
      skippedCount++;
      continue;
    }

    let anySent = false;
    let anyTransient = false;
    let lastError = '';

    for (const tokenRow of tokens) {
      const result = await sendFcmV1Message({
        projectId: serviceAccount.project_id,
        accessToken,
        fcmToken: tokenRow.fcm_token,
        delivery,
      });

      if (result.ok) {
        anySent = true;
      } else {
        lastError = result.errorCode ?? 'FCM_SEND_ERROR';
        if (result.invalidToken) {
          await supabase.rpc('deactivate_invalid_fcm_token', {
            p_fcm_token: tokenRow.fcm_token,
            p_reason: lastError,
          });
          deactivatedTokens++;
        } else if (result.transient) {
          anyTransient = true;
        }
      }
    }

    if (anySent) {
      await supabase.rpc('record_push_delivery_result', {
        p_delivery_id: delivery.delivery_id,
        p_status: 'sent',
      });
      sentCount++;
    } else if (anyTransient && delivery.attempts + 1 < MAX_ATTEMPTS) {
      const backoff = BACKOFF_SECONDS[Math.min(delivery.attempts, BACKOFF_SECONDS.length - 1)];
      await supabase.rpc('record_push_delivery_result', {
        p_delivery_id: delivery.delivery_id,
        p_status: 'queued',
        p_error: lastError,
        p_retry_after_seconds: backoff,
      });
      retryCount++;
    } else {
      await supabase.rpc('record_push_delivery_result', {
        p_delivery_id: delivery.delivery_id,
        p_status: 'failed',
        p_error: lastError || 'DELIVERY_FAILED',
      });
      failedCount++;
    }
  }

  return new Response(
    JSON.stringify({
      ok: true,
      processed: rows.length,
      sent: sentCount,
      skipped: skippedCount,
      requeued: retryCount,
      failed: failedCount,
      deactivated_tokens: deactivatedTokens,
    }),
    { status: 200, headers: { 'Content-Type': 'application/json' } },
  );
});

