-- ============================================================================
-- 00013_module4_phase1_savings_accounts.sql
-- MODULE 4 (Savings & Financial Management) - PHASE 1: Savings Accounts
--
-- NOTE: All interest rates and products are DEMO ONLY for learning purposes.
-- Interest formula (integer math, round half up, NEVER floats):
--   daily_interest_minor = ((balance_minor * annual_rate_bp) + 1825000) / 3650000
--   where annual_rate_bp is basis points (100 bp = 1.00%, 10000 bp = 100.00%)
--   and 3650000 = 365 days * 10000 bp; 1825000 = 3650000 / 2 (round half up).
--
-- ROLLBACK NOTES:
--   1. Unschedule cron jobs if pg_cron is enabled:
--      SELECT cron.unschedule('m4_accrue_interest_daily');
--      SELECT cron.unschedule('m4_pay_interest_daily');
--   2. DROP FUNCTION IF EXISTS public.simulate_savings_interest(uuid, integer);
--   3. DROP FUNCTION IF EXISTS public.pay_interest(date, boolean);
--   4. DROP FUNCTION IF EXISTS public.accrue_interest(date);
--   5. DROP FUNCTION IF EXISTS public.open_savings_account(uuid, bigint, uuid, uuid, text);
--   6. DROP TABLE IF EXISTS public.savings_idempotency;
--   7. DROP TABLE IF EXISTS public.savings_accounts;
--   8. DROP TABLE IF EXISTS public.savings_products;
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Notifications table (ensure exists for atomic RPC notifications)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  title text NOT NULL,
  body text NOT NULL,
  category text NOT NULL DEFAULT 'general',
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  is_read boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_notifications_user_created
  ON public.notifications(user_id, created_at DESC);

ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS notifications_select_own ON public.notifications;
CREATE POLICY notifications_select_own ON public.notifications
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS notifications_update_own ON public.notifications;
CREATE POLICY notifications_update_own ON public.notifications
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

-- ----------------------------------------------------------------------------
-- 2. Extend transactions.type CHECK to allow 'interest'
-- ----------------------------------------------------------------------------
ALTER TABLE public.transactions DROP CONSTRAINT IF EXISTS transactions_type_check;
ALTER TABLE public.transactions ADD CONSTRAINT transactions_type_check
  CHECK (type IN (
    'deposit', 'withdraw', 'transfer_in', 'transfer_out', 'transfer',
    'payment', 'fee', 'qr_payment', 'top_up', 'bill_payment', 'interest'
  ));

