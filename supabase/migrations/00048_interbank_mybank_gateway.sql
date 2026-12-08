-- ============================================================================
-- 00048_interbank_mybank_gateway.sql
-- Bi-directional Interbank Bridge between DEMOBANK (Supabase) & MYBANK (Firebase)
--   1. Adds `khqr_gui` and `gateway_url` to public.banks & seeds DEMOBANK + MYBANK.
--   2. Creates `public.interbank_idempotency` for exactly-once cross-bank credit/debit.
--   3. Exposes service-role RPCs for the `interbank_gateway` Edge Function:
--        - interbank_inbound_lookup
--        - interbank_inbound_credit
--        - interbank_outbound_prepare
--        - interbank_outbound_finalize
--        - interbank_outbound_refund
-- ============================================================================

-- 1. Extend public.banks with KHQR GUI and Partner Gateway URL
ALTER TABLE public.banks
  ADD COLUMN IF NOT EXISTS khqr_gui text,
  ADD COLUMN IF NOT EXISTS gateway_url text;

UPDATE public.banks
SET khqr_gui = 'demobank@khqr',
    gateway_url = 'https://rxlluffdibfoclobmsne.supabase.co/functions/v1/interbank_gateway'
WHERE code = 'DEMO';

INSERT INTO public.banks (code, name_km, name_en, khqr_gui, gateway_url, is_active)
VALUES
  (
    'DEMOBANK',
    'ធនាគារសាកល្បង (Demo Bank)',
    'Demo Bank',
    'demobank@khqr',
    'https://rxlluffdibfoclobmsne.supabase.co/functions/v1/interbank_gateway',
    true
  ),
  (
    'MYBANK',
    'ធនាគារ ម៉ាយ ប៊ែង (My Bank)',
    'My Bank',
    'mybank@khqr',
    'firestore://my-bank-app-600ec',
    true
  )
ON CONFLICT (code) DO UPDATE
SET name_km = EXCLUDED.name_km,
    name_en = EXCLUDED.name_en,
    khqr_gui = EXCLUDED.khqr_gui,
    gateway_url = COALESCE(NULLIF(public.banks.gateway_url, ''), EXCLUDED.gateway_url),
    is_active = true;

