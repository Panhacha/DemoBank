-- 00032_web_admin_rbac_and_lock.sql
-- Web Admin Portal - Phase 1: Self-Contained Admin RBAC, Fraud Alerts, Lock Enforcement & Session Guard
-- Scope: Supabase backend only (zero changes to Flutter mobile app code)

-- ============================================================================
-- 1. Admin Role Column & Tamper-Protection Trigger on public.profiles
-- ============================================================================
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS role text NOT NULL DEFAULT 'customer'
  CHECK (role IN ('customer', 'admin', 'super_admin'));

CREATE INDEX IF NOT EXISTS idx_profiles_role ON public.profiles(role);

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, extensions
AS $$
  SELECT auth.uid() IS NOT NULL AND EXISTS (
    SELECT 1
    FROM public.profiles
    WHERE id = auth.uid()
      AND role IN ('admin', 'super_admin')
  );
$$;

CREATE OR REPLACE FUNCTION public.is_super_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, extensions
AS $$
  SELECT auth.uid() IS NOT NULL AND EXISTS (
    SELECT 1
    FROM public.profiles
    WHERE id = auth.uid()
      AND role = 'super_admin'
  );
$$;

REVOKE ALL ON FUNCTION public.is_admin() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_admin() TO authenticated;

REVOKE ALL ON FUNCTION public.is_super_admin() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_super_admin() TO authenticated;

CREATE OR REPLACE FUNCTION public._protect_profile_role_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  IF NEW.role IS DISTINCT FROM OLD.role THEN
    IF COALESCE(current_setting('demo_bank.allow_role_change', true), '') = 'true'
       OR current_user IN ('postgres', 'supabase_admin')
       OR COALESCE(current_setting('role', true), '') = 'service_role'
       OR auth.uid() IS NULL THEN
      RETURN NEW;
    END IF;

    RAISE EXCEPTION 'FORBIDDEN_ROLE_MODIFICATION' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_protect_profile_role ON public.profiles;
CREATE TRIGGER trg_protect_profile_role
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW
  EXECUTE FUNCTION public._protect_profile_role_change();

-- ============================================================================
-- 2. Ensure Core Security / Audit / Account Columns Exist (Safe if earlier migrations skipped)
-- ============================================================================
ALTER TABLE public.accounts
  ADD COLUMN IF NOT EXISTS status text NOT NULL DEFAULT 'active',
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

CREATE TABLE IF NOT EXISTS public.audit_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid REFERENCES auth.users(id) ON DELETE CASCADE,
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

