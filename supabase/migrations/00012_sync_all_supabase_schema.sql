-- ============================================================================
-- 00012_sync_all_supabase_schema.sql
-- Complete, idempotent Supabase schema & RPC sync script.
-- Safe to run once (or multiple times) in Supabase Dashboard -> SQL Editor.
-- Brings an existing 00001-00003 database up to 100% parity with the app.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

-- ----------------------------------------------------------------------------
-- 1. Profiles & profile_summary view
-- ----------------------------------------------------------------------------
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS language text NOT NULL DEFAULT 'km';

GRANT UPDATE (full_name, phone, language) ON public.profiles TO authenticated;

DROP VIEW IF EXISTS public.profile_summary;
CREATE VIEW public.profile_summary AS
SELECT
  p.id,
  p.full_name,
  p.phone,
  p.language,
  (p.pin_hash IS NOT NULL) AS has_pin,
  p.created_at
FROM public.profiles p
WHERE p.id = auth.uid();

REVOKE ALL ON public.profile_summary FROM anon, authenticated;
GRANT SELECT ON public.profile_summary TO authenticated;

-- ----------------------------------------------------------------------------
-- 2. Accounts schema upgrade & backfill
-- ----------------------------------------------------------------------------
ALTER TABLE public.accounts
  ADD COLUMN IF NOT EXISTS account_number text,
  ADD COLUMN IF NOT EXISTS nickname text,
  ADD COLUMN IF NOT EXISTS type text CHECK (type IN ('savings', 'current', 'fixed')) DEFAULT 'savings',
  ADD COLUMN IF NOT EXISTS balance_minor bigint NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS available_balance_minor bigint,
  ADD COLUMN IF NOT EXISTS status text CHECK (status IN ('active', 'frozen', 'closed')) DEFAULT 'active',
  ADD COLUMN IF NOT EXISTS is_primary boolean NOT NULL DEFAULT false;

UPDATE public.accounts
SET account_number = account_no
WHERE account_number IS NULL AND account_no IS NOT NULL;

UPDATE public.accounts
SET balance_minor = round(balance * 100)::bigint
WHERE balance_minor = 0 AND balance > 0;

UPDATE public.accounts
SET available_balance_minor = COALESCE(balance_minor, round(balance * 100)::bigint, 0)
WHERE available_balance_minor IS NULL;

ALTER TABLE public.accounts
  ALTER COLUMN available_balance_minor SET DEFAULT 0,
  ALTER COLUMN available_balance_minor SET NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_accounts_account_number ON public.accounts(account_number);

-- Ensure every existing user has at least one primary account
UPDATE public.accounts a
SET is_primary = true
WHERE a.id IN (
  SELECT DISTINCT ON (user_id) id
  FROM public.accounts
  WHERE user_id NOT IN (SELECT user_id FROM public.accounts WHERE is_primary = true)
  ORDER BY user_id, (currency = 'USD') DESC, created_at ASC
);

-- Unique 9-digit account number generator
CREATE OR REPLACE FUNCTION public.generate_account_number()
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_num text;
BEGIN
  LOOP
    v_num := (100000000 + floor(random() * 900000000)::bigint)::text;
    EXIT WHEN NOT EXISTS (
      SELECT 1 FROM public.accounts WHERE account_number = v_num OR account_no = v_num
    );
  END LOOP;
  RETURN v_num;
END;
$$;

-- Updated signup trigger: creates profile + USD ($1,000) & KHR (4,000,000) accounts with all columns populated
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_full_name text;
  v_phone text;
  v_usd_no text;
  v_khr_no text;
BEGIN
  v_full_name := COALESCE(
    NULLIF(trim(NEW.raw_user_meta_data ->> 'full_name'), ''),
    NULLIF(split_part(COALESCE(NEW.email, ''), '@', 1), ''),
    'Demo User'
  );

  v_phone := COALESCE(
    NULLIF(trim(NEW.phone), ''),
    NULLIF(trim(NEW.raw_user_meta_data ->> 'phone'), '')
  );

  INSERT INTO public.profiles (id, full_name, phone, language)
  VALUES (NEW.id, v_full_name, v_phone, 'km')
  ON CONFLICT (id) DO NOTHING;

  v_usd_no := public.generate_account_number();
  INSERT INTO public.accounts (
    user_id, account_no, account_number, nickname, type, currency,
    balance, balance_minor, available_balance_minor, status, is_primary
  ) VALUES (
    NEW.id, v_usd_no, v_usd_no, 'Main Savings USD', 'savings', 'USD',
    1000.00, 100000, 100000, 'active', true
  );

  v_khr_no := public.generate_account_number();
  INSERT INTO public.accounts (
    user_id, account_no, account_number, nickname, type, currency,
    balance, balance_minor, available_balance_minor, status, is_primary
  ) VALUES (
    NEW.id, v_khr_no, v_khr_no, 'Daily Wallet KHR', 'current', 'KHR',
    4000000.00, 400000000, 400000000, 'active', false
  );

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_new_user();

