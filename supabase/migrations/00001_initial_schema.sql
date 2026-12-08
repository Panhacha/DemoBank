-- 00001_initial_schema.sql
-- Demo Bank App: core tables, constraints, indexes, and Realtime publication.

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

-- 1. User profiles (1:1 with auth.users)
CREATE TABLE IF NOT EXISTS public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name text NOT NULL,
  phone text UNIQUE,
  pin_hash text,
  pin_failed_attempts integer NOT NULL DEFAULT 0,
  pin_locked_until timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- 2. Bank accounts (USD and KHR demo accounts)
CREATE TABLE IF NOT EXISTS public.accounts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  account_no text UNIQUE NOT NULL CHECK (account_no ~ '^[0-9]{9}$'),
  currency text NOT NULL CHECK (currency IN ('USD', 'KHR')),
  balance numeric(18,2) NOT NULL DEFAULT 0 CHECK (balance >= 0),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_accounts_user_id ON public.accounts(user_id);
CREATE INDEX IF NOT EXISTS idx_accounts_account_no ON public.accounts(account_no);

-- 3. Transactions ledger (written only by SECURITY DEFINER RPCs)
CREATE TABLE IF NOT EXISTS public.transactions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  from_account uuid REFERENCES public.accounts(id),
  to_account uuid REFERENCES public.accounts(id),
  amount numeric(18,2) NOT NULL CHECK (amount > 0),
  currency text NOT NULL CHECK (currency IN ('USD', 'KHR')),
  type text NOT NULL CHECK (type IN ('transfer', 'qr_payment')),
  status text NOT NULL CHECK (status IN ('success', 'failed')) DEFAULT 'success',
  note text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_transactions_from_account ON public.transactions(from_account);
CREATE INDEX IF NOT EXISTS idx_transactions_to_account ON public.transactions(to_account);
CREATE INDEX IF NOT EXISTS idx_transactions_created_at ON public.transactions(created_at DESC);

-- 4. Saved beneficiary contacts
CREATE TABLE IF NOT EXISTS public.contacts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  name text NOT NULL,
  account_no text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, account_no)
);

CREATE INDEX IF NOT EXISTS idx_contacts_user_id ON public.contacts(user_id);

-- 5. QR login sessions (Phase 5)
CREATE TABLE IF NOT EXISTS public.qr_sessions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  token text UNIQUE NOT NULL,
  status text NOT NULL CHECK (status IN ('pending', 'approved', 'expired')) DEFAULT 'pending',
  approved_by uuid REFERENCES public.profiles(id),
  expires_at timestamptz NOT NULL DEFAULT (now() + interval '2 minutes'),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_qr_sessions_token ON public.qr_sessions(token);

-- Enable Supabase Realtime for accounts, transactions, and qr_sessions
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    BEGIN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.accounts;
    EXCEPTION WHEN duplicate_object THEN NULL;
    END;
    BEGIN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.transactions;
    EXCEPTION WHEN duplicate_object THEN NULL;
    END;
    BEGIN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.qr_sessions;
    EXCEPTION WHEN duplicate_object THEN NULL;
    END;
  END IF;
END
$$;

