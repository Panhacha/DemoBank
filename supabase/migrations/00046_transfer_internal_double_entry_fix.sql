-- ============================================================================
-- 00046_transfer_internal_double_entry_fix.sql
-- Ensures atomic double-entry accounting on internal transfers:
--   1. Backfills out-of-sync balance_minor / available_balance_minor / account_number
--      and ensures transactions schema & constraints support transfer_in/transfer_out.
--   2. Publishes accounts, transactions & transfers to supabase_realtime.
--   3. Deducts balance_minor, available_balance_minor & balance from Account 1.
--   4. Credits balance_minor, available_balance_minor & balance to Account 2.
--   5. Inserts BOTH `transfer_out` (Sender) and `transfer_in` (Recipient)
--      immutable transaction rows into public.transactions.
--   6. Notifies Recipient via create_notification if transaction-alert trigger is absent.
-- ============================================================================

-- A. Ensure required columns exist & repair any out-of-sync accounts rows
ALTER TABLE public.accounts
  ADD COLUMN IF NOT EXISTS account_number text,
  ADD COLUMN IF NOT EXISTS nickname text,
  ADD COLUMN IF NOT EXISTS type text DEFAULT 'savings',
  ADD COLUMN IF NOT EXISTS balance_minor bigint NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS available_balance_minor bigint NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS status text DEFAULT 'active',
  ADD COLUMN IF NOT EXISTS is_primary boolean NOT NULL DEFAULT false;

UPDATE public.accounts
SET account_number = account_no
WHERE account_number IS NULL AND account_no IS NOT NULL;

UPDATE public.accounts
SET account_no = account_number
WHERE account_no IS NULL AND account_number IS NOT NULL;

-- Sync balance_minor whenever an older migration updated `balance` without `balance_minor`
-- or when both were updated out of order.
UPDATE public.accounts
SET balance_minor = round(COALESCE(balance, 0) * 100)::bigint
WHERE balance_minor = 0 AND COALESCE(balance, 0) > 0;

UPDATE public.accounts
SET available_balance_minor = balance_minor
WHERE available_balance_minor IS NULL
   OR (available_balance_minor = 0 AND balance_minor > 0);

UPDATE public.accounts
SET balance = (balance_minor::numeric / 100.0)
WHERE balance_minor IS NOT NULL
  AND balance IS DISTINCT FROM (balance_minor::numeric / 100.0);