-- 2. Interbank idempotency & saga ledger
CREATE TABLE IF NOT EXISTS public.interbank_idempotency (
  idempotency_key text PRIMARY KEY,
  direction text NOT NULL CHECK (direction IN ('inbound', 'outbound')),
  from_bank_code text NOT NULL,
  to_bank_code text NOT NULL,
  transfer_id uuid REFERENCES public.transfers(id),
  transaction_id uuid REFERENCES public.transactions(id),
  status text NOT NULL CHECK (status IN ('pending', 'success', 'failed')) DEFAULT 'pending',
  amount_minor bigint NOT NULL CHECK (amount_minor > 0),
  currency text NOT NULL CHECK (currency IN ('USD', 'KHR')),
  response_json jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.interbank_idempotency ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.interbank_idempotency FROM anon, authenticated;

-- 3. Inbound lookup RPC (called by service_role Edge Function)
CREATE OR REPLACE FUNCTION public.interbank_inbound_lookup(
  p_account_no text,
  p_currency text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_clean_no text := regexp_replace(COALESCE(p_account_no, ''), '\s+', '', 'g');
  v_acc public.accounts%ROWTYPE;
  v_owner_name text;
BEGIN
  IF v_clean_no !~ '^[0-9]{8,10}$' THEN
    RETURN jsonb_build_object(
      'exists', false,
      'http_status', 404,
      'error', 'ACCOUNT_NOT_FOUND'
    );
  END IF;

  SELECT * INTO v_acc
  FROM public.accounts
  WHERE (account_no = v_clean_no OR account_number = v_clean_no)
    AND COALESCE(status, 'active') = 'active'
  LIMIT 1;

  IF v_acc.id IS NULL THEN
    RETURN jsonb_build_object(
      'exists', false,
      'http_status', 404,
      'error', 'ACCOUNT_NOT_FOUND'
    );
  END IF;

  IF p_currency IS NOT NULL AND trim(p_currency) <> '' AND upper(trim(p_currency)) <> v_acc.currency THEN
    RETURN jsonb_build_object(
      'exists', false,
      'http_status', 400,
      'error', 'CURRENCY_MISMATCH'
    );
  END IF;

  SELECT COALESCE(NULLIF(trim(full_name), ''), 'Demo Bank Customer')
  INTO v_owner_name
  FROM public.profiles
  WHERE id = v_acc.user_id;

  RETURN jsonb_build_object(
    'exists', true,
    'http_status', 200,
    'bankCode', 'DEMOBANK',
    'accountNo', COALESCE(v_acc.account_no, v_acc.account_number),
    'ownerName', v_owner_name,
    'currency', v_acc.currency
  );
END;
$$;

-- 4. Inbound atomic & idempotent credit RPC (MYBANK -> DEMOBANK)
CREATE OR REPLACE FUNCTION public.interbank_inbound_credit(
  p_idempotency_key text,
  p_from_bank_code text,
  p_from_account_no text,
  p_from_owner_name text,
  p_to_account_no text,
  p_amount_minor bigint,
  p_currency text,
  p_note text DEFAULT NULL,
  p_reference text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_key text := trim(COALESCE(p_idempotency_key, ''));
  v_clean_to text := regexp_replace(COALESCE(p_to_account_no, ''), '\s+', '', 'g');
  v_curr text := upper(trim(COALESCE(p_currency, '')));
  v_from_bank text := upper(trim(COALESCE(p_from_bank_code, 'MYBANK')));
  v_existing public.interbank_idempotency%ROWTYPE;
  v_to_acc public.accounts%ROWTYPE;
  v_to_owner_name text;
  v_cur_minor bigint;
  v_cur_avail bigint;
  v_new_minor bigint;
  v_new_avail bigint;
  v_amount numeric(18,2);
  v_tx_id uuid;
  v_ref text;
  v_formatted_amount text;
  v_resp jsonb;
BEGIN
  IF v_key = '' THEN
    RETURN jsonb_build_object('status', 'failed', 'http_status', 400, 'error', 'IDEMPOTENCY_KEY_REQUIRED');
  END IF;
  IF p_amount_minor IS NULL OR p_amount_minor <= 0 THEN
    RETURN jsonb_build_object('status', 'failed', 'http_status', 400, 'error', 'INVALID_AMOUNT');
  END IF;
  IF v_curr NOT IN ('USD', 'KHR') THEN
    RETURN jsonb_build_object('status', 'failed', 'http_status', 400, 'error', 'UNSUPPORTED_CURRENCY');
  END IF;

  -- Exactly-once idempotency lock check
  SELECT * INTO v_existing
  FROM public.interbank_idempotency
  WHERE idempotency_key = v_key
  FOR UPDATE;

  IF v_existing.idempotency_key IS NOT NULL AND v_existing.status = 'success' THEN
    RETURN v_existing.response_json || jsonb_build_object('duplicate', true, 'http_status', 200);
  END IF;

  SELECT * INTO v_to_acc
  FROM public.accounts
  WHERE account_no = v_clean_to OR account_number = v_clean_to
  FOR UPDATE;

  IF v_to_acc.id IS NULL THEN
    RETURN jsonb_build_object('status', 'failed', 'http_status', 404, 'error', 'ACCOUNT_NOT_FOUND');
  END IF;
  IF COALESCE(v_to_acc.status, 'active') <> 'active' THEN
    RETURN jsonb_build_object('status', 'failed', 'http_status', 400, 'error', 'RECIPIENT_FROZEN');
  END IF;
  IF v_to_acc.currency <> v_curr THEN
    RETURN jsonb_build_object('status', 'failed', 'http_status', 400, 'error', 'CURRENCY_MISMATCH');
  END IF;

  v_cur_minor := CASE
    WHEN COALESCE(v_to_acc.balance_minor, 0) = 0 AND COALESCE(v_to_acc.balance, 0) > 0
      THEN round(v_to_acc.balance * 100)::bigint
    ELSE COALESCE(v_to_acc.balance_minor, 0)
  END;
  v_cur_avail := CASE
    WHEN v_to_acc.available_balance_minor IS NULL
      OR (v_to_acc.available_balance_minor = 0 AND v_cur_minor > 0)
      THEN v_cur_minor
    ELSE v_to_acc.available_balance_minor
  END;

  v_new_minor := v_cur_minor + p_amount_minor;
  v_new_avail := v_cur_avail + p_amount_minor;
  v_amount := (p_amount_minor::numeric / 100.0);

  UPDATE public.accounts
  SET balance_minor = v_new_minor,
      available_balance_minor = v_new_avail,
      balance = (v_new_minor::numeric / 100.0)
  WHERE id = v_to_acc.id;

  SELECT COALESCE(NULLIF(trim(full_name), ''), 'Demo Bank Customer')
  INTO v_to_owner_name
  FROM public.profiles
  WHERE id = v_to_acc.user_id;

  v_ref := COALESCE(NULLIF(trim(p_reference), ''), 'IBK-' || upper(substring(gen_random_uuid()::text, 1, 8)));

  INSERT INTO public.transactions (
    account_id, from_account, to_account, amount, amount_minor, currency,
    type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
  ) VALUES (
    v_to_acc.id, NULL, v_to_acc.id, v_amount, p_amount_minor, v_curr,
    'transfer_in', 'success',
    COALESCE(NULLIF(trim(p_from_owner_name), ''), v_from_bank),
    COALESCE(NULLIF(trim(p_from_account_no), ''), v_from_bank),
    v_ref,
    COALESCE(NULLIF(trim(p_note), ''), 'Interbank transfer from ' || v_from_bank),
    v_new_minor
  ) RETURNING id INTO v_tx_id;

  v_resp := jsonb_build_object(
    'status', 'success',
    'transactionId', v_tx_id::text,
    'reference', v_ref,
    'recipientName', v_to_owner_name,
    'balanceAfterMinor', v_new_minor,
    'duplicate', false
  );

  INSERT INTO public.interbank_idempotency (
    idempotency_key, direction, from_bank_code, to_bank_code,
    transaction_id, status, amount_minor, currency, response_json
  ) VALUES (
    v_key, 'inbound', v_from_bank, 'DEMOBANK',
    v_tx_id, 'success', p_amount_minor, v_curr, v_resp
  )
  ON CONFLICT (idempotency_key) DO UPDATE
  SET transaction_id = EXCLUDED.transaction_id,
      status = 'success',
      response_json = EXCLUDED.response_json,
      updated_at = now();

  -- Notify recipient if trigger from 00020 is absent
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc pr
    JOIN pg_namespace n ON n.oid = pr.pronamespace
    WHERE n.nspname = 'public' AND pr.proname = '_emit_transaction_notification'
  ) AND EXISTS (
    SELECT 1 FROM pg_proc pr
    JOIN pg_namespace n ON n.oid = pr.pronamespace
    WHERE n.nspname = 'public' AND pr.proname = 'create_notification'
  ) THEN
    v_formatted_amount := CASE
      WHEN v_curr = 'KHR' THEN to_char(v_amount, 'FM999,999,999,990') || ' ៛'
      ELSE '$' || to_char(v_amount, 'FM999,999,990.00')
    END;

    EXECUTE $n$
      SELECT public.create_notification(
        p_user_id := $1,
        p_type := 'money_received',
        p_title_key := 'notif.money_received.title',
        p_body_key := 'notif.money_received.body',
        p_params := $2,
        p_priority := 'high',
        p_dedupe_key := $3,
        p_related_entity_type := 'transfer',
        p_related_entity_id := $4,
        p_category := 'transaction',
        p_rendered_title := 'បានទទួលប្រាក់ឆ្លងធនាគារ ' || $5,
        p_rendered_body := 'គណនីរបស់អ្នកបានទទួលប្រាក់ ' || $5 || ' ពី ' || $6 || ' (' || $7 || ')។'
      )
    $n$ USING
      v_to_acc.user_id,
      jsonb_build_object(
        'amount', v_formatted_amount,
        'sender_name', COALESCE(NULLIF(trim(p_from_owner_name), ''), v_from_bank),
        'from_bank', v_from_bank
      ),
      'ibk_in:' || v_key,
      v_tx_id::text,
      v_formatted_amount,
      COALESCE(NULLIF(trim(p_from_owner_name), ''), v_from_bank),
      v_from_bank;
  END IF;

  RETURN v_resp || jsonb_build_object('http_status', 200);
END;
$$;

-- 5. Outbound prepare: verifies PIN & debits sender atomically as pending (DEMOBANK -> MYBANK)
CREATE OR REPLACE FUNCTION public.interbank_outbound_prepare(
  p_user_id uuid,
  p_from_account_id uuid,
  p_to_bank_code text,
  p_to_account_no text,
  p_to_name text,
  p_amount_minor bigint,
  p_note text,
  p_idempotency_key text,
  p_pin text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_profile public.profiles%ROWTYPE;
  v_from_acc public.accounts%ROWTYPE;
  v_existing public.interbank_idempotency%ROWTYPE;
  v_clean_to text := regexp_replace(COALESCE(p_to_account_no, ''), '\s+', '', 'g');
  v_to_bank text := upper(trim(COALESCE(p_to_bank_code, 'MYBANK')));
  v_key text := trim(COALESCE(p_idempotency_key, ''));
  v_cur_minor bigint;
  v_cur_avail bigint;
  v_new_minor bigint;
  v_new_avail bigint;
  v_amount numeric(18,2);
  v_transfer_id uuid;
  v_tx_id uuid;
  v_ref text;
BEGIN
  IF p_user_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'http_status', 401, 'error', 'UNAUTHORIZED');
  END IF;
  IF v_key = '' THEN
    RETURN jsonb_build_object('ok', false, 'http_status', 400, 'error', 'IDEMPOTENCY_KEY_REQUIRED');
  END IF;
  IF p_amount_minor IS NULL OR p_amount_minor <= 0 THEN
    RETURN jsonb_build_object('ok', false, 'http_status', 400, 'error', 'INVALID_AMOUNT');
  END IF;

  -- Check PIN against profiles.pin_hash
  SELECT * INTO v_profile FROM public.profiles WHERE id = p_user_id FOR UPDATE;
  IF v_profile.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'http_status', 401, 'error', 'UNAUTHORIZED');
  END IF;
  IF v_profile.pin_locked_until IS NOT NULL AND v_profile.pin_locked_until > now() THEN
    RETURN jsonb_build_object('ok', false, 'http_status', 423, 'error', 'PIN_LOCKED');
  END IF;
  IF v_profile.pin_hash IS NULL OR extensions.crypt(COALESCE(p_pin, ''), v_profile.pin_hash) <> v_profile.pin_hash THEN
    UPDATE public.profiles
    SET pin_failed_attempts = COALESCE(pin_failed_attempts, 0) + 1,
        pin_locked_until = CASE
          WHEN COALESCE(pin_failed_attempts, 0) + 1 >= 5 THEN now() + interval '15 minutes'
          ELSE NULL
        END
    WHERE id = p_user_id;
    RETURN jsonb_build_object('ok', false, 'http_status', 400, 'error', 'INVALID_PIN');
  END IF;

  UPDATE public.profiles
  SET pin_failed_attempts = 0, pin_locked_until = NULL
  WHERE id = p_user_id;

  -- Check idempotency
  SELECT * INTO v_existing
  FROM public.interbank_idempotency
  WHERE idempotency_key = v_key
  FOR UPDATE;
  IF v_existing.idempotency_key IS NOT NULL AND v_existing.status = 'success' THEN
    RETURN jsonb_build_object(
      'ok', true,
      'alreadyCompleted', true,
      'transferId', v_existing.transfer_id::text,
      'transactionId', v_existing.transaction_id::text
    );
  END IF;

  SELECT * INTO v_from_acc
  FROM public.accounts
  WHERE id = p_from_account_id AND user_id = p_user_id
  FOR UPDATE;

  IF v_from_acc.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'http_status', 404, 'error', 'ACCOUNT_NOT_FOUND');
  END IF;
  IF COALESCE(v_from_acc.status, 'active') <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'http_status', 400, 'error', 'ACCOUNT_FROZEN');
  END IF;

  v_cur_minor := CASE
    WHEN COALESCE(v_from_acc.balance_minor, 0) = 0 AND COALESCE(v_from_acc.balance, 0) > 0
      THEN round(v_from_acc.balance * 100)::bigint
    ELSE COALESCE(v_from_acc.balance_minor, 0)
  END;
  v_cur_avail := CASE
    WHEN v_from_acc.available_balance_minor IS NULL
      OR (v_from_acc.available_balance_minor = 0 AND v_cur_minor > 0)
      THEN v_cur_minor
    ELSE v_from_acc.available_balance_minor
  END;

  IF v_cur_avail < p_amount_minor THEN
    RETURN jsonb_build_object('ok', false, 'http_status', 400, 'error', 'INSUFFICIENT_FUNDS');
  END IF;

  v_new_minor := v_cur_minor - p_amount_minor;
  v_new_avail := GREATEST(0, v_cur_avail - p_amount_minor);
  v_amount := (p_amount_minor::numeric / 100.0);

  UPDATE public.accounts
  SET balance_minor = v_new_minor,
      available_balance_minor = v_new_avail,
      balance = (v_new_minor::numeric / 100.0)
  WHERE id = v_from_acc.id;

  INSERT INTO public.transfers (
    user_id, from_account_id, type, to_account_number, to_bank_code, to_name,
    amount_minor, fee_minor, currency, note, status, idempotency_key
  ) VALUES (
    p_user_id, v_from_acc.id, 'interbank', v_clean_to, v_to_bank,
    COALESCE(NULLIF(trim(p_to_name), ''), v_clean_to),
    p_amount_minor, 0, v_from_acc.currency, p_note, 'pending',
    COALESCE(NULLIF(v_key, '')::uuid, gen_random_uuid())
  ) RETURNING id INTO v_transfer_id;

  v_ref := 'IBK-' || upper(substring(v_transfer_id::text, 1, 8));

  INSERT INTO public.transactions (
    account_id, from_account, to_account, amount, amount_minor, currency,
    type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
  ) VALUES (
    v_from_acc.id, v_from_acc.id, NULL, v_amount, p_amount_minor, v_from_acc.currency,
    'transfer_out', 'pending',
    COALESCE(NULLIF(trim(p_to_name), ''), v_clean_to) || ' (' || v_to_bank || ')',
    v_clean_to, v_ref, p_note, v_new_minor
  ) RETURNING id INTO v_tx_id;

  INSERT INTO public.interbank_idempotency (
    idempotency_key, direction, from_bank_code, to_bank_code,
    transfer_id, transaction_id, status, amount_minor, currency
  ) VALUES (
    v_key, 'outbound', 'DEMOBANK', v_to_bank,
    v_transfer_id, v_tx_id, 'pending', p_amount_minor, v_from_acc.currency
  )
  ON CONFLICT (idempotency_key) DO UPDATE
  SET transfer_id = EXCLUDED.transfer_id,
      transaction_id = EXCLUDED.transaction_id,
      status = 'pending',
      updated_at = now();

  RETURN jsonb_build_object(
    'ok', true,
    'alreadyCompleted', false,
    'transferId', v_transfer_id::text,
    'transactionId', v_tx_id::text,
    'reference', v_ref,
    'fromAccountNo', COALESCE(v_from_acc.account_no, v_from_acc.account_number),
    'fromOwnerName', COALESCE(NULLIF(trim(v_profile.full_name), ''), 'Demo Bank User'),
    'currency', v_from_acc.currency,
    'balanceAfterMinor', v_new_minor
  );
