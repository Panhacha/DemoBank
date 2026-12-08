-- 00008_account_management_rpc.sql
-- RPC functions for Phase 2: Open account, edit nickname, set primary, freeze, unfreeze, close account with PIN verification.

-- 1. RPC: create_account (choose type + currency + optional nickname)
CREATE OR REPLACE FUNCTION public.create_account(
  p_type text,
  p_currency text,
  p_nickname text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_type text := lower(trim(p_type));
  v_curr text := upper(trim(p_currency));
  v_acc_no text;
  v_is_primary boolean;
  v_new_account public.accounts%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF v_type NOT IN ('savings', 'current', 'fixed') THEN
    RAISE EXCEPTION 'INVALID_ACCOUNT_TYPE' USING ERRCODE = '22023';
  END IF;

  IF v_curr NOT IN ('USD', 'KHR') THEN
    RAISE EXCEPTION 'INVALID_CURRENCY' USING ERRCODE = '22023';
  END IF;

  -- Generate unique account number
  v_acc_no := public.generate_account_number();

  -- If user has no active account, make this primary
  SELECT NOT EXISTS (
    SELECT 1 FROM public.accounts WHERE user_id = v_uid AND is_primary = true AND status = 'active'
  ) INTO v_is_primary;

  INSERT INTO public.accounts (
    user_id,
    account_number,
    account_no,
    nickname,
    type,
    currency,
    balance,
    balance_minor,
    status,
    is_primary,
    created_at
  )
  VALUES (
    v_uid,
    v_acc_no,
    v_acc_no,
    NULLIF(trim(p_nickname), ''),
    v_type,
    v_curr,
    0.00,
    0,
    'active',
    v_is_primary,
    now()
  )
  RETURNING * INTO v_new_account;

  -- Audit log
  INSERT INTO public.audit_logs (user_id, action, metadata)
  VALUES (v_uid, 'account_created', jsonb_build_object(
    'account_id', v_new_account.id,
    'account_number', v_acc_no,
    'type', v_type,
    'currency', v_curr
  ));

  RETURN to_jsonb(v_new_account);
END;
$$;

-- 2. RPC: update_account_nickname
CREATE OR REPLACE FUNCTION public.update_account_nickname(
  p_account_id uuid,
  p_nickname text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  UPDATE public.accounts
  SET nickname = NULLIF(trim(p_nickname), '')
  WHERE id = p_account_id AND user_id = v_uid;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;
END;
$$;

-- 3. RPC: set_primary_account
CREATE OR REPLACE FUNCTION public.set_primary_account(
  p_account_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_status text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT status INTO v_status
  FROM public.accounts
  WHERE id = p_account_id AND user_id = v_uid;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_status <> 'active' THEN
    RAISE EXCEPTION 'CANNOT_SET_INACTIVE_PRIMARY' USING ERRCODE = 'P0001';
  END IF;

  -- Remove primary from other accounts of this user
  UPDATE public.accounts
  SET is_primary = false
  WHERE user_id = v_uid;

  -- Set target account as primary
  UPDATE public.accounts
  SET is_primary = true
  WHERE id = p_account_id AND user_id = v_uid;
END;
$$;

-- 4. RPC: freeze_account (PIN required)
CREATE OR REPLACE FUNCTION public.freeze_account(
  p_account_id uuid,
  p_pin text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_pin_ok boolean;
  v_status text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT public.verify_pin(p_pin) INTO v_pin_ok;
  IF NOT v_pin_ok THEN
    RAISE EXCEPTION 'WRONG_PIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT status INTO v_status
  FROM public.accounts
  WHERE id = p_account_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_status <> 'active' THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_ACTIVE' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.accounts
  SET status = 'frozen'
  WHERE id = p_account_id;

  INSERT INTO public.audit_logs (user_id, action, metadata)
  VALUES (v_uid, 'account_frozen', jsonb_build_object('account_id', p_account_id));
END;
$$;

-- 5. RPC: unfreeze_account (PIN required)
CREATE OR REPLACE FUNCTION public.unfreeze_account(
  p_account_id uuid,
  p_pin text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_pin_ok boolean;
  v_status text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT public.verify_pin(p_pin) INTO v_pin_ok;
  IF NOT v_pin_ok THEN
    RAISE EXCEPTION 'WRONG_PIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT status INTO v_status
  FROM public.accounts
  WHERE id = p_account_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_status <> 'frozen' THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.accounts
  SET status = 'active'
  WHERE id = p_account_id;

  INSERT INTO public.audit_logs (user_id, action, metadata)
  VALUES (v_uid, 'account_unfrozen', jsonb_build_object('account_id', p_account_id));
END;
$$;

-- 6. RPC: close_account (PIN required; balance must be 0)
CREATE OR REPLACE FUNCTION public.close_account(
  p_account_id uuid,
  p_pin text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_pin_ok boolean;
  v_status text;
  v_bal_minor bigint;
  v_bal numeric;
  v_is_primary boolean;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT public.verify_pin(p_pin) INTO v_pin_ok;
  IF NOT v_pin_ok THEN
    RAISE EXCEPTION 'WRONG_PIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT status, balance_minor, balance, is_primary
  INTO v_status, v_bal_minor, v_bal, v_is_primary
  FROM public.accounts
  WHERE id = p_account_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_status = 'closed' THEN
    RAISE EXCEPTION 'ACCOUNT_ALREADY_CLOSED' USING ERRCODE = 'P0001';
  END IF;

  -- Enforce zero balance check
  IF COALESCE(v_bal_minor, (v_bal * 100)::bigint, 0) > 0 THEN
    RAISE EXCEPTION 'ACCOUNT_BALANCE_POSITIVE' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.accounts
  SET status = 'closed', is_primary = false
  WHERE id = p_account_id;

  -- If this was primary, elect another active account if exists
  IF v_is_primary THEN
    UPDATE public.accounts
    SET is_primary = true
    WHERE id = (
      SELECT id FROM public.accounts
      WHERE user_id = v_uid AND status = 'active'
      LIMIT 1
    );
  END IF;

  INSERT INTO public.audit_logs (user_id, action, metadata)
  VALUES (v_uid, 'account_closed', jsonb_build_object('account_id', p_account_id));
END;
$$;

-- Grant execution to authenticated users
GRANT EXECUTE ON FUNCTION public.create_account TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_account_nickname TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_primary_account TO authenticated;
GRANT EXECUTE ON FUNCTION public.freeze_account TO authenticated;
GRANT EXECUTE ON FUNCTION public.unfreeze_account TO authenticated;
GRANT EXECUTE ON FUNCTION public.close_account TO authenticated;