-- ----------------------------------------------------------------------------
-- 3. Savings Products table (DEMO rates & products)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.savings_products (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code text UNIQUE NOT NULL,
  name_km text NOT NULL,
  name_en text NOT NULL,
  currency text NOT NULL CHECK (currency IN ('USD', 'KHR')),
  annual_rate_bp integer NOT NULL CHECK (annual_rate_bp >= 0 AND annual_rate_bp <= 5000),
  min_opening_minor bigint NOT NULL DEFAULT 0 CHECK (min_opening_minor >= 0),
  min_balance_minor bigint NOT NULL DEFAULT 0 CHECK (min_balance_minor >= 0),
  interest_payout text NOT NULL CHECK (interest_payout IN ('monthly', 'quarterly')) DEFAULT 'monthly',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.savings_products ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS savings_products_read_active ON public.savings_products;
CREATE POLICY savings_products_read_active ON public.savings_products
  FOR SELECT TO authenticated
  USING (is_active = true);

-- Seed sample DEMO savings products (idempotent)
INSERT INTO public.savings_products (
  code, name_km, name_en, currency, annual_rate_bp,
  min_opening_minor, min_balance_minor, interest_payout, is_active
) VALUES
  (
    'SAV_USD_FLEX',
    'សន្សំបត់បែន USD',
    'Flexi Savings USD',
    'USD',
    350,         -- 3.50% APR (DEMO)
    1000,        -- $10.00 min opening
    500,         -- $5.00 min balance
    'monthly',
    true
  ),
  (
    'SAV_USD_PLUS',
    'សន្សំពិសេស USD',
    'Plus Savings USD',
    'USD',
    475,         -- 4.75% APR (DEMO)
    10000,       -- $100.00 min opening
    5000,        -- $50.00 min balance
    'quarterly',
    true
  ),
  (
    'SAV_KHR_FLEX',
    'សន្សំបត់បែន KHR',
    'Flexi Savings KHR',
    'KHR',
    550,         -- 5.50% APR (DEMO)
    4000000,     -- 40,000 KHR min opening (minor units = *100)
    2000000,     -- 20,000 KHR min balance
    'monthly',
    true
  ),
  (
    'SAV_KHR_PLUS',
    'សន្សំពិសេស KHR',
    'Plus Savings KHR',
    'KHR',
    675,         -- 6.75% APR (DEMO)
    40000000,    -- 400,000 KHR min opening
    20000000,    -- 200,000 KHR min balance
    'quarterly',
    true
  )
ON CONFLICT (code) DO NOTHING;

-- ----------------------------------------------------------------------------
-- 4. Savings Accounts table (links 1:1 with accounts where type = 'savings')
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.savings_accounts (
  account_id uuid PRIMARY KEY REFERENCES public.accounts(id) ON DELETE CASCADE,
  product_id uuid NOT NULL REFERENCES public.savings_products(id),
  opened_at timestamptz NOT NULL DEFAULT now(),
  accrued_interest_minor bigint NOT NULL DEFAULT 0 CHECK (accrued_interest_minor >= 0),
  last_interest_at timestamptz,
  last_interest_date date,
  last_payout_at timestamptz
);

CREATE INDEX IF NOT EXISTS idx_savings_accounts_product_id
  ON public.savings_accounts(product_id);

ALTER TABLE public.savings_accounts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS savings_accounts_select_own ON public.savings_accounts;
CREATE POLICY savings_accounts_select_own ON public.savings_accounts
  FOR SELECT TO authenticated
  USING (
    account_id IN (SELECT id FROM public.accounts WHERE user_id = auth.uid())
  );

-- ----------------------------------------------------------------------------
-- 5. Idempotency log for Savings RPCs
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.savings_idempotency (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  operation text NOT NULL,
  idempotency_key uuid NOT NULL,
  response jsonb NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, operation, idempotency_key)
);

ALTER TABLE public.savings_idempotency ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS savings_idempotency_select_own ON public.savings_idempotency;
CREATE POLICY savings_idempotency_select_own ON public.savings_idempotency
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