-- B. Ensure public.transactions has double-entry columns & type constraint
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS account_id uuid REFERENCES public.accounts(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS amount_minor bigint,
  ADD COLUMN IF NOT EXISTS counterparty_name text,
  ADD COLUMN IF NOT EXISTS counterparty_account text,
  ADD COLUMN IF NOT EXISTS reference text,
  ADD COLUMN IF NOT EXISTS balance_after_minor bigint;

ALTER TABLE public.transactions
  DROP CONSTRAINT IF EXISTS transactions_type_check;

ALTER TABLE public.transactions
  ADD CONSTRAINT transactions_type_check
  CHECK (type IN (
    'deposit', 'withdraw', 'transfer_in', 'transfer_out',
    'payment', 'qr_payment', 'top_up', 'interest', 'transfer'
  ));

-- C. Ensure Realtime broadcasts balance & ledger changes to Recipient immediately
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    BEGIN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.accounts;
    EXCEPTION WHEN duplicate_object THEN NULL;
    END;
    BEGIN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.transactions;
    EXCEPTION WHEN duplicate_object THEN NULL;
    END;
    BEGIN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.transfers;
    EXCEPTION WHEN duplicate_object THEN NULL;
    END;
  END IF;
END
$$;

-- D. Hardened atomic transfer_internal RPC
CREATE OR REPLACE FUNCTION public.transfer_internal(
  p_from_account_id uuid,
  p_to_account_no text,
  p_amount_minor bigint,
  p_note text,
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_existing_id uuid;
  v_from_acc public.accounts%ROWTYPE;
  v_to_acc public.accounts%ROWTYPE;
  v_clean_to_no text;
  v_amount numeric(18,2);
  v_transfer_id uuid;
  v_daily_limit bigint := 50000000;
  v_per_tx_limit bigint := 10000000;
  v_spent_today bigint := 0;
  v_to_owner_name text;
  v_from_owner_name text;
  v_from_cur_minor bigint;
  v_from_avail_minor bigint;
  v_to_cur_minor bigint;
  v_to_avail_minor bigint;
  v_new_from_minor bigint;
  v_new_from_avail_minor bigint;
  v_new_to_minor bigint;
  v_new_to_avail_minor bigint;
  v_from_no text;
  v_to_no text;
  v_ref text;
  v_formatted_amount text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'IDEMPOTENCY_KEY_REQUIRED' USING ERRCODE = '22023';
  END IF;

  SELECT id INTO v_existing_id
  FROM public.transfers
  WHERE user_id = v_uid
    AND idempotency_key = p_idempotency_key;
  IF v_existing_id IS NOT NULL THEN
    RETURN v_existing_id;
  END IF;

  IF p_amount_minor IS NULL OR p_amount_minor <= 0 THEN
    RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = '22023';
  END IF;
  v_amount := (p_amount_minor::numeric / 100.0);

  v_clean_to_no := regexp_replace(COALESCE(p_to_account_no, ''), '\s+', '', 'g');
  IF v_clean_to_no = '' THEN
    RAISE EXCEPTION 'INVALID_ACCOUNT' USING ERRCODE = '22023';
  END IF;

  -- Lock source account
  SELECT * INTO v_from_acc
  FROM public.accounts
  WHERE id = p_from_account_id
    AND user_id = v_uid
  FOR UPDATE;

  IF v_from_acc.id IS NULL THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;
  IF COALESCE(v_from_acc.status, 'active') <> 'active' THEN
    RAISE EXCEPTION 'ACCOUNT_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  v_from_cur_minor := CASE
    WHEN COALESCE(v_from_acc.balance_minor, 0) = 0 AND COALESCE(v_from_acc.balance, 0) > 0
      THEN round(v_from_acc.balance * 100)::bigint
    ELSE COALESCE(v_from_acc.balance_minor, 0)
  END;
  v_from_avail_minor := CASE
    WHEN v_from_acc.available_balance_minor IS NULL
      OR (v_from_acc.available_balance_minor = 0 AND v_from_cur_minor > 0)
      THEN v_from_cur_minor
    ELSE v_from_acc.available_balance_minor
  END;

  IF v_from_avail_minor < p_amount_minor THEN
    RAISE EXCEPTION 'INSUFFICIENT_FUNDS' USING ERRCODE = 'P0001';
  END IF;

  -- Lock destination account (match either account_no or account_number)
  SELECT * INTO v_to_acc
  FROM public.accounts
  WHERE account_no = v_clean_to_no
     OR account_number = v_clean_to_no
  FOR UPDATE;

  IF v_to_acc.id IS NULL THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;
  IF v_to_acc.id = v_from_acc.id THEN
    RAISE EXCEPTION 'SAME_ACCOUNT' USING ERRCODE = 'P0001';
  END IF;
  IF COALESCE(v_to_acc.status, 'active') <> 'active' THEN
    RAISE EXCEPTION 'RECIPIENT_FROZEN' USING ERRCODE = 'P0001';
  END IF;
  IF v_from_acc.currency <> v_to_acc.currency THEN
    RAISE EXCEPTION 'CURRENCY_MISMATCH' USING ERRCODE = 'P0001';
  END IF;

  -- Enforce daily and per-transaction limits
  SELECT daily_limit_minor, per_transaction_limit_minor
  INTO v_daily_limit, v_per_tx_limit
  FROM public.transfer_limits
  WHERE user_id = v_uid
    AND currency = v_from_acc.currency;

  IF v_per_tx_limit IS NOT NULL AND p_amount_minor > v_per_tx_limit THEN
    RAISE EXCEPTION 'PER_TRANSACTION_LIMIT_EXCEEDED' USING ERRCODE = 'P0001';
  END IF;

  SELECT COALESCE(SUM(amount_minor), 0)
  INTO v_spent_today
  FROM public.transfers
  WHERE user_id = v_uid
    AND currency = v_from_acc.currency
    AND status = 'success'
    AND created_at >= date_trunc('day', now());

  IF v_daily_limit IS NOT NULL AND (v_spent_today + p_amount_minor) > v_daily_limit THEN
    RAISE EXCEPTION 'DAILY_LIMIT_EXCEEDED' USING ERRCODE = 'P0001';
  END IF;

  -- Optional KYC tier limit check if deployed
  IF EXISTS (
    SELECT 1 FROM pg_proc pr
    JOIN pg_namespace n ON n.oid = pr.pronamespace
    WHERE n.nspname = 'public' AND pr.proname = 'check_kyc_transfer_limit'
  ) THEN
    PERFORM public.check_kyc_transfer_limit(v_uid, p_amount_minor, v_from_acc.currency);
  END IF;

  SELECT full_name INTO v_from_owner_name FROM public.profiles WHERE id = v_uid;
  SELECT full_name INTO v_to_owner_name FROM public.profiles WHERE id = v_to_acc.user_id;

  v_from_no := COALESCE(v_from_acc.account_no, v_from_acc.account_number);
  v_to_no := COALESCE(v_to_acc.account_no, v_to_acc.account_number, v_clean_to_no);

  -- Compute defensive minor balances so un-backfilled recipient balances are preserved
  v_to_cur_minor := CASE
    WHEN COALESCE(v_to_acc.balance_minor, 0) = 0 AND COALESCE(v_to_acc.balance, 0) > 0
      THEN round(v_to_acc.balance * 100)::bigint
    ELSE COALESCE(v_to_acc.balance_minor, 0)
  END;
  v_to_avail_minor := CASE
    WHEN v_to_acc.available_balance_minor IS NULL
      OR (v_to_acc.available_balance_minor = 0 AND v_to_cur_minor > 0)
      THEN v_to_cur_minor
    ELSE v_to_acc.available_balance_minor
  END;

  v_new_from_minor := v_from_cur_minor - p_amount_minor;
  v_new_from_avail_minor := GREATEST(0, v_from_avail_minor - p_amount_minor);
  v_new_to_minor := v_to_cur_minor + p_amount_minor;
  v_new_to_avail_minor := v_to_avail_minor + p_amount_minor;

  -- Atomic debit on Account 1 & credit on Account 2
  UPDATE public.accounts
  SET balance_minor = v_new_from_minor,
      available_balance_minor = v_new_from_avail_minor,
      balance = (v_new_from_minor::numeric / 100.0)
  WHERE id = v_from_acc.id;

  UPDATE public.accounts
  SET balance_minor = v_new_to_minor,
      available_balance_minor = v_new_to_avail_minor,
      balance = (v_new_to_minor::numeric / 100.0)
  WHERE id = v_to_acc.id;

  INSERT INTO public.transfers (
    user_id, from_account_id, type, to_account_number, to_bank_code, to_name,
    amount_minor, fee_minor, currency, note, status, idempotency_key
  ) VALUES (
    v_uid, v_from_acc.id, 'internal', v_to_no, 'DEMO',
    COALESCE(v_to_owner_name, v_to_no),
    p_amount_minor, 0, v_from_acc.currency, p_note, 'success', p_idempotency_key
  ) RETURNING id INTO v_transfer_id;

  v_ref := 'TRF-' || upper(substring(v_transfer_id::text, 1, 8));

  -- Sender debit ledger row
  INSERT INTO public.transactions (
    account_id, from_account, to_account, amount, amount_minor, currency,
    type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
  ) VALUES (
    v_from_acc.id, v_from_acc.id, v_to_acc.id, v_amount, p_amount_minor, v_from_acc.currency,
    'transfer_out', 'success', COALESCE(v_to_owner_name, v_to_no), v_to_no,
    v_ref, p_note, v_new_from_minor
  );

  -- Recipient credit ledger row
  INSERT INTO public.transactions (
    account_id, from_account, to_account, amount, amount_minor, currency,
    type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
  ) VALUES (
    v_to_acc.id, v_from_acc.id, v_to_acc.id, v_amount, p_amount_minor, v_to_acc.currency,
    'transfer_in', 'success', COALESCE(v_from_owner_name, v_from_no),
    v_from_no, v_ref, p_note, v_new_to_minor
  );

  -- Notify recipient manually ONLY if 00020 transaction alert trigger is not installed
  IF v_to_acc.user_id IS DISTINCT FROM v_uid
     AND NOT EXISTS (
       SELECT 1 FROM pg_proc pr
       JOIN pg_namespace n ON n.oid = pr.pronamespace
       WHERE n.nspname = 'public' AND pr.proname = '_emit_transaction_notification'
     )
     AND EXISTS (
       SELECT 1 FROM pg_proc pr
       JOIN pg_namespace n ON n.oid = pr.pronamespace
       WHERE n.nspname = 'public' AND pr.proname = 'create_notification'
     ) THEN
    v_formatted_amount := CASE
      WHEN v_from_acc.currency = 'KHR' THEN to_char(v_amount, 'FM999,999,999,990') || ' ៛'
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
        p_rendered_title := 'បានទទួលប្រាក់ ' || $5,
        p_rendered_body := 'គណនីរបស់អ្នកបានទទួលប្រាក់ ' || $5 || ' ពី ' || $6 || '។'
      )
    $n$ USING
      v_to_acc.user_id,
      jsonb_build_object(
        'amount', v_formatted_amount,
        'sender_name', COALESCE(v_from_owner_name, v_from_no),
        'account_no', v_to_no
      ),
      'tx_in:' || v_transfer_id::text,
      v_transfer_id::text,
      v_formatted_amount,
      COALESCE(v_from_owner_name, v_from_no);
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'TRANSFER_INTERNAL',
    'transfers',
    v_transfer_id::text,
    jsonb_build_object(
      'from_account', v_from_no,
      'to_account', v_to_no,
      'amount_minor', p_amount_minor,
      'currency', v_from_acc.currency,
      'from_balance_after_minor', v_new_from_minor,
      'to_balance_after_minor', v_new_to_minor,
      'idempotency_key', p_idempotency_key
    ),
    jsonb_build_object('transfer_id', v_transfer_id)
  );

  RETURN v_transfer_id;
END;
$$;

REVOKE ALL ON FUNCTION public.transfer_internal(uuid, text, bigint, text, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.transfer_internal(uuid, text, bigint, text, uuid) TO authenticated;
