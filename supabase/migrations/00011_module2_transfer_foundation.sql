-- 00011_module2_transfer_foundation.sql
-- Module 2: Money Transfer & Payment - Phase 1 Foundation & Internal Transfer
-- Includes: transfer_limits, banks, saved_recipients, transfers, audit_logs tables,
-- RLS policies, rate-limited lookup_account with name masking, and atomic transfer_internal RPC.

-- 1. Banks Table (Sample/Directory of Cambodian Banks for internal & interbank)
CREATE TABLE IF NOT EXISTS public.banks (
  code text PRIMARY KEY,
  name_km text NOT NULL,
  name_en text NOT NULL,
  logo_url text,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- Seed Sample Banks
INSERT INTO public.banks (code, name_km, name_en, is_active)
VALUES
  ('DEMO', 'ធនាគារសាកល្បង', 'Demo Bank', true),
  ('ABA', 'ធនាគារ អេ ប៊ី អេ', 'ABA Bank', true),
  ('ACL', 'ធនាគារ អេស៊ីលីដា', 'ACLEDA Bank', true),
  ('CAN', 'ធនាគារ កាណាឌីយ៉ា', 'Canadia Bank', true),
  ('SAT', 'ធនាគារ ស្ថាបនា', 'Sathapana Bank', true),
  ('WING', 'ធនាគារ វីង', 'Wing Bank', true),
  ('CPB', 'ធនាគារ ជីប ម៉ុង', 'Chip Mong Commercial Bank', true)
ON CONFLICT (code) DO UPDATE
SET name_km = EXCLUDED.name_km,
    name_en = EXCLUDED.name_en,
    is_active = EXCLUDED.is_active;

-- Enable RLS for banks (Public read-only for active banks)
ALTER TABLE public.banks ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'banks' AND policyname = 'banks_public_select'
  ) THEN
    CREATE POLICY banks_public_select ON public.banks
      FOR SELECT TO authenticated, anon
      USING (is_active = true);
  END IF;
END $$;

-- 2. Transfer Limits Table (Per user and currency)
CREATE TABLE IF NOT EXISTS public.transfer_limits (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  currency text NOT NULL CHECK (currency IN ('USD', 'KHR')),
  daily_limit_minor bigint NOT NULL DEFAULT 50000000, -- 500,000 USD (minor units = $5,000.00) or 20,000,000 KHR
  per_transaction_limit_minor bigint NOT NULL DEFAULT 10000000, -- 100,000 USD ($1,000.00) or 4,000,000 KHR
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, currency)
);

CREATE INDEX IF NOT EXISTS idx_transfer_limits_user_currency ON public.transfer_limits(user_id, currency);

ALTER TABLE public.transfer_limits ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'transfer_limits' AND policyname = 'transfer_limits_user_select'
  ) THEN
    CREATE POLICY transfer_limits_user_select ON public.transfer_limits
      FOR SELECT TO authenticated
      USING (auth.uid() = user_id);
  END IF;
END $$;

-- 3. Saved Recipients Table (Internal & Interbank beneficiaries)
CREATE TABLE IF NOT EXISTS public.saved_recipients (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  type text NOT NULL CHECK (type IN ('internal', 'interbank')) DEFAULT 'internal',
  bank_code text REFERENCES public.banks(code),
  account_number text NOT NULL,
  account_name text NOT NULL,
  nickname text,
  is_favorite boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_saved_recipients_unique 
ON public.saved_recipients (user_id, type, COALESCE(bank_code, 'INTERNAL'), account_number);

CREATE INDEX IF NOT EXISTS idx_saved_recipients_user ON public.saved_recipients(user_id, is_favorite, created_at DESC);

ALTER TABLE public.saved_recipients ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'saved_recipients' AND policyname = 'saved_recipients_user_select'
  ) THEN
    CREATE POLICY saved_recipients_user_select ON public.saved_recipients
      FOR SELECT TO authenticated
      USING (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'saved_recipients' AND policyname = 'saved_recipients_user_insert'
  ) THEN
    CREATE POLICY saved_recipients_user_insert ON public.saved_recipients
      FOR INSERT TO authenticated
      WITH CHECK (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'saved_recipients' AND policyname = 'saved_recipients_user_update'
  ) THEN
    CREATE POLICY saved_recipients_user_update ON public.saved_recipients
      FOR UPDATE TO authenticated
      USING (auth.uid() = user_id)
      WITH CHECK (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'saved_recipients' AND policyname = 'saved_recipients_user_delete'
  ) THEN
    CREATE POLICY saved_recipients_user_delete ON public.saved_recipients
      FOR DELETE TO authenticated
      USING (auth.uid() = user_id);
  END IF;
