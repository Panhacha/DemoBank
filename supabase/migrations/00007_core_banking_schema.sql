-- 00007_core_banking_schema.sql
-- Core Banking Module Schema: profiles, accounts, transactions, statements, audit_logs, RLS & Storage

-- 1. Profiles enhancement: language preference
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS language text NOT NULL DEFAULT 'km';

-- Grant authenticated user update on language
GRANT UPDATE (full_name, phone, language) ON public.profiles TO authenticated;

-- Update profile_summary view to include language
CREATE OR REPLACE VIEW public.profile_summary AS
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

-- 2. Accounts: Core banking specification
-- (id, user_id, account_number, nickname, type, currency, balance_minor, status, is_primary, created_at)
ALTER TABLE public.accounts
  ADD COLUMN IF NOT EXISTS account_number text,
  ADD COLUMN IF NOT EXISTS nickname text,
  ADD COLUMN IF NOT EXISTS type text CHECK (type IN ('savings', 'current', 'fixed')) DEFAULT 'savings',
  ADD COLUMN IF NOT EXISTS balance_minor bigint NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS status text CHECK (status IN ('active', 'frozen', 'closed')) DEFAULT 'active',
  ADD COLUMN IF NOT EXISTS is_primary boolean NOT NULL DEFAULT false;

-- Backfill account_number from account_no if not set
UPDATE public.accounts SET account_number = account_no WHERE account_number IS NULL AND account_no IS NOT NULL;
UPDATE public.accounts SET balance_minor = (balance * 100)::bigint WHERE balance_minor = 0 AND balance > 0;

-- Ensure unique constraint on account_number
CREATE UNIQUE INDEX IF NOT EXISTS idx_accounts_account_number ON public.accounts(account_number);

-- 3. Unique account number generator DB function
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

-- 4. Transactions table enhancement for Core Banking
-- (id, account_id, type, amount_minor, currency, status, counterparty_name, counterparty_account, reference, note, balance_after_minor, created_at)
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS account_id uuid REFERENCES public.accounts(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS amount_minor bigint,
  ADD COLUMN IF NOT EXISTS balance_after_minor bigint,
  ADD COLUMN IF NOT EXISTS counterparty_name text,
  ADD COLUMN IF NOT EXISTS counterparty_account text,
  ADD COLUMN IF NOT EXISTS reference text;

-- Index on transactions(account_id, created_at desc)
CREATE INDEX IF NOT EXISTS idx_transactions_account_created_at
  ON public.transactions(account_id, created_at DESC);

-- 5. Statements table
CREATE TABLE IF NOT EXISTS public.statements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  account_id uuid NOT NULL REFERENCES public.accounts(id) ON DELETE CASCADE,
  period_start timestamptz NOT NULL,
  period_end timestamptz NOT NULL,
  file_url text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_statements_account_id ON public.statements(account_id);
CREATE INDEX IF NOT EXISTS idx_statements_created_at ON public.statements(created_at DESC);

-- 6. Audit logs table
CREATE TABLE IF NOT EXISTS public.audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  action text NOT NULL,
  metadata jsonb DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_audit_logs_user_id ON public.audit_logs(user_id);
CREATE INDEX IF NOT EXISTS idx_audit_logs_created_at ON public.audit_logs(created_at DESC);

-- 7. Row Level Security for all tables
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.statements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

-- Statements RLS: Users can only read/insert statements for their own accounts
DROP POLICY IF EXISTS statements_select_own ON public.statements;
CREATE POLICY statements_select_own ON public.statements
  FOR SELECT TO authenticated
  USING (
    account_id IN (SELECT id FROM public.accounts WHERE user_id = auth.uid())
  );

DROP POLICY IF EXISTS statements_insert_own ON public.statements;
CREATE POLICY statements_insert_own ON public.statements
  FOR INSERT TO authenticated
  WITH CHECK (
    account_id IN (SELECT id FROM public.accounts WHERE user_id = auth.uid())
  );

-- Audit logs RLS: Users can only read and write their own audit logs
DROP POLICY IF EXISTS audit_logs_select_own ON public.audit_logs;
CREATE POLICY audit_logs_select_own ON public.audit_logs
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS audit_logs_insert_own ON public.audit_logs;
CREATE POLICY audit_logs_insert_own ON public.audit_logs
  FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

-- 8. Storage bucket for statements: statements/{user_id}/...
INSERT INTO storage.buckets (id, name, public)
VALUES ('statements', 'statements', false)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS statements_storage_read ON storage.objects;
CREATE POLICY statements_storage_read ON storage.objects
  FOR SELECT TO authenticated
  USING (
    bucket_id = 'statements' AND (storage.foldername(name))[1] = auth.uid()::text
  );

DROP POLICY IF EXISTS statements_storage_insert ON storage.objects;
CREATE POLICY statements_storage_insert ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'statements' AND (storage.foldername(name))[1] = auth.uid()::text
  );