CREATE TABLE IF NOT EXISTS public.user_security (
  user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  pin_hash text,
  pin_set_at timestamptz,
  pin_attempts integer NOT NULL DEFAULT 0 CHECK (pin_attempts >= 0),
  pin_lockout_level integer NOT NULL DEFAULT 0 CHECK (pin_lockout_level >= 0),
  pin_locked_until timestamptz,
  password_changed_at timestamptz,
  biometric_enabled boolean NOT NULL DEFAULT false,
  mfa_enabled boolean NOT NULL DEFAULT false,
  mfa_method text CHECK (mfa_method IS NULL OR mfa_method IN ('totp', 'sms')),
  mfa_enrolled_at timestamptz,
  security_level integer NOT NULL DEFAULT 1 CHECK (security_level BETWEEN 1 AND 3),
  account_status text NOT NULL DEFAULT 'active'
    CHECK (account_status IN ('active', 'frozen_by_user', 'frozen_by_system', 'closed')),
  frozen_at timestamptz,
  frozen_reason text,
  frozen_by uuid,
  risk_score integer NOT NULL DEFAULT 0 CHECK (risk_score BETWEEN 0 AND 100),
  fraud_flags_count integer NOT NULL DEFAULT 0 CHECK (fraud_flags_count >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.user_security
  ADD COLUMN IF NOT EXISTS risk_score integer NOT NULL DEFAULT 0 CHECK (risk_score BETWEEN 0 AND 100),
  ADD COLUMN IF NOT EXISTS fraud_flags_count integer NOT NULL DEFAULT 0 CHECK (fraud_flags_count >= 0);

INSERT INTO public.user_security (
  user_id,
  pin_hash,
  pin_set_at,
  pin_attempts,
  pin_locked_until
)
SELECT
  p.id,
  p.pin_hash,
  CASE WHEN p.pin_hash IS NOT NULL THEN COALESCE(p.created_at, now()) ELSE NULL END,
  COALESCE(p.pin_failed_attempts, 0),
  p.pin_locked_until
FROM public.profiles p
ON CONFLICT (user_id) DO NOTHING;

ALTER TABLE public.user_security ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.user_security FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.user_security TO service_role;

CREATE TABLE IF NOT EXISTS public.step_up_tokens (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  token_hash text NOT NULL UNIQUE,
  action_scope text NOT NULL DEFAULT 'any',
  issued_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  used_at timestamptz
);

CREATE INDEX IF NOT EXISTS idx_step_up_tokens_user_expires
  ON public.step_up_tokens (user_id, expires_at DESC);

ALTER TABLE public.step_up_tokens ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.step_up_tokens FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.step_up_tokens TO service_role;

CREATE OR REPLACE FUNCTION public._ensure_user_security(p_user_id uuid)
RETURNS public.user_security
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_sec public.user_security%ROWTYPE;
BEGIN
  SELECT * INTO v_sec FROM public.user_security WHERE user_id = p_user_id;
  IF FOUND THEN
    RETURN v_sec;
  END IF;

  INSERT INTO public.user_security (user_id, pin_hash, pin_set_at, pin_attempts, pin_locked_until)
  SELECT
    p.id,
    p.pin_hash,
    CASE WHEN p.pin_hash IS NOT NULL THEN COALESCE(p.created_at, now()) ELSE NULL END,
    COALESCE(p.pin_failed_attempts, 0),
    p.pin_locked_until
  FROM public.profiles p
  WHERE p.id = p_user_id
  ON CONFLICT (user_id) DO NOTHING;

  SELECT * INTO v_sec FROM public.user_security WHERE user_id = p_user_id;
  RETURN v_sec;
END;
$$;

REVOKE ALL ON FUNCTION public._ensure_user_security(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public._ensure_user_security(uuid) TO service_role;

-- ============================================================================
-- 3. Fraud Alerts Table (Admin-only visibility via RLS)
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.fraud_alerts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  transfer_id uuid,
  rule_code text NOT NULL,
  severity text NOT NULL DEFAULT 'medium'
    CHECK (severity IN ('low', 'medium', 'high', 'critical')),
  title text NOT NULL,
  description text NOT NULL,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  status text NOT NULL DEFAULT 'open'
    CHECK (status IN ('open', 'investigating', 'resolved_locked', 'dismissed')),
  resolved_by uuid REFERENCES public.profiles(id),
  resolution_note text,
  resolved_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_fraud_alerts_status_created
  ON public.fraud_alerts(status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_fraud_alerts_user_id
  ON public.fraud_alerts(user_id, created_at DESC);

ALTER TABLE public.fraud_alerts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS fraud_alerts_admin_all ON public.fraud_alerts;
CREATE POLICY fraud_alerts_admin_all ON public.fraud_alerts
  FOR ALL TO authenticated
  USING (public.is_admin())
  WITH CHECK (public.is_admin());

GRANT ALL ON public.fraud_alerts TO service_role;

-- ============================================================================
-- 4. Server-Side Admin Lock Enforcement in Existing App RPCs
-- ============================================================================
CREATE OR REPLACE FUNCTION public.verify_pin_with_step_up(
  p_pin text,
  p_action text DEFAULT 'any'
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_sec public.user_security%ROWTYPE;
  v_new_attempts integer;
  v_next_level integer;
  v_lock_minutes integer;
  v_locked_until timestamptz;
  v_rem_secs integer;
  v_raw_token text;
  v_token_hash text;
  v_expires_at timestamptz;
  v_scope text := COALESCE(NULLIF(trim(p_action), ''), 'any');
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  PERFORM public._ensure_user_security(v_uid);

  SELECT * INTO v_sec
  FROM public.user_security
  WHERE user_id = v_uid
  FOR UPDATE;

  IF v_sec.account_status IN ('frozen_by_system', 'closed') THEN
    RAISE EXCEPTION 'ACCOUNT_LOCKED_BY_ADMIN:%',
      COALESCE(v_sec.frozen_reason, 'Account locked due to suspicious activity')
      USING ERRCODE = 'P0001';
  END IF;

  IF NOT FOUND OR v_sec.pin_hash IS NULL THEN
    RAISE EXCEPTION 'PIN_NOT_SET' USING ERRCODE = 'P0001';
  END IF;

  IF v_sec.pin_locked_until IS NOT NULL AND v_sec.pin_locked_until > now() THEN
    v_rem_secs := GREATEST(ceil(extract(epoch FROM (v_sec.pin_locked_until - now())))::integer, 1);
    RETURN jsonb_build_object(
      'verified', false,
      'locked', true,
      'attempts_remaining', 0,
      'locked_until', v_sec.pin_locked_until,
      'remaining_seconds', v_rem_secs
    );
  END IF;

  IF extensions.crypt(COALESCE(p_pin, ''), v_sec.pin_hash) = v_sec.pin_hash THEN
    UPDATE public.user_security
    SET pin_attempts = 0,
        pin_lockout_level = 0,
        pin_locked_until = NULL,
        updated_at = now()
    WHERE user_id = v_uid;

    UPDATE public.profiles
    SET pin_failed_attempts = 0,
        pin_locked_until = NULL
    WHERE id = v_uid;

    v_raw_token := encode(extensions.gen_random_bytes(32), 'hex');
    v_token_hash := encode(extensions.digest(v_raw_token, 'sha256'), 'hex');
    v_expires_at := now() + interval '5 minutes';

    INSERT INTO public.step_up_tokens (user_id, token_hash, action_scope, expires_at)
    VALUES (v_uid, v_token_hash, v_scope, v_expires_at);

    RETURN jsonb_build_object(
      'verified', true,
      'locked', false,
      'step_up_token', v_raw_token,
      'expires_at', v_expires_at,
      'action_scope', v_scope
    );
  END IF;

  v_new_attempts := v_sec.pin_attempts + 1;
  IF v_new_attempts >= 5 THEN
    v_next_level := v_sec.pin_lockout_level + 1;
    v_lock_minutes := CASE v_next_level
      WHEN 1 THEN 5
      WHEN 2 THEN 15
      WHEN 3 THEN 30
      ELSE 60
    END;
    v_locked_until := now() + make_interval(mins => v_lock_minutes);
    v_rem_secs := v_lock_minutes * 60;

    UPDATE public.user_security
    SET pin_attempts = 0,
        pin_lockout_level = v_next_level,
        pin_locked_until = v_locked_until,
        updated_at = now()
    WHERE user_id = v_uid;

    UPDATE public.profiles
    SET pin_failed_attempts = 5,
        pin_locked_until = v_locked_until
    WHERE id = v_uid;

    INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
    VALUES (
      v_uid,
      'PIN_LOCKOUT',
      'user_security',
      v_uid::text,
      jsonb_build_object('lockout_level', v_next_level, 'lock_minutes', v_lock_minutes),
      '{}'::jsonb
    );

    IF EXISTS (
      SELECT 1 FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname = 'public' AND p.proname = 'create_notification'
    ) THEN
      PERFORM public.create_notification(
        p_user_id := v_uid,
        p_type := 'suspicious_activity',
        p_title_key := 'notif.suspicious_activity.title',
        p_body_key := 'notif.suspicious_activity.body',
        p_params := jsonb_build_object(
          'reason', 'multiple_wrong_pin',
          'lock_minutes', v_lock_minutes
        ),
        p_priority := 'critical',
        p_dedupe_key := 'pin_lock:' || v_uid::text || ':' || to_char(v_locked_until, 'YYYYMMDDHH24MI'),
        p_related_entity_type := 'security',
        p_related_entity_id := v_uid::text,
        p_category := 'security'
      );
    END IF;

    RETURN jsonb_build_object(
      'verified', false,
      'locked', true,
      'attempts_remaining', 0,
      'locked_until', v_locked_until,
      'remaining_seconds', v_rem_secs
    );
  ELSE
    UPDATE public.user_security
    SET pin_attempts = v_new_attempts,
        updated_at = now()
    WHERE user_id = v_uid;

    UPDATE public.profiles
    SET pin_failed_attempts = v_new_attempts
    WHERE id = v_uid;

    INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
    VALUES (
      v_uid,
      'PIN_FAILED',
      'user_security',
      v_uid::text,
      jsonb_build_object('attempt', v_new_attempts),
      '{}'::jsonb
    );

    RETURN jsonb_build_object(
      'verified', false,
      'locked', false,
      'attempts_remaining', GREATEST(5 - v_new_attempts, 0),
      'locked_until', NULL,
      'remaining_seconds', 0
    );
  END IF;
END;
$$;

-- Enforce user-level Admin lock across ALL transfers (internal, interbank, QR, scheduled)
-- without altering existing transfer RPC signatures or column layouts
CREATE OR REPLACE FUNCTION public._enforce_user_not_locked_on_transfer()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_status text;
  v_reason text;
BEGIN
  SELECT account_status, frozen_reason
  INTO v_status, v_reason
  FROM public.user_security
  WHERE user_id = NEW.user_id;

  IF FOUND AND v_status IN ('frozen_by_system', 'frozen_by_user', 'closed') THEN
    RAISE EXCEPTION 'ACCOUNT_LOCKED_BY_ADMIN:%',
      COALESCE(v_reason, 'Account is currently locked or frozen')
      USING ERRCODE = 'P0001';
  END IF;

  RETURN NEW;
END;
$$;

DO $$
BEGIN
  IF to_regclass('public.transfers') IS NOT NULL THEN
    DROP TRIGGER IF EXISTS trg_block_locked_user_transfers ON public.transfers;
    CREATE TRIGGER trg_block_locked_user_transfers
      BEFORE INSERT ON public.transfers
      FOR EACH ROW
      EXECUTE FUNCTION public._enforce_user_not_locked_on_transfer();
  END IF;
END $$;

-- ============================================================================
-- 5. Phase 1 RPC: admin_get_session() -> Admin Auth Guard for Web Admin
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_get_session()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_prof record;
  v_email text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT id, full_name, to_jsonb(profiles)->>'display_name' AS display_name, role, created_at
  INTO v_prof
  FROM public.profiles
  WHERE id = v_uid;

  IF NOT FOUND OR v_prof.role NOT IN ('admin', 'super_admin') THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT email INTO v_email FROM auth.users WHERE id = v_uid;

  RETURN jsonb_build_object(
    'id', v_prof.id,
    'email', v_email,
    'full_name', COALESCE(NULLIF(v_prof.display_name, ''), v_prof.full_name, 'Admin'),
    'role', v_prof.role,
    'created_at', v_prof.created_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_get_session() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_get_session() TO authenticated;