-- ----------------------------------------------------------------------------
-- 6. RPC: open_savings_account
--    Atomically locks source account, validates product/currency/minimums,
--    creates new savings account + savings_accounts row, moves initial deposit,
--    inserts immutable ledger transactions, notification, and audit_log.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.open_savings_account(
  p_product_id uuid,
  p_initial_deposit_minor bigint,
  p_from_account_id uuid,
  p_idempotency_key uuid,
  p_nickname text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_existing jsonb;
  v_product public.savings_products%ROWTYPE;
  v_source public.accounts%ROWTYPE;
  v_new_acc public.accounts%ROWTYPE;
  v_new_acc_no text;
  v_new_source_balance bigint;
  v_ref text;
  v_result jsonb;
  v_display_name text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'IDEMPOTENCY_KEY_REQUIRED' USING ERRCODE = '22023';
  END IF;

  -- Idempotency check
  SELECT response INTO v_existing
  FROM public.savings_idempotency
  WHERE user_id = v_uid
    AND operation = 'open_savings_account'
    AND idempotency_key = p_idempotency_key;

  IF v_existing IS NOT NULL THEN
    RETURN v_existing;
  END IF;

  -- Validate product
  SELECT * INTO v_product
  FROM public.savings_products
  WHERE id = p_product_id AND is_active = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'PRODUCT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF p_initial_deposit_minor IS NULL OR p_initial_deposit_minor < v_product.min_opening_minor THEN
    RAISE EXCEPTION 'BELOW_MIN_OPENING_DEPOSIT' USING ERRCODE = 'P0001';
  END IF;

  IF p_initial_deposit_minor < 0 THEN
    RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = '22023';
  END IF;

  -- Lock source account row FOR UPDATE
  SELECT * INTO v_source
  FROM public.accounts
  WHERE id = p_from_account_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SOURCE_ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_source.status <> 'active' THEN
    RAISE EXCEPTION 'SOURCE_ACCOUNT_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  IF v_source.currency <> v_product.currency THEN
    RAISE EXCEPTION 'CURRENCY_MISMATCH' USING ERRCODE = 'P0001';
  END IF;

  IF v_source.available_balance_minor < p_initial_deposit_minor THEN
    RAISE EXCEPTION 'INSUFFICIENT_FUNDS' USING ERRCODE = 'P0001';
  END IF;

  -- Create new savings account
  v_new_acc_no := public.generate_account_number();
  v_display_name := COALESCE(NULLIF(trim(p_nickname), ''), v_product.name_en);

  INSERT INTO public.accounts (
    user_id, account_no, account_number, nickname, type, currency,
    balance, balance_minor, available_balance_minor, status, is_primary, created_at
  ) VALUES (
    v_uid, v_new_acc_no, v_new_acc_no, v_display_name, 'savings', v_product.currency,
    (p_initial_deposit_minor / 100.0), p_initial_deposit_minor, p_initial_deposit_minor,
    'active', false, now()
  )
  RETURNING * INTO v_new_acc;

  INSERT INTO public.savings_accounts (
    account_id, product_id, opened_at, accrued_interest_minor
  ) VALUES (
    v_new_acc.id, v_product.id, now(), 0
  );

  -- Debit source account if initial deposit > 0
  IF p_initial_deposit_minor > 0 THEN
    v_new_source_balance := v_source.balance_minor - p_initial_deposit_minor;

    UPDATE public.accounts
    SET balance_minor = v_new_source_balance,
        available_balance_minor = available_balance_minor - p_initial_deposit_minor,
        balance = (v_new_source_balance / 100.0)
    WHERE id = v_source.id;

    v_ref := 'SAV-' || upper(substring(gen_random_uuid()::text, 1, 8));

    -- Outgoing ledger entry on source account
    INSERT INTO public.transactions (
      account_id, from_account, to_account, amount, amount_minor, currency,
      type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
    ) VALUES (
      v_source.id, v_source.id, v_new_acc.id,
      (p_initial_deposit_minor / 100.0), p_initial_deposit_minor, v_source.currency,
      'transfer_out', 'success', v_display_name, v_new_acc_no,
      v_ref, 'Opening deposit for ' || v_product.name_en, v_new_source_balance
    );

    -- Incoming ledger entry on new savings account
    INSERT INTO public.transactions (
      account_id, from_account, to_account, amount, amount_minor, currency,
      type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
    ) VALUES (
      v_new_acc.id, v_source.id, v_new_acc.id,
      (p_initial_deposit_minor / 100.0), p_initial_deposit_minor, v_new_acc.currency,
      'deposit', 'success', COALESCE(v_source.nickname, v_source.account_no), v_source.account_no,
      v_ref, 'Opening deposit (' || v_product.name_en || ')', p_initial_deposit_minor
    );
  END IF;

  -- Notification
  INSERT INTO public.notifications (user_id, title, body, category, metadata)
  VALUES (
    v_uid,
    'បើកគណនីសន្សំជោគជ័យ / Savings Account Opened',
    v_product.name_km || ' (' || v_new_acc_no || ') • ' ||
      to_char(v_product.annual_rate_bp / 100.0, 'FM990.00') || '% APR',
    'savings',
    jsonb_build_object(
      'account_id', v_new_acc.id,
      'account_no', v_new_acc_no,
      'product_id', v_product.id,
      'initial_deposit_minor', p_initial_deposit_minor,
      'currency', v_product.currency
    )
  );

  -- Audit log
  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'OPEN_SAVINGS_ACCOUNT',
    'savings_accounts',
    v_new_acc.id::text,
    jsonb_build_object(
      'product_id', v_product.id,
      'product_code', v_product.code,
      'from_account_id', v_source.id,
      'initial_deposit_minor', p_initial_deposit_minor,
      'currency', v_product.currency,
      'idempotency_key', p_idempotency_key
    ),
    jsonb_build_object('account_id', v_new_acc.id)
  );

  v_result := jsonb_build_object(
    'account', to_jsonb(v_new_acc),
    'product', to_jsonb(v_product),
    'accrued_interest_minor', 0,
    'opened_at', now()
  );

  INSERT INTO public.savings_idempotency (user_id, operation, idempotency_key, response)
  VALUES (v_uid, 'open_savings_account', p_idempotency_key, v_result);

  RETURN v_result;