-- ----------------------------------------------------------------------------
-- 3. Transactions schema upgrade & RLS
-- ----------------------------------------------------------------------------
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS account_id uuid REFERENCES public.accounts(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS amount_minor bigint,
  ADD COLUMN IF NOT EXISTS balance_after_minor bigint,
  ADD COLUMN IF NOT EXISTS counterparty_name text,
  ADD COLUMN IF NOT EXISTS counterparty_account text,
  ADD COLUMN IF NOT EXISTS reference text;

UPDATE public.transactions
SET amount_minor = round(amount * 100)::bigint
WHERE amount_minor IS NULL AND amount IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_transactions_account_created_at
  ON public.transactions(account_id, created_at DESC);

ALTER TABLE public.transactions DROP CONSTRAINT IF EXISTS transactions_type_check;
ALTER TABLE public.transactions ADD CONSTRAINT transactions_type_check
  CHECK (type IN (
    'deposit', 'withdraw', 'transfer_in', 'transfer_out', 'transfer',
    'payment', 'fee', 'qr_payment', 'top_up', 'bill_payment'
  ));

ALTER TABLE public.transactions DROP CONSTRAINT IF EXISTS transactions_status_check;
ALTER TABLE public.transactions ADD CONSTRAINT transactions_status_check
  CHECK (status IN ('success', 'pending', 'failed'));

DROP POLICY IF EXISTS transactions_select_own ON public.transactions;
CREATE POLICY transactions_select_own
  ON public.transactions
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.accounts a
      WHERE (
        a.id = transactions.from_account
        OR a.id = transactions.to_account
        OR a.id = transactions.account_id
      )
      AND a.user_id = auth.uid()
    )
  );

-- ----------------------------------------------------------------------------
-- 4. Statements, Audit Logs, Banks, Transfer Limits, Saved Recipients, Transfers
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.statements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  account_id uuid NOT NULL REFERENCES public.accounts(id) ON DELETE CASCADE,
  period_start timestamptz NOT NULL,
  period_end timestamptz NOT NULL,
  file_url text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.statements ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS statements_select_own ON public.statements;
CREATE POLICY statements_select_own ON public.statements
  FOR SELECT TO authenticated
  USING (account_id IN (SELECT id FROM public.accounts WHERE user_id = auth.uid()));

DROP POLICY IF EXISTS statements_insert_own ON public.statements;
CREATE POLICY statements_insert_own ON public.statements
  FOR INSERT TO authenticated
  WITH CHECK (account_id IN (SELECT id FROM public.accounts WHERE user_id = auth.uid()));

INSERT INTO storage.buckets (id, name, public)
VALUES ('statements', 'statements', false)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS statements_storage_read ON storage.objects;
CREATE POLICY statements_storage_read ON storage.objects
  FOR SELECT TO authenticated
  USING (bucket_id = 'statements' AND (storage.foldername(name))[1] = auth.uid()::text);

DROP POLICY IF EXISTS statements_storage_insert ON storage.objects;
CREATE POLICY statements_storage_insert ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'statements' AND (storage.foldername(name))[1] = auth.uid()::text);

CREATE TABLE IF NOT EXISTS public.audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  action text NOT NULL,
  metadata jsonb DEFAULT '{}'::jsonb,
  entity_type text,
  entity_id text,
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  ip_address text,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.audit_logs
  ADD COLUMN IF NOT EXISTS metadata jsonb DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS entity_type text,
  ADD COLUMN IF NOT EXISTS entity_id text,
  ADD COLUMN IF NOT EXISTS details jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS ip_address text;

CREATE INDEX IF NOT EXISTS idx_audit_logs_user_created ON public.audit_logs(user_id, created_at DESC);
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS audit_logs_select_own ON public.audit_logs;
CREATE POLICY audit_logs_select_own ON public.audit_logs
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS audit_logs_insert_own ON public.audit_logs;
CREATE POLICY audit_logs_insert_own ON public.audit_logs
  FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

CREATE TABLE IF NOT EXISTS public.banks (
  code text PRIMARY KEY,
  name_km text NOT NULL,
  name_en text NOT NULL,
  logo_url text,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.banks ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS banks_public_read ON public.banks;
CREATE POLICY banks_public_read ON public.banks
  FOR SELECT TO authenticated USING (is_active = true);

INSERT INTO public.banks (code, name_km, name_en, is_active) VALUES
  ('DEMO', 'ធនាគារសាកល្បង (Demo Bank)', 'Demo Bank (Internal)', true),
  ('ABA', 'ធនាគារ អេ ប៊ី អេ', 'ABA Bank', true),
  ('ACL', 'ធនាគារ អេស៊ីលីដា', 'ACLEDA Bank', true),
  ('CAN', 'ធនាគារ កាណាឌីយ៉ា', 'Canadia Bank', true),
  ('SAT', 'ធនាគារ ស្ថាបនា', 'Sathapana Bank', true),
  ('WING', 'ធនាគារ វីង', 'Wing Bank', true),
  ('CPB', 'ធនាគារ ប្រៃសណីយ៍កម្ពុជា', 'Cambodia Post Bank', true)
ON CONFLICT (code) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.transfer_limits (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  currency text NOT NULL CHECK (currency IN ('USD', 'KHR')),
  daily_limit_minor bigint NOT NULL DEFAULT 50000000,
  per_transaction_limit_minor bigint NOT NULL DEFAULT 10000000,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, currency)
);
ALTER TABLE public.transfer_limits ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS transfer_limits_user_select ON public.transfer_limits;
CREATE POLICY transfer_limits_user_select ON public.transfer_limits
  FOR SELECT TO authenticated USING (auth.uid() = user_id);

DROP POLICY IF EXISTS transfer_limits_user_insert ON public.transfer_limits;
CREATE POLICY transfer_limits_user_insert ON public.transfer_limits
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS transfer_limits_user_update ON public.transfer_limits;
CREATE POLICY transfer_limits_user_update ON public.transfer_limits
  FOR UPDATE TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

CREATE TABLE IF NOT EXISTS public.saved_recipients (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  type text NOT NULL CHECK (type IN ('internal', 'interbank')) DEFAULT 'internal',
  bank_code text REFERENCES public.banks(code),
  account_number text NOT NULL,
  account_name text NOT NULL,
  nickname text,
  is_favorite boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, type, bank_code, account_number)
);
CREATE INDEX IF NOT EXISTS idx_saved_recipients_user_id ON public.saved_recipients(user_id);
ALTER TABLE public.saved_recipients ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS saved_recipients_user_all ON public.saved_recipients;
CREATE POLICY saved_recipients_user_all ON public.saved_recipients
  FOR ALL TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

