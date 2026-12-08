-- 00010_transaction_history_and_mock_actions.sql
-- Phase 4: Core Banking Transaction History, Filters & Mock Actions (Deposit / Transfer)

-- 1. Ensure type check or enum supports core banking transaction types:
-- deposit, withdraw, transfer_in, transfer_out, payment, fee, qr_payment, transfer
ALTER TABLE public.transactions
  DROP CONSTRAINT IF EXISTS transactions_type_check;

ALTER TABLE public.transactions
  ADD CONSTRAINT transactions_type_check
  CHECK (type IN ('deposit', 'withdraw', 'transfer_in', 'transfer_out', 'transfer', 'payment', 'fee', 'qr_payment'));

-- Ensure status check supports success, pending, failed
ALTER TABLE public.transactions
  DROP CONSTRAINT IF EXISTS transactions_status_check;

ALTER TABLE public.transactions
  ADD CONSTRAINT transactions_status_check
  CHECK (status IN ('success', 'pending', 'failed'));

-- 2. Mock Deposit RPC (Atomic balance update & immutable transaction insertion)
CREATE OR REPLACE FUNCTION public.mock_deposit(
  p_account_id uuid,
  p_amount_minor bigint,
  p_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_acc public.accounts%ROWTYPE;
  v_new_balance bigint;
  v_ref text;
  v_tx_id uuid;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_amount_minor <= 0 THEN
    RAISE EXCEPTION 'Amount must be greater than zero' USING ERRCODE = '22003';
  END IF;

  -- Verify account ownership and active status
  SELECT * INTO v_acc
  FROM public.accounts
  WHERE id = p_account_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Account not found' USING ERRCODE = 'P0002';
  END IF;

  IF v_acc.status != 'active' THEN
    RAISE EXCEPTION 'Account is %', v_acc.status USING ERRCODE = '55000';
  END IF;

  -- Atomic balance increment
  v_new_balance := v_acc.balance_minor + p_amount_minor;

  UPDATE public.accounts
  SET balance_minor = v_new_balance,
      available_balance_minor = available_balance_minor + p_amount_minor,
      balance = (v_new_balance / 100.0)
  WHERE id = p_account_id;

  v_ref := 'DEP-' || upper(substring(gen_random_uuid()::text, 1, 8));

  -- Insert immutable transaction record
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
    balance_after_minor,
    created_at
  ) VALUES (
    v_acc.id,
    NULL,
    v_acc.account_number,
    (p_amount_minor / 100.0),
    p_amount_minor,
    v_acc.currency,
    'deposit',
    'success',
    'Self Deposit',
    v_acc.account_number,
    v_ref,
    COALESCE(p_note, 'Demo funds deposit'),
    v_new_balance,
    now()
  )
  RETURNING id INTO v_tx_id;

  -- Audit log entry
  INSERT INTO public.audit_logs (user_id, action, metadata)
  VALUES (
    v_uid,
    'mock_deposit',
    jsonb_build_object(
      'account_id', v_acc.id,
      'amount_minor', p_amount_minor,
      'currency', v_acc.currency,
      'transaction_id', v_tx_id
    )
  );

  SELECT to_jsonb(t) INTO v_result
  FROM public.transactions t
  WHERE t.id = v_tx_id;

  RETURN v_result;
END;
$$;

GRANT EXECUTE ON FUNCTION public.mock_deposit(uuid, bigint, text) TO authenticated;

-- 3. Mock Transfer RPC (Atomic balance deduction & immutable transaction insertion)
CREATE OR REPLACE FUNCTION public.mock_transfer(
  p_from_account_id uuid,
  p_to_account text,
  p_amount_minor bigint,
  p_counterparty_name text DEFAULT NULL,
  p_reference text DEFAULT NULL,
  p_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_sender public.accounts%ROWTYPE;
  v_receiver public.accounts%ROWTYPE;
  v_new_sender_balance bigint;
  v_ref text;
  v_tx_id uuid;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_amount_minor <= 0 THEN
    RAISE EXCEPTION 'Amount must be greater than zero' USING ERRCODE = '22003';
  END IF;

  -- Lock sender account
  SELECT * INTO v_sender
  FROM public.accounts
  WHERE id = p_from_account_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Sender account not found' USING ERRCODE = 'P0002';
  END IF;

  IF v_sender.status != 'active' THEN
    RAISE EXCEPTION 'Account is %', v_sender.status USING ERRCODE = '55000';
  END IF;

  IF v_sender.available_balance_minor < p_amount_minor THEN
    RAISE EXCEPTION 'Insufficient funds' USING ERRCODE = '54023';
  END IF;

  -- Atomic deduction
  v_new_sender_balance := v_sender.balance_minor - p_amount_minor;

  UPDATE public.accounts
  SET balance_minor = v_new_sender_balance,
      available_balance_minor = available_balance_minor - p_amount_minor,
      balance = (v_new_sender_balance / 100.0)
  WHERE id = v_sender.id;

  v_ref := COALESCE(p_reference, 'TRF-' || upper(substring(gen_random_uuid()::text, 1, 8)));

  -- Insert outgoing transaction for sender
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
    balance_after_minor,
    created_at
  ) VALUES (
    v_sender.id,
    v_sender.account_number,
    p_to_account,
    (p_amount_minor / 100.0),
    p_amount_minor,
    v_sender.currency,
    'transfer_out',
    'success',
    COALESCE(p_counterparty_name, 'Transfer Recipient'),
    p_to_account,
    v_ref,
    COALESCE(p_note, 'Funds transfer'),
    v_new_sender_balance,
    now()
  )
  RETURNING id INTO v_tx_id;

  -- If receiver account is inside our DB, credit it atomically
  SELECT * INTO v_receiver
  FROM public.accounts
  WHERE (account_number = p_to_account OR account_no = p_to_account)
    AND currency = v_sender.currency
  FOR UPDATE;

  IF FOUND AND v_receiver.status = 'active' THEN
    UPDATE public.accounts
    SET balance_minor = balance_minor + p_amount_minor,
        available_balance_minor = available_balance_minor + p_amount_minor,
        balance = ((balance_minor + p_amount_minor) / 100.0)
    WHERE id = v_receiver.id;

    -- Insert incoming transaction for receiver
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
      balance_after_minor,
      created_at
    ) VALUES (
      v_receiver.id,
      v_sender.account_number,
      v_receiver.account_number,
      (p_amount_minor / 100.0),
      p_amount_minor,
      v_receiver.currency,
      'transfer_in',
      'success',
      v_sender.nickname,
      v_sender.account_number,
      v_ref,
      COALESCE(p_note, 'Funds transfer received'),
      v_receiver.balance_minor + p_amount_minor,
      now()
    );
  END IF;

  -- Audit log
  INSERT INTO public.audit_logs (user_id, action, metadata)
  VALUES (
    v_uid,
    'mock_transfer',
    jsonb_build_object(
      'from_account_id', v_sender.id,
      'to_account', p_to_account,
      'amount_minor', p_amount_minor,
      'currency', v_sender.currency,
      'transaction_id', v_tx_id
    )
  );

  SELECT to_jsonb(t) INTO v_result
  FROM public.transactions t
  WHERE t.id = v_tx_id;

  RETURN v_result;
END;
$$;

GRANT EXECUTE ON FUNCTION public.mock_transfer(uuid, text, bigint, text, text, text) TO authenticated;

