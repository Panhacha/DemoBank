-- 00004_transfer_and_lookup_rpc.sql
-- Implements lookup_account and atomic transfer_funds RPCs with row-level locking.

CREATE OR REPLACE FUNCTION public.lookup_account(p_account_no text)
RETURNS TABLE (account_no text, owner_name text, currency text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_clean_no text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  v_clean_no := regexp_replace(COALESCE(p_account_no, ''), '\s+', '', 'g');
  IF v_clean_no !~ '^[0-9]{9}$' THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    a.account_no,
    p.full_name AS owner_name,
    a.currency
  FROM public.accounts a
  JOIN public.profiles p ON p.id = a.user_id
  WHERE a.account_no = v_clean_no
  LIMIT 1;
END;
$$;

CREATE OR REPLACE FUNCTION public.transfer_funds(
  p_from_account uuid,
  p_to_account_no text,
  p_amount numeric,
  p_note text,
  p_pin text,
  p_type text DEFAULT 'transfer'
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_clean_to_no text;
  v_from_id uuid;
  v_to_id uuid;
  v_first_id uuid;
  v_second_id uuid;
  v_first_row public.accounts%ROWTYPE;
  v_second_row public.accounts%ROWTYPE;
  v_from_acc public.accounts%ROWTYPE;
  v_to_acc public.accounts%ROWTYPE;
  v_amount numeric(18,2);
  v_tx_id uuid;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_type IS NULL OR p_type NOT IN ('transfer', 'qr_payment') THEN
    RAISE EXCEPTION 'INVALID_TRANSFER_TYPE' USING ERRCODE = '22023';
  END IF;

  IF p_amount IS NULL OR p_amount <= 0 OR round(p_amount, 2) <> p_amount THEN
    RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = '22023';
  END IF;
  v_amount := p_amount::numeric(18,2);

  -- Verify caller's 6-digit PIN (propagates PIN_LOCKED / PIN_NOT_SET if triggered)
  IF NOT public.verify_pin(p_pin) THEN
    RAISE EXCEPTION 'INVALID_PIN' USING ERRCODE = 'P0001';
  END IF;

  -- Verify sender owns the source account
  SELECT id INTO v_from_id
  FROM public.accounts
  WHERE id = p_from_account
    AND user_id = v_uid;

  IF v_from_id IS NULL THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  -- Resolve recipient account by 9-digit account number
  v_clean_to_no := regexp_replace(COALESCE(p_to_account_no, ''), '\s+', '', 'g');
  SELECT id INTO v_to_id
  FROM public.accounts
  WHERE account_no = v_clean_to_no;

  IF v_to_id IS NULL THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_from_id = v_to_id THEN
    RAISE EXCEPTION 'SAME_ACCOUNT' USING ERRCODE = 'P0001';
  END IF;

  -- Lock both account rows in deterministic UUID order to prevent deadlocks
  v_first_id := LEAST(v_from_id, v_to_id);
  v_second_id := GREATEST(v_from_id, v_to_id);

  SELECT * INTO v_first_row
  FROM public.accounts
  WHERE id = v_first_id
  FOR UPDATE;

  SELECT * INTO v_second_row
  FROM public.accounts
  WHERE id = v_second_id
  FOR UPDATE;

  IF v_from_id = v_first_id THEN
    v_from_acc := v_first_row;
    v_to_acc := v_second_row;
  ELSE
    v_from_acc := v_second_row;
    v_to_acc := v_first_row;
  END IF;

  IF v_from_acc.currency <> v_to_acc.currency THEN
    RAISE EXCEPTION 'CURRENCY_MISMATCH' USING ERRCODE = 'P0001';
  END IF;

  IF v_from_acc.balance < v_amount THEN
    RAISE EXCEPTION 'INSUFFICIENT_FUNDS' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.accounts
  SET balance = balance - v_amount
  WHERE id = v_from_acc.id;

  UPDATE public.accounts
  SET balance = balance + v_amount
  WHERE id = v_to_acc.id;

  INSERT INTO public.transactions (
    from_account,
    to_account,
    amount,
    currency,
    type,
    status,
    note
  )
  VALUES (
    v_from_acc.id,
    v_to_acc.id,
    v_amount,
    v_from_acc.currency,
    p_type,
    'success',
    NULLIF(trim(COALESCE(p_note, '')), '')
  )
  RETURNING id INTO v_tx_id;

  RETURN v_tx_id;
END;
$$;

REVOKE ALL ON FUNCTION public.lookup_account(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.lookup_account(text) TO authenticated;

REVOKE ALL ON FUNCTION public.transfer_funds(uuid, text, numeric, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.transfer_funds(uuid, text, numeric, text, text, text) TO authenticated;