CREATE TABLE IF NOT EXISTS public.transfers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  from_account_id uuid NOT NULL REFERENCES public.accounts(id),
  type text NOT NULL CHECK (type IN ('internal', 'interbank', 'qr', 'scheduled')),
  to_account_number text NOT NULL,
  to_bank_code text,
  to_name text NOT NULL,
  amount_minor bigint NOT NULL CHECK (amount_minor > 0),
  fee_minor bigint NOT NULL DEFAULT 0 CHECK (fee_minor >= 0),
  currency text NOT NULL CHECK (currency IN ('USD', 'KHR')),
  note text,
  status text NOT NULL CHECK (status IN ('pending', 'success', 'failed')) DEFAULT 'pending',
  failure_reason text,
  idempotency_key uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, idempotency_key)
);
CREATE INDEX IF NOT EXISTS idx_transfers_user_created ON public.transfers(user_id, created_at DESC);
ALTER TABLE public.transfers ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS transfers_user_select ON public.transfers;
CREATE POLICY transfers_user_select ON public.transfers
  FOR SELECT TO authenticated USING (auth.uid() = user_id);

-- ----------------------------------------------------------------------------
-- 5. Account Management RPCs
-- ----------------------------------------------------------------------------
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
  IF v_uid IS NULL THEN RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501'; END IF;
  IF v_type NOT IN ('savings', 'current', 'fixed') THEN RAISE EXCEPTION 'INVALID_ACCOUNT_TYPE' USING ERRCODE = '22023'; END IF;
  IF v_curr NOT IN ('USD', 'KHR') THEN RAISE EXCEPTION 'INVALID_CURRENCY' USING ERRCODE = '22023'; END IF;

  v_acc_no := public.generate_account_number();
  SELECT NOT EXISTS (
    SELECT 1 FROM public.accounts WHERE user_id = v_uid AND is_primary = true AND status = 'active'
  ) INTO v_is_primary;

  INSERT INTO public.accounts (
    user_id, account_number, account_no, nickname, type, currency,
    balance, balance_minor, available_balance_minor, status, is_primary, created_at
  ) VALUES (
    v_uid, v_acc_no, v_acc_no, NULLIF(trim(p_nickname), ''), v_type, v_curr,
    0.00, 0, 0, 'active', v_is_primary, now()
  ) RETURNING * INTO v_new_account;

  INSERT INTO public.audit_logs (user_id, action, metadata)
  VALUES (v_uid, 'account_created', jsonb_build_object(
    'account_id', v_new_account.id, 'account_number', v_acc_no, 'type', v_type, 'currency', v_curr
  ));

  RETURN to_jsonb(v_new_account);
END;
$$;

