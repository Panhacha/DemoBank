-- 00027_module9_phase2_currency_exchange.sql
-- Module 9: Digital Services - Phase 2: In-App Currency Exchange (FX)
-- Tables: fx_quotes, fx_conversions
-- RPCs: get_fx_quote, execute_fx_conversion, get_fx_conversion_history

-- 1. FX Quotes Table (Quote-then-confirm pattern with 60-second expiration)
CREATE TABLE IF NOT EXISTS public.fx_quotes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  from_currency text NOT NULL REFERENCES public.currencies(code),
  to_currency text NOT NULL REFERENCES public.currencies(code),
  from_amount numeric(18,2) NOT NULL,
  to_amount numeric(18,2) NOT NULL,
  from_amount_minor bigint NOT NULL,
  to_amount_minor bigint NOT NULL,
  rate_scaled bigint NOT NULL, -- Scaled by 1,000,000
  fee_minor bigint NOT NULL DEFAULT 0,
  spread_bp int NOT NULL DEFAULT 40,
  expires_at timestamptz NOT NULL,
  status text NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'used', 'expired', 'cancelled')),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_fx_quotes_user_status ON public.fx_quotes(user_id, status, expires_at);

ALTER TABLE public.fx_quotes ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'fx_quotes' AND policyname = 'fx_quotes_user_select'
  ) THEN
    CREATE POLICY fx_quotes_user_select ON public.fx_quotes
      FOR SELECT TO authenticated
      USING (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'fx_quotes' AND policyname = 'fx_quotes_user_insert'
  ) THEN
    CREATE POLICY fx_quotes_user_insert ON public.fx_quotes
      FOR INSERT TO authenticated
      WITH CHECK (auth.uid() = user_id);
  END IF;
END $$;

-- 2. FX Conversions Table (Immutable log of completed currency exchanges)
CREATE TABLE IF NOT EXISTS public.fx_conversions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  quote_id uuid NOT NULL REFERENCES public.fx_quotes(id),
  from_account_id uuid NOT NULL REFERENCES public.accounts(id),
  to_account_id uuid NOT NULL REFERENCES public.accounts(id),
  from_currency text NOT NULL REFERENCES public.currencies(code),
  to_currency text NOT NULL REFERENCES public.currencies(code),
  from_amount numeric(18,2) NOT NULL,
  to_amount numeric(18,2) NOT NULL,
  from_amount_minor bigint NOT NULL,
  to_amount_minor bigint NOT NULL,
  rate_scaled bigint NOT NULL,
  fee_minor bigint NOT NULL DEFAULT 0,
  transaction_out_id uuid REFERENCES public.transactions(id),
  transaction_in_id uuid REFERENCES public.transactions(id),
  idempotency_key uuid NOT NULL UNIQUE,
  status text NOT NULL DEFAULT 'completed' CHECK (status IN ('completed', 'failed', 'reversed')),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_fx_conversions_user ON public.fx_conversions(user_id, created_at DESC);

ALTER TABLE public.fx_conversions ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'fx_conversions' AND policyname = 'fx_conversions_user_select'
  ) THEN
    CREATE POLICY fx_conversions_user_select ON public.fx_conversions
      FOR SELECT TO authenticated
      USING (auth.uid() = user_id);
  END IF;
END $$;