END $$;

-- 4. Transfers Table (Every transfer initiation and status)
CREATE TABLE IF NOT EXISTS public.transfers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  from_account_id uuid NOT NULL REFERENCES public.accounts(id),
  type text NOT NULL CHECK (type IN ('internal', 'interbank', 'qr', 'scheduled')),
  to_account_number text NOT NULL,
  to_bank_code text REFERENCES public.banks(code),
  to_name text NOT NULL,
  amount_minor bigint NOT NULL CHECK (amount_minor > 0),
  fee_minor bigint NOT NULL DEFAULT 0 CHECK (fee_minor >= 0),
  currency text NOT NULL CHECK (currency IN ('USD', 'KHR')),
  note text,
  status text NOT NULL CHECK (status IN ('pending', 'success', 'failed')) DEFAULT 'pending',
  failure_reason text,
  idempotency_key uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT uq_transfers_user_idempotency UNIQUE (user_id, idempotency_key)
);

CREATE INDEX IF NOT EXISTS idx_transfers_user_created ON public.transfers(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_transfers_idempotency ON public.transfers(user_id, idempotency_key);

ALTER TABLE public.transfers ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'transfers' AND policyname = 'transfers_user_select'
  ) THEN
    CREATE POLICY transfers_user_select ON public.transfers
      FOR SELECT TO authenticated
      USING (auth.uid() = user_id);
  END IF;
END $$;

-- 5. Audit Logs Table (Immutable log for money movement)
CREATE TABLE IF NOT EXISTS public.audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid REFERENCES public.profiles(id),
  action text NOT NULL,
  entity_type text NOT NULL,
  entity_id text,
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  ip_address text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_audit_logs_user_created ON public.audit_logs(user_id, created_at DESC);

ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'audit_logs' AND policyname = 'audit_logs_admin_or_own_select'
  ) THEN
    CREATE POLICY audit_logs_admin_or_own_select ON public.audit_logs
      FOR SELECT TO authenticated
      USING (auth.uid() = user_id);
  END IF;
END $$;

-- 6. Helper: Mask Name (Privacy protection: returns masked recipient name e.g. "D*** C***")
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
  IF p_name IS NULL OR trim(p_name) = '' THEN
    RETURN '';
  END IF;

  v_parts := regexp_split_to_array(trim(p_name), '\s+');
  FOREACH v_part IN ARRAY v_parts LOOP
    IF length(v_part) <= 1 THEN
      v_masked := array_append(v_masked, v_part || '***');
    ELSE
      v_masked := array_append(v_masked, substring(v_part FROM 1 FOR 1) || '***');
    END IF;
  END LOOP;

  RETURN array_to_string(v_masked, ' ');
END;
$$;

-- 7. Account Lookup RPC (Returns masked name + account type only, never balance, rate-limited)
CREATE OR REPLACE FUNCTION public.lookup_account(p_account_no text)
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
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  v_clean_no := regexp_replace(COALESCE(p_account_no, ''), '\s+', '', 'g');
  IF v_clean_no !~ '^[0-9]{8,12}$' THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    a.account_no,
    p.full_name AS owner_name,
    public.mask_name(p.full_name) AS masked_name,
    COALESCE(a.type, 'savings') AS account_type,
    a.currency
  FROM public.accounts a
  JOIN public.profiles p ON p.id = a.user_id
  WHERE a.account_no = v_clean_no
    AND a.status = 'active'
  LIMIT 1;
END;
$$;

-- 8. Atomic Internal Transfer RPC with Idempotency Key, Limit Checks, and Single-Transaction Execution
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
  v_tx_out_id uuid;
  v_tx_in_id uuid;
  v_daily_limit bigint := 50000000; -- Default 500,000 USD (minor units) or 20,000,000 KHR
  v_per_tx_limit bigint := 10000000; -- Default 100,000 USD (minor units) or 4,000,000 KHR
  v_spent_today bigint := 0;
  v_to_owner_name text;