CREATE OR REPLACE FUNCTION public.update_account_nickname(p_account_id uuid, p_nickname text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501'; END IF;
  UPDATE public.accounts SET nickname = NULLIF(trim(p_nickname), '') WHERE id = p_account_id AND user_id = v_uid;
  IF NOT FOUND THEN RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_primary_account(p_account_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_status text;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501'; END IF;
  SELECT status INTO v_status FROM public.accounts WHERE id = p_account_id AND user_id = v_uid;
  IF NOT FOUND THEN RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_status <> 'active' THEN RAISE EXCEPTION 'CANNOT_SET_INACTIVE_PRIMARY' USING ERRCODE = 'P0001'; END IF;

  UPDATE public.accounts SET is_primary = false WHERE user_id = v_uid;
  UPDATE public.accounts SET is_primary = true WHERE id = p_account_id AND user_id = v_uid;
END;
$$;

CREATE OR REPLACE FUNCTION public.freeze_account(p_account_id uuid, p_pin text)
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
  IF v_uid IS NULL THEN RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501'; END IF;
  SELECT public.verify_pin(p_pin) INTO v_pin_ok;
  IF NOT v_pin_ok THEN RAISE EXCEPTION 'WRONG_PIN' USING ERRCODE = 'P0001'; END IF;
  SELECT status INTO v_status FROM public.accounts WHERE id = p_account_id AND user_id = v_uid FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_status <> 'active' THEN RAISE EXCEPTION 'ACCOUNT_NOT_ACTIVE' USING ERRCODE = 'P0001'; END IF;
  UPDATE public.accounts SET status = 'frozen' WHERE id = p_account_id;
  INSERT INTO public.audit_logs (user_id, action, metadata) VALUES (v_uid, 'account_frozen', jsonb_build_object('account_id', p_account_id));
END;
$$;

CREATE OR REPLACE FUNCTION public.unfreeze_account(p_account_id uuid, p_pin text)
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
  IF v_uid IS NULL THEN RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501'; END IF;
  SELECT public.verify_pin(p_pin) INTO v_pin_ok;
  IF NOT v_pin_ok THEN RAISE EXCEPTION 'WRONG_PIN' USING ERRCODE = 'P0001'; END IF;
  SELECT status INTO v_status FROM public.accounts WHERE id = p_account_id AND user_id = v_uid FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_status <> 'frozen' THEN RAISE EXCEPTION 'ACCOUNT_NOT_FROZEN' USING ERRCODE = 'P0001'; END IF;
  UPDATE public.accounts SET status = 'active' WHERE id = p_account_id;
  INSERT INTO public.audit_logs (user_id, action, metadata) VALUES (v_uid, 'account_unfrozen', jsonb_build_object('account_id', p_account_id));
END;
$$;

CREATE OR REPLACE FUNCTION public.close_account(p_account_id uuid, p_pin text)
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
  IF v_uid IS NULL THEN RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501'; END IF;
  SELECT public.verify_pin(p_pin) INTO v_pin_ok;
  IF NOT v_pin_ok THEN RAISE EXCEPTION 'WRONG_PIN' USING ERRCODE = 'P0001'; END IF;
  SELECT status, balance_minor, balance, is_primary INTO v_status, v_bal_minor, v_bal, v_is_primary
  FROM public.accounts WHERE id = p_account_id AND user_id = v_uid FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_status = 'closed' THEN RAISE EXCEPTION 'ACCOUNT_ALREADY_CLOSED' USING ERRCODE = 'P0001'; END IF;
  IF COALESCE(v_bal_minor, round(v_bal * 100)::bigint, 0) > 0 THEN RAISE EXCEPTION 'ACCOUNT_BALANCE_POSITIVE' USING ERRCODE = 'P0001'; END IF;

  UPDATE public.accounts SET status = 'closed', is_primary = false WHERE id = p_account_id;
  IF v_is_primary THEN
    UPDATE public.accounts SET is_primary = true
    WHERE id = (SELECT id FROM public.accounts WHERE user_id = v_uid AND status = 'active' LIMIT 1);
  END IF;
  INSERT INTO public.audit_logs (user_id, action, metadata) VALUES (v_uid, 'account_closed', jsonb_build_object('account_id', p_account_id));
END;
$$;

-- ----------------------------------------------------------------------------
-- 6. Monthly Summary RPC (UUID-safe join)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_monthly_summary(
  p_year int DEFAULT EXTRACT(YEAR FROM CURRENT_DATE)::int,
  p_month int DEFAULT EXTRACT(MONTH FROM CURRENT_DATE)::int
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_start timestamptz;
  v_end timestamptz;
  v_income_usd bigint := 0;
  v_expense_usd bigint := 0;
  v_income_khr bigint := 0;
  v_expense_khr bigint := 0;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501'; END IF;

  v_start := make_timestamptz(p_year, p_month, 1, 0, 0, 0, 'UTC');
  v_end := (v_start + interval '1 month');

  SELECT
    COALESCE(SUM(CASE WHEN t.type IN ('deposit', 'transfer_in') OR (t.type = 'transfer' AND t.to_account = a.id AND t.from_account <> a.id) THEN COALESCE(t.amount_minor, round(t.amount * 100)::bigint, 0) ELSE 0 END), 0),
    COALESCE(SUM(CASE WHEN t.type IN ('withdraw', 'transfer_out', 'payment', 'fee', 'qr_payment', 'top_up', 'bill_payment') OR (t.type = 'transfer' AND t.from_account = a.id) THEN COALESCE(t.amount_minor, round(t.amount * 100)::bigint, 0) ELSE 0 END), 0)
  INTO v_income_usd, v_expense_usd
  FROM public.transactions t
  JOIN public.accounts a ON (t.account_id = a.id OR t.from_account = a.id OR t.to_account = a.id)
  WHERE a.user_id = v_uid AND a.currency = 'USD'
    AND t.created_at >= v_start AND t.created_at < v_end AND t.status = 'success';

  SELECT
    COALESCE(SUM(CASE WHEN t.type IN ('deposit', 'transfer_in') OR (t.type = 'transfer' AND t.to_account = a.id AND t.from_account <> a.id) THEN COALESCE(t.amount_minor, round(t.amount * 100)::bigint, 0) ELSE 0 END), 0),
    COALESCE(SUM(CASE WHEN t.type IN ('withdraw', 'transfer_out', 'payment', 'fee', 'qr_payment', 'top_up', 'bill_payment') OR (t.type = 'transfer' AND t.from_account = a.id) THEN COALESCE(t.amount_minor, round(t.amount * 100)::bigint, 0) ELSE 0 END), 0)
  INTO v_income_khr, v_expense_khr
  FROM public.transactions t
  JOIN public.accounts a ON (t.account_id = a.id OR t.from_account = a.id OR t.to_account = a.id)
  WHERE a.user_id = v_uid AND a.currency = 'KHR'
    AND t.created_at >= v_start AND t.created_at < v_end AND t.status = 'success';

  RETURN jsonb_build_object(
    'year', p_year,
    'month', p_month,
    'income_usd_minor', v_income_usd,
    'expense_usd_minor', v_expense_usd,
    'income_khr_minor', v_income_khr,
    'expense_khr_minor', v_expense_khr
  );
END;
$$;

-- ----------------------------------------------------------------------------
-- 7. Lookup Account, Mask Name, Transfers, Payments, Mock Actions (UUID-safe & minor-unit synced)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.mask_name(p_name text)
RETURNS text
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
  v_parts text[];
  v_part text;
  v_masked text[] := ARRAY[]::text[];
BEGIN
  IF p_name IS NULL OR trim(p_name) = '' THEN RETURN ''; END IF;
  v_parts := regexp_split_to_array(trim(p_name), '\s+');
  FOREACH v_part IN ARRAY v_parts LOOP
    v_masked := array_append(v_masked, substring(v_part FROM 1 FOR 1) || '***');
  END LOOP;
  RETURN array_to_string(v_masked, ' ');
END;
$$;

DROP FUNCTION IF EXISTS public.lookup_account(text);
CREATE FUNCTION public.lookup_account(p_account_no text)
RETURNS TABLE (
  account_no text,
  owner_name text,
  masked_name text,
  account_type text,
  currency text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_clean_no text;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501'; END IF;
  v_clean_no := regexp_replace(COALESCE(p_account_no, ''), '\s+', '', 'g');
  IF v_clean_no !~ '^[0-9]{8,12}$' THEN RETURN; END IF;

  RETURN QUERY
  SELECT
    a.account_no,
    p.full_name AS owner_name,
    public.mask_name(p.full_name) AS masked_name,
    COALESCE(a.type, 'savings') AS account_type,
    a.currency
  FROM public.accounts a
  JOIN public.profiles p ON p.id = a.user_id
  WHERE (a.account_no = v_clean_no OR a.account_number = v_clean_no)
    AND a.status = 'active'
  LIMIT 1;
END;
$$;

-- Atomic transfer_funds (updates balance, balance_minor, available_balance_minor + full ledger)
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
  v_to_owner_name text;
  v_amount numeric(18,2);
  v_amount_minor bigint;
  v_new_from_minor bigint;
  v_new_to_minor bigint;
  v_ref text;
  v_tx_id uuid;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501'; END IF;
  IF p_type IS NULL OR p_type NOT IN ('transfer', 'qr_payment') THEN RAISE EXCEPTION 'INVALID_TRANSFER_TYPE' USING ERRCODE = '22023'; END IF;
  IF p_amount IS NULL OR p_amount <= 0 OR round(p_amount, 2) <> p_amount THEN RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = '22023'; END IF;

  v_amount := p_amount::numeric(18,2);
  v_amount_minor := round(v_amount * 100)::bigint;

  IF NOT public.verify_pin(p_pin) THEN RAISE EXCEPTION 'INVALID_PIN' USING ERRCODE = 'P0001'; END IF;

  SELECT id INTO v_from_id FROM public.accounts WHERE id = p_from_account AND user_id = v_uid;
  IF v_from_id IS NULL THEN RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;

  v_clean_to_no := regexp_replace(COALESCE(p_to_account_no, ''), '\s+', '', 'g');
  SELECT id INTO v_to_id FROM public.accounts WHERE account_no = v_clean_to_no OR account_number = v_clean_to_no;
  IF v_to_id IS NULL THEN RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_from_id = v_to_id THEN RAISE EXCEPTION 'SAME_ACCOUNT' USING ERRCODE = 'P0001'; END IF;

  v_first_id := LEAST(v_from_id, v_to_id);
  v_second_id := GREATEST(v_from_id, v_to_id);
  SELECT * INTO v_first_row FROM public.accounts WHERE id = v_first_id FOR UPDATE;
  SELECT * INTO v_second_row FROM public.accounts WHERE id = v_second_id FOR UPDATE;

  IF v_from_id = v_first_id THEN
    v_from_acc := v_first_row; v_to_acc := v_second_row;
  ELSE
    v_from_acc := v_second_row; v_to_acc := v_first_row;
  END IF;

  IF v_from_acc.status <> 'active' THEN RAISE EXCEPTION 'ACCOUNT_FROZEN' USING ERRCODE = 'P0001'; END IF;
  IF v_to_acc.status <> 'active' THEN RAISE EXCEPTION 'RECIPIENT_FROZEN' USING ERRCODE = 'P0001'; END IF;
  IF v_from_acc.currency <> v_to_acc.currency THEN RAISE EXCEPTION 'CURRENCY_MISMATCH' USING ERRCODE = 'P0001'; END IF;
  IF v_from_acc.available_balance_minor < v_amount_minor THEN RAISE EXCEPTION 'INSUFFICIENT_FUNDS' USING ERRCODE = 'P0001'; END IF;

  v_new_from_minor := v_from_acc.balance_minor - v_amount_minor;
  v_new_to_minor := v_to_acc.balance_minor + v_amount_minor;

  UPDATE public.accounts
  SET balance_minor = v_new_from_minor,
      available_balance_minor = available_balance_minor - v_amount_minor,
      balance = (v_new_from_minor / 100.0)
  WHERE id = v_from_acc.id;

  UPDATE public.accounts
  SET balance_minor = v_new_to_minor,
      available_balance_minor = available_balance_minor + v_amount_minor,
      balance = (v_new_to_minor / 100.0)
  WHERE id = v_to_acc.id;

  SELECT full_name INTO v_to_owner_name FROM public.profiles WHERE id = v_to_acc.user_id;
  v_ref := 'TRF-' || upper(substring(gen_random_uuid()::text, 1, 8));

  INSERT INTO public.transactions (
    account_id, from_account, to_account, amount, amount_minor, currency,
    type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
  ) VALUES (
    v_from_acc.id, v_from_acc.id, v_to_acc.id, v_amount, v_amount_minor, v_from_acc.currency,
    p_type, 'success', COALESCE(v_to_owner_name, v_clean_to_no), v_clean_to_no,
    v_ref, NULLIF(trim(COALESCE(p_note, '')), ''), v_new_from_minor
  ) RETURNING id INTO v_tx_id;

  RETURN v_tx_id;
END;
$$;

-- Atomic transfer_internal with idempotency key + limits + minor units synced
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
  v_new_from_minor bigint;
  v_new_to_minor bigint;
  v_ref text;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501'; END IF;
  IF p_idempotency_key IS NULL THEN RAISE EXCEPTION 'IDEMPOTENCY_KEY_REQUIRED' USING ERRCODE = '22023'; END IF;

  SELECT id INTO v_existing_id FROM public.transfers
  WHERE user_id = v_uid AND idempotency_key = p_idempotency_key;
  IF v_existing_id IS NOT NULL THEN RETURN v_existing_id; END IF;

  IF p_amount_minor IS NULL OR p_amount_minor <= 0 THEN RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = '22023'; END IF;
  v_amount := (p_amount_minor::numeric / 100.0);

  v_clean_to_no := regexp_replace(COALESCE(p_to_account_no, ''), '\s+', '', 'g');
  IF v_clean_to_no = '' THEN RAISE EXCEPTION 'INVALID_ACCOUNT' USING ERRCODE = '22023'; END IF;

  SELECT * INTO v_from_acc FROM public.accounts WHERE id = p_from_account_id AND user_id = v_uid FOR UPDATE;
  IF v_from_acc.id IS NULL THEN RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_from_acc.status <> 'active' THEN RAISE EXCEPTION 'ACCOUNT_FROZEN' USING ERRCODE = 'P0001'; END IF;
  IF v_from_acc.available_balance_minor < p_amount_minor THEN RAISE EXCEPTION 'INSUFFICIENT_FUNDS' USING ERRCODE = 'P0001'; END IF;

  SELECT * INTO v_to_acc FROM public.accounts WHERE account_no = v_clean_to_no OR account_number = v_clean_to_no FOR UPDATE;
  IF v_to_acc.id IS NULL THEN RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002'; END IF;
  IF v_to_acc.id = v_from_acc.id THEN RAISE EXCEPTION 'SAME_ACCOUNT' USING ERRCODE = 'P0001'; END IF;
  IF v_to_acc.status <> 'active' THEN RAISE EXCEPTION 'RECIPIENT_FROZEN' USING ERRCODE = 'P0001'; END IF;
  IF v_from_acc.currency <> v_to_acc.currency THEN RAISE EXCEPTION 'CURRENCY_MISMATCH' USING ERRCODE = 'P0001'; END IF;

  SELECT daily_limit_minor, per_transaction_limit_minor INTO v_daily_limit, v_per_tx_limit
  FROM public.transfer_limits WHERE user_id = v_uid AND currency = v_from_acc.currency;

  IF v_per_tx_limit IS NOT NULL AND p_amount_minor > v_per_tx_limit THEN
    RAISE EXCEPTION 'PER_TRANSACTION_LIMIT_EXCEEDED' USING ERRCODE = 'P0001';
  END IF;

  SELECT COALESCE(SUM(amount_minor), 0) INTO v_spent_today
  FROM public.transfers
  WHERE user_id = v_uid AND currency = v_from_acc.currency AND status = 'success'
    AND created_at >= date_trunc('day', now());

  IF v_daily_limit IS NOT NULL AND (v_spent_today + p_amount_minor) > v_daily_limit THEN
    RAISE EXCEPTION 'DAILY_LIMIT_EXCEEDED' USING ERRCODE = 'P0001';
  END IF;

  SELECT full_name INTO v_to_owner_name FROM public.profiles WHERE id = v_to_acc.user_id;

  v_new_from_minor := v_from_acc.balance_minor - p_amount_minor;
  v_new_to_minor := v_to_acc.balance_minor + p_amount_minor;

  UPDATE public.accounts
  SET balance_minor = v_new_from_minor,
      available_balance_minor = available_balance_minor - p_amount_minor,
      balance = (v_new_from_minor / 100.0)
  WHERE id = v_from_acc.id;

  UPDATE public.accounts
  SET balance_minor = v_new_to_minor,
      available_balance_minor = available_balance_minor + p_amount_minor,
      balance = (v_new_to_minor / 100.0)
  WHERE id = v_to_acc.id;

  INSERT INTO public.transfers (
    user_id, from_account_id, type, to_account_number, to_bank_code, to_name,
    amount_minor, fee_minor, currency, note, status, idempotency_key
  ) VALUES (
    v_uid, v_from_acc.id, 'internal', v_clean_to_no, 'DEMO', COALESCE(v_to_owner_name, v_clean_to_no),
    p_amount_minor, 0, v_from_acc.currency, p_note, 'success', p_idempotency_key
  ) RETURNING id INTO v_transfer_id;

  v_ref := 'TRF-' || upper(substring(v_transfer_id::text, 1, 8));

  INSERT INTO public.transactions (
    account_id, from_account, to_account, amount, amount_minor, currency,
    type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
  ) VALUES (
    v_from_acc.id, v_from_acc.id, v_to_acc.id, v_amount, p_amount_minor, v_from_acc.currency,
    'transfer_out', 'success', COALESCE(v_to_owner_name, v_clean_to_no), v_clean_to_no,
    v_ref, p_note, v_new_from_minor
  );

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid, 'TRANSFER_INTERNAL', 'transfers', v_transfer_id::text,
    jsonb_build_object('from_account', v_from_acc.account_no, 'to_account', v_clean_to_no, 'amount_minor', p_amount_minor, 'currency', v_from_acc.currency, 'idempotency_key', p_idempotency_key),
    jsonb_build_object('transfer_id', v_transfer_id)
  );

  RETURN v_transfer_id;
END;
$$;

-- Atomic bill payment & mobile top-up RPC (syncs balance_minor & available_balance_minor + full ledger)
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
  v_user_id uuid := auth.uid();
  v_acc public.accounts%ROWTYPE;
  v_amount_minor bigint;
  v_new_balance_minor bigint;
  v_tx_id uuid;
  v_ref text;
  v_note text;
BEGIN
  IF v_user_id IS NULL THEN RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = 'P0001'; END IF;
  IF p_amount IS NULL OR p_amount <= 0 THEN RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = 'P0002'; END IF;
  IF p_type NOT IN ('top_up', 'bill_payment') THEN RAISE EXCEPTION 'INVALID_PAYMENT_TYPE' USING ERRCODE = 'P0003'; END IF;

  IF NOT public.verify_pin(p_pin) THEN RAISE EXCEPTION 'INVALID_PIN' USING ERRCODE = 'P0006'; END IF;

  v_amount_minor := round(p_amount * 100)::bigint;

  SELECT * INTO v_acc FROM public.accounts WHERE id = p_from_account FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0007'; END IF;
  IF v_acc.user_id <> v_user_id THEN RAISE EXCEPTION 'FORBIDDEN_ACCOUNT' USING ERRCODE = 'P0008'; END IF;
  IF v_acc.status <> 'active' THEN RAISE EXCEPTION 'ACCOUNT_FROZEN' USING ERRCODE = 'P0001'; END IF;
  IF v_acc.available_balance_minor < v_amount_minor THEN RAISE EXCEPTION 'INSUFFICIENT_FUNDS' USING ERRCODE = 'P0009'; END IF;

  v_new_balance_minor := v_acc.balance_minor - v_amount_minor;

  UPDATE public.accounts
  SET balance_minor = v_new_balance_minor,
      available_balance_minor = available_balance_minor - v_amount_minor,
      balance = (v_new_balance_minor / 100.0)
  WHERE id = p_from_account;

  v_ref := 'PAY-' || upper(substring(gen_random_uuid()::text, 1, 8));
  v_note := CASE WHEN p_type = 'top_up'
    THEN 'បញ្ចូលលុយទូរស័ព្ទ (' || COALESCE(p_biller, 'Top-Up') || ')'
    ELSE 'បង់វិក្កយបត្រ (' || COALESCE(p_biller, 'Bill') || ')'
  END;

  INSERT INTO public.transactions (
    account_id, from_account, to_account, amount, amount_minor, currency,
    type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
  ) VALUES (
    p_from_account, p_from_account, NULL, p_amount, v_amount_minor, v_acc.currency,
    'payment', 'success', COALESCE(p_biller, 'Payment'), p_reference, v_ref, v_note, v_new_balance_minor
  ) RETURNING id INTO v_tx_id;

  RETURN jsonb_build_object(
    'success', true,
    'transaction_id', v_tx_id,
    'new_balance', (v_new_balance_minor / 100.0),
    'currency', v_acc.currency,
    'type', p_type,
    'biller', p_biller,
    'reference', p_reference,
    'amount', p_amount,
    'timestamp', now()
  );
END;
$$;

-- Mock Deposit RPC (UUID-safe for to_account)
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
  IF v_uid IS NULL THEN RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501'; END IF;
  IF p_amount_minor <= 0 THEN RAISE EXCEPTION 'Amount must be greater than zero' USING ERRCODE = '22003'; END IF;

  SELECT * INTO v_acc FROM public.accounts WHERE id = p_account_id AND user_id = v_uid FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Account not found' USING ERRCODE = 'P0002'; END IF;
  IF v_acc.status != 'active' THEN RAISE EXCEPTION 'Account is %', v_acc.status USING ERRCODE = '55000'; END IF;

  v_new_balance := v_acc.balance_minor + p_amount_minor;
  UPDATE public.accounts
  SET balance_minor = v_new_balance,
      available_balance_minor = available_balance_minor + p_amount_minor,
      balance = (v_new_balance / 100.0)
  WHERE id = p_account_id;

  v_ref := 'DEP-' || upper(substring(gen_random_uuid()::text, 1, 8));

  INSERT INTO public.transactions (
    account_id, from_account, to_account, amount, amount_minor, currency,
    type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor, created_at
  ) VALUES (
    v_acc.id, NULL, v_acc.id, (p_amount_minor / 100.0), p_amount_minor, v_acc.currency,
    'deposit', 'success', 'Self Deposit', COALESCE(v_acc.account_number, v_acc.account_no),
    v_ref, COALESCE(p_note, 'Demo funds deposit'), v_new_balance, now()
  ) RETURNING id INTO v_tx_id;

  INSERT INTO public.audit_logs (user_id, action, metadata)
  VALUES (v_uid, 'mock_deposit', jsonb_build_object(
    'account_id', v_acc.id, 'amount_minor', p_amount_minor, 'currency', v_acc.currency, 'transaction_id', v_tx_id
  ));

  SELECT to_jsonb(t) INTO v_result FROM public.transactions t WHERE t.id = v_tx_id;
  RETURN v_result;
END;
$$;

-- Mock Transfer RPC (UUID-safe for from_account & to_account)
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
  v_receiver_id uuid;
  v_new_sender_balance bigint;
  v_new_receiver_balance bigint;
  v_ref text;
  v_tx_id uuid;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501'; END IF;
  IF p_amount_minor <= 0 THEN RAISE EXCEPTION 'Amount must be greater than zero' USING ERRCODE = '22003'; END IF;

  SELECT * INTO v_sender FROM public.accounts WHERE id = p_from_account_id AND user_id = v_uid FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Sender account not found' USING ERRCODE = 'P0002'; END IF;
  IF v_sender.status != 'active' THEN RAISE EXCEPTION 'Account is %', v_sender.status USING ERRCODE = '55000'; END IF;
  IF v_sender.available_balance_minor < p_amount_minor THEN RAISE EXCEPTION 'Insufficient funds' USING ERRCODE = '54023'; END IF;

  SELECT * INTO v_receiver FROM public.accounts
  WHERE (account_number = p_to_account OR account_no = p_to_account) AND currency = v_sender.currency
  FOR UPDATE;
  IF FOUND AND v_receiver.status = 'active' THEN
    v_receiver_id := v_receiver.id;
  END IF;

  v_new_sender_balance := v_sender.balance_minor - p_amount_minor;
  UPDATE public.accounts
  SET balance_minor = v_new_sender_balance,
      available_balance_minor = available_balance_minor - p_amount_minor,
      balance = (v_new_sender_balance / 100.0)
  WHERE id = v_sender.id;

  v_ref := COALESCE(NULLIF(trim(p_reference), ''), 'TRF-' || upper(substring(gen_random_uuid()::text, 1, 8)));

  INSERT INTO public.transactions (
    account_id, from_account, to_account, amount, amount_minor, currency,
    type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor, created_at
  ) VALUES (
    v_sender.id, v_sender.id, v_receiver_id, (p_amount_minor / 100.0), p_amount_minor, v_sender.currency,
    'transfer_out', 'success', COALESCE(p_counterparty_name, 'Transfer Recipient'), p_to_account,
    v_ref, COALESCE(p_note, 'Funds transfer'), v_new_sender_balance, now()
  ) RETURNING id INTO v_tx_id;

  IF v_receiver_id IS NOT NULL THEN
    v_new_receiver_balance := v_receiver.balance_minor + p_amount_minor;
    UPDATE public.accounts
    SET balance_minor = v_new_receiver_balance,
        available_balance_minor = available_balance_minor + p_amount_minor,
        balance = (v_new_receiver_balance / 100.0)
    WHERE id = v_receiver.id;

    INSERT INTO public.transactions (
      account_id, from_account, to_account, amount, amount_minor, currency,
      type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor, created_at
    ) VALUES (
      v_receiver.id, v_sender.id, v_receiver.id, (p_amount_minor / 100.0), p_amount_minor, v_receiver.currency,
      'transfer_in', 'success', COALESCE(v_sender.nickname, v_sender.account_no), COALESCE(v_sender.account_number, v_sender.account_no),
      v_ref, COALESCE(p_note, 'Incoming transfer'), v_new_receiver_balance, now()
    );
  END IF;

  SELECT to_jsonb(t) INTO v_result FROM public.transactions t WHERE t.id = v_tx_id;
  RETURN v_result;
END;
$$;

-- QR Login RPCs
CREATE OR REPLACE FUNCTION public.approve_qr_session(p_token text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_session public.qr_sessions%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501'; END IF;
  IF p_token IS NULL OR length(trim(p_token)) = 0 THEN RAISE EXCEPTION 'QR_SESSION_NOT_FOUND' USING ERRCODE = 'P0001'; END IF;
  SELECT * INTO v_session FROM public.qr_sessions WHERE token = trim(p_token) FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'QR_SESSION_NOT_FOUND' USING ERRCODE = 'P0001'; END IF;
  IF v_session.status = 'approved' THEN RAISE EXCEPTION 'QR_SESSION_ALREADY_APPROVED' USING ERRCODE = 'P0001'; END IF;
  IF v_session.status = 'expired' OR v_session.expires_at <= now() THEN
    UPDATE public.qr_sessions SET status = 'expired' WHERE id = v_session.id;
    RAISE EXCEPTION 'QR_SESSION_EXPIRED' USING ERRCODE = 'P0001';
  END IF;
  UPDATE public.qr_sessions SET status = 'approved', approved_by = v_uid WHERE id = v_session.id;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_qr_session_result(p_token text)
RETURNS TABLE (token text, status text, approved_by_name text, expires_at timestamptz)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  IF p_token IS NULL OR length(trim(p_token)) = 0 THEN RETURN; END IF;
  RETURN QUERY
  SELECT
    qs.token,
    CASE WHEN qs.status = 'pending' AND qs.expires_at <= now() THEN 'expired'::text ELSE qs.status END AS status,
    CASE WHEN qs.status = 'approved' THEN p.full_name ELSE NULL::text END AS approved_by_name,
    qs.expires_at
  FROM public.qr_sessions qs
  LEFT JOIN public.profiles p ON p.id = qs.approved_by
  WHERE qs.token = trim(p_token) AND qs.expires_at > now() - interval '5 minutes'
  LIMIT 1;
END;
$$;

-- ----------------------------------------------------------------------------
-- 8. Grants & Realtime Publications & Schema Cache Reload
-- ----------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.create_account(text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_account(text, text, text) TO authenticated;
REVOKE ALL ON FUNCTION public.update_account_nickname(uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.update_account_nickname(uuid, text) TO authenticated;
REVOKE ALL ON FUNCTION public.set_primary_account(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.set_primary_account(uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.freeze_account(uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.freeze_account(uuid, text) TO authenticated;
REVOKE ALL ON FUNCTION public.unfreeze_account(uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.unfreeze_account(uuid, text) TO authenticated;
REVOKE ALL ON FUNCTION public.close_account(uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.close_account(uuid, text) TO authenticated;
REVOKE ALL ON FUNCTION public.get_monthly_summary(int, int) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_monthly_summary(int, int) TO authenticated;
REVOKE ALL ON FUNCTION public.lookup_account(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.lookup_account(text) TO authenticated;
REVOKE ALL ON FUNCTION public.transfer_funds(uuid, text, numeric, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.transfer_funds(uuid, text, numeric, text, text, text) TO authenticated;
REVOKE ALL ON FUNCTION public.transfer_internal(uuid, text, bigint, text, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.transfer_internal(uuid, text, bigint, text, uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.pay_bill_or_topup(uuid, numeric, text, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.pay_bill_or_topup(uuid, numeric, text, text, text, text) TO authenticated;
REVOKE ALL ON FUNCTION public.mock_deposit(uuid, bigint, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.mock_deposit(uuid, bigint, text) TO authenticated;
REVOKE ALL ON FUNCTION public.mock_transfer(uuid, text, bigint, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.mock_transfer(uuid, text, bigint, text, text, text) TO authenticated;
REVOKE ALL ON FUNCTION public.approve_qr_session(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.approve_qr_session(text) TO authenticated;
REVOKE ALL ON FUNCTION public.get_qr_session_result(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_qr_session_result(text) TO anon, authenticated;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.accounts; EXCEPTION WHEN duplicate_object THEN NULL; END;
    BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.transactions; EXCEPTION WHEN duplicate_object THEN NULL; END;
    BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.transfers; EXCEPTION WHEN duplicate_object THEN NULL; END;
    BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.saved_recipients; EXCEPTION WHEN duplicate_object THEN NULL; END;
    BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.transfer_limits; EXCEPTION WHEN duplicate_object THEN NULL; END;
    BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.qr_sessions; EXCEPTION WHEN duplicate_object THEN NULL; END;
  END IF;
END
$$;

-- Reload PostgREST schema cache immediately
NOTIFY pgrst, 'reload schema';