END;
$$;

-- 6. Outbound finalize (after partner MYBANK returns 200 OK)
CREATE OR REPLACE FUNCTION public.interbank_outbound_finalize(
  p_idempotency_key text,
  p_transfer_id uuid,
  p_transaction_id uuid,
  p_partner_tx_id text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  UPDATE public.transfers
  SET status = 'success'
  WHERE id = p_transfer_id;

  UPDATE public.transactions
  SET status = 'success'
  WHERE id = p_transaction_id;

  UPDATE public.interbank_idempotency
  SET status = 'success',
      response_json = jsonb_build_object('partnerTransactionId', p_partner_tx_id),
      updated_at = now()
  WHERE idempotency_key = p_idempotency_key;
END;
$$;

-- 7. Outbound compensating refund (Saga rollback if partner MYBANK fails / times out)
CREATE OR REPLACE FUNCTION public.interbank_outbound_refund(
  p_idempotency_key text,
  p_transfer_id uuid,
  p_transaction_id uuid,
  p_reason text DEFAULT 'PARTNER_CREDIT_FAILED'
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_trf public.transfers%ROWTYPE;
  v_acc public.accounts%ROWTYPE;
  v_new_minor bigint;
  v_new_avail bigint;
BEGIN
  SELECT * INTO v_trf FROM public.transfers WHERE id = p_transfer_id FOR UPDATE;
  IF v_trf.id IS NULL OR v_trf.status = 'failed' THEN
    RETURN;
  END IF;

  SELECT * INTO v_acc FROM public.accounts WHERE id = v_trf.from_account_id FOR UPDATE;
  IF v_acc.id IS NOT NULL THEN
    v_new_minor := COALESCE(v_acc.balance_minor, 0) + v_trf.amount_minor;
    v_new_avail := COALESCE(v_acc.available_balance_minor, 0) + v_trf.amount_minor;

    UPDATE public.accounts
    SET balance_minor = v_new_minor,
        available_balance_minor = v_new_avail,
        balance = (v_new_minor::numeric / 100.0)
    WHERE id = v_acc.id;
  END IF;

  UPDATE public.transfers
  SET status = 'failed',
      failure_reason = left(COALESCE(p_reason, 'PARTNER_CREDIT_FAILED'), 200)
  WHERE id = p_transfer_id;

  UPDATE public.transactions
  SET status = 'failed'
  WHERE id = p_transaction_id;

  UPDATE public.interbank_idempotency
  SET status = 'failed',
      response_json = jsonb_build_object('error', p_reason),
      updated_at = now()
  WHERE idempotency_key = p_idempotency_key;
END;
$$;

REVOKE ALL ON FUNCTION public.interbank_inbound_lookup(text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.interbank_inbound_credit(text, text, text, text, text, bigint, text, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.interbank_outbound_prepare(uuid, uuid, text, text, text, bigint, text, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.interbank_outbound_finalize(text, uuid, uuid, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.interbank_outbound_refund(text, uuid, uuid, text) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.interbank_inbound_lookup(text, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.interbank_inbound_credit(text, text, text, text, text, bigint, text, text, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.interbank_outbound_prepare(uuid, uuid, text, text, text, bigint, text, text, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.interbank_outbound_finalize(text, uuid, uuid, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.interbank_outbound_refund(text, uuid, uuid, text) TO service_role;

