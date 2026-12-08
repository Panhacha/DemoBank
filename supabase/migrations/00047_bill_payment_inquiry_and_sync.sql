-- ============================================================================
-- 00047_bill_payment_inquiry_and_sync.sql
-- Ensures `pay_bill_or_topup` RPC exists and atomically updates:
--   1. balance_minor, available_balance_minor & balance on public.accounts
--   2. Inserts `payment` or `top_up` immutable ledger row in public.transactions
--   3. Records audit_logs entry
-- ============================================================================

CREATE OR REPLACE FUNCTION public.pay_bill_or_topup(
  p_from_account uuid,
  p_amount numeric,
  p_type text,
  p_biller text,
  p_reference text,
  p_pin text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_acc public.accounts%ROWTYPE;
  v_amount_minor bigint;
  v_cur_minor bigint;
  v_cur_avail_minor bigint;
  v_new_minor bigint;
  v_new_avail_minor bigint;
  v_tx_type text;
  v_tx_id uuid;
  v_now timestamptz := now();
  v_ref text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_amount IS NULL OR p_amount <= 0 THEN
    RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = '22023';
  END IF;

  PERFORM public.verify_pin(p_pin);

  SELECT * INTO v_acc
  FROM public.accounts
  WHERE id = p_from_account
    AND user_id = v_uid
  FOR UPDATE;

  IF v_acc.id IS NULL THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;
  IF COALESCE(v_acc.status, 'active') <> 'active' THEN
    RAISE EXCEPTION 'ACCOUNT_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  v_amount_minor := round(p_amount * 100)::bigint;
  v_cur_minor := CASE
    WHEN COALESCE(v_acc.balance_minor, 0) = 0 AND COALESCE(v_acc.balance, 0) > 0
      THEN round(v_acc.balance * 100)::bigint
    ELSE COALESCE(v_acc.balance_minor, 0)
  END;
  v_cur_avail_minor := CASE
    WHEN v_acc.available_balance_minor IS NULL
      OR (v_acc.available_balance_minor = 0 AND v_cur_minor > 0)
      THEN v_cur_minor
    ELSE v_acc.available_balance_minor
  END;

  IF v_cur_avail_minor < v_amount_minor THEN
    RAISE EXCEPTION 'INSUFFICIENT_FUNDS' USING ERRCODE = 'P0001';
  END IF;

  v_new_minor := v_cur_minor - v_amount_minor;
  v_new_avail_minor := GREATEST(0, v_cur_avail_minor - v_amount_minor);

  UPDATE public.accounts
  SET balance_minor = v_new_minor,
      available_balance_minor = v_new_avail_minor,
      balance = (v_new_minor::numeric / 100.0)
  WHERE id = v_acc.id;

  v_tx_type := CASE
    WHEN lower(COALESCE(p_type, '')) IN ('top_up', 'topup') THEN 'top_up'
    ELSE 'payment'
  END;
  v_ref := 'PAY-' || upper(substring(gen_random_uuid()::text, 1, 8));

  INSERT INTO public.transactions (
    account_id,
    from_account,
    to_account,
    amount,
    amount_minor,
    currency,
    type,
    status,
    counterparty_name,
    counterparty_account,
    reference,
    note,
    balance_after_minor
  ) VALUES (
    v_acc.id,
    v_acc.id,
    NULL,
    (v_amount_minor::numeric / 100.0),
    v_amount_minor,
    v_acc.currency,
    v_tx_type,
    'success',
    COALESCE(NULLIF(trim(p_biller), ''), 'Utility Biller'),
    NULLIF(trim(p_reference), ''),
    v_ref,
    COALESCE(NULLIF(trim(p_biller), ''), 'Bill') || ': ' || COALESCE(trim(p_reference), ''),
    v_new_minor
  ) RETURNING id INTO v_tx_id;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    upper(v_tx_type),
    'transactions',
    v_tx_id::text,
    jsonb_build_object(
      'account_id', v_acc.id,
      'biller', p_biller,
      'reference', p_reference,
      'amount_minor', v_amount_minor,
      'currency', v_acc.currency
    ),
    jsonb_build_object('transaction_id', v_tx_id)
  );

  RETURN jsonb_build_object(
    'transaction_id', v_tx_id::text,
    'reference', v_ref,
    'timestamp', v_now
  );
END;
$$;

REVOKE ALL ON FUNCTION public.pay_bill_or_topup(uuid, numeric, text, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.pay_bill_or_topup(uuid, numeric, text, text, text, text) TO authenticated;