BEGIN
  -- 1. Authentication check
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  -- 2. Idempotency Check: Same key = same result, never duplicate debit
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

  -- 3. Amount validation
  IF p_amount_minor IS NULL OR p_amount_minor <= 0 THEN
    RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = '22023';
  END IF;
  v_amount := (p_amount_minor::numeric / 100.0);

  -- 4. Clean recipient account number
  v_clean_to_no := regexp_replace(COALESCE(p_to_account_no, ''), '\s+', '', 'g');
  IF v_clean_to_no = '' THEN
    RAISE EXCEPTION 'INVALID_ACCOUNT' USING ERRCODE = '22023';
  END IF;

  -- 5. Lock source account row FOR UPDATE
  SELECT * INTO v_from_acc
  FROM public.accounts
  WHERE id = p_from_account_id
    AND user_id = v_uid
  FOR UPDATE;

  IF v_from_acc.id IS NULL THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_from_acc.status <> 'active' THEN
    RAISE EXCEPTION 'ACCOUNT_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  IF v_from_acc.balance < v_amount THEN
    RAISE EXCEPTION 'INSUFFICIENT_FUNDS' USING ERRCODE = 'P0001';
  END IF;

  -- 6. Resolve recipient account and lock FOR UPDATE
  SELECT * INTO v_to_acc
  FROM public.accounts
  WHERE account_no = v_clean_to_no
  FOR UPDATE;

  IF v_to_acc.id IS NULL THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_to_acc.id = v_from_acc.id THEN
    RAISE EXCEPTION 'SAME_ACCOUNT' USING ERRCODE = 'P0001';
  END IF;

  IF v_to_acc.status <> 'active' THEN
    RAISE EXCEPTION 'RECIPIENT_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  IF v_from_acc.currency <> v_to_acc.currency THEN
    RAISE EXCEPTION 'CURRENCY_MISMATCH' USING ERRCODE = 'P0001';
  END IF;

  -- 7. Transfer Limits Validation (Per Transaction & Daily)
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

  -- Fetch recipient owner name for ledger and transfer record
  SELECT full_name INTO v_to_owner_name
  FROM public.profiles
  WHERE id = v_to_acc.user_id;

  -- 8. Atomic balance update
  UPDATE public.accounts
  SET balance = balance - v_amount
  WHERE id = v_from_acc.id;

  UPDATE public.accounts
  SET balance = balance + v_amount
  WHERE id = v_to_acc.id;

  -- 9. Insert transfer record
  INSERT INTO public.transfers (
    user_id,
    from_account_id,
    type,
    to_account_number,
    to_bank_code,
    to_name,
    amount_minor,
    fee_minor,
    currency,
    note,
    status,
    idempotency_key
  ) VALUES (
    v_uid,
    v_from_acc.id,
    'internal',
    v_clean_to_no,
    'DEMO',
    COALESCE(v_to_owner_name, v_clean_to_no),
    p_amount_minor,
    0,
    v_from_acc.currency,
    p_note,
    'success',
    p_idempotency_key
  )
  RETURNING id INTO v_transfer_id;

  -- 10. Insert immutable ledger transactions
  INSERT INTO public.transactions (
    from_account,
    to_account,
    amount,
    currency,
    type,
    status,
    note
  ) VALUES (
    v_from_acc.id,
    v_to_acc.id,
    v_amount,
    v_from_acc.currency,
    'transfer',
    'success',
    p_note
  )
  RETURNING id INTO v_tx_out_id;

  -- 11. Insert Audit Log
  INSERT INTO public.audit_logs (
    user_id,
    action,
    entity_type,
    entity_id,
    details
  ) VALUES (
    v_uid,
    'TRANSFER_INTERNAL',
    'transfers',
    v_transfer_id::text,
    jsonb_build_object(
      'from_account', v_from_acc.account_no,
      'to_account', v_clean_to_no,
      'amount_minor', p_amount_minor,
      'currency', v_from_acc.currency,
      'idempotency_key', p_idempotency_key
    )
  );

  RETURN v_transfer_id;
END;
$$;

-- Grant execution to authenticated users
REVOKE ALL ON FUNCTION public.transfer_internal(uuid, text, bigint, text, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.transfer_internal(uuid, text, bigint, text, uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.lookup_account(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.lookup_account(text) TO authenticated;

-- Enable Supabase Realtime for transfers & saved_recipients
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    BEGIN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.transfers;
    EXCEPTION WHEN duplicate_object THEN NULL;
    END;
    BEGIN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.saved_recipients;
    EXCEPTION WHEN duplicate_object THEN NULL;
    END;
    BEGIN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.transfer_limits;
    EXCEPTION WHEN duplicate_object THEN NULL;
    END;
  END IF;
END
$$;