END;
$$;

-- ----------------------------------------------------------------------------
-- 7. RPC: accrue_interest (DEMO scheduled job - daily integer math)
--    Formula (round half up):
--      daily_interest_minor = ((balance_minor * annual_rate_bp) + 1825000) / 3650000
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.accrue_interest(
  p_as_of_date date DEFAULT (now() AT TIME ZONE 'Asia/Phnom_Penh')::date
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_row record;
  v_daily_minor bigint;
  v_processed integer := 0;
  v_total_accrued bigint := 0;
BEGIN
  FOR v_row IN
    SELECT
      sa.account_id,
      sa.accrued_interest_minor,
      sa.last_interest_date,
      a.balance_minor,
      a.status,
      sp.annual_rate_bp,
      sp.min_balance_minor
    FROM public.savings_accounts sa
    JOIN public.accounts a ON a.id = sa.account_id
    JOIN public.savings_products sp ON sp.id = sa.product_id
    WHERE a.status = 'active'
      AND (sa.last_interest_date IS NULL OR sa.last_interest_date < p_as_of_date)
    FOR UPDATE OF sa, a
  LOOP
    -- Skip accrual if below product minimum balance
    IF v_row.balance_minor >= v_row.min_balance_minor AND v_row.balance_minor > 0 THEN
      -- Integer math round half up: (balance_minor * rate_bp + 1825000) / 3650000
      v_daily_minor := ((v_row.balance_minor * v_row.annual_rate_bp::bigint) + 1825000) / 3650000;
    ELSE
      v_daily_minor := 0;
    END IF;

    UPDATE public.savings_accounts
    SET accrued_interest_minor = accrued_interest_minor + v_daily_minor,
        last_interest_at = now(),
        last_interest_date = p_as_of_date
    WHERE account_id = v_row.account_id;

    v_processed := v_processed + 1;
    v_total_accrued := v_total_accrued + v_daily_minor;
  END LOOP;

  RETURN jsonb_build_object(
    'as_of_date', p_as_of_date,
    'accounts_processed', v_processed,
    'total_accrued_minor', v_total_accrued
  );
END;
$$;

-- ----------------------------------------------------------------------------
-- 8. RPC: pay_interest (DEMO scheduled job - credits accrued interest on payout date)
--    Monthly payout: 1st day of month (EXTRACT(DAY FROM p_as_of_date) = 1)
--    Quarterly payout: 1st day of Jan/Apr/Jul/Oct
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.pay_interest(
  p_as_of_date date DEFAULT (now() AT TIME ZONE 'Asia/Phnom_Penh')::date,
  p_force boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_row record;
  v_is_month_start boolean := (EXTRACT(DAY FROM p_as_of_date) = 1);
  v_is_quarter_start boolean := (
    EXTRACT(DAY FROM p_as_of_date) = 1
    AND EXTRACT(MONTH FROM p_as_of_date) IN (1, 4, 7, 10)
  );
  v_new_balance bigint;
  v_ref text;
  v_paid_count integer := 0;
  v_total_paid bigint := 0;
BEGIN
  FOR v_row IN
    SELECT
      sa.account_id,
      sa.accrued_interest_minor,
      a.user_id,
      a.account_no,
      a.currency,
      a.balance_minor,
      sp.name_km,
      sp.name_en,
      sp.annual_rate_bp,
      sp.interest_payout
    FROM public.savings_accounts sa
    JOIN public.accounts a ON a.id = sa.account_id
    JOIN public.savings_products sp ON sp.id = sa.product_id
    WHERE a.status = 'active'
      AND sa.accrued_interest_minor > 0
      AND (
        p_force = true
        OR (sp.interest_payout = 'monthly' AND v_is_month_start)
        OR (sp.interest_payout = 'quarterly' AND v_is_quarter_start)
      )
    FOR UPDATE OF sa, a
  LOOP
    v_new_balance := v_row.balance_minor + v_row.accrued_interest_minor;

    UPDATE public.accounts
    SET balance_minor = v_new_balance,
        available_balance_minor = available_balance_minor + v_row.accrued_interest_minor,
        balance = (v_new_balance / 100.0)
    WHERE id = v_row.account_id;

    UPDATE public.savings_accounts
    SET accrued_interest_minor = 0,
        last_payout_at = now()
    WHERE account_id = v_row.account_id;

    v_ref := 'INT-' || upper(substring(gen_random_uuid()::text, 1, 8));

    INSERT INTO public.transactions (
      account_id, from_account, to_account, amount, amount_minor, currency,
      type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
    ) VALUES (
      v_row.account_id, NULL, v_row.account_id,
      (v_row.accrued_interest_minor / 100.0), v_row.accrued_interest_minor, v_row.currency,
      'interest', 'success', v_row.name_en, v_row.account_no, v_ref,
      'Demo interest payout (' || to_char(v_row.annual_rate_bp / 100.0, 'FM990.00') || '% APR)',
      v_new_balance
    );

    INSERT INTO public.notifications (user_id, title, body, category, metadata)
    VALUES (
      v_row.user_id,
      'ទទួលបានការប្រាក់សន្សំ / Savings Interest Credited',
      v_row.name_km || ' (' || v_row.account_no || ')',
      'savings_interest',
      jsonb_build_object(
        'account_id', v_row.account_id,
        'amount_minor', v_row.accrued_interest_minor,
        'currency', v_row.currency,
        'reference', v_ref
      )
    );

    INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
    VALUES (
      v_row.user_id,
      'SAVINGS_INTEREST_PAID',
      'savings_accounts',
      v_row.account_id::text,
      jsonb_build_object(
        'amount_minor', v_row.accrued_interest_minor,
        'currency', v_row.currency,
        'as_of_date', p_as_of_date,
        'reference', v_ref
      ),
      jsonb_build_object('account_id', v_row.account_id)
    );

    v_paid_count := v_paid_count + 1;
    v_total_paid := v_total_paid + v_row.accrued_interest_minor;
  END LOOP;

  RETURN jsonb_build_object(
    'as_of_date', p_as_of_date,
    'accounts_paid', v_paid_count,
    'total_paid_minor', v_total_paid
  );
END;
$$;

-- ----------------------------------------------------------------------------
-- 9. DEMO-ONLY RPC: simulate_savings_interest
--    Lets the user test integer interest accrual & payout immediately for a
--    chosen number of days (1..365) on their own active savings account.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.simulate_savings_interest(
  p_account_id uuid,
  p_days integer DEFAULT 30
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_acc public.accounts%ROWTYPE;
  v_sa public.savings_accounts%ROWTYPE;
  v_prod public.savings_products%ROWTYPE;
  v_daily_minor bigint;
  v_earned_minor bigint;
  v_total_credit bigint;
  v_new_balance bigint;
  v_ref text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_days IS NULL OR p_days < 1 OR p_days > 365 THEN
    RAISE EXCEPTION 'INVALID_DAYS_RANGE' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_acc
  FROM public.accounts
  WHERE id = p_account_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_acc.status <> 'active' THEN
    RAISE EXCEPTION 'ACCOUNT_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_sa FROM public.savings_accounts WHERE account_id = p_account_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'NOT_A_SAVINGS_ACCOUNT' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_prod FROM public.savings_products WHERE id = v_sa.product_id;

  IF v_acc.balance_minor < v_prod.min_balance_minor THEN
    RAISE EXCEPTION 'BELOW_MIN_BALANCE' USING ERRCODE = 'P0001';
  END IF;

  -- Integer math round half up per day * p_days
  v_daily_minor := ((v_acc.balance_minor * v_prod.annual_rate_bp::bigint) + 1825000) / 3650000;
  v_earned_minor := v_daily_minor * p_days;
  v_total_credit := v_sa.accrued_interest_minor + v_earned_minor;

  IF v_total_credit <= 0 THEN
    RETURN jsonb_build_object('credited_minor', 0, 'new_balance_minor', v_acc.balance_minor);
  END IF;

  v_new_balance := v_acc.balance_minor + v_total_credit;

  UPDATE public.accounts
  SET balance_minor = v_new_balance,
      available_balance_minor = available_balance_minor + v_total_credit,
      balance = (v_new_balance / 100.0)
  WHERE id = v_acc.id;

  UPDATE public.savings_accounts
  SET accrued_interest_minor = 0,
      last_interest_at = now(),
      last_payout_at = now()
  WHERE account_id = v_acc.id;

  v_ref := 'INT-' || upper(substring(gen_random_uuid()::text, 1, 8));

  INSERT INTO public.transactions (
    account_id, from_account, to_account, amount, amount_minor, currency,
    type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
  ) VALUES (
    v_acc.id, NULL, v_acc.id,
    (v_total_credit / 100.0), v_total_credit, v_acc.currency,
    'interest', 'success', v_prod.name_en, v_acc.account_no, v_ref,
    'Demo interest (' || p_days || 'd @ ' || to_char(v_prod.annual_rate_bp / 100.0, 'FM990.00') || '% APR)',
    v_new_balance
  );

  INSERT INTO public.notifications (user_id, title, body, category, metadata)
  VALUES (
    v_uid,
    'ទទួលបានការប្រាក់សន្សំ / Savings Interest Credited',
    v_prod.name_km || ' (' || v_acc.account_no || ') • ' || p_days || 'd Demo Payout',
    'savings_interest',
    jsonb_build_object('account_id', v_acc.id, 'amount_minor', v_total_credit, 'currency', v_acc.currency, 'reference', v_ref)
  );

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'DEMO_SIMULATE_INTEREST',
    'savings_accounts',
    v_acc.id::text,
    jsonb_build_object('days', p_days, 'credited_minor', v_total_credit, 'currency', v_acc.currency, 'reference', v_ref),
    jsonb_build_object('account_id', v_acc.id)
  );

  RETURN jsonb_build_object(
    'credited_minor', v_total_credit,
    'new_balance_minor', v_new_balance,
    'reference', v_ref,
    'currency', v_acc.currency
  );
END;
$$;

-- ----------------------------------------------------------------------------
-- 10. Grants, pg_cron Schedules & Realtime
-- ----------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.open_savings_account(uuid, bigint, uuid, uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.open_savings_account(uuid, bigint, uuid, uuid, text) TO authenticated;

REVOKE ALL ON FUNCTION public.accrue_interest(date) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.accrue_interest(date) TO service_role;

REVOKE ALL ON FUNCTION public.pay_interest(date, boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.pay_interest(date, boolean) TO service_role;

REVOKE ALL ON FUNCTION public.simulate_savings_interest(uuid, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.simulate_savings_interest(uuid, integer) TO authenticated;

-- Schedule pg_cron jobs if pg_cron extension is enabled in this Supabase project
-- (17:05 UTC = 00:05 Asia/Phnom_Penh; 17:15 UTC = 00:15 Asia/Phnom_Penh)
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    PERFORM cron.unschedule(jobid)
    FROM cron.job
    WHERE jobname IN ('m4_accrue_interest_daily', 'm4_pay_interest_daily');

    PERFORM cron.schedule(
      'm4_accrue_interest_daily',
      '5 17 * * *',
      'SELECT public.accrue_interest();'
    );

    PERFORM cron.schedule(
      'm4_pay_interest_daily',
      '15 17 * * *',
      'SELECT public.pay_interest();'
    );
  END IF;
END
$$;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.savings_accounts; EXCEPTION WHEN duplicate_object THEN NULL; END;
    BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications; EXCEPTION WHEN duplicate_object THEN NULL; END;
  END IF;
END
$$;

NOTIFY pgrst, 'reload schema';

