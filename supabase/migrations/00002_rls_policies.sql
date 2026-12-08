-- 00002_rls_policies.sql
-- Row Level Security and column privileges for Demo Bank App.

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.contacts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.qr_sessions ENABLE ROW LEVEL SECURITY;

-- =========================================================
-- 1. profiles: own row only; pin_hash is never selectable
-- =========================================================
REVOKE ALL ON public.profiles FROM anon, authenticated;
GRANT SELECT (id, full_name, phone, created_at) ON public.profiles TO authenticated;
GRANT UPDATE (full_name, phone) ON public.profiles TO authenticated;

DROP POLICY IF EXISTS profiles_select_own ON public.profiles;
CREATE POLICY profiles_select_own
  ON public.profiles
  FOR SELECT
  TO authenticated
  USING (id = auth.uid());

DROP POLICY IF EXISTS profiles_update_own ON public.profiles;
CREATE POLICY profiles_update_own
  ON public.profiles
  FOR UPDATE
  TO authenticated
  USING (id = auth.uid())
  WITH CHECK (id = auth.uid());

-- Safe profile view including has_pin boolean without exposing pin_hash
CREATE OR REPLACE VIEW public.profile_summary AS
SELECT
  p.id,
  p.full_name,
  p.phone,
  (p.pin_hash IS NOT NULL) AS has_pin,
  p.created_at
FROM public.profiles p
WHERE p.id = auth.uid();

REVOKE ALL ON public.profile_summary FROM anon, authenticated;
GRANT SELECT ON public.profile_summary TO authenticated;

-- =========================================================
-- 2. accounts: read-only for owner; no client writes
-- =========================================================
REVOKE ALL ON public.accounts FROM anon, authenticated;
GRANT SELECT ON public.accounts TO authenticated;

DROP POLICY IF EXISTS accounts_select_own ON public.accounts;
CREATE POLICY accounts_select_own
  ON public.accounts
  FOR SELECT
  TO authenticated
  USING (user_id = auth.uid());

-- =========================================================
-- 3. transactions: read-only for sender/recipient; no client writes
-- =========================================================
REVOKE ALL ON public.transactions FROM anon, authenticated;
GRANT SELECT ON public.transactions TO authenticated;

DROP POLICY IF EXISTS transactions_select_own ON public.transactions;
CREATE POLICY transactions_select_own
  ON public.transactions
  FOR SELECT
  TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.accounts a
      WHERE (a.id = transactions.from_account OR a.id = transactions.to_account)
        AND a.user_id = auth.uid()
    )
  );

-- =========================================================
-- 4. contacts: full CRUD for owner
-- =========================================================
REVOKE ALL ON public.contacts FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.contacts TO authenticated;

DROP POLICY IF EXISTS contacts_select_own ON public.contacts;
CREATE POLICY contacts_select_own
  ON public.contacts
  FOR SELECT
  TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS contacts_insert_own ON public.contacts;
CREATE POLICY contacts_insert_own
  ON public.contacts
  FOR INSERT
  TO authenticated
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS contacts_update_own ON public.contacts;
CREATE POLICY contacts_update_own
  ON public.contacts
  FOR UPDATE
  TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS contacts_delete_own ON public.contacts;
CREATE POLICY contacts_delete_own
  ON public.contacts
  FOR DELETE
  TO authenticated
  USING (user_id = auth.uid());

-- =========================================================
-- 5. qr_sessions: anon/auth may insert pending & select; updates only via RPC
-- =========================================================
REVOKE ALL ON public.qr_sessions FROM anon, authenticated;
GRANT SELECT, INSERT ON public.qr_sessions TO anon, authenticated;

DROP POLICY IF EXISTS qr_sessions_insert_pending ON public.qr_sessions;
CREATE POLICY qr_sessions_insert_pending
  ON public.qr_sessions
  FOR INSERT
  TO anon, authenticated
  WITH CHECK (status = 'pending' AND approved_by IS NULL);

DROP POLICY IF EXISTS qr_sessions_select_active ON public.qr_sessions;
CREATE POLICY qr_sessions_select_active
  ON public.qr_sessions
  FOR SELECT
  TO anon, authenticated
  USING (expires_at > now() - interval '5 minutes');