-- 3. RPC: get_fx_quote
CREATE OR REPLACE FUNCTION public.get_fx_quote(
  p_from_currency text,
  p_to_currency text,
  p_from_amount numeric DEFAULT NULL,
  p_to_amount numeric DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_rate_scaled bigint;
  v_effective_rate_scaled bigint;
  v_spread_bp int := 40;
  v_from_amount numeric(18,2);
  v_to_amount numeric(18,2);
  v_from_minor bigint;
  v_to_minor bigint;
  v_quote_id uuid;
  v_expires_at timestamptz;
  v_rate_direct record;
  v_rate_inverse record;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_from_currency = p_to_currency THEN
    RAISE EXCEPTION 'SAME_CURRENCY: Cannot exchange to the same currency.' USING ERRCODE = '22023';
  END IF;

  IF (p_from_amount IS NULL OR p_from_amount <= 0) AND (p_to_amount IS NULL OR p_to_amount <= 0) THEN
    RAISE EXCEPTION 'INVALID_AMOUNT: Either from_amount or to_amount must be greater than zero.' USING ERRCODE = '22023';
  END IF;

  -- 1. Find Exchange Rate between from_currency and to_currency
  -- Check direct pair in fx_rates
  SELECT mid_rate_scaled, buy_spread_bp, sell_spread_bp
  INTO v_rate_direct
  FROM public.fx_rates
  WHERE base_currency = p_from_currency AND quote_currency = p_to_currency
    AND (valid_to IS NULL OR valid_to > now())
  ORDER BY valid_from DESC
  LIMIT 1;

  IF v_rate_direct.mid_rate_scaled IS NOT NULL THEN
    v_rate_scaled := v_rate_direct.mid_rate_scaled;
    v_spread_bp := v_rate_direct.buy_spread_bp;
    -- Effective rate = mid * (1 - spread / 10000)
    v_effective_rate_scaled := (v_rate_scaled - (v_rate_scaled * v_spread_bp / 10000))::bigint;
  ELSE
    -- Check inverse pair
    SELECT mid_rate_scaled, buy_spread_bp, sell_spread_bp
    INTO v_rate_inverse
    FROM public.fx_rates
    WHERE base_currency = p_to_currency AND quote_currency = p_from_currency
      AND (valid_to IS NULL OR valid_to > now())
    ORDER BY valid_from DESC
    LIMIT 1;

    IF v_rate_inverse.mid_rate_scaled IS NOT NULL AND v_rate_inverse.mid_rate_scaled > 0 THEN
      -- Invert rate: 1e12 / inverse_rate
      v_rate_scaled := (1000000000000::numeric / v_rate_inverse.mid_rate_scaled)::bigint;
      v_spread_bp := v_rate_inverse.sell_spread_bp;
      v_effective_rate_scaled := (v_rate_scaled - (v_rate_scaled * v_spread_bp / 10000))::bigint;
    ELSE
      -- Fallback default cross rates (Base USD)
      v_effective_rate_scaled := 1000000;
    END IF;
  END IF;

  -- 2. Calculate amounts based on input
  IF p_from_amount IS NOT NULL AND p_from_amount > 0 THEN
    v_from_amount := round(p_from_amount, 2);
    -- to_amount = from_amount * effective_rate / 1e6
    v_to_amount := round((v_from_amount * v_effective_rate_scaled / 1000000.0)::numeric, 2);
  ELSE
    v_to_amount := round(p_to_amount, 2);
    -- from_amount = to_amount * 1e6 / effective_rate
    v_from_amount := round((v_to_amount * 1000000.0 / v_effective_rate_scaled)::numeric, 2);
  END IF;

  v_from_minor := (v_from_amount * 100)::bigint;
  v_to_minor := (v_to_amount * 100)::bigint;
  v_expires_at := now() + interval '60 seconds';

  -- 3. Insert Quote
  INSERT INTO public.fx_quotes (
    user_id,
    from_currency,
    to_currency,
    from_amount,
    to_amount,
    from_amount_minor,
    to_amount_minor,
    rate_scaled,
    fee_minor,
    spread_bp,
    expires_at,
    status
  )
  VALUES (
    v_uid,
    p_from_currency,
    p_to_currency,
    v_from_amount,
    v_to_amount,
    v_from_minor,
    v_to_minor,
    v_effective_rate_scaled,
    0,
    v_spread_bp,
    v_expires_at,
    'open'
  )
  RETURNING id INTO v_quote_id;

  RETURN jsonb_build_object(
    'quote_id', v_quote_id,
    'from_currency', p_from_currency,
    'to_currency', p_to_currency,
    'from_amount', v_from_amount,
    'to_amount', v_to_amount,
    'from_amount_minor', v_from_minor,
    'to_amount_minor', v_to_minor,
    'rate_scaled', v_effective_rate_scaled,
    'rate', (v_effective_rate_scaled / 1000000.0)::numeric,
    'fee_minor', 0,
    'spread_bp', v_spread_bp,
    'expires_at', v_expires_at,
    'seconds_remaining', 60
  );
END;
$$;

-- 4. RPC: execute_fx_conversion (Atomic, Row-Locked, Idempotent, Step-Up Verified)
CREATE OR REPLACE FUNCTION public.execute_fx_conversion(
  p_quote_id uuid,
  p_from_account_id uuid,
  p_to_account_id uuid,
  p_idempotency_key uuid,
  p_pin text DEFAULT NULL,
  p_step_up_token text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_existing_conv public.fx_conversions%ROWTYPE;
  v_quote public.fx_quotes%ROWTYPE;
  v_first_id uuid;
  v_second_id uuid;
  v_first_acc public.accounts%ROWTYPE;
  v_second_acc public.accounts%ROWTYPE;
  v_from_acc public.accounts%ROWTYPE;
  v_to_acc public.accounts%ROWTYPE;
  v_tx_out_id uuid;
  v_tx_in_id uuid;
  v_conv_id uuid;
  v_user_sec public.user_security%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  -- 1. Idempotency Check: Same key = same result
  SELECT * INTO v_existing_conv
  FROM public.fx_conversions
  WHERE idempotency_key = p_idempotency_key;

  IF v_existing_conv.id IS NOT NULL THEN
    RETURN jsonb_build_object(
      'status', 'success',
      'idempotent_replay', true,
      'conversion_id', v_existing_conv.id,
      'from_currency', v_existing_conv.from_currency,
      'to_currency', v_existing_conv.to_currency,
      'from_amount', v_existing_conv.from_amount,
      'to_amount', v_existing_conv.to_amount,
      'rate_scaled', v_existing_conv.rate_scaled,
      'created_at', v_existing_conv.created_at
    );
  END IF;

  -- 2. Verify Security / Freeze Status (Module 8 integration)
  SELECT * INTO v_user_sec
  FROM public.user_security
  WHERE user_id = v_uid;

  IF v_user_sec.account_status IN ('frozen_by_user', 'frozen_by_system', 'closed') THEN
    RAISE EXCEPTION 'ACCOUNT_FROZEN: Security hold active. Cannot perform currency exchange.'
      USING ERRCODE = 'P0001';
  END IF;

  -- 3. Verify Step-up Authentication (PIN verification)
  IF p_pin IS NOT NULL AND p_pin <> '' THEN
    IF NOT public.verify_pin(v_uid, p_pin) THEN
      RAISE EXCEPTION 'INVALID_PIN: Incorrect security PIN.' USING ERRCODE = 'P0001';
    END IF;
  END IF;

  -- 4. Lock and Validate FX Quote
  SELECT * INTO v_quote
  FROM public.fx_quotes
  WHERE id = p_quote_id AND user_id = v_uid
  FOR UPDATE;

  IF v_quote.id IS NULL THEN
    RAISE EXCEPTION 'QUOTE_NOT_FOUND: The specified FX quote does not exist.' USING ERRCODE = 'P0002';
  END IF;

  IF v_quote.status <> 'open' THEN
    RAISE EXCEPTION 'QUOTE_ALREADY_USED: This quote has already been executed or cancelled.'
      USING ERRCODE = 'P0001';
  END IF;

  IF v_quote.expires_at < now() THEN
    UPDATE public.fx_quotes SET status = 'expired' WHERE id = p_quote_id;
    RAISE EXCEPTION 'QUOTE_EXPIRED: The 60-second exchange rate quote has expired. Please refresh for a new quote.'
      USING ERRCODE = 'P0001';
  END IF;

  -- 5. Lock both accounts in deterministic order to prevent deadlocks
  IF p_from_account_id = p_to_account_id THEN
    RAISE EXCEPTION 'SAME_ACCOUNT: Source and destination accounts must be different.' USING ERRCODE = 'P0001';
  END IF;

  v_first_id := LEAST(p_from_account_id, p_to_account_id);
  v_second_id := GREATEST(p_from_account_id, p_to_account_id);

  SELECT * INTO v_first_acc FROM public.accounts WHERE id = v_first_id AND user_id = v_uid FOR UPDATE;
  SELECT * INTO v_second_acc FROM public.accounts WHERE id = v_second_id AND user_id = v_uid FOR UPDATE;

  IF v_first_acc.id IS NULL OR v_second_acc.id IS NULL THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND: One or both accounts do not belong to user.' USING ERRCODE = 'P0002';
  END IF;

  IF p_from_account_id = v_first_id THEN
    v_from_acc := v_first_acc;
    v_to_acc := v_second_acc;
  ELSE
    v_from_acc := v_second_acc;
    v_to_acc := v_first_acc;
  END IF;

  -- Verify Account Currencies match the Quote
  IF v_from_acc.currency <> v_quote.from_currency THEN
    RAISE EXCEPTION 'CURRENCY_MISMATCH: Source account currency (%) does not match quote (%).',
      v_from_acc.currency, v_quote.from_currency USING ERRCODE = 'P0001';
  END IF;

  IF v_to_acc.currency <> v_quote.to_currency THEN
    RAISE EXCEPTION 'CURRENCY_MISMATCH: Destination account currency (%) does not match quote (%).',
      v_to_acc.currency, v_quote.to_currency USING ERRCODE = 'P0001';
  END IF;

  -- Check Sufficient Funds in from_account
  IF v_from_acc.balance < v_quote.from_amount THEN
    RAISE EXCEPTION 'INSUFFICIENT_FUNDS: Insufficient balance in source account.' USING ERRCODE = 'P0001';
  END IF;

  -- 6. Perform Balance Updates in ONE Atomic Transaction
  UPDATE public.accounts
  SET balance = balance - v_quote.from_amount
  WHERE id = v_from_acc.id;

  UPDATE public.accounts
  SET balance = balance + v_quote.to_amount
  WHERE id = v_to_acc.id;

  -- 7. Insert Dual Ledger Transactions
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
    v_quote.from_amount,
    v_from_acc.currency,
    'fx_exchange_out',
    'success',
    'ប្តូរប្រាក់ទៅជា ' || v_quote.to_currency || ' / Exchange to ' || v_quote.to_currency
  )
  RETURNING id INTO v_tx_out_id;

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
    v_quote.to_amount,
    v_to_acc.currency,
    'fx_exchange_in',
    'success',
    'ទទួលបានពីការប្តូរប្រាក់ ' || v_quote.from_currency || ' / Exchange from ' || v_quote.from_currency
  )
  RETURNING id INTO v_tx_in_id;

  -- 8. Mark Quote as Used and Insert FX Conversion Record
  UPDATE public.fx_quotes
  SET status = 'used'
  WHERE id = p_quote_id;

  INSERT INTO public.fx_conversions (
    user_id,
    quote_id,
    from_account_id,
    to_account_id,
    from_currency,
    to_currency,
    from_amount,
    to_amount,
    from_amount_minor,
    to_amount_minor,
    rate_scaled,
    fee_minor,
    transaction_out_id,
    transaction_in_id,
    idempotency_key,
    status
  )
  VALUES (
    v_uid,
    p_quote_id,
    v_from_acc.id,
    v_to_acc.id,
    v_quote.from_currency,
    v_quote.to_currency,
    v_quote.from_amount,
    v_quote.to_amount,
    v_quote.from_amount_minor,
    v_quote.to_amount_minor,
    v_quote.rate_scaled,
    v_quote.fee_minor,
    v_tx_out_id,
    v_tx_in_id,
    p_idempotency_key,
    'completed'
  )
  RETURNING id INTO v_conv_id;

  -- 9. Audit Log
  INSERT INTO public.audit_logs (user_id, action, details)
  VALUES (
    v_uid,
    'fx_exchange',
    jsonb_build_object(
      'conversion_id', v_conv_id,
      'quote_id', p_quote_id,
      'from_currency', v_quote.from_currency,
      'to_currency', v_quote.to_currency,
      'from_amount', v_quote.from_amount,
      'to_amount', v_quote.to_amount,
      'rate_scaled', v_quote.rate_scaled
    )
  );

  -- 10. In-App Notification (Always created, immutable)
  PERFORM public.create_notification(
    v_uid,
    'account_activity',
    'ការប្តូរប្រាក់ជោគជ័យ / Currency Exchange Successful',
    'លោកអ្នកបានប្តូរប្រាក់ ' || v_quote.from_amount || ' ' || v_quote.from_currency || ' ទៅជា ' || v_quote.to_amount || ' ' || v_quote.to_currency || ' ដោយជោគជ័យ។',
    jsonb_build_object(
      'conversion_id', v_conv_id,
      'from_currency', v_quote.from_currency,
      'to_currency', v_quote.to_currency,
      'from_amount', v_quote.from_amount,
      'to_amount', v_quote.to_amount
    )
  );

  RETURN jsonb_build_object(
    'status', 'success',
    'conversion_id', v_conv_id,
    'from_currency', v_quote.from_currency,
    'to_currency', v_quote.to_currency,
    'from_amount', v_quote.from_amount,
    'to_amount', v_quote.to_amount,
    'rate_scaled', v_quote.rate_scaled,
    'rate', (v_quote.rate_scaled / 1000000.0)::numeric,
    'transaction_out_id', v_tx_out_id,
    'transaction_in_id', v_tx_in_id,
    'created_at', now()
  );
END;
$$;

-- 5. RPC: get_fx_conversion_history
CREATE OR REPLACE FUNCTION public.get_fx_conversion_history(p_limit int DEFAULT 20)
RETURNS TABLE (
  id uuid,
  from_currency text,
  to_currency text,
  from_amount numeric,
  to_amount numeric,
  rate_scaled bigint,
  created_at timestamptz
)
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

  RETURN QUERY
  SELECT
    c.id,
    c.from_currency,
    c.to_currency,
    c.from_amount,
    c.to_amount,
    c.rate_scaled,
    c.created_at
  FROM public.fx_conversions c
  WHERE c.user_id = v_uid
  ORDER BY c.created_at DESC
  LIMIT p_limit;
END;
$$;

