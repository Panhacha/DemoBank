-- 00006_bill_payments.sql
-- Support for simulated phone top-up and utility bill payments.

-- 1. Extend transactions.type CHECK constraint to allow 'top_up' and 'bill_payment'
ALTER TABLE public.transactions DROP CONSTRAINT IF EXISTS transactions_type_check;
ALTER TABLE public.transactions ADD CONSTRAINT transactions_type_check
  CHECK (type IN ('transfer', 'qr_payment', 'top_up', 'bill_payment'));

-- 2. Atomic RPC for bill payment and phone top-up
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
  v_user_id uuid;
  v_pin_hash text;
  v_failed_attempts integer;
  v_locked_until timestamptz;
  v_account_user_id uuid;
  v_account_currency text;
  v_current_balance numeric(18,2);
  v_new_balance numeric(18,2);
  v_tx_id uuid;
  v_note text;
BEGIN
  v_user_id := auth.uid();
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = 'P0001';
  END IF;

  IF p_amount IS NULL OR p_amount <= 0 THEN
    RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = 'P0002';
  END IF;

  IF p_type NOT IN ('top_up', 'bill_payment') THEN
    RAISE EXCEPTION 'INVALID_PAYMENT_TYPE' USING ERRCODE = 'P0003';
  END IF;

  -- 1. Verify PIN and account lock status
  SELECT pin_hash, pin_failed_attempts, pin_locked_until
    INTO v_pin_hash, v_failed_attempts, v_locked_until
    FROM public.profiles
   WHERE id = v_user_id
     FOR UPDATE;

  IF NOT FOUND OR v_pin_hash IS NULL THEN
    RAISE EXCEPTION 'PIN_NOT_SET' USING ERRCODE = 'P0004';
  END IF;

  IF v_locked_until IS NOT NULL AND v_locked_until > now() THEN
    RAISE EXCEPTION 'PIN_LOCKED' USING ERRCODE = 'P0005';
  END IF;

  IF crypt(p_pin, v_pin_hash) <> v_pin_hash THEN
    v_failed_attempts := v_failed_attempts + 1;
    IF v_failed_attempts >= 5 THEN
      UPDATE public.profiles
         SET pin_failed_attempts = v_failed_attempts,
             pin_locked_until = now() + interval '5 minutes'
       WHERE id = v_user_id;
      RAISE EXCEPTION 'PIN_LOCKED' USING ERRCODE = 'P0005';
    ELSE
      UPDATE public.profiles
         SET pin_failed_attempts = v_failed_attempts
       WHERE id = v_user_id;
      RAISE EXCEPTION 'INVALID_PIN' USING ERRCODE = 'P0006';
    END IF;
  END IF;

  -- Reset failed PIN attempts on successful PIN
  UPDATE public.profiles
     SET pin_failed_attempts = 0,
         pin_locked_until = NULL
   WHERE id = v_user_id;

  -- 2. Lock and verify source account
  SELECT user_id, currency, balance
    INTO v_account_user_id, v_account_currency, v_current_balance
    FROM public.accounts
   WHERE id = p_from_account
     FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0007';
  END IF;

  IF v_account_user_id <> v_user_id THEN
    RAISE EXCEPTION 'FORBIDDEN_ACCOUNT' USING ERRCODE = 'P0008';
  END IF;

  IF v_current_balance < p_amount THEN
    RAISE EXCEPTION 'INSUFFICIENT_FUNDS' USING ERRCODE = 'P0009';
  END IF;

  -- 3. Deduct balance from source account
  v_new_balance := v_current_balance - p_amount;
  UPDATE public.accounts
     SET balance = v_new_balance
   WHERE id = p_from_account;

  -- 4. Record transaction in ledger
  v_note := COALESCE(p_biller, 'Payment') || ': ' || COALESCE(p_reference, '');
  INSERT INTO public.transactions (
    from_account,
    to_account,
    amount,
    currency,
    type,
    status,
    note
  ) VALUES (
    p_from_account,
    NULL,
    p_amount,
    v_account_currency,
    p_type,
    'success',
    v_note
  )
  RETURNING id INTO v_tx_id;

  RETURN jsonb_build_object(
    'success', true,
    'transaction_id', v_tx_id,
    'new_balance', v_new_balance,
    'currency', v_account_currency,
    'type', p_type,
    'biller', p_biller,
    'reference', p_reference,
    'amount', p_amount,
    'timestamp', now()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.pay_bill_or_topup(uuid, numeric, text, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.pay_bill_or_topup(uuid, numeric, text, text, text, text) TO authenticated;

