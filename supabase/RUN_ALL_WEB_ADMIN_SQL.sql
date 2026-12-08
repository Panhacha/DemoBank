-- Combined Web Admin, Realtime, Push & Customer Card SQL (00032 - 00043)
-- =============================================================================
-- FILE: 00032_web_admin_rbac_and_lock.sql
-- =============================================================================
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


-- =============================================================================
-- FILE: 00033_web_admin_dashboard_metrics.sql
-- =============================================================================
-- 00033_web_admin_dashboard_metrics.sql
-- Web Admin Portal - Phase 2: Dashboard Overview KPIs, Liquidity, Queues & Time-Series Chart RPC
-- Scope: Supabase backend only (zero changes to Flutter mobile app code)

CREATE OR REPLACE FUNCTION public.admin_get_dashboard_metrics(
  p_days integer DEFAULT 14
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_days integer := LEAST(GREATEST(COALESCE(p_days, 14), 7), 90);
  v_total_users bigint := 0;
  v_locked_users bigint := 0;
  v_new_users_7d bigint := 0;
  v_total_usd numeric := 0;
  v_total_khr numeric := 0;
  v_active_accounts bigint := 0;
  v_frozen_accounts bigint := 0;
  v_today_tx_count bigint := 0;
  v_today_usd numeric := 0;
  v_today_khr numeric := 0;
  v_period_tx_count bigint := 0;
  v_period_usd numeric := 0;
  v_period_khr numeric := 0;
  v_pending_kyc bigint := 0;
  v_pending_identity bigint := 0;
  v_open_fraud bigint := 0;
  v_daily_series jsonb := '[]'::jsonb;
  v_recent_transfers jsonb := '[]'::jsonb;
  v_recent_security jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  -- 1. User KPIs
  SELECT COUNT(*) INTO v_total_users FROM public.profiles;

  SELECT COUNT(*) INTO v_new_users_7d
  FROM public.profiles
  WHERE created_at >= now() - interval '7 days';

  SELECT COUNT(*) INTO v_locked_users
  FROM public.user_security
  WHERE account_status IN ('frozen_by_system', 'frozen_by_user', 'closed');

  -- 2. System Liquidity & Account Status
  SELECT
    COALESCE(SUM(CASE WHEN currency = 'USD' AND COALESCE(status, 'active') <> 'closed' THEN balance ELSE 0 END), 0),
    COALESCE(SUM(CASE WHEN currency = 'KHR' AND COALESCE(status, 'active') <> 'closed' THEN balance ELSE 0 END), 0),
    COUNT(*) FILTER (WHERE COALESCE(status, 'active') = 'active'),
    COUNT(*) FILTER (WHERE status = 'frozen')
  INTO v_total_usd, v_total_khr, v_active_accounts, v_frozen_accounts
  FROM public.accounts;

  -- 3. Transfer Volume (Today & Selected Window)
  IF to_regclass('public.transfers') IS NOT NULL THEN
    EXECUTE $sql$
      SELECT
        COUNT(*) FILTER (WHERE created_at >= date_trunc('day', now())),
        COALESCE(SUM(CASE WHEN currency = 'USD' AND created_at >= date_trunc('day', now()) THEN amount_minor / 100.0 ELSE 0 END), 0),
        COALESCE(SUM(CASE WHEN currency = 'KHR' AND created_at >= date_trunc('day', now()) THEN amount_minor ELSE 0 END), 0),
        COUNT(*),
        COALESCE(SUM(CASE WHEN currency = 'USD' THEN amount_minor / 100.0 ELSE 0 END), 0),
        COALESCE(SUM(CASE WHEN currency = 'KHR' THEN amount_minor ELSE 0 END), 0)
      FROM public.transfers
      WHERE status = 'success'
        AND created_at >= (CURRENT_DATE - ($1 - 1))
    $sql$
    INTO
      v_today_tx_count,
      v_today_usd,
      v_today_khr,
      v_period_tx_count,
      v_period_usd,
      v_period_khr
    USING v_days;
  END IF;

  -- 4. Pending Review Queues
  IF to_regclass('public.kyc_profiles') IS NOT NULL THEN
    SELECT COUNT(*) INTO v_pending_kyc
    FROM public.kyc_profiles
    WHERE status = 'pending_review';
  END IF;

  IF to_regclass('public.profile_change_requests') IS NOT NULL THEN
    EXECUTE 'SELECT COUNT(*) FROM public.profile_change_requests WHERE status = ''pending_review'''
      INTO v_pending_identity;
  END IF;

  IF to_regclass('public.fraud_alerts') IS NOT NULL THEN
    SELECT COUNT(*) INTO v_open_fraud
    FROM public.fraud_alerts
    WHERE status IN ('open', 'investigating');
  END IF;

  -- 5. Daily Chart Time-Series
  IF to_regclass('public.transfers') IS NOT NULL THEN
    EXECUTE $sql$
      WITH days AS (
        SELECT generate_series(
          (CURRENT_DATE - ($1 - 1))::date,
          CURRENT_DATE::date,
          interval '1 day'
        )::date AS day_date
      ),
      agg AS (
        SELECT
          created_at::date AS tx_date,
          COUNT(*) AS tx_count,
          COALESCE(SUM(CASE WHEN currency = 'USD' THEN amount_minor / 100.0 ELSE 0 END), 0) AS usd_volume,
          COALESCE(SUM(CASE WHEN currency = 'KHR' THEN amount_minor ELSE 0 END), 0) AS khr_volume
        FROM public.transfers
        WHERE status = 'success'
          AND created_at >= (CURRENT_DATE - ($1 - 1))
        GROUP BY created_at::date
      )
      SELECT COALESCE(
        jsonb_agg(
          jsonb_build_object(
            'date', to_char(d.day_date, 'YYYY-MM-DD'),
            'label', to_char(d.day_date, 'MM/DD'),
            'tx_count', COALESCE(a.tx_count, 0),
            'usd_volume', COALESCE(a.usd_volume, 0),
            'khr_volume', COALESCE(a.khr_volume, 0)
          )
          ORDER BY d.day_date ASC
        ),
        '[]'::jsonb
      )
      FROM days d
      LEFT JOIN agg a ON a.tx_date = d.day_date
    $sql$
    INTO v_daily_series
    USING v_days;
  ELSE
    WITH days AS (
      SELECT generate_series(
        (CURRENT_DATE - (v_days - 1))::date,
        CURRENT_DATE::date,
        interval '1 day'
      )::date AS day_date
    )
    SELECT COALESCE(
      jsonb_agg(
        jsonb_build_object(
          'date', to_char(d.day_date, 'YYYY-MM-DD'),
          'label', to_char(d.day_date, 'MM/DD'),
          'tx_count', 0,
          'usd_volume', 0,
          'khr_volume', 0
        )
        ORDER BY d.day_date ASC
      ),
      '[]'::jsonb
    ) INTO v_daily_series
    FROM days d;
  END IF;

  -- 6. Recent Transfers Feed (schema-resilient across 00012 and 00025 columns)
  IF to_regclass('public.transfers') IS NOT NULL THEN
    EXECUTE $sql$
      SELECT COALESCE(
        jsonb_agg(row_obj),
        '[]'::jsonb
      )
      FROM (
        SELECT jsonb_build_object(
          'id', t.id,
          'user_id', t.user_id,
          'sender_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
          'recipient_name', COALESCE(
            to_jsonb(t)->>'recipient_name',
            to_jsonb(t)->>'to_name',
            to_jsonb(t)->>'to_account_number',
            to_jsonb(t)->>'to_account_no',
            '-'
          ),
          'transfer_type', COALESCE(to_jsonb(t)->>'transfer_type', to_jsonb(t)->>'type', 'internal'),
          'amount_minor', t.amount_minor,
          'currency', t.currency,
          'status', t.status,
          'created_at', t.created_at
        ) AS row_obj
        FROM public.transfers t
        LEFT JOIN public.profiles p ON p.id = t.user_id
        ORDER BY t.created_at DESC
        LIMIT 6
      ) sub
    $sql$
    INTO v_recent_transfers;
  END IF;

  -- 7. Recent Security & Fraud Feed (open fraud alerts + recent critical audit logs)
  SELECT COALESCE(
    jsonb_agg(sec_obj),
    '[]'::jsonb
  ) INTO v_recent_security
  FROM (
    SELECT sec_obj
    FROM (
      SELECT
        fa.created_at AS sort_ts,
        jsonb_build_object(
          'id', fa.id,
          'source', 'fraud_alert',
          'user_id', fa.user_id,
          'user_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'User'),
          'title', fa.title,
          'severity', fa.severity,
          'status', fa.status,
          'created_at', fa.created_at
        ) AS sec_obj
      FROM public.fraud_alerts fa
      LEFT JOIN public.profiles p ON p.id = fa.user_id
      WHERE fa.status IN ('open', 'investigating')

      UNION ALL

      SELECT
        al.created_at AS sort_ts,
        jsonb_build_object(
          'id', al.id,
          'source', 'audit_log',
          'user_id', al.user_id,
          'user_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'System'),
          'title', al.action,
          'severity', CASE
            WHEN al.action IN ('PIN_LOCKOUT', 'USER_LOCKED_BY_ADMIN', 'NEW_DEVICE_LOGIN') THEN 'high'
            ELSE 'medium'
          END,
          'status', 'logged',
          'created_at', al.created_at
        ) AS sec_obj
      FROM public.audit_logs al
      LEFT JOIN public.profiles p ON p.id = al.user_id
      WHERE al.action IN (
        'PIN_LOCKOUT',
        'PIN_FAILED',
        'USER_LOCKED_BY_ADMIN',
        'USER_UNLOCKED_BY_ADMIN',
        'account_number_revealed',
        'NEW_DEVICE_LOGIN',
        'transfer_internal'
      )
    ) combined
    ORDER BY sort_ts DESC
    LIMIT 6
  ) feed;

  RETURN jsonb_build_object(
    'kpis', jsonb_build_object(
      'total_users', v_total_users,
      'active_users', GREATEST(v_total_users - v_locked_users, 0),
      'locked_users', v_locked_users,
      'new_users_7d', v_new_users_7d,
      'total_usd', v_total_usd,
      'total_khr', v_total_khr,
      'active_accounts', v_active_accounts,
      'frozen_accounts', v_frozen_accounts,
      'today_tx_count', v_today_tx_count,
      'today_usd', v_today_usd,
      'today_khr', v_today_khr,
      'period_tx_count', v_period_tx_count,
      'period_usd', v_period_usd,
      'period_khr', v_period_khr
    ),
    'queues', jsonb_build_object(
      'pending_kyc', v_pending_kyc,
      'pending_identity_changes', v_pending_identity,
      'open_fraud_alerts', v_open_fraud
    ),
    'daily_series', v_daily_series,
    'recent_transfers', v_recent_transfers,
    'recent_security', v_recent_security
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_get_dashboard_metrics(integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_get_dashboard_metrics(integer) TO authenticated;



-- =============================================================================
-- FILE: 00034_web_admin_users_and_lock.sql
-- =============================================================================
-- 00034_web_admin_users_and_lock.sql
-- Web Admin Portal - Phase 3: User Directory, 360Â° User Inspection, Real Lock & Unlock RPCs
-- Scope: Supabase backend only (zero changes to Flutter mobile app code)

-- ============================================================================
-- 1. RPC: admin_list_users(p_search, p_status_filter, p_limit, p_offset)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_list_users(
  p_search text DEFAULT NULL,
  p_status_filter text DEFAULT 'all',
  p_limit integer DEFAULT 50,
  p_offset integer DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_search text := NULLIF(trim(COALESCE(p_search, '')), '');
  v_filter text := lower(COALESCE(NULLIF(trim(p_status_filter), ''), 'all'));
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 50), 1), 100);
  v_offset integer := GREATEST(COALESCE(p_offset, 0), 0);
  v_has_kyc boolean := to_regclass('public.kyc_profiles') IS NOT NULL;
  v_total bigint := 0;
  v_users jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  -- Ensure all profiles have a user_security row
  INSERT INTO public.user_security (user_id, pin_hash, pin_set_at, pin_attempts, pin_locked_until)
  SELECT
    p.id,
    p.pin_hash,
    CASE WHEN p.pin_hash IS NOT NULL THEN COALESCE(p.created_at, now()) ELSE NULL END,
    COALESCE(p.pin_failed_attempts, 0),
    p.pin_locked_until
  FROM public.profiles p
  ON CONFLICT (user_id) DO NOTHING;

  CREATE TEMP TABLE IF NOT EXISTS _tmp_admin_users (
    id uuid,
    email text,
    full_name text,
    display_name text,
    phone text,
    role text,
    customer_id text,
    account_status text,
    frozen_reason text,
    frozen_at timestamptz,
    risk_score integer,
    fraud_flags_count integer,
    pin_locked_until timestamptz,
    kyc_level integer,
    kyc_status text,
    usd_balance numeric,
    khr_balance numeric,
    accounts_count bigint,
    created_at timestamptz
  ) ON COMMIT DROP;

  TRUNCATE TABLE _tmp_admin_users;

  INSERT INTO _tmp_admin_users
  SELECT
    p.id,
    u.email,
    p.full_name,
    to_jsonb(p)->>'display_name',
    COALESCE(NULLIF(to_jsonb(p)->>'phone_e164', ''), p.phone),
    p.role,
    to_jsonb(p)->>'customer_id',
    COALESCE(us.account_status, 'active'),
    us.frozen_reason,
    us.frozen_at,
    COALESCE(us.risk_score, 0),
    COALESCE(us.fraud_flags_count, 0),
    us.pin_locked_until,
    0,
    'not_started',
    COALESCE(acc_agg.usd_balance, 0),
    COALESCE(acc_agg.khr_balance, 0),
    COALESCE(acc_agg.accounts_count, 0),
    p.created_at
  FROM public.profiles p
  LEFT JOIN auth.users u ON u.id = p.id
  LEFT JOIN public.user_security us ON us.user_id = p.id
  LEFT JOIN LATERAL (
    SELECT
      COALESCE(SUM(CASE WHEN a.currency = 'USD' AND COALESCE(a.status, 'active') <> 'closed' THEN a.balance ELSE 0 END), 0) AS usd_balance,
      COALESCE(SUM(CASE WHEN a.currency = 'KHR' AND COALESCE(a.status, 'active') <> 'closed' THEN a.balance ELSE 0 END), 0) AS khr_balance,
      COUNT(*) FILTER (WHERE COALESCE(a.status, 'active') <> 'closed') AS accounts_count
    FROM public.accounts a
    WHERE a.user_id = p.id
  ) acc_agg ON true;

  IF v_has_kyc THEN
    EXECUTE $kyc$
      UPDATE _tmp_admin_users t
      SET kyc_level = COALESCE(k.level, 0),
          kyc_status = COALESCE(k.status, 'not_started')
      FROM public.kyc_profiles k
      WHERE k.user_id = t.id
    $kyc$;
  END IF;

  SELECT COUNT(*) INTO v_total
  FROM _tmp_admin_users t
  WHERE (
    v_search IS NULL
    OR COALESCE(t.full_name, '') ILIKE '%' || v_search || '%'
    OR COALESCE(t.display_name, '') ILIKE '%' || v_search || '%'
    OR COALESCE(t.email, '') ILIKE '%' || v_search || '%'
    OR COALESCE(t.phone, '') ILIKE '%' || v_search || '%'
    OR COALESCE(t.customer_id, '') ILIKE '%' || v_search || '%'
    OR EXISTS (
      SELECT 1 FROM public.accounts a
      WHERE a.user_id = t.id
        AND (
          COALESCE(a.account_no, '') ILIKE '%' || v_search || '%'
          OR COALESCE(to_jsonb(a)->>'account_number', '') ILIKE '%' || v_search || '%'
        )
    )
  )
  AND (
    v_filter = 'all'
    OR (v_filter = 'active' AND t.account_status = 'active')
    OR (v_filter = 'locked' AND t.account_status IN ('frozen_by_system', 'frozen_by_user', 'closed'))
    OR (v_filter = 'pin_locked' AND t.pin_locked_until IS NOT NULL AND t.pin_locked_until > now())
    OR (v_filter = 'admin' AND t.role IN ('admin', 'super_admin'))
  );

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_users
  FROM (
    SELECT to_jsonb(t) AS row_obj
    FROM _tmp_admin_users t
    WHERE (
      v_search IS NULL
      OR COALESCE(t.full_name, '') ILIKE '%' || v_search || '%'
      OR COALESCE(t.display_name, '') ILIKE '%' || v_search || '%'
      OR COALESCE(t.email, '') ILIKE '%' || v_search || '%'
      OR COALESCE(t.phone, '') ILIKE '%' || v_search || '%'
      OR COALESCE(t.customer_id, '') ILIKE '%' || v_search || '%'
      OR EXISTS (
        SELECT 1 FROM public.accounts a
        WHERE a.user_id = t.id
          AND (
            COALESCE(a.account_no, '') ILIKE '%' || v_search || '%'
            OR COALESCE(to_jsonb(a)->>'account_number', '') ILIKE '%' || v_search || '%'
          )
      )
    )
    AND (
      v_filter = 'all'
      OR (v_filter = 'active' AND t.account_status = 'active')
      OR (v_filter = 'locked' AND t.account_status IN ('frozen_by_system', 'frozen_by_user', 'closed'))
      OR (v_filter = 'pin_locked' AND t.pin_locked_until IS NOT NULL AND t.pin_locked_until > now())
      OR (v_filter = 'admin' AND t.role IN ('admin', 'super_admin'))
    )
    ORDER BY
      CASE WHEN t.account_status IN ('frozen_by_system', 'frozen_by_user') THEN 0 ELSE 1 END,
      t.created_at DESC
    LIMIT v_limit OFFSET v_offset
  ) sub;

  RETURN jsonb_build_object(
    'total', v_total,
    'users', v_users
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_users(text, text, integer, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_users(text, text, integer, integer) TO authenticated;

-- ============================================================================
-- 2. RPC: admin_get_user_detail(p_user_id)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_get_user_detail(p_user_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_prof record;
  v_auth record;
  v_sec public.user_security%ROWTYPE;
  v_kyc jsonb := jsonb_build_object('level', 0, 'status', 'not_started', 'risk_rating', 'low');
  v_accounts jsonb := '[]'::jsonb;
  v_devices jsonb := '[]'::jsonb;
  v_login_events jsonb := '[]'::jsonb;
  v_transfers jsonb := '[]'::jsonb;
  v_audit_logs jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT
    p.id,
    p.full_name,
    to_jsonb(p)->>'display_name' AS display_name,
    COALESCE(NULLIF(to_jsonb(p)->>'phone_e164', ''), p.phone) AS phone,
    p.role,
    COALESCE(to_jsonb(p)->>'language', 'km') AS language,
    to_jsonb(p)->>'customer_id' AS customer_id,
    p.created_at
  INTO v_prof
  FROM public.profiles p
  WHERE p.id = p_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'USER_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  SELECT email, email_confirmed_at, last_sign_in_at
  INTO v_auth
  FROM auth.users
  WHERE id = p_user_id;

  PERFORM public._ensure_user_security(p_user_id);
  SELECT * INTO v_sec FROM public.user_security WHERE user_id = p_user_id;

  IF to_regclass('public.kyc_profiles') IS NOT NULL THEN
    EXECUTE $q$
      SELECT COALESCE(
        (SELECT jsonb_build_object(
          'level', k.level,
          'status', k.status,
          'risk_rating', k.risk_rating,
          'document_type', k.document_type,
          'submitted_at', k.submitted_at,
          'reviewed_at', k.reviewed_at
        )
        FROM public.kyc_profiles k WHERE k.user_id = $1),
        '{"level":0,"status":"not_started","risk_rating":"low"}'::jsonb
      )
    $q$ INTO v_kyc USING p_user_id;
  END IF;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', a.id,
    'account_no', COALESCE(to_jsonb(a)->>'account_number', a.account_no),
    'currency', a.currency,
    'type', COALESCE(to_jsonb(a)->>'type', 'savings'),
    'nickname', to_jsonb(a)->>'nickname',
    'balance', a.balance,
    'status', COALESCE(a.status, 'active'),
    'is_primary', COALESCE((to_jsonb(a)->>'is_primary')::boolean, false),
    'created_at', a.created_at
  ) ORDER BY a.created_at ASC), '[]'::jsonb)
  INTO v_accounts
  FROM public.accounts a
  WHERE a.user_id = p_user_id;

  IF to_regclass('public.devices') IS NOT NULL THEN
    EXECUTE $d$
      SELECT COALESCE(jsonb_agg(to_jsonb(d) ORDER BY d.last_active_at DESC), '[]'::jsonb)
      FROM public.devices d
      WHERE d.user_id = $1
    $d$ INTO v_devices USING p_user_id;
  END IF;

  IF to_regclass('public.login_events') IS NOT NULL THEN
    EXECUTE $l$
      SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb)
      FROM (
        SELECT to_jsonb(le) AS row_obj
        FROM public.login_events le
        WHERE le.user_id = $1
        ORDER BY le.created_at DESC
        LIMIT 10
      ) s
    $l$ INTO v_login_events USING p_user_id;
  END IF;

  IF to_regclass('public.transfers') IS NOT NULL THEN
    EXECUTE $t$
      SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb)
      FROM (
        SELECT jsonb_build_object(
          'id', t.id,
          'recipient_name', COALESCE(to_jsonb(t)->>'recipient_name', to_jsonb(t)->>'to_name', '-'),
          'to_account', COALESCE(to_jsonb(t)->>'to_account_no', to_jsonb(t)->>'to_account_number', '-'),
          'transfer_type', COALESCE(to_jsonb(t)->>'transfer_type', to_jsonb(t)->>'type', 'internal'),
          'amount_minor', t.amount_minor,
          'currency', t.currency,
          'status', t.status,
          'note', t.note,
          'created_at', t.created_at
        ) AS row_obj
        FROM public.transfers t
        WHERE t.user_id = $1
        ORDER BY t.created_at DESC
        LIMIT 10
      ) s
    $t$ INTO v_transfers USING p_user_id;
  END IF;

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb)
  INTO v_audit_logs
  FROM (
    SELECT jsonb_build_object(
      'id', al.id,
      'action', al.action,
      'entity_type', al.entity_type,
      'details', COALESCE(al.details, al.metadata, '{}'::jsonb),
      'created_at', al.created_at
    ) AS row_obj
    FROM public.audit_logs al
    WHERE al.user_id = p_user_id
    ORDER BY al.created_at DESC
    LIMIT 15
  ) sub;

  RETURN jsonb_build_object(
    'profile', jsonb_build_object(
      'id', v_prof.id,
      'email', v_auth.email,
      'full_name', v_prof.full_name,
      'display_name', v_prof.display_name,
      'phone', v_prof.phone,
      'role', v_prof.role,
      'language', v_prof.language,
      'customer_id', v_prof.customer_id,
      'created_at', v_prof.created_at,
      'email_confirmed_at', v_auth.email_confirmed_at,
      'last_sign_in_at', v_auth.last_sign_in_at
    ),
    'security', jsonb_build_object(
      'account_status', v_sec.account_status,
      'frozen_at', v_sec.frozen_at,
      'frozen_reason', v_sec.frozen_reason,
      'frozen_by', v_sec.frozen_by,
      'pin_set', (v_sec.pin_hash IS NOT NULL),
      'pin_attempts', v_sec.pin_attempts,
      'pin_lockout_level', v_sec.pin_lockout_level,
      'pin_locked_until', v_sec.pin_locked_until,
      'biometric_enabled', v_sec.biometric_enabled,
      'mfa_enabled', v_sec.mfa_enabled,
      'security_level', v_sec.security_level,
      'risk_score', v_sec.risk_score,
      'fraud_flags_count', v_sec.fraud_flags_count
    ),
    'kyc', v_kyc,
    'accounts', v_accounts,
    'devices', v_devices,
    'login_events', v_login_events,
    'recent_transfers', v_transfers,
    'audit_logs', v_audit_logs
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_get_user_detail(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_get_user_detail(uuid) TO authenticated;

-- ============================================================================
-- 3. RPC: admin_lock_user(...)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_lock_user(
  p_target_user_id uuid,
  p_reason text,
  p_freeze_accounts boolean DEFAULT true,
  p_revoke_devices boolean DEFAULT true,
  p_risk_score integer DEFAULT 85
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_target_role text;
  v_clean_reason text := COALESCE(NULLIF(trim(p_reason), ''), 'Suspicious or abnormal activity detected');
  v_frozen_accounts integer := 0;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF p_target_user_id = v_admin_id THEN
    RAISE EXCEPTION 'CANNOT_LOCK_SELF' USING ERRCODE = '22023';
  END IF;

  SELECT role INTO v_target_role FROM public.profiles WHERE id = p_target_user_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'USER_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_target_role = 'super_admin' AND NOT public.is_super_admin() THEN
    RAISE EXCEPTION 'CANNOT_LOCK_SUPER_ADMIN' USING ERRCODE = '42501';
  END IF;

  PERFORM public._ensure_user_security(p_target_user_id);

  UPDATE public.user_security
  SET account_status = 'frozen_by_system',
      frozen_at = now(),
      frozen_reason = v_clean_reason,
      frozen_by = v_admin_id,
      risk_score = GREATEST(risk_score, LEAST(100, GREATEST(0, COALESCE(p_risk_score, 85)))),
      fraud_flags_count = fraud_flags_count + 1,
      updated_at = now()
  WHERE user_id = p_target_user_id;

  IF COALESCE(p_freeze_accounts, true) THEN
    UPDATE public.accounts
    SET status = 'frozen',
        updated_at = now()
    WHERE user_id = p_target_user_id
      AND COALESCE(status, 'active') = 'active';
    GET DIAGNOSTICS v_frozen_accounts = ROW_COUNT;
  END IF;

  IF COALESCE(p_revoke_devices, true) AND to_regclass('public.devices') IS NOT NULL THEN
    EXECUTE $rev$
      UPDATE public.devices
      SET is_active = false,
          revoked_at = now(),
          revoked_reason = 'Locked by Admin'
      WHERE user_id = $1 AND is_active = true
    $rev$ USING p_target_user_id;
  END IF;

  INSERT INTO public.fraud_alerts (
    user_id, rule_code, severity, title, description, metadata, status, resolved_by, resolution_note, resolved_at
  )
  VALUES (
    p_target_user_id,
    'MANUAL_ADMIN_LOCK',
    'high',
    'Account locked by Admin',
    v_clean_reason,
    jsonb_build_object('admin_id', v_admin_id, 'frozen_accounts', v_frozen_accounts),
    'resolved_locked',
    v_admin_id,
    v_clean_reason,
    now()
  );

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    p_target_user_id,
    'USER_LOCKED_BY_ADMIN',
    'user_security',
    p_target_user_id::text,
    jsonb_build_object(
      'locked_by', v_admin_id,
      'reason', v_clean_reason,
      'freeze_accounts', p_freeze_accounts,
      'frozen_accounts_count', v_frozen_accounts,
      'revoke_devices', p_revoke_devices
    ),
    '{}'::jsonb
  );

  IF EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'create_notification'
  ) THEN
    PERFORM public.create_notification(
      p_user_id := p_target_user_id,
      p_type := 'security_alert',
      p_title_key := 'notif.account_locked.title',
      p_body_key := 'notif.account_locked.body',
      p_params := jsonb_build_object('reason', v_clean_reason),
      p_priority := 'critical',
      p_related_entity_type := 'security',
      p_related_entity_id := p_target_user_id::text,
      p_category := 'security',
      p_rendered_title := 'áž‚ážŽáž“áž¸ážáŸ’ážšáž¼ážœáž”áž¶áž“áž•áŸ’áž¢áž¶áž€áž”ážŽáŸ’ážáŸ„áŸ‡áž¢áž¶ážŸáž“áŸ’áž“ (Account Locked)',
      p_rendered_body := 'áž‚ážŽáž“áž¸ážšáž”ážŸáŸ‹áž¢áŸ’áž“áž€ážáŸ’ážšáž¼ážœáž”áž¶áž“áž•áŸ’áž¢áž¶áž€ážŠáŸ„áž™áž¢áŸ’áž“áž€áž‚áŸ’ážšáž”áŸ‹áž‚áŸ’ážšáž„áž”áŸ’ážšáž–áŸáž“áŸ’áž’áŸ– ' || v_clean_reason
    );
  END IF;

  RETURN jsonb_build_object(
    'success', true,
    'user_id', p_target_user_id,
    'account_status', 'frozen_by_system',
    'frozen_accounts', v_frozen_accounts
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_lock_user(uuid, text, boolean, boolean, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_lock_user(uuid, text, boolean, boolean, integer) TO authenticated;

-- ============================================================================
-- 4. RPC: admin_unlock_user(...)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_unlock_user(
  p_target_user_id uuid,
  p_reason text DEFAULT 'Verified and restored by Admin',
  p_unfreeze_accounts boolean DEFAULT true,
  p_reset_pin_lockout boolean DEFAULT true
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_clean_reason text := COALESCE(NULLIF(trim(p_reason), ''), 'Verified and restored by Admin');
  v_unfrozen_accounts integer := 0;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = p_target_user_id) THEN
    RAISE EXCEPTION 'USER_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  PERFORM public._ensure_user_security(p_target_user_id);

  UPDATE public.user_security
  SET account_status = 'active',
      frozen_at = NULL,
      frozen_reason = NULL,
      frozen_by = NULL,
      risk_score = 0,
      pin_attempts = CASE WHEN COALESCE(p_reset_pin_lockout, true) THEN 0 ELSE pin_attempts END,
      pin_lockout_level = CASE WHEN COALESCE(p_reset_pin_lockout, true) THEN 0 ELSE pin_lockout_level END,
      pin_locked_until = CASE WHEN COALESCE(p_reset_pin_lockout, true) THEN NULL ELSE pin_locked_until END,
      updated_at = now()
  WHERE user_id = p_target_user_id;

  IF COALESCE(p_reset_pin_lockout, true) THEN
    UPDATE public.profiles
    SET pin_failed_attempts = 0,
        pin_locked_until = NULL
    WHERE id = p_target_user_id;
  END IF;

  IF COALESCE(p_unfreeze_accounts, true) THEN
    UPDATE public.accounts
    SET status = 'active',
        updated_at = now()
    WHERE user_id = p_target_user_id
      AND status = 'frozen';
    GET DIAGNOSTICS v_unfrozen_accounts = ROW_COUNT;
  END IF;

  UPDATE public.fraud_alerts
  SET status = 'dismissed',
      resolved_by = v_admin_id,
      resolution_note = 'User unlocked: ' || v_clean_reason,
      resolved_at = now()
  WHERE user_id = p_target_user_id
    AND status IN ('open', 'investigating');

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    p_target_user_id,
    'USER_UNLOCKED_BY_ADMIN',
    'user_security',
    p_target_user_id::text,
    jsonb_build_object(
      'unlocked_by', v_admin_id,
      'reason', v_clean_reason,
      'unfreeze_accounts', p_unfreeze_accounts,
      'unfrozen_accounts_count', v_unfrozen_accounts,
      'reset_pin_lockout', p_reset_pin_lockout
    ),
    '{}'::jsonb
  );

  IF EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'create_notification'
  ) THEN
    PERFORM public.create_notification(
      p_user_id := p_target_user_id,
      p_type := 'security_alert',
      p_title_key := 'notif.account_unlocked.title',
      p_body_key := 'notif.account_unlocked.body',
      p_params := jsonb_build_object('reason', v_clean_reason),
      p_priority := 'high',
      p_related_entity_type := 'security',
      p_related_entity_id := p_target_user_id::text,
      p_category := 'security',
      p_rendered_title := 'áž‚ážŽáž“áž¸ážáŸ’ážšáž¼ážœáž”áž¶áž“ážŠáŸ„áŸ‡ážŸáŸ„ážœáž·áž‰ (Account Restored)',
      p_rendered_body := 'áž‚ážŽáž“áž¸ážšáž”ážŸáŸ‹áž¢áŸ’áž“áž€ážáŸ’ážšáž¼ážœáž”áž¶áž“áž”áž¾áž€ážŠáŸ†ážŽáž¾ážšáž€áž¶ážšážœáž·áž‰ážŠáŸ„áž™áž¢áŸ’áž“áž€áž‚áŸ’ážšáž”áŸ‹áž‚áŸ’ážšáž„áž”áŸ’ážšáž–áŸáž“áŸ’áž’áŸ– ' || v_clean_reason
    );
  END IF;

  RETURN jsonb_build_object(
    'success', true,
    'user_id', p_target_user_id,
    'account_status', 'active',
    'unfrozen_accounts', v_unfrozen_accounts
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_unlock_user(uuid, text, boolean, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_unlock_user(uuid, text, boolean, boolean) TO authenticated;



-- =============================================================================
-- FILE: 00035_web_admin_transfers_and_fraud.sql
-- =============================================================================
-- 00035_web_admin_transfers_and_fraud.sql
-- Web Admin Portal - Phase 4: Transfers Explorer, Auto-Fraud Detection, Alert Resolution & Demo Reversal
-- Scope: Supabase backend only (zero changes to Flutter mobile app code)

-- ============================================================================
-- 1. Automated Fraud Detection Trigger on public.transfers
-- ============================================================================
CREATE OR REPLACE FUNCTION public._detect_suspicious_transfer()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_sec jsonb;
  v_cooling_until timestamptz;
  v_recent_count integer := 0;
  v_is_large boolean := false;
  v_is_cooling_breach boolean := false;
BEGIN
  IF NEW.status = 'failed' THEN
    RETURN NEW;
  END IF;

  -- Check large transfer thresholds ($2,000 USD or 8,000,000 KHR)
  IF (NEW.currency = 'USD' AND NEW.amount_minor >= 200000)
     OR (NEW.currency = 'KHR' AND NEW.amount_minor >= 8000000) THEN
    v_is_large := true;
    INSERT INTO public.fraud_alerts (
      user_id, transfer_id, rule_code, severity, title, description, metadata
    )
    VALUES (
      NEW.user_id,
      NEW.id,
      'LARGE_TRANSFER',
      'high',
      'High-value transfer detected',
      'Transfer exceeded monitoring threshold (' || NEW.currency || ')',
      jsonb_build_object('amount_minor', NEW.amount_minor, 'currency', NEW.currency)
    );
  END IF;

  -- Check rapid burst transfers (>= 5 transfers in last 10 minutes)
  SELECT COUNT(*) INTO v_recent_count
  FROM public.transfers
  WHERE user_id = NEW.user_id
    AND created_at >= now() - interval '10 minutes';

  IF v_recent_count >= 5 THEN
    INSERT INTO public.fraud_alerts (
      user_id, transfer_id, rule_code, severity, title, description, metadata
    )
    VALUES (
      NEW.user_id,
      NEW.id,
      'BURST_TRANSFERS',
      'high',
      'Rapid burst transfer velocity',
      v_recent_count || ' transfers initiated within 10 minutes',
      jsonb_build_object('count_10m', v_recent_count, 'currency', NEW.currency)
    );
  END IF;

  -- Check cooling-off breach if cooling_off_until column exists on user_security
  SELECT to_jsonb(us) INTO v_sec
  FROM public.user_security us
  WHERE us.user_id = NEW.user_id;

  IF v_sec IS NOT NULL AND (v_sec->>'cooling_off_until') IS NOT NULL THEN
    v_cooling_until := (v_sec->>'cooling_off_until')::timestamptz;
    IF v_cooling_until > now()
       AND ((NEW.currency = 'USD' AND NEW.amount_minor >= 50000)
            OR (NEW.currency = 'KHR' AND NEW.amount_minor >= 2000000)) THEN
      v_is_cooling_breach := true;
      INSERT INTO public.fraud_alerts (
        user_id, transfer_id, rule_code, severity, title, description, metadata
      )
      VALUES (
        NEW.user_id,
        NEW.id,
        'COOLING_OFF_BREACH',
        'critical',
        'Large transfer during 24h cooling-off window',
        'Transfer initiated shortly after sensitive security/contact update',
        jsonb_build_object('amount_minor', NEW.amount_minor, 'currency', NEW.currency, 'cooling_until', v_cooling_until)
      );
    END IF;
  END IF;

  IF v_is_large OR v_recent_count >= 5 OR v_is_cooling_breach THEN
    UPDATE public.user_security
    SET risk_score = LEAST(100, risk_score + CASE WHEN v_is_cooling_breach THEN 45 ELSE 25 END),
        fraud_flags_count = fraud_flags_count + 1,
        updated_at = now()
    WHERE user_id = NEW.user_id;
  END IF;

  RETURN NEW;
END;
$$;

DO $$
BEGIN
  IF to_regclass('public.transfers') IS NOT NULL THEN
    DROP TRIGGER IF EXISTS trg_detect_suspicious_transfer ON public.transfers;
    CREATE TRIGGER trg_detect_suspicious_transfer
      AFTER INSERT ON public.transfers
      FOR EACH ROW
      EXECUTE FUNCTION public._detect_suspicious_transfer();
  END IF;
END $$;

-- ============================================================================
-- 2. RPC: admin_list_transfers(...)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_list_transfers(
  p_search text DEFAULT NULL,
  p_currency text DEFAULT 'all',
  p_status text DEFAULT 'all',
  p_flagged_only boolean DEFAULT false,
  p_limit integer DEFAULT 50,
  p_offset integer DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_search text := NULLIF(trim(COALESCE(p_search, '')), '');
  v_curr text := upper(COALESCE(NULLIF(trim(p_currency), ''), 'ALL'));
  v_status text := lower(COALESCE(NULLIF(trim(p_status), ''), 'all'));
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 50), 1), 100);
  v_offset integer := GREATEST(COALESCE(p_offset, 0), 0);
  v_total bigint := 0;
  v_transfers jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF to_regclass('public.transfers') IS NULL THEN
    RETURN jsonb_build_object('total', 0, 'transfers', '[]'::jsonb);
  END IF;

  EXECUTE $q$
    WITH base AS (
      SELECT
        t.id,
        t.user_id,
        COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer') AS sender_name,
        u.email AS sender_email,
        COALESCE(to_jsonb(a)->>'account_number', a.account_no, '-') AS from_account_no,
        COALESCE(
          to_jsonb(t)->>'recipient_name',
          to_jsonb(t)->>'to_name',
          '-'
        ) AS recipient_name,
        COALESCE(
          to_jsonb(t)->>'to_account_no',
          to_jsonb(t)->>'to_account_number',
          '-'
        ) AS to_account_no,
        COALESCE(to_jsonb(t)->>'transfer_type', to_jsonb(t)->>'type', 'internal') AS transfer_type,
        t.amount_minor,
        t.fee_minor,
        t.currency,
        t.status,
        t.note,
        t.created_at,
        COALESCE(us.account_status, 'active') AS sender_account_status,
        EXISTS (
          SELECT 1 FROM public.fraud_alerts fa
          WHERE fa.transfer_id = t.id
            AND fa.status IN ('open', 'investigating')
        ) AS has_open_flag,
        EXISTS (
          SELECT 1 FROM public.audit_logs al
          WHERE al.action = 'ADMIN_REVERSE_TRANSFER'
            AND al.entity_id = t.id::text
        ) AS is_reversed
      FROM public.transfers t
      LEFT JOIN public.profiles p ON p.id = t.user_id
      LEFT JOIN auth.users u ON u.id = t.user_id
      LEFT JOIN public.accounts a ON a.id = t.from_account_id
      LEFT JOIN public.user_security us ON us.user_id = t.user_id
    )
    SELECT COUNT(*)
    FROM base b
    WHERE ($1 IS NULL
      OR b.sender_name ILIKE '%' || $1 || '%'
      OR COALESCE(b.sender_email, '') ILIKE '%' || $1 || '%'
      OR b.recipient_name ILIKE '%' || $1 || '%'
      OR b.from_account_no ILIKE '%' || $1 || '%'
      OR b.to_account_no ILIKE '%' || $1 || '%'
      OR COALESCE(b.note, '') ILIKE '%' || $1 || '%')
      AND ($2 = 'ALL' OR b.currency = $2)
      AND ($3 = 'all' OR b.status = $3)
      AND (NOT $4 OR b.has_open_flag)
  $q$
  INTO v_total
  USING v_search, v_curr, v_status, COALESCE(p_flagged_only, false);

  EXECUTE $q$
    WITH base AS (
      SELECT
        t.id,
        t.user_id,
        COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer') AS sender_name,
        u.email AS sender_email,
        COALESCE(to_jsonb(a)->>'account_number', a.account_no, '-') AS from_account_no,
        COALESCE(
          to_jsonb(t)->>'recipient_name',
          to_jsonb(t)->>'to_name',
          '-'
        ) AS recipient_name,
        COALESCE(
          to_jsonb(t)->>'to_account_no',
          to_jsonb(t)->>'to_account_number',
          '-'
        ) AS to_account_no,
        COALESCE(to_jsonb(t)->>'transfer_type', to_jsonb(t)->>'type', 'internal') AS transfer_type,
        t.amount_minor,
        t.fee_minor,
        t.currency,
        t.status,
        t.note,
        t.created_at,
        COALESCE(us.account_status, 'active') AS sender_account_status,
        EXISTS (
          SELECT 1 FROM public.fraud_alerts fa
          WHERE fa.transfer_id = t.id
            AND fa.status IN ('open', 'investigating')
        ) AS has_open_flag,
        EXISTS (
          SELECT 1 FROM public.audit_logs al
          WHERE al.action = 'ADMIN_REVERSE_TRANSFER'
            AND al.entity_id = t.id::text
        ) AS is_reversed
      FROM public.transfers t
      LEFT JOIN public.profiles p ON p.id = t.user_id
      LEFT JOIN auth.users u ON u.id = t.user_id
      LEFT JOIN public.accounts a ON a.id = t.from_account_id
      LEFT JOIN public.user_security us ON us.user_id = t.user_id
    )
    SELECT COALESCE(jsonb_agg(to_jsonb(sub)), '[]'::jsonb)
    FROM (
      SELECT *
      FROM base b
      WHERE ($1 IS NULL
        OR b.sender_name ILIKE '%' || $1 || '%'
        OR COALESCE(b.sender_email, '') ILIKE '%' || $1 || '%'
        OR b.recipient_name ILIKE '%' || $1 || '%'
        OR b.from_account_no ILIKE '%' || $1 || '%'
        OR b.to_account_no ILIKE '%' || $1 || '%'
        OR COALESCE(b.note, '') ILIKE '%' || $1 || '%')
        AND ($2 = 'ALL' OR b.currency = $2)
        AND ($3 = 'all' OR b.status = $3)
        AND (NOT $4 OR b.has_open_flag)
      ORDER BY b.created_at DESC
      LIMIT $5 OFFSET $6
    ) sub
  $q$
  INTO v_transfers
  USING v_search, v_curr, v_status, COALESCE(p_flagged_only, false), v_limit, v_offset;

  RETURN jsonb_build_object(
    'total', v_total,
    'transfers', v_transfers
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_transfers(text, text, text, boolean, integer, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_transfers(text, text, text, boolean, integer, integer) TO authenticated;

-- ============================================================================
-- 3. RPC: admin_list_fraud_alerts(...) & admin_flag_transfer(...)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_list_fraud_alerts(
  p_status text DEFAULT 'active',
  p_limit integer DEFAULT 50
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_filter text := lower(COALESCE(NULLIF(trim(p_status), ''), 'active'));
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 50), 1), 100);
  v_alerts jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_alerts
  FROM (
    SELECT jsonb_build_object(
      'id', fa.id,
      'user_id', fa.user_id,
      'user_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'User'),
      'user_email', u.email,
      'account_status', COALESCE(us.account_status, 'active'),
      'risk_score', COALESCE(us.risk_score, 0),
      'transfer_id', fa.transfer_id,
      'rule_code', fa.rule_code,
      'severity', fa.severity,
      'title', fa.title,
      'description', fa.description,
      'metadata', fa.metadata,
      'status', fa.status,
      'resolution_note', fa.resolution_note,
      'resolved_at', fa.resolved_at,
      'created_at', fa.created_at
    ) AS row_obj
    FROM public.fraud_alerts fa
    LEFT JOIN public.profiles p ON p.id = fa.user_id
    LEFT JOIN auth.users u ON u.id = fa.user_id
    LEFT JOIN public.user_security us ON us.user_id = fa.user_id
    WHERE (
      v_filter = 'all'
      OR (v_filter = 'active' AND fa.status IN ('open', 'investigating'))
      OR fa.status = v_filter
    )
    ORDER BY
      CASE fa.severity
        WHEN 'critical' THEN 0
        WHEN 'high' THEN 1
        WHEN 'medium' THEN 2
        ELSE 3
      END,
      fa.created_at DESC
    LIMIT v_limit
  ) sub;

  RETURN v_alerts;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_fraud_alerts(text, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_fraud_alerts(text, integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_flag_transfer(
  p_transfer_id uuid,
  p_severity text DEFAULT 'high',
  p_reason text DEFAULT 'Flagged by Admin for suspicious activity review'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_tx record;
  v_alert_id uuid;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT id, user_id, amount_minor, currency
  INTO v_tx
  FROM public.transfers
  WHERE id = p_transfer_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'TRANSFER_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.fraud_alerts (
    user_id, transfer_id, rule_code, severity, title, description, metadata, status
  )
  VALUES (
    v_tx.user_id,
    v_tx.id,
    'MANUAL_TRANSFER_FLAG',
    CASE WHEN p_severity IN ('low', 'medium', 'high', 'critical') THEN p_severity ELSE 'high' END,
    'Transfer flagged by Admin',
    COALESCE(NULLIF(trim(p_reason), ''), 'Flagged for manual investigation'),
    jsonb_build_object('flagged_by', v_admin_id, 'amount_minor', v_tx.amount_minor, 'currency', v_tx.currency),
    'open'
  )
  RETURNING id INTO v_alert_id;

  PERFORM public._ensure_user_security(v_tx.user_id);
  UPDATE public.user_security
  SET risk_score = LEAST(100, risk_score + 20),
      fraud_flags_count = fraud_flags_count + 1,
      updated_at = now()
  WHERE user_id = v_tx.user_id;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_tx.user_id,
    'ADMIN_FLAG_TRANSFER',
    'transfers',
    v_tx.id::text,
    jsonb_build_object('admin_id', v_admin_id, 'alert_id', v_alert_id, 'reason', p_reason),
    '{}'::jsonb
  );

  RETURN jsonb_build_object('success', true, 'alert_id', v_alert_id);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_flag_transfer(uuid, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_flag_transfer(uuid, text, text) TO authenticated;

-- ============================================================================
-- 4. RPC: admin_resolve_fraud_alert(...)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_resolve_fraud_alert(
  p_alert_id uuid,
  p_action text,
  p_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_action text := lower(trim(COALESCE(p_action, '')));
  v_alert public.fraud_alerts%ROWTYPE;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF v_action NOT IN ('investigate', 'dismiss', 'lock_user') THEN
    RAISE EXCEPTION 'INVALID_ACTION' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_alert FROM public.fraud_alerts WHERE id = p_alert_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'ALERT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_action = 'investigate' THEN
    UPDATE public.fraud_alerts
    SET status = 'investigating',
        resolution_note = COALESCE(NULLIF(trim(p_note), ''), resolution_note)
    WHERE id = p_alert_id;
  ELSIF v_action = 'dismiss' THEN
    UPDATE public.fraud_alerts
    SET status = 'dismissed',
        resolved_by = v_admin_id,
        resolution_note = COALESCE(NULLIF(trim(p_note), ''), 'Dismissed after review'),
        resolved_at = now()
    WHERE id = p_alert_id;
  ELSIF v_action = 'lock_user' THEN
    PERFORM public.admin_lock_user(
      v_alert.user_id,
      COALESCE(NULLIF(trim(p_note), ''), v_alert.title || ': ' || v_alert.description),
      true,
      true,
      95
    );
    UPDATE public.fraud_alerts
    SET status = 'resolved_locked',
        resolved_by = v_admin_id,
        resolution_note = COALESCE(NULLIF(trim(p_note), ''), 'User locked by Admin'),
        resolved_at = now()
    WHERE id = p_alert_id;
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_alert.user_id,
    'ADMIN_RESOLVE_FRAUD_ALERT',
    'fraud_alerts',
    p_alert_id::text,
    jsonb_build_object('admin_id', v_admin_id, 'action', v_action, 'note', p_note),
    '{}'::jsonb
  );

  RETURN jsonb_build_object('success', true, 'alert_id', p_alert_id, 'action', v_action);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_resolve_fraud_alert(uuid, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_resolve_fraud_alert(uuid, text, text) TO authenticated;

-- ============================================================================
-- 5. RPC: admin_reverse_demo_transfer(...) -> Demo Ledger Reversal
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_reverse_demo_transfer(
  p_transfer_id uuid,
  p_reason text DEFAULT 'Reversed by Admin (Demo dispute/fraud resolution)'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_tx record;
  v_tx_json jsonb;
  v_to_acc_no text;
  v_from_acc public.accounts%ROWTYPE;
  v_to_acc public.accounts%ROWTYPE;
  v_amount numeric(18,2);
  v_clean_reason text := COALESCE(NULLIF(trim(p_reason), ''), 'Reversed by Admin');
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_tx FROM public.transfers WHERE id = p_transfer_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'TRANSFER_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  v_tx_json := to_jsonb(v_tx);
  IF COALESCE(v_tx_json->>'transfer_type', v_tx_json->>'type', 'internal') <> 'internal' THEN
    RAISE EXCEPTION 'ONLY_INTERNAL_TRANSFERS_REVERSIBLE' USING ERRCODE = '22023';
  END IF;

  IF v_tx.status <> 'success' THEN
    RAISE EXCEPTION 'TRANSFER_NOT_COMPLETED' USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.audit_logs
    WHERE action = 'ADMIN_REVERSE_TRANSFER' AND entity_id = p_transfer_id::text
  ) THEN
    RAISE EXCEPTION 'TRANSFER_ALREADY_REVERSED' USING ERRCODE = 'P0001';
  END IF;

  v_to_acc_no := COALESCE(v_tx_json->>'to_account_no', v_tx_json->>'to_account_number');
  v_amount := CASE
    WHEN v_tx.currency = 'KHR' THEN v_tx.amount_minor::numeric
    ELSE (v_tx.amount_minor::numeric / 100.0)
  END;

  SELECT * INTO v_from_acc FROM public.accounts WHERE id = v_tx.from_account_id FOR UPDATE;
  SELECT * INTO v_to_acc
  FROM public.accounts
  WHERE account_no = v_to_acc_no OR COALESCE(to_jsonb(accounts)->>'account_number', '') = v_to_acc_no
  FOR UPDATE;

  IF v_from_acc.id IS NULL OR v_to_acc.id IS NULL THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_to_acc.balance < v_amount THEN
    RAISE EXCEPTION 'RECIPIENT_INSUFFICIENT_FUNDS_FOR_REVERSAL' USING ERRCODE = 'P0001';
  END IF;

  -- Reverse atomic balances
  UPDATE public.accounts
  SET balance = balance - v_amount,
      updated_at = now()
  WHERE id = v_to_acc.id;

  UPDATE public.accounts
  SET balance = balance + v_amount,
      updated_at = now()
  WHERE id = v_from_acc.id;

  UPDATE public.transfers
  SET note = COALESCE(note || ' ', '') || '[REVERSED BY ADMIN: ' || v_clean_reason || ']'
  WHERE id = p_transfer_id;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_tx.user_id,
    'ADMIN_REVERSE_TRANSFER',
    'transfers',
    p_transfer_id::text,
    jsonb_build_object(
      'admin_id', v_admin_id,
      'reason', v_clean_reason,
      'amount_minor', v_tx.amount_minor,
      'currency', v_tx.currency,
      'from_account_id', v_from_acc.id,
      'to_account_id', v_to_acc.id
    ),
    '{}'::jsonb
  );

  RETURN jsonb_build_object(
    'success', true,
    'transfer_id', p_transfer_id,
    'reversed_amount', v_amount,
    'currency', v_tx.currency
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_reverse_demo_transfer(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_reverse_demo_transfer(uuid, text) TO authenticated;


-- =============================================================================
-- FILE: 00036_web_admin_kyc_and_accounts.sql
-- =============================================================================
-- 00036_web_admin_kyc_and_accounts.sql
-- Web Admin Portal - Phase 5: KYC Verification Queue, Identity Change Requests, Accounts & Limits Control
-- Scope: Supabase backend only (zero changes to Flutter mobile app code)

-- ============================================================================
-- 1. Ensure Referenced Tables Exist Safely (Idempotent with 00011/00025/00030)
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.kyc_profiles (
  user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  level smallint NOT NULL DEFAULT 0 CHECK (level IN (0, 1, 2)),
  status text NOT NULL DEFAULT 'not_started' CHECK (status IN ('not_started', 'in_progress', 'pending_review', 'verified', 'rejected', 'expired')),
  document_type text CHECK (document_type IN ('national_id', 'passport', 'driver_license')),
  full_name_km text,
  full_name_en text,
  date_of_birth date,
  id_number text,
  id_expiry_date date,
  nationality text NOT NULL DEFAULT 'Cambodian',
  address text,
  occupation text,
  source_of_funds text,
  risk_rating text NOT NULL DEFAULT 'low' CHECK (risk_rating IN ('low', 'medium', 'high')),
  liveness_score numeric(4,2) DEFAULT 0.00,
  pep_screening_flag boolean NOT NULL DEFAULT false,
  submitted_at timestamptz,
  reviewed_at timestamptz,
  reviewed_by uuid REFERENCES public.profiles(id),
  rejection_reason text,
  expires_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.kyc_documents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  type text NOT NULL,
  storage_path text NOT NULL,
  file_hash text,
  file_size_bytes bigint,
  status text NOT NULL DEFAULT 'uploaded',
  ocr_data_encrypted text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.kyc_audit (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  action text NOT NULL,
  actor text NOT NULL CHECK (actor IN ('user', 'system', 'admin')),
  actor_id uuid REFERENCES public.profiles(id),
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.profile_change_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  field_group text NOT NULL CHECK (field_group IN ('identity', 'contact', 'address')),
  old_value_masked text,
  new_value_encrypted text NOT NULL,
  reason text,
  supporting_doc_path text,
  status text NOT NULL DEFAULT 'pending_review' CHECK (status IN ('pending_verification', 'pending_review', 'approved', 'rejected', 'cancelled')),
  verification_method text NOT NULL DEFAULT 'admin' CHECK (verification_method IN ('otp', 'admin')),
  reviewed_by uuid REFERENCES public.profiles(id),
  rejection_reason text,
  created_at timestamptz NOT NULL DEFAULT now(),
  resolved_at timestamptz
);

CREATE TABLE IF NOT EXISTS public.profile_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  field text NOT NULL,
  old_value_masked text,
  new_value_masked text,
  changed_by text NOT NULL DEFAULT 'user' CHECK (changed_by IN ('user', 'admin', 'system')),
  device_id text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.transfer_limits (
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  currency text NOT NULL CHECK (currency IN ('USD', 'KHR')),
  daily_limit_minor bigint NOT NULL,
  per_transaction_limit_minor bigint NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, currency)
);

-- Allow Admin to read private kyc-documents & profiles storage objects (for signed URLs)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'storage' AND tablename = 'objects' AND policyname = 'kyc_docs_admin_select'
  ) THEN
    CREATE POLICY kyc_docs_admin_select ON storage.objects
      FOR SELECT TO authenticated
      USING (bucket_id IN ('kyc-documents', 'profiles') AND public.is_admin());
  END IF;
END $$;

-- ============================================================================
-- 2. RPC: admin_list_kyc_queue(p_status, p_limit)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_list_kyc_queue(
  p_status text DEFAULT 'pending_review',
  p_limit integer DEFAULT 50
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_status text := lower(COALESCE(NULLIF(trim(p_status), ''), 'pending_review'));
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 50), 1), 100);
  v_rows jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_rows
  FROM (
    SELECT jsonb_build_object(
      'user_id', k.user_id,
      'email', u.email,
      'profile_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
      'level', k.level,
      'status', k.status,
      'document_type', k.document_type,
      'full_name_km', k.full_name_km,
      'full_name_en', k.full_name_en,
      'date_of_birth', k.date_of_birth,
      'id_number', k.id_number,
      'id_expiry_date', k.id_expiry_date,
      'nationality', k.nationality,
      'address', k.address,
      'occupation', k.occupation,
      'source_of_funds', k.source_of_funds,
      'risk_rating', k.risk_rating,
      'liveness_score', k.liveness_score,
      'pep_screening_flag', k.pep_screening_flag,
      'submitted_at', k.submitted_at,
      'reviewed_at', k.reviewed_at,
      'rejection_reason', k.rejection_reason,
      'documents', COALESCE((
        SELECT jsonb_agg(jsonb_build_object(
          'id', d.id,
          'type', d.type,
          'storage_path', d.storage_path,
          'status', d.status,
          'created_at', d.created_at
        ) ORDER BY d.created_at ASC)
        FROM public.kyc_documents d
        WHERE d.user_id = k.user_id
      ), '[]'::jsonb)
    ) AS row_obj
    FROM public.kyc_profiles k
    LEFT JOIN public.profiles p ON p.id = k.user_id
    LEFT JOIN auth.users u ON u.id = k.user_id
    WHERE (v_status = 'all' OR k.status = v_status)
    ORDER BY
      CASE WHEN k.status = 'pending_review' THEN 0 ELSE 1 END,
      COALESCE(k.submitted_at, k.updated_at) DESC
    LIMIT v_limit
  ) sub;

  RETURN v_rows;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_kyc_queue(text, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_kyc_queue(text, integer) TO authenticated;

-- ============================================================================
-- 3. RPC: admin_review_kyc(...) (Strictly guarded by public.is_admin())
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_review_kyc(
  p_target_user_id uuid,
  p_decision text,
  p_approved_level integer DEFAULT 1,
  p_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_reviewer_id uuid := auth.uid();
  v_decision text := lower(trim(COALESCE(p_decision, '')));
  v_new_status text;
  v_level smallint;
  v_profile public.kyc_profiles%ROWTYPE;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF v_decision NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'INVALID_DECISION' USING ERRCODE = '22023';
  END IF;

  IF v_decision = 'approve' THEN
    v_new_status := 'verified';
    v_level := LEAST(2, GREATEST(1, COALESCE(p_approved_level, 1)));

    UPDATE public.kyc_profiles
    SET status = v_new_status,
        level = v_level,
        reviewed_at = now(),
        reviewed_by = v_reviewer_id,
        rejection_reason = NULL,
        updated_at = now()
    WHERE user_id = p_target_user_id
    RETURNING * INTO v_profile;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'KYC_PROFILE_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;

    UPDATE public.kyc_documents
    SET status = 'accepted'
    WHERE user_id = p_target_user_id AND status = 'uploaded';

    PERFORM public._ensure_user_security(p_target_user_id);
    UPDATE public.user_security
    SET security_level = v_level,
        updated_at = now()
    WHERE user_id = p_target_user_id;

    -- Lock legal identity fields on profiles if column exists (Module 11)
    IF EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema = 'public' AND table_name = 'profiles' AND column_name = 'identity_locked'
    ) THEN
      EXECUTE 'UPDATE public.profiles SET identity_locked = true WHERE id = $1' USING p_target_user_id;
    END IF;

    -- Update tiered transfer limits
    IF v_level = 2 THEN
      INSERT INTO public.transfer_limits (user_id, currency, daily_limit_minor, per_transaction_limit_minor)
      VALUES (p_target_user_id, 'USD', 1000000, 500000)
      ON CONFLICT (user_id, currency) DO UPDATE
      SET daily_limit_minor = 1000000, per_transaction_limit_minor = 500000, updated_at = now();

      INSERT INTO public.transfer_limits (user_id, currency, daily_limit_minor, per_transaction_limit_minor)
      VALUES (p_target_user_id, 'KHR', 40000000, 20000000)
      ON CONFLICT (user_id, currency) DO UPDATE
      SET daily_limit_minor = 40000000, per_transaction_limit_minor = 20000000, updated_at = now();
    ELSE
      INSERT INTO public.transfer_limits (user_id, currency, daily_limit_minor, per_transaction_limit_minor)
      VALUES (p_target_user_id, 'USD', 200000, 100000)
      ON CONFLICT (user_id, currency) DO UPDATE
      SET daily_limit_minor = 200000, per_transaction_limit_minor = 100000, updated_at = now();

      INSERT INTO public.transfer_limits (user_id, currency, daily_limit_minor, per_transaction_limit_minor)
      VALUES (p_target_user_id, 'KHR', 8000000, 4000000)
      ON CONFLICT (user_id, currency) DO UPDATE
      SET daily_limit_minor = 8000000, per_transaction_limit_minor = 4000000, updated_at = now();
    END IF;
  ELSE
    v_new_status := 'rejected';

    UPDATE public.kyc_profiles
    SET status = v_new_status,
        reviewed_at = now(),
        reviewed_by = v_reviewer_id,
        rejection_reason = COALESCE(NULLIF(trim(p_reason), ''), 'áž¯áž€ážŸáž¶ážšáž˜áž·áž“áž…áŸ’áž”áž¶ážŸáŸ‹áž›áž¶ážŸáŸ‹ áž¬áž–áŸážáŸŒáž˜áž¶áž“áž˜áž·áž“ážáŸ’ážšáž¹áž˜ážáŸ’ážšáž¼ážœ / Unclear or mismatched document'),
        updated_at = now()
    WHERE user_id = p_target_user_id
    RETURNING * INTO v_profile;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'KYC_PROFILE_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;

    UPDATE public.kyc_documents
    SET status = 'rejected'
    WHERE user_id = p_target_user_id AND status = 'uploaded';
  END IF;

  INSERT INTO public.kyc_audit (user_id, action, actor, actor_id, details)
  VALUES (
    p_target_user_id,
    CASE WHEN v_decision = 'approve' THEN 'kyc_approved' ELSE 'kyc_rejected' END,
    'admin',
    v_reviewer_id,
    jsonb_build_object('decision', v_decision, 'approved_level', p_approved_level, 'reason', p_reason)
  );

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    p_target_user_id,
    CASE WHEN v_decision = 'approve' THEN 'ADMIN_KYC_APPROVED' ELSE 'ADMIN_KYC_REJECTED' END,
    'kyc_profiles',
    p_target_user_id::text,
    jsonb_build_object('admin_id', v_reviewer_id, 'level', COALESCE(v_level, v_profile.level), 'reason', p_reason),
    '{}'::jsonb
  );

  IF EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'create_notification'
  ) THEN
    PERFORM public.create_notification(
      p_user_id := p_target_user_id,
      p_type := 'security_alert',
      p_title_key := CASE WHEN v_decision = 'approve' THEN 'notif.kyc_approved.title' ELSE 'notif.kyc_rejected.title' END,
      p_body_key := CASE WHEN v_decision = 'approve' THEN 'notif.kyc_approved.body' ELSE 'notif.kyc_rejected.body' END,
      p_params := jsonb_build_object('level', COALESCE(v_level, v_profile.level), 'reason', p_reason),
      p_priority := 'high',
      p_category := 'security',
      p_rendered_title := CASE
        WHEN v_decision = 'approve' THEN 'áž¢ážáŸ’ážážŸáž‰áŸ’áž‰áž¶ážŽážáŸ’ážšáž¼ážœáž”áž¶áž“áž•áŸ’áž‘áŸ€áž„áž•áŸ’áž‘áž¶ážáŸ‹áž‡áŸ„áž‚áž‡áŸáž™ (KYC Approved)'
        ELSE 'áž€áž¶ážšáž•áŸ’áž‘áŸ€áž„áž•áŸ’áž‘áž¶ážáŸ‹ KYC áž˜áž·áž“áž”áž¶áž“ážŸáž˜áŸ’ážšáŸáž… (KYC Rejected)'
      END,
      p_rendered_body := CASE
        WHEN v_decision = 'approve' THEN 'áž‚ážŽáž“áž¸ážšáž”ážŸáŸ‹áž¢áŸ’áž“áž€ážáŸ’ážšáž¼ážœáž”áž¶áž“áž•áŸ’áž‘áŸ€áž„áž•áŸ’áž‘áž¶ážáŸ‹ KYC áž€áž˜áŸ’ážšáž·áž ' || v_level || 'áŸ”'
        ELSE 'ážŸáž¼áž˜áž–áž·áž“áž·ážáŸ’áž™áž¯áž€ážŸáž¶ážšáž¡áž¾áž„ážœáž·áž‰áŸ– ' || COALESCE(NULLIF(trim(p_reason), ''), 'Unclear document')
      END
    );
  END IF;

  RETURN jsonb_build_object(
    'success', true,
    'user_id', p_target_user_id,
    'status', v_new_status,
    'level', COALESCE(v_level, v_profile.level)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_review_kyc(uuid, text, integer, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_review_kyc(uuid, text, integer, text) TO authenticated;

-- ============================================================================
-- 4. RPCs: Identity Change Requests Queue & Review (Module 11 Integration)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_list_identity_requests(
  p_status text DEFAULT 'pending_review',
  p_limit integer DEFAULT 50
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_status text := lower(COALESCE(NULLIF(trim(p_status), ''), 'pending_review'));
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 50), 1), 100);
  v_rows jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_rows
  FROM (
    SELECT jsonb_build_object(
      'id', r.id,
      'user_id', r.user_id,
      'user_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
      'user_email', u.email,
      'field_group', r.field_group,
      'old_value_masked', r.old_value_masked,
      'new_value_encrypted', r.new_value_encrypted,
      'reason', r.reason,
      'supporting_doc_path', r.supporting_doc_path,
      'status', r.status,
      'rejection_reason', r.rejection_reason,
      'created_at', r.created_at,
      'resolved_at', r.resolved_at
    ) AS row_obj
    FROM public.profile_change_requests r
    LEFT JOIN public.profiles p ON p.id = r.user_id
    LEFT JOIN auth.users u ON u.id = r.user_id
    WHERE (v_status = 'all' OR r.status = v_status)
    ORDER BY
      CASE WHEN r.status = 'pending_review' THEN 0 ELSE 1 END,
      r.created_at DESC
    LIMIT v_limit
  ) sub;

  RETURN v_rows;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_identity_requests(text, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_identity_requests(text, integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_review_identity_change(
  p_request_id uuid,
  p_decision text,
  p_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_decision text := lower(trim(COALESCE(p_decision, '')));
  v_req public.profile_change_requests%ROWTYPE;
  v_new_json jsonb := '{}'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF v_decision NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'INVALID_DECISION' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_req FROM public.profile_change_requests WHERE id = p_request_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'REQUEST_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_req.status <> 'pending_review' THEN
    RAISE EXCEPTION 'REQUEST_ALREADY_RESOLVED' USING ERRCODE = 'P0001';
  END IF;

  IF v_decision = 'approve' THEN
    BEGIN
      v_new_json := v_req.new_value_encrypted::jsonb;
    EXCEPTION WHEN others THEN
      v_new_json := '{}'::jsonb;
    END;

    -- Apply approved fields if columns exist on profiles
    IF (v_new_json->>'full_name_en') IS NOT NULL THEN
      UPDATE public.profiles SET full_name = v_new_json->>'full_name_en' WHERE id = v_req.user_id;
    END IF;

    IF EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema = 'public' AND table_name = 'profiles' AND column_name = 'full_name_km'
    ) THEN
      IF (v_new_json->>'full_name_km') IS NOT NULL THEN
        EXECUTE 'UPDATE public.profiles SET full_name_km = $1 WHERE id = $2'
          USING v_new_json->>'full_name_km', v_req.user_id;
      END IF;
      IF (v_new_json->>'full_name_en') IS NOT NULL THEN
        EXECUTE 'UPDATE public.profiles SET full_name_en = $1 WHERE id = $2'
          USING v_new_json->>'full_name_en', v_req.user_id;
      END IF;
      IF (v_new_json->>'date_of_birth') IS NOT NULL THEN
        EXECUTE 'UPDATE public.profiles SET date_of_birth = ($1)::date WHERE id = $2'
          USING v_new_json->>'date_of_birth', v_req.user_id;
      END IF;
    END IF;

    UPDATE public.profile_change_requests
    SET status = 'approved',
        reviewed_by = v_admin_id,
        resolved_at = now()
    WHERE id = p_request_id;

    INSERT INTO public.profile_history (user_id, field, old_value_masked, new_value_masked, changed_by)
    VALUES (
      v_req.user_id,
      v_req.field_group,
      v_req.old_value_masked,
      COALESCE(v_new_json->>'full_name_en', v_new_json->>'full_name_km', 'Approved update'),
      'admin'
    );
  ELSE
    UPDATE public.profile_change_requests
    SET status = 'rejected',
        reviewed_by = v_admin_id,
        rejection_reason = COALESCE(NULLIF(trim(p_reason), ''), 'Rejected after document review'),
        resolved_at = now()
    WHERE id = p_request_id;
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_req.user_id,
    CASE WHEN v_decision = 'approve' THEN 'ADMIN_IDENTITY_APPROVED' ELSE 'ADMIN_IDENTITY_REJECTED' END,
    'profile_change_requests',
    p_request_id::text,
    jsonb_build_object('admin_id', v_admin_id, 'reason', p_reason),
    '{}'::jsonb
  );

  RETURN jsonb_build_object('success', true, 'id', p_request_id, 'decision', v_decision);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_review_identity_change(uuid, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_review_identity_change(uuid, text, text) TO authenticated;

-- ============================================================================
-- 5. RPCs: Accounts Directory, Account Freeze/Unfreeze & Transfer Limits Override
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_list_accounts(
  p_search text DEFAULT NULL,
  p_currency text DEFAULT 'all',
  p_status text DEFAULT 'all',
  p_limit integer DEFAULT 60,
  p_offset integer DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_search text := NULLIF(trim(COALESCE(p_search, '')), '');
  v_curr text := upper(COALESCE(NULLIF(trim(p_currency), ''), 'ALL'));
  v_status text := lower(COALESCE(NULLIF(trim(p_status), ''), 'all'));
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 60), 1), 100);
  v_offset integer := GREATEST(COALESCE(p_offset, 0), 0);
  v_total bigint := 0;
  v_accounts jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT COUNT(*) INTO v_total
  FROM public.accounts a
  LEFT JOIN public.profiles p ON p.id = a.user_id
  LEFT JOIN auth.users u ON u.id = a.user_id
  WHERE (
    v_search IS NULL
    OR COALESCE(to_jsonb(a)->>'account_number', a.account_no, '') ILIKE '%' || v_search || '%'
    OR COALESCE(p.full_name, '') ILIKE '%' || v_search || '%'
    OR COALESCE(u.email, '') ILIKE '%' || v_search || '%'
    OR COALESCE(to_jsonb(a)->>'nickname', '') ILIKE '%' || v_search || '%'
  )
  AND (v_curr = 'ALL' OR a.currency = v_curr)
  AND (v_status = 'all' OR COALESCE(a.status, 'active') = v_status);

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_accounts
  FROM (
    SELECT jsonb_build_object(
      'id', a.id,
      'user_id', a.user_id,
      'owner_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
      'owner_email', u.email,
      'account_no', COALESCE(to_jsonb(a)->>'account_number', a.account_no),
      'nickname', to_jsonb(a)->>'nickname',
      'type', COALESCE(to_jsonb(a)->>'type', 'savings'),
      'currency', a.currency,
      'balance', a.balance,
      'status', COALESCE(a.status, 'active'),
      'is_primary', COALESCE((to_jsonb(a)->>'is_primary')::boolean, false),
      'kyc_level', COALESCE(k.level, 0),
      'daily_limit_minor', COALESCE(tl.daily_limit_minor, CASE WHEN a.currency = 'KHR' THEN 2000000 ELSE 50000 END),
      'per_tx_limit_minor', COALESCE(tl.per_transaction_limit_minor, CASE WHEN a.currency = 'KHR' THEN 800000 ELSE 20000 END),
      'created_at', a.created_at
    ) AS row_obj
    FROM public.accounts a
    LEFT JOIN public.profiles p ON p.id = a.user_id
    LEFT JOIN auth.users u ON u.id = a.user_id
    LEFT JOIN public.kyc_profiles k ON k.user_id = a.user_id
    LEFT JOIN public.transfer_limits tl ON tl.user_id = a.user_id AND tl.currency = a.currency
    WHERE (
      v_search IS NULL
      OR COALESCE(to_jsonb(a)->>'account_number', a.account_no, '') ILIKE '%' || v_search || '%'
      OR COALESCE(p.full_name, '') ILIKE '%' || v_search || '%'
      OR COALESCE(u.email, '') ILIKE '%' || v_search || '%'
      OR COALESCE(to_jsonb(a)->>'nickname', '') ILIKE '%' || v_search || '%'
    )
    AND (v_curr = 'ALL' OR a.currency = v_curr)
    AND (v_status = 'all' OR COALESCE(a.status, 'active') = v_status)
    ORDER BY
      CASE WHEN COALESCE(a.status, 'active') = 'frozen' THEN 0 ELSE 1 END,
      a.created_at DESC
    LIMIT v_limit OFFSET v_offset
  ) sub;

  RETURN jsonb_build_object(
    'total', v_total,
    'accounts', v_accounts
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_accounts(text, text, text, integer, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_accounts(text, text, text, integer, integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_toggle_account_freeze(
  p_account_id uuid,
  p_freeze boolean,
  p_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_acc public.accounts%ROWTYPE;
  v_new_status text := CASE WHEN p_freeze THEN 'frozen' ELSE 'active' END;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_acc FROM public.accounts WHERE id = p_account_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_acc.status = 'closed' THEN
    RAISE EXCEPTION 'CANNOT_MODIFY_CLOSED_ACCOUNT' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.accounts
  SET status = v_new_status,
      updated_at = now()
  WHERE id = p_account_id;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_acc.user_id,
    CASE WHEN p_freeze THEN 'ADMIN_ACCOUNT_FROZEN' ELSE 'ADMIN_ACCOUNT_UNFROZEN' END,
    'accounts',
    p_account_id::text,
    jsonb_build_object(
      'admin_id', v_admin_id,
      'account_no', COALESCE(to_jsonb(v_acc)->>'account_number', v_acc.account_no),
      'reason', p_reason
    ),
    '{}'::jsonb
  );

  RETURN jsonb_build_object('success', true, 'account_id', p_account_id, 'status', v_new_status);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_toggle_account_freeze(uuid, boolean, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_toggle_account_freeze(uuid, boolean, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_update_user_limits(
  p_user_id uuid,
  p_currency text,
  p_daily_limit_minor bigint,
  p_per_tx_limit_minor bigint
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_curr text := upper(trim(COALESCE(p_currency, 'USD')));
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF v_curr NOT IN ('USD', 'KHR') THEN
    RAISE EXCEPTION 'INVALID_CURRENCY' USING ERRCODE = '22023';
  END IF;

  IF p_daily_limit_minor <= 0 OR p_per_tx_limit_minor <= 0 OR p_per_tx_limit_minor > p_daily_limit_minor THEN
    RAISE EXCEPTION 'INVALID_LIMIT_VALUES' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.transfer_limits (user_id, currency, daily_limit_minor, per_transaction_limit_minor, updated_at)
  VALUES (p_user_id, v_curr, p_daily_limit_minor, p_per_tx_limit_minor, now())
  ON CONFLICT (user_id, currency) DO UPDATE
  SET daily_limit_minor = p_daily_limit_minor,
      per_transaction_limit_minor = p_per_tx_limit_minor,
      updated_at = now();

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    p_user_id,
    'ADMIN_LIMITS_UPDATED',
    'transfer_limits',
    p_user_id::text,
    jsonb_build_object(
      'admin_id', v_admin_id,
      'currency', v_curr,
      'daily_limit_minor', p_daily_limit_minor,
      'per_tx_limit_minor', p_per_tx_limit_minor
    ),
    '{}'::jsonb
  );

  RETURN jsonb_build_object('success', true, 'user_id', p_user_id, 'currency', v_curr);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_update_user_limits(uuid, text, bigint, bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_update_user_limits(uuid, text, bigint, bigint) TO authenticated;



-- =============================================================================
-- FILE: 00037_web_admin_audit_and_notifications.sql
-- =============================================================================
-- 00037_web_admin_audit_and_notifications.sql
-- Web Admin Portal - Phase 6: Global Audit Logs Explorer & Admin Targeted / Broadcast Notifications
-- Scope: Supabase backend only (zero changes to Flutter mobile app code)

-- ============================================================================
-- 1. RPC: admin_list_audit_logs(...)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_list_audit_logs(
  p_search text DEFAULT NULL,
  p_action text DEFAULT 'all',
  p_limit integer DEFAULT 100,
  p_offset integer DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_search text := NULLIF(trim(COALESCE(p_search, '')), '');
  v_action text := COALESCE(NULLIF(trim(p_action), ''), 'all');
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 100), 1), 200);
  v_offset integer := GREATEST(COALESCE(p_offset, 0), 0);
  v_total bigint := 0;
  v_logs jsonb := '[]'::jsonb;
  v_actions jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(act ORDER BY act ASC), '[]'::jsonb)
  INTO v_actions
  FROM (
    SELECT DISTINCT action AS act
    FROM public.audit_logs
    WHERE action IS NOT NULL
    ORDER BY action ASC
    LIMIT 100
  ) a;

  SELECT COUNT(*) INTO v_total
  FROM public.audit_logs al
  LEFT JOIN public.profiles p ON p.id = al.user_id
  LEFT JOIN auth.users u ON u.id = al.user_id
  WHERE (
    v_search IS NULL
    OR al.action ILIKE '%' || v_search || '%'
    OR COALESCE(al.entity_type, '') ILIKE '%' || v_search || '%'
    OR COALESCE(al.entity_id, '') ILIKE '%' || v_search || '%'
    OR COALESCE(p.full_name, '') ILIKE '%' || v_search || '%'
    OR COALESCE(u.email, '') ILIKE '%' || v_search || '%'
    OR COALESCE(al.details::text, al.metadata::text, '') ILIKE '%' || v_search || '%'
  )
  AND (lower(v_action) = 'all' OR al.action = v_action);

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_logs
  FROM (
    SELECT jsonb_build_object(
      'id', al.id,
      'user_id', al.user_id,
      'user_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'System'),
      'user_email', u.email,
      'action', al.action,
      'entity_type', al.entity_type,
      'entity_id', al.entity_id,
      'details', COALESCE(al.details, al.metadata, '{}'::jsonb),
      'ip_address', al.ip_address,
      'created_at', al.created_at
    ) AS row_obj
    FROM public.audit_logs al
    LEFT JOIN public.profiles p ON p.id = al.user_id
    LEFT JOIN auth.users u ON u.id = al.user_id
    WHERE (
      v_search IS NULL
      OR al.action ILIKE '%' || v_search || '%'
      OR COALESCE(al.entity_type, '') ILIKE '%' || v_search || '%'
      OR COALESCE(al.entity_id, '') ILIKE '%' || v_search || '%'
      OR COALESCE(p.full_name, '') ILIKE '%' || v_search || '%'
      OR COALESCE(u.email, '') ILIKE '%' || v_search || '%'
      OR COALESCE(al.details::text, al.metadata::text, '') ILIKE '%' || v_search || '%'
    )
    AND (lower(v_action) = 'all' OR al.action = v_action)
    ORDER BY al.created_at DESC
    LIMIT v_limit OFFSET v_offset
  ) sub;

  RETURN jsonb_build_object(
    'total', v_total,
    'actions', v_actions,
    'logs', v_logs
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_audit_logs(text, text, integer, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_audit_logs(text, text, integer, integer) TO authenticated;

-- ============================================================================
-- 2. RPC: admin_send_notification(...) & Sent History
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_send_notification(
  p_target_user_id uuid DEFAULT NULL,
  p_title text DEFAULT '',
  p_body text DEFAULT '',
  p_priority text DEFAULT 'normal',
  p_category text DEFAULT 'system'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_title text := trim(COALESCE(p_title, ''));
  v_body text := trim(COALESCE(p_body, ''));
  v_priority text := CASE
    WHEN lower(COALESCE(p_priority, 'normal')) IN ('low', 'normal', 'high', 'critical')
    THEN lower(p_priority)
    ELSE 'normal'
  END;
  v_category text := CASE
    WHEN lower(COALESCE(p_category, 'system')) IN ('security', 'transaction', 'system', 'promotion')
    THEN lower(p_category)
    ELSE 'system'
  END;
  v_has_create_notif boolean;
  v_sent_count integer := 0;
  v_rec record;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF v_title = '' OR v_body = '' THEN
    RAISE EXCEPTION 'TITLE_AND_BODY_REQUIRED' USING ERRCODE = '22023';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'create_notification'
  ) INTO v_has_create_notif;

  IF p_target_user_id IS NOT NULL THEN
    IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = p_target_user_id) THEN
      RAISE EXCEPTION 'USER_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;

    IF v_has_create_notif THEN
      PERFORM public.create_notification(
        p_user_id := p_target_user_id,
        p_type := CASE WHEN v_category = 'security' THEN 'security_alert' ELSE 'system_announcement' END,
        p_title_key := 'notif.admin_message.title',
        p_body_key := 'notif.admin_message.body',
        p_params := jsonb_build_object('admin_id', v_admin_id),
        p_priority := v_priority,
        p_related_entity_type := 'admin_notification',
        p_related_entity_id := v_admin_id::text,
        p_category := v_category,
        p_rendered_title := v_title,
        p_rendered_body := v_body
      );
    END IF;
    v_sent_count := 1;
  ELSE
    -- Broadcast to all customer profiles
    FOR v_rec IN
      SELECT id FROM public.profiles WHERE role = 'customer'
    LOOP
      IF v_has_create_notif THEN
        PERFORM public.create_notification(
          p_user_id := v_rec.id,
          p_type := CASE WHEN v_category = 'security' THEN 'security_alert' ELSE 'system_announcement' END,
          p_title_key := 'notif.admin_broadcast.title',
          p_body_key := 'notif.admin_broadcast.body',
          p_params := jsonb_build_object('admin_id', v_admin_id),
          p_priority := v_priority,
          p_related_entity_type := 'admin_broadcast',
          p_related_entity_id := v_admin_id::text,
          p_category := v_category,
          p_rendered_title := v_title,
          p_rendered_body := v_body
        );
      END IF;
      v_sent_count := v_sent_count + 1;
    END LOOP;
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    COALESCE(p_target_user_id, v_admin_id),
    CASE WHEN p_target_user_id IS NOT NULL THEN 'ADMIN_SEND_NOTIFICATION' ELSE 'ADMIN_BROADCAST_NOTIFICATION' END,
    'notifications',
    COALESCE(p_target_user_id::text, 'ALL_CUSTOMERS'),
    jsonb_build_object(
      'admin_id', v_admin_id,
      'target_user_id', p_target_user_id,
      'title', v_title,
      'body', v_body,
      'priority', v_priority,
      'category', v_category,
      'sent_count', v_sent_count,
      'delivered_to_notifications_table', v_has_create_notif
    ),
    '{}'::jsonb
  );

  RETURN jsonb_build_object(
    'success', true,
    'sent_count', v_sent_count,
    'delivered_to_notifications_table', v_has_create_notif
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_send_notification(uuid, text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_send_notification(uuid, text, text, text, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_list_sent_notifications(
  p_limit integer DEFAULT 30
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 30), 1), 100);
  v_rows jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_rows
  FROM (
    SELECT jsonb_build_object(
      'id', al.id,
      'action', al.action,
      'target_user_id', al.details->>'target_user_id',
      'target_name', CASE
        WHEN (al.details->>'target_user_id') IS NULL THEN 'All Customers (Broadcast)'
        ELSE COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, u.email, 'User')
      END,
      'title', al.details->>'title',
      'body', al.details->>'body',
      'priority', COALESCE(al.details->>'priority', 'normal'),
      'category', COALESCE(al.details->>'category', 'system'),
      'sent_count', COALESCE((al.details->>'sent_count')::integer, 1),
      'created_at', al.created_at
    ) AS row_obj
    FROM public.audit_logs al
    LEFT JOIN public.profiles p ON p.id = al.user_id
    LEFT JOIN auth.users u ON u.id = al.user_id
    WHERE al.action IN ('ADMIN_SEND_NOTIFICATION', 'ADMIN_BROADCAST_NOTIFICATION')
    ORDER BY al.created_at DESC
    LIMIT v_limit
  ) sub;

  RETURN v_rows;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_sent_notifications(integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_sent_notifications(integer) TO authenticated;



-- =============================================================================
-- FILE: 00038_web_admin_roles_cards_support.sql
-- =============================================================================
-- 00038_web_admin_roles_cards_support.sql
-- Web Admin Portal - Extended Features: Admin Roles & Team, Card Control & Customer Support Desk
-- Scope: Supabase backend & Web Admin only (zero changes to Flutter mobile app code)

-- ============================================================================
-- 1. Admin Team & Role Management RPCs (Super Admin Controlled)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_list_team()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_rows jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_rows
  FROM (
    SELECT jsonb_build_object(
      'id', p.id,
      'email', u.email,
      'full_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Admin'),
      'role', p.role,
      'last_sign_in_at', u.last_sign_in_at,
      'created_at', p.created_at
    ) AS row_obj
    FROM public.profiles p
    LEFT JOIN auth.users u ON u.id = p.id
    WHERE p.role IN ('admin', 'super_admin')
    ORDER BY
      CASE WHEN p.role = 'super_admin' THEN 0 ELSE 1 END,
      p.created_at ASC
  ) sub;

  RETURN v_rows;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_team() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_team() TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_set_user_role(
  p_target_email text,
  p_new_role text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_caller uuid := auth.uid();
  v_email text := lower(trim(COALESCE(p_target_email, '')));
  v_role text := lower(trim(COALESCE(p_new_role, '')));
  v_target_id uuid;
  v_old_role text;
BEGIN
  IF NOT public.is_super_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_SUPER_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF v_role NOT IN ('customer', 'admin', 'super_admin') THEN
    RAISE EXCEPTION 'INVALID_ROLE' USING ERRCODE = '22023';
  END IF;

  SELECT u.id INTO v_target_id
  FROM auth.users u
  WHERE lower(u.email) = v_email;

  IF v_target_id IS NULL THEN
    RAISE EXCEPTION 'USER_EMAIL_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_target_id = v_caller AND v_role <> 'super_admin' THEN
    RAISE EXCEPTION 'CANNOT_DEMOTE_SELF' USING ERRCODE = '22023';
  END IF;

  SELECT role INTO v_old_role FROM public.profiles WHERE id = v_target_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'PROFILE_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  -- Authorize role change inside trigger
  PERFORM set_config('demo_bank.allow_role_change', 'true', true);

  UPDATE public.profiles
  SET role = v_role
  WHERE id = v_target_id;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_target_id,
    'ADMIN_ROLE_CHANGED',
    'profiles',
    v_target_id::text,
    jsonb_build_object(
      'changed_by', v_caller,
      'email', v_email,
      'old_role', v_old_role,
      'new_role', v_role
    ),
    '{}'::jsonb
  );

  RETURN jsonb_build_object(
    'success', true,
    'user_id', v_target_id,
    'email', v_email,
    'old_role', v_old_role,
    'new_role', v_role
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_set_user_role(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_set_user_role(text, text) TO authenticated;

-- ============================================================================
-- 2. Bank / Virtual Cards Control Table & RPCs
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.bank_cards (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  account_id uuid REFERENCES public.accounts(id) ON DELETE SET NULL,
  card_label text NOT NULL DEFAULT 'Demo Virtual Visa',
  card_brand text NOT NULL DEFAULT 'VISA' CHECK (card_brand IN ('VISA', 'MASTERCARD', 'CSS')),
  card_type text NOT NULL DEFAULT 'virtual' CHECK (card_type IN ('virtual', 'physical')),
  card_last4 text NOT NULL CHECK (card_last4 ~ '^[0-9]{4}$'),
  expiry_month smallint NOT NULL CHECK (expiry_month BETWEEN 1 AND 12),
  expiry_year smallint NOT NULL,
  spending_limit_usd numeric(18,2) NOT NULL DEFAULT 1000.00 CHECK (spending_limit_usd >= 0),
  online_payments_enabled boolean NOT NULL DEFAULT true,
  international_enabled boolean NOT NULL DEFAULT true,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'frozen', 'blocked', 'expired')),
  frozen_reason text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_bank_cards_user ON public.bank_cards(user_id, created_at DESC);
ALTER TABLE public.bank_cards ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS bank_cards_select_own ON public.bank_cards;
CREATE POLICY bank_cards_select_own ON public.bank_cards
  FOR SELECT TO authenticated USING (auth.uid() = user_id);

DROP POLICY IF EXISTS bank_cards_admin_all ON public.bank_cards;
CREATE POLICY bank_cards_admin_all ON public.bank_cards
  FOR ALL TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());

CREATE OR REPLACE FUNCTION public.admin_list_cards(
  p_search text DEFAULT NULL,
  p_status text DEFAULT 'all',
  p_limit integer DEFAULT 60
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_search text := NULLIF(trim(COALESCE(p_search, '')), '');
  v_status text := lower(COALESCE(NULLIF(trim(p_status), ''), 'all'));
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 60), 1), 100);
  v_rows jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_rows
  FROM (
    SELECT jsonb_build_object(
      'id', c.id,
      'user_id', c.user_id,
      'owner_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
      'owner_email', u.email,
      'account_id', c.account_id,
      'account_no', COALESCE(to_jsonb(a)->>'account_number', a.account_no),
      'card_label', c.card_label,
      'card_brand', c.card_brand,
      'card_type', c.card_type,
      'card_last4', c.card_last4,
      'expiry_month', c.expiry_month,
      'expiry_year', c.expiry_year,
      'spending_limit_usd', c.spending_limit_usd,
      'online_payments_enabled', c.online_payments_enabled,
      'international_enabled', c.international_enabled,
      'status', c.status,
      'frozen_reason', c.frozen_reason,
      'created_at', c.created_at
    ) AS row_obj
    FROM public.bank_cards c
    LEFT JOIN public.profiles p ON p.id = c.user_id
    LEFT JOIN auth.users u ON u.id = c.user_id
    LEFT JOIN public.accounts a ON a.id = c.account_id
    WHERE (
      v_search IS NULL
      OR c.card_last4 ILIKE '%' || v_search || '%'
      OR c.card_label ILIKE '%' || v_search || '%'
      OR COALESCE(p.full_name, '') ILIKE '%' || v_search || '%'
      OR COALESCE(u.email, '') ILIKE '%' || v_search || '%'
    )
    AND (v_status = 'all' OR c.status = v_status)
    ORDER BY c.created_at DESC
    LIMIT v_limit
  ) sub;

  RETURN v_rows;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_cards(text, text, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_cards(text, text, integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_issue_demo_card(
  p_user_id uuid,
  p_card_label text DEFAULT 'Demo Virtual Visa',
  p_card_brand text DEFAULT 'VISA',
  p_card_type text DEFAULT 'virtual',
  p_spending_limit_usd numeric DEFAULT 1000.00
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_acc_id uuid;
  v_last4 text := lpad(floor(random() * 10000)::text, 4, '0');
  v_card public.bank_cards%ROWTYPE;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = p_user_id) THEN
    RAISE EXCEPTION 'USER_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  SELECT id INTO v_acc_id
  FROM public.accounts
  WHERE user_id = p_user_id AND COALESCE(status, 'active') = 'active'
  ORDER BY (currency = 'USD') DESC, created_at ASC
  LIMIT 1;

  INSERT INTO public.bank_cards (
    user_id, account_id, card_label, card_brand, card_type, card_last4,
    expiry_month, expiry_year, spending_limit_usd
  )
  VALUES (
    p_user_id,
    v_acc_id,
    COALESCE(NULLIF(trim(p_card_label), ''), 'Demo Virtual Visa'),
    CASE WHEN upper(p_card_brand) IN ('VISA', 'MASTERCARD', 'CSS') THEN upper(p_card_brand) ELSE 'VISA' END,
    CASE WHEN lower(p_card_type) IN ('virtual', 'physical') THEN lower(p_card_type) ELSE 'virtual' END,
    v_last4,
    extract(month FROM CURRENT_DATE)::smallint,
    (extract(year FROM CURRENT_DATE) + 4)::smallint,
    GREATEST(0, COALESCE(p_spending_limit_usd, 1000.00))
  )
  RETURNING * INTO v_card;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    p_user_id,
    'ADMIN_CARD_ISSUED',
    'bank_cards',
    v_card.id::text,
    jsonb_build_object('admin_id', v_admin_id, 'brand', v_card.card_brand, 'last4', v_last4),
    '{}'::jsonb
  );

  RETURN to_jsonb(v_card);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_issue_demo_card(uuid, text, text, text, numeric) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_issue_demo_card(uuid, text, text, text, numeric) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_update_card_control(
  p_card_id uuid,
  p_status text DEFAULT NULL,
  p_reason text DEFAULT NULL,
  p_online_enabled boolean DEFAULT NULL,
  p_intl_enabled boolean DEFAULT NULL,
  p_spending_limit_usd numeric DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_card public.bank_cards%ROWTYPE;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_card FROM public.bank_cards WHERE id = p_card_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'CARD_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.bank_cards
  SET status = COALESCE(NULLIF(lower(trim(p_status)), ''), status),
      frozen_reason = CASE
        WHEN lower(COALESCE(p_status, '')) IN ('frozen', 'blocked') THEN COALESCE(NULLIF(trim(p_reason), ''), 'Updated by Admin')
        WHEN lower(COALESCE(p_status, '')) = 'active' THEN NULL
        ELSE frozen_reason
      END,
      online_payments_enabled = COALESCE(p_online_enabled, online_payments_enabled),
      international_enabled = COALESCE(p_intl_enabled, international_enabled),
      spending_limit_usd = COALESCE(p_spending_limit_usd, spending_limit_usd),
      updated_at = now()
  WHERE id = p_card_id
  RETURNING * INTO v_card;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_card.user_id,
    'ADMIN_CARD_UPDATED',
    'bank_cards',
    p_card_id::text,
    jsonb_build_object(
      'admin_id', v_admin_id,
      'status', v_card.status,
      'online_payments_enabled', v_card.online_payments_enabled,
      'international_enabled', v_card.international_enabled,
      'spending_limit_usd', v_card.spending_limit_usd,
      'reason', p_reason
    ),
    '{}'::jsonb
  );

  RETURN to_jsonb(v_card);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_update_card_control(uuid, text, text, boolean, boolean, numeric) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_update_card_control(uuid, text, text, boolean, boolean, numeric) TO authenticated;

-- ============================================================================
-- 3. Customer Support Tickets Desk
-- ============================================================================
CREATE TABLE IF NOT EXISTS public.support_tickets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_number text UNIQUE NOT NULL,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  category text NOT NULL DEFAULT 'general'
    CHECK (category IN ('general', 'transfer_issue', 'account_lock', 'kyc_help', 'card_issue', 'fraud_report')),
  priority text NOT NULL DEFAULT 'normal'
    CHECK (priority IN ('low', 'normal', 'high', 'urgent')),
  subject text NOT NULL,
  description text NOT NULL,
  status text NOT NULL DEFAULT 'open'
    CHECK (status IN ('open', 'in_progress', 'resolved', 'closed')),
  admin_reply text,
  assigned_to uuid REFERENCES public.profiles(id),
  resolved_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_support_tickets_status ON public.support_tickets(status, created_at DESC);
ALTER TABLE public.support_tickets ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS support_tickets_own_select ON public.support_tickets;
CREATE POLICY support_tickets_own_select ON public.support_tickets
  FOR SELECT TO authenticated USING (auth.uid() = user_id);

DROP POLICY IF EXISTS support_tickets_own_insert ON public.support_tickets;
CREATE POLICY support_tickets_own_insert ON public.support_tickets
  FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS support_tickets_admin_all ON public.support_tickets;
CREATE POLICY support_tickets_admin_all ON public.support_tickets
  FOR ALL TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());

CREATE OR REPLACE FUNCTION public.admin_list_tickets(
  p_status text DEFAULT 'all',
  p_priority text DEFAULT 'all',
  p_search text DEFAULT NULL,
  p_limit integer DEFAULT 60
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_status text := lower(COALESCE(NULLIF(trim(p_status), ''), 'all'));
  v_prio text := lower(COALESCE(NULLIF(trim(p_priority), ''), 'all'));
  v_search text := NULLIF(trim(COALESCE(p_search, '')), '');
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 60), 1), 100);
  v_rows jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_rows
  FROM (
    SELECT jsonb_build_object(
      'id', st.id,
      'ticket_number', st.ticket_number,
      'user_id', st.user_id,
      'user_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
      'user_email', u.email,
      'category', st.category,
      'priority', st.priority,
      'subject', st.subject,
      'description', st.description,
      'status', st.status,
      'admin_reply', st.admin_reply,
      'resolved_at', st.resolved_at,
      'created_at', st.created_at
    ) AS row_obj
    FROM public.support_tickets st
    LEFT JOIN public.profiles p ON p.id = st.user_id
    LEFT JOIN auth.users u ON u.id = st.user_id
    WHERE (v_status = 'all' OR st.status = v_status)
      AND (v_prio = 'all' OR st.priority = v_prio)
      AND (
        v_search IS NULL
        OR st.ticket_number ILIKE '%' || v_search || '%'
        OR st.subject ILIKE '%' || v_search || '%'
        OR COALESCE(p.full_name, '') ILIKE '%' || v_search || '%'
        OR COALESCE(u.email, '') ILIKE '%' || v_search || '%'
      )
    ORDER BY
      CASE WHEN st.status IN ('open', 'in_progress') THEN 0 ELSE 1 END,
      CASE st.priority WHEN 'urgent' THEN 0 WHEN 'high' THEN 1 WHEN 'normal' THEN 2 ELSE 3 END,
      st.created_at DESC
    LIMIT v_limit
  ) sub;

  RETURN v_rows;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_tickets(text, text, text, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_tickets(text, text, text, integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_create_ticket(
  p_user_id uuid,
  p_category text,
  p_priority text,
  p_subject text,
  p_description text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_ticket_no text := 'TKT-' || to_char(CURRENT_DATE, 'YYYY') || '-' || lpad(floor(random() * 90000 + 10000)::text, 5, '0');
  v_row public.support_tickets%ROWTYPE;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.support_tickets (
    ticket_number, user_id, category, priority, subject, description, assigned_to
  )
  VALUES (
    v_ticket_no,
    p_user_id,
    CASE WHEN p_category IN ('general', 'transfer_issue', 'account_lock', 'kyc_help', 'card_issue', 'fraud_report') THEN p_category ELSE 'general' END,
    CASE WHEN p_priority IN ('low', 'normal', 'high', 'urgent') THEN p_priority ELSE 'normal' END,
    trim(p_subject),
    trim(p_description),
    v_admin_id
  )
  RETURNING * INTO v_row;

  RETURN to_jsonb(v_row);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_create_ticket(uuid, text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_create_ticket(uuid, text, text, text, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_reply_ticket(
  p_ticket_id uuid,
  p_status text,
  p_reply text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_status text := lower(trim(COALESCE(p_status, 'in_progress')));
  v_row public.support_tickets%ROWTYPE;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF v_status NOT IN ('open', 'in_progress', 'resolved', 'closed') THEN
    RAISE EXCEPTION 'INVALID_TICKET_STATUS' USING ERRCODE = '22023';
  END IF;

  UPDATE public.support_tickets
  SET status = v_status,
      admin_reply = COALESCE(NULLIF(trim(p_reply), ''), admin_reply),
      assigned_to = v_admin_id,
      resolved_at = CASE WHEN v_status IN ('resolved', 'closed') THEN now() ELSE resolved_at END,
      updated_at = now()
  WHERE id = p_ticket_id
  RETURNING * INTO v_row;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'TICKET_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_row.user_id,
    'ADMIN_TICKET_UPDATED',
    'support_tickets',
    p_ticket_id::text,
    jsonb_build_object('admin_id', v_admin_id, 'ticket_number', v_row.ticket_number, 'status', v_status),
    '{}'::jsonb
  );

  IF EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'create_notification'
  ) THEN
    PERFORM public.create_notification(
      p_user_id := v_row.user_id,
      p_type := 'system_announcement',
      p_title_key := 'notif.support_reply.title',
      p_body_key := 'notif.support_reply.body',
      p_params := jsonb_build_object('ticket_number', v_row.ticket_number),
      p_priority := 'normal',
      p_category := 'system',
      p_rendered_title := 'áž†áŸ’áž›áž¾áž™ážáž”ážŸáŸ†ážŽáž¾áž‡áŸ†áž“áž½áž™ ' || v_row.ticket_number,
      p_rendered_body := COALESCE(NULLIF(trim(p_reply), ''), 'ážŸáŸ’ážáž¶áž“áž—áž¶áž–ážŸáŸ†ážŽáž¾áŸ– ' || v_status)
    );
  END IF;

  RETURN to_jsonb(v_row);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_reply_ticket(uuid, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_reply_ticket(uuid, text, text) TO authenticated;



-- =============================================================================
-- FILE: 00039_web_admin_modules_and_mobile_bridge.sql
-- =============================================================================
-- ============================================================================
-- 00039_web_admin_modules_and_mobile_bridge.sql
-- Demo Bank Web Admin (Part A: Savings, FX/Intl, Bills, Devices & 2FA)
-- + Mobile App Bridge RPCs (Part B: Cards Control & Customer Support Tickets)
-- Self-contained: uses to_regclass() + dynamic EXECUTE for optional tables.
-- ============================================================================

-- 1. Track whether a card was locked/blocked by Admin so customers cannot override
ALTER TABLE public.bank_cards
  ADD COLUMN IF NOT EXISTS locked_by_admin boolean NOT NULL DEFAULT false;

CREATE OR REPLACE FUNCTION public.admin_update_card_control(
  p_card_id uuid,
  p_status text DEFAULT NULL,
  p_reason text DEFAULT NULL,
  p_online_enabled boolean DEFAULT NULL,
  p_intl_enabled boolean DEFAULT NULL,
  p_spending_limit_usd numeric DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_card public.bank_cards%ROWTYPE;
  v_next_status text := NULLIF(lower(trim(COALESCE(p_status, ''))), '');
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_card FROM public.bank_cards WHERE id = p_card_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'CARD_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.bank_cards
  SET status = COALESCE(v_next_status, status),
      locked_by_admin = CASE
        WHEN v_next_status IN ('frozen', 'blocked') THEN true
        WHEN v_next_status = 'active' THEN false
        ELSE locked_by_admin
      END,
      frozen_reason = CASE
        WHEN v_next_status IN ('frozen', 'blocked') THEN COALESCE(NULLIF(trim(p_reason), ''), 'Updated by Admin')
        WHEN v_next_status = 'active' THEN NULL
        ELSE frozen_reason
      END,
      online_payments_enabled = COALESCE(p_online_enabled, online_payments_enabled),
      international_enabled = COALESCE(p_intl_enabled, international_enabled),
      spending_limit_usd = COALESCE(p_spending_limit_usd, spending_limit_usd),
      updated_at = now()
  WHERE id = p_card_id
  RETURNING * INTO v_card;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_card.user_id,
    'ADMIN_CARD_UPDATED',
    'bank_cards',
    p_card_id::text,
    jsonb_build_object(
      'admin_id', v_admin_id,
      'status', v_card.status,
      'locked_by_admin', v_card.locked_by_admin,
      'online_payments_enabled', v_card.online_payments_enabled,
      'international_enabled', v_card.international_enabled,
      'spending_limit_usd', v_card.spending_limit_usd,
      'reason', p_reason
    ),
    '{}'::jsonb
  );

  RETURN to_jsonb(v_card);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_update_card_control(uuid, text, text, boolean, boolean, numeric) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_update_card_control(uuid, text, text, boolean, boolean, numeric) TO authenticated;

-- ============================================================================
-- PART A.1: Savings Products, Accounts, Goals, Auto-Save Rules & Budgets
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_list_savings_overview()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_products jsonb := '[]'::jsonb;
  v_accounts jsonb := '[]'::jsonb;
  v_goals jsonb := '[]'::jsonb;
  v_rules jsonb := '[]'::jsonb;
  v_budgets jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF to_regclass('public.savings_products') IS NOT NULL THEN
    EXECUTE $q$
      SELECT COALESCE(jsonb_agg(to_jsonb(sp) ORDER BY sp.currency, sp.annual_rate_bp), '[]'::jsonb)
      FROM public.savings_products sp
    $q$ INTO v_products;
  END IF;

  IF to_regclass('public.savings_accounts') IS NOT NULL THEN
    EXECUTE $q$
      SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb)
      FROM (
        SELECT jsonb_build_object(
          'account_id', sa.account_id,
          'owner_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
          'owner_email', u.email,
          'account_no', COALESCE(to_jsonb(a)->>'account_number', a.account_no),
          'currency', a.currency,
          'balance', a.balance,
          'status', COALESCE(a.status, 'active'),
          'product_code', sp.code,
          'product_name_en', sp.name_en,
          'annual_rate_bp', sp.annual_rate_bp,
          'accrued_interest_minor', sa.accrued_interest_minor,
          'opened_at', sa.opened_at
        ) AS row_obj
        FROM public.savings_accounts sa
        JOIN public.accounts a ON a.id = sa.account_id
        LEFT JOIN public.savings_products sp ON sp.id = sa.product_id
        LEFT JOIN public.profiles p ON p.id = a.user_id
        LEFT JOIN auth.users u ON u.id = a.user_id
        ORDER BY sa.opened_at DESC
        LIMIT 80
      ) sub
    $q$ INTO v_accounts;
  END IF;

  IF to_regclass('public.savings_goals') IS NOT NULL THEN
    EXECUTE $q$
      SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb)
      FROM (
        SELECT jsonb_build_object(
          'id', g.id,
          'user_id', g.user_id,
          'owner_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
          'owner_email', u.email,
          'name', g.name,
          'currency', g.currency,
          'target_minor', g.target_minor,
          'saved_minor', g.saved_minor,
          'status', g.status,
          'deadline', g.deadline,
          'created_at', g.created_at
        ) AS row_obj
        FROM public.savings_goals g
        LEFT JOIN public.profiles p ON p.id = g.user_id
        LEFT JOIN auth.users u ON u.id = g.user_id
        ORDER BY g.created_at DESC
        LIMIT 80
      ) sub
    $q$ INTO v_goals;
  END IF;

  IF to_regclass('public.auto_save_rules') IS NOT NULL AND to_regclass('public.savings_goals') IS NOT NULL THEN
    EXECUTE $q$
      SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb)
      FROM (
        SELECT jsonb_build_object(
          'id', r.id,
          'owner_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
          'goal_name', g.name,
          'currency', g.currency,
          'type', r.type,
          'amount_minor', r.amount_minor,
          'percent_bp', r.percent_bp,
          'frequency', r.frequency,
          'status', r.status,
          'last_status', r.last_status,
          'next_run_at', r.next_run_at,
          'created_at', r.created_at
        ) AS row_obj
        FROM public.auto_save_rules r
        LEFT JOIN public.savings_goals g ON g.id = r.goal_id
        LEFT JOIN public.profiles p ON p.id = r.user_id
        ORDER BY r.created_at DESC
        LIMIT 80
      ) sub
    $q$ INTO v_rules;
  END IF;

  IF to_regclass('public.budgets') IS NOT NULL THEN
    EXECUTE $q$
      SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb)
      FROM (
        SELECT jsonb_build_object(
          'id', b.id,
          'owner_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
          'category_name', COALESCE(to_jsonb(c)->>'name_en', 'Overall Monthly'),
          'month', b.month,
          'currency', b.currency,
          'limit_minor', b.limit_minor,
          'alert_percent', b.alert_percent,
          'rollover', b.rollover,
          'created_at', b.created_at
        ) AS row_obj
        FROM public.budgets b
        LEFT JOIN public.profiles p ON p.id = b.user_id
        LEFT JOIN public.categories c ON c.id = b.category_id
        ORDER BY b.month DESC, b.created_at DESC
        LIMIT 80
      ) sub
    $q$ INTO v_budgets;
  END IF;

  RETURN jsonb_build_object(
    'products', COALESCE(v_products, '[]'::jsonb),
    'accounts', COALESCE(v_accounts, '[]'::jsonb),
    'goals', COALESCE(v_goals, '[]'::jsonb),
    'auto_save_rules', COALESCE(v_rules, '[]'::jsonb),
    'budgets', COALESCE(v_budgets, '[]'::jsonb)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_savings_overview() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_savings_overview() TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_toggle_savings_product(
  p_product_id uuid,
  p_is_active boolean
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_row jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF to_regclass('public.savings_products') IS NULL THEN
    RAISE EXCEPTION 'SAVINGS_PRODUCTS_NOT_INITIALIZED' USING ERRCODE = 'P0002';
  END IF;

  EXECUTE $q$
    UPDATE public.savings_products
    SET is_active = $2
    WHERE id = $1
    RETURNING to_jsonb(savings_products.*)
  $q$ INTO v_row USING p_product_id, p_is_active;

  IF v_row IS NULL THEN
    RAISE EXCEPTION 'PRODUCT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_admin_id,
    'ADMIN_SAVINGS_PRODUCT_TOGGLED',
    'savings_products',
    p_product_id::text,
    jsonb_build_object('is_active', p_is_active),
    '{}'::jsonb
  );

  RETURN v_row;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_toggle_savings_product(uuid, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_toggle_savings_product(uuid, boolean) TO authenticated;

-- ============================================================================
-- PART A.2: FX Rates, Currency Conversions & International Transfers
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_list_fx_and_intl(
  p_limit integer DEFAULT 60
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 60), 1), 100);
  v_currencies jsonb := '[]'::jsonb;
  v_rates jsonb := '[]'::jsonb;
  v_conversions jsonb := '[]'::jsonb;
  v_intl jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF to_regclass('public.currencies') IS NOT NULL THEN
    EXECUTE $q$
      SELECT COALESCE(jsonb_agg(to_jsonb(c) ORDER BY c.sort_order), '[]'::jsonb)
      FROM public.currencies c
    $q$ INTO v_currencies;
  END IF;

  IF to_regclass('public.fx_rates') IS NOT NULL THEN
    EXECUTE $q$
      SELECT COALESCE(jsonb_agg(to_jsonb(r) ORDER BY r.base_currency, r.quote_currency), '[]'::jsonb)
      FROM public.fx_rates r
      WHERE r.valid_to IS NULL OR r.valid_to > now()
    $q$ INTO v_rates;
  END IF;

  IF to_regclass('public.fx_conversions') IS NOT NULL THEN
    EXECUTE format($q$
      SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb)
      FROM (
        SELECT jsonb_build_object(
          'id', fc.id,
          'owner_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
          'from_currency', to_jsonb(fc)->>'from_currency',
          'to_currency', to_jsonb(fc)->>'to_currency',
          'sell_amount_minor', to_jsonb(fc)->'sell_amount_minor',
          'buy_amount_minor', to_jsonb(fc)->'buy_amount_minor',
          'rate_scaled', to_jsonb(fc)->'rate_scaled',
          'status', COALESCE(to_jsonb(fc)->>'status', 'completed'),
          'created_at', fc.created_at
        ) AS row_obj
        FROM public.fx_conversions fc
        LEFT JOIN public.profiles p ON p.id = fc.user_id
        ORDER BY fc.created_at DESC
        LIMIT %s
      ) sub
    $q$, v_limit) INTO v_conversions;
  END IF;

  IF to_regclass('public.international_transfers') IS NOT NULL THEN
    EXECUTE format($q$
      SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb)
      FROM (
        SELECT jsonb_build_object(
          'id', it.id,
          'user_id', it.user_id,
          'owner_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
          'owner_email', u.email,
          'swift_reference', it.swift_reference,
          'send_amount_minor', it.send_amount_minor,
          'send_currency', it.send_currency,
          'receive_amount_minor', it.receive_amount_minor,
          'receive_currency', it.receive_currency,
          'fee_minor', it.fee_minor,
          'charge_type', it.charge_type,
          'purpose_code', it.purpose_code,
          'status', it.status,
          'failure_reason', it.failure_reason,
          'created_at', it.created_at
        ) AS row_obj
        FROM public.international_transfers it
        LEFT JOIN public.profiles p ON p.id = it.user_id
        LEFT JOIN auth.users u ON u.id = it.user_id
        ORDER BY it.created_at DESC
        LIMIT %s
      ) sub
    $q$, v_limit) INTO v_intl;
  END IF;

  RETURN jsonb_build_object(
    'currencies', COALESCE(v_currencies, '[]'::jsonb),
    'fx_rates', COALESCE(v_rates, '[]'::jsonb),
    'fx_conversions', COALESCE(v_conversions, '[]'::jsonb),
    'international_transfers', COALESCE(v_intl, '[]'::jsonb)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_fx_and_intl(integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_fx_and_intl(integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_upsert_fx_rate(
  p_base_currency text,
  p_quote_currency text,
  p_mid_rate_scaled bigint,
  p_buy_spread_bp integer DEFAULT 40,
  p_sell_spread_bp integer DEFAULT 40
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_base text := upper(trim(p_base_currency));
  v_quote text := upper(trim(p_quote_currency));
  v_row jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF to_regclass('public.fx_rates') IS NULL THEN
    RAISE EXCEPTION 'FX_RATES_NOT_INITIALIZED' USING ERRCODE = 'P0002';
  END IF;

  IF p_mid_rate_scaled IS NULL OR p_mid_rate_scaled <= 0 THEN
    RAISE EXCEPTION 'INVALID_FX_RATE' USING ERRCODE = '22023';
  END IF;

  EXECUTE $q$
    UPDATE public.fx_rates
    SET valid_to = now()
    WHERE base_currency = $1
      AND quote_currency = $2
      AND (valid_to IS NULL OR valid_to > now())
  $q$ USING v_base, v_quote;

  EXECUTE $q$
    INSERT INTO public.fx_rates (
      base_currency, quote_currency, mid_rate_scaled, buy_spread_bp, sell_spread_bp, source, created_by
    )
    VALUES ($1, $2, $3, $4, $5, 'web_admin', $6)
    RETURNING to_jsonb(fx_rates.*)
  $q$ INTO v_row USING v_base, v_quote, p_mid_rate_scaled, COALESCE(p_buy_spread_bp, 40), COALESCE(p_sell_spread_bp, 40), v_admin_id;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_admin_id,
    'ADMIN_FX_RATE_UPDATED',
    'fx_rates',
    v_base || '_' || v_quote,
    jsonb_build_object('mid_rate_scaled', p_mid_rate_scaled, 'buy_spread_bp', p_buy_spread_bp, 'sell_spread_bp', p_sell_spread_bp),
    '{}'::jsonb
  );

  RETURN v_row;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_upsert_fx_rate(text, text, bigint, integer, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_upsert_fx_rate(text, text, bigint, integer, integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_update_intl_transfer_status(
  p_transfer_id uuid,
  p_status text,
  p_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_status text := lower(trim(COALESCE(p_status, '')));
  v_row jsonb;
  v_user_id uuid;
  v_swift_ref text;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF to_regclass('public.international_transfers') IS NULL THEN
    RAISE EXCEPTION 'INTL_TRANSFERS_NOT_INITIALIZED' USING ERRCODE = 'P0002';
  END IF;

  IF v_status NOT IN ('screening', 'held', 'submitted', 'in_transit', 'completed', 'failed', 'returned', 'cancelled') THEN
    RAISE EXCEPTION 'INVALID_STATUS' USING ERRCODE = '22023';
  END IF;

  EXECUTE $q$
    UPDATE public.international_transfers
    SET status = $2,
        failure_reason = CASE WHEN $2 IN ('failed', 'returned', 'cancelled', 'held') THEN COALESCE(NULLIF(trim($3), ''), failure_reason) ELSE failure_reason END,
        completed_at = CASE WHEN $2 = 'completed' THEN COALESCE(completed_at, now()) ELSE completed_at END,
        status_history = COALESCE(status_history, '[]'::jsonb) || jsonb_build_array(
          jsonb_build_object('status', $2, 'at', now(), 'by', 'web_admin', 'note', $3)
        )
    WHERE id = $1
    RETURNING to_jsonb(international_transfers.*)
  $q$ INTO v_row USING p_transfer_id, v_status, p_reason;

  IF v_row IS NULL THEN
    RAISE EXCEPTION 'TRANSFER_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  v_user_id := (v_row->>'user_id')::uuid;
  v_swift_ref := v_row->>'swift_reference';

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_user_id,
    'ADMIN_INTL_TRANSFER_STATUS',
    'international_transfers',
    p_transfer_id::text,
    jsonb_build_object('admin_id', v_admin_id, 'status', v_status, 'reason', p_reason),
    '{}'::jsonb
  );

  IF v_user_id IS NOT NULL AND EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'create_notification'
  ) THEN
    PERFORM public.create_notification(
      p_user_id := v_user_id,
      p_type := 'system_announcement',
      p_title_key := 'notif.intl_status.title',
      p_body_key := 'notif.intl_status.body',
      p_params := jsonb_build_object('swift_reference', v_swift_ref, 'status', v_status),
      p_priority := 'normal',
      p_category := 'transfer',
      p_rendered_title := 'áž”áž…áŸ’áž…áž»áž”áŸ’áž”áž“áŸ’áž“áž—áž¶áž–áž•áŸ’áž‘áŸážšáž”áŸ’ážšáž¶áž€áŸ‹áž¢áž“áŸ’ážážšáž‡áž¶ážáž· ' || COALESCE(v_swift_ref, ''),
      p_rendered_body := 'ážŸáŸ’ážáž¶áž“áž—áž¶áž–áŸ– ' || upper(v_status) || CASE WHEN p_reason IS NOT NULL AND trim(p_reason) <> '' THEN ' â€” ' || trim(p_reason) ELSE '' END
    );
  END IF;

  RETURN v_row;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_update_intl_transfer_status(uuid, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_update_intl_transfer_status(uuid, text, text) TO authenticated;

-- ============================================================================
-- PART A.3: Bill Payments / Top-Ups & Security Telemetry (2FA, Devices, Logins)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_list_bill_payments(
  p_limit integer DEFAULT 60
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 60), 1), 100);
  v_rows jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF to_regclass('public.transactions') IS NULL THEN
    RETURN '[]'::jsonb;
  END IF;

  EXECUTE format($q$
    SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb)
    FROM (
      SELECT jsonb_build_object(
        'id', t.id,
        'type', t.type,
        'amount', t.amount,
        'currency', t.currency,
        'note', COALESCE(to_jsonb(t)->>'note', to_jsonb(t)->>'description', ''),
        'counterparty', COALESCE(to_jsonb(t)->>'counterparty_name', to_jsonb(t)->>'to_name', '-'),
        'owner_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
        'owner_email', u.email,
        'created_at', t.created_at
      ) AS row_obj
      FROM public.transactions t
      LEFT JOIN public.accounts a ON a.id = (to_jsonb(t)->>'account_id')::uuid
      LEFT JOIN public.profiles p ON p.id = COALESCE((to_jsonb(t)->>'user_id')::uuid, a.user_id)
      LEFT JOIN auth.users u ON u.id = p.id
      WHERE t.type IN ('top_up', 'bill_payment')
      ORDER BY t.created_at DESC
      LIMIT %s
    ) sub
  $q$, v_limit) INTO v_rows;

  RETURN COALESCE(v_rows, '[]'::jsonb);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_bill_payments(integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_bill_payments(integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_list_security_telemetry(
  p_limit integer DEFAULT 60
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 60), 1), 100);
  v_devices jsonb := '[]'::jsonb;
  v_mfa jsonb := '[]'::jsonb;
  v_events jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF to_regclass('public.devices') IS NOT NULL THEN
    EXECUTE format($q$
      SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb)
      FROM (
        SELECT jsonb_build_object(
          'id', d.id,
          'user_id', d.user_id,
          'owner_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
          'owner_email', u.email,
          'name', d.name,
          'platform', d.platform,
          'model', d.model,
          'status', d.status,
          'is_current_active', d.is_current_active,
          'last_location', d.last_location,
          'last_seen_at', d.last_seen_at
        ) AS row_obj
        FROM public.devices d
        LEFT JOIN public.profiles p ON p.id = d.user_id
        LEFT JOIN auth.users u ON u.id = d.user_id
        ORDER BY d.is_current_active DESC, d.last_seen_at DESC
        LIMIT %s
      ) sub
    $q$, v_limit) INTO v_devices;
  END IF;

  IF to_regclass('public.mfa_factors') IS NOT NULL THEN
    EXECUTE format($q$
      SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb)
      FROM (
        SELECT jsonb_build_object(
          'id', mf.id,
          'user_id', mf.user_id,
          'owner_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
          'owner_email', u.email,
          'type', mf.type,
          'is_active', mf.is_active,
          'verified_at', mf.verified_at,
          'failed_attempts', mf.failed_attempts,
          'created_at', mf.created_at
        ) AS row_obj
        FROM public.mfa_factors mf
        LEFT JOIN public.profiles p ON p.id = mf.user_id
        LEFT JOIN auth.users u ON u.id = mf.user_id
        ORDER BY mf.created_at DESC
        LIMIT %s
      ) sub
    $q$, v_limit) INTO v_mfa;
  END IF;

  IF to_regclass('public.login_events') IS NOT NULL THEN
    EXECUTE format($q$
      SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb)
      FROM (
        SELECT jsonb_build_object(
          'id', le.id,
          'owner_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
          'event_type', le.event_type,
          'device_name', le.device_name,
          'ip_address', to_jsonb(le)->>'ip_address',
          'location', to_jsonb(le)->>'location',
          'created_at', le.created_at
        ) AS row_obj
        FROM public.login_events le
        LEFT JOIN public.profiles p ON p.id = le.user_id
        ORDER BY le.created_at DESC
        LIMIT %s
      ) sub
    $q$, v_limit) INTO v_events;
  END IF;

  RETURN jsonb_build_object(
    'devices', COALESCE(v_devices, '[]'::jsonb),
    'mfa_factors', COALESCE(v_mfa, '[]'::jsonb),
    'login_events', COALESCE(v_events, '[]'::jsonb)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_security_telemetry(integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_security_telemetry(integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_revoke_user_device(
  p_device_row_id uuid,
  p_block boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_row jsonb;
  v_next_status text := CASE WHEN COALESCE(p_block, false) THEN 'blocked' ELSE 'removed' END;
  v_user_id uuid;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF to_regclass('public.devices') IS NULL THEN
    RAISE EXCEPTION 'DEVICES_NOT_INITIALIZED' USING ERRCODE = 'P0002';
  END IF;

  EXECUTE $q$
    UPDATE public.devices
    SET is_current_active = false,
        status = $2,
        session_revoked_at = now()
    WHERE id = $1
    RETURNING to_jsonb(devices.*)
  $q$ INTO v_row USING p_device_row_id, v_next_status;

  IF v_row IS NULL THEN
    RAISE EXCEPTION 'DEVICE_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  v_user_id := (v_row->>'user_id')::uuid;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_user_id,
    'ADMIN_DEVICE_REVOKED',
    'devices',
    p_device_row_id::text,
    jsonb_build_object('admin_id', v_admin_id, 'status', v_next_status),
    '{}'::jsonb
  );

  RETURN v_row;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_revoke_user_device(uuid, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_revoke_user_device(uuid, boolean) TO authenticated;

-- ============================================================================
-- PART B: Customer-Facing Mobile App RPCs (Cards Control & Support Tickets)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.customer_list_cards()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_count integer;
  v_acc_id uuid;
  v_rows jsonb := '[]'::jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = 'P0001';
  END IF;

  SELECT COUNT(*) INTO v_count FROM public.bank_cards WHERE user_id = v_uid;

  IF v_count = 0 THEN
    SELECT id INTO v_acc_id
    FROM public.accounts
    WHERE user_id = v_uid AND COALESCE(status, 'active') = 'active'
    ORDER BY (currency = 'USD') DESC, created_at ASC
    LIMIT 1;

    INSERT INTO public.bank_cards (
      user_id, account_id, card_label, card_brand, card_type, card_last4,
      expiry_month, expiry_year, spending_limit_usd,
      online_payments_enabled, international_enabled, status, locked_by_admin
    )
    VALUES (
      v_uid, v_acc_id, 'Demo Virtual Mastercard', 'MASTERCARD', 'virtual', '8824',
      12, 2029, 2500.00, true, true, 'active', false
    );
  END IF;

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_rows
  FROM (
    SELECT jsonb_build_object(
      'id', c.id,
      'user_id', c.user_id,
      'account_id', c.account_id,
      'account_no', COALESCE(to_jsonb(a)->>'account_number', a.account_no),
      'holder_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'DEMO USER'),
      'card_label', c.card_label,
      'card_brand', c.card_brand,
      'card_type', c.card_type,
      'card_last4', c.card_last4,
      'expiry_month', c.expiry_month,
      'expiry_year', c.expiry_year,
      'spending_limit_usd', c.spending_limit_usd,
      'online_payments_enabled', c.online_payments_enabled,
      'international_enabled', c.international_enabled,
      'status', c.status,
      'locked_by_admin', c.locked_by_admin,
      'frozen_reason', c.frozen_reason,
      'created_at', c.created_at
    ) AS row_obj
    FROM public.bank_cards c
    LEFT JOIN public.accounts a ON a.id = c.account_id
    LEFT JOIN public.profiles p ON p.id = c.user_id
    WHERE c.user_id = v_uid
    ORDER BY c.created_at DESC
  ) sub;

  RETURN v_rows;
END;
$$;

REVOKE ALL ON FUNCTION public.customer_list_cards() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.customer_list_cards() TO authenticated;

CREATE OR REPLACE FUNCTION public.customer_update_card_preferences(
  p_card_id uuid,
  p_freeze boolean DEFAULT NULL,
  p_online_enabled boolean DEFAULT NULL,
  p_intl_enabled boolean DEFAULT NULL,
  p_spending_limit_usd numeric DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_card public.bank_cards%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_card
  FROM public.bank_cards
  WHERE id = p_card_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'CARD_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_card.status = 'blocked' THEN
    RAISE EXCEPTION 'CARD_BLOCKED_BY_ADMIN' USING ERRCODE = '42501';
  END IF;

  IF v_card.locked_by_admin AND p_freeze IS NOT NULL AND p_freeze = false THEN
    RAISE EXCEPTION 'CARD_LOCKED_BY_ADMIN' USING ERRCODE = '42501';
  END IF;

  UPDATE public.bank_cards
  SET status = CASE
        WHEN p_freeze IS NULL THEN status
        WHEN p_freeze THEN 'frozen'
        ELSE 'active'
      END,
      frozen_reason = CASE
        WHEN p_freeze IS NULL THEN frozen_reason
        WHEN p_freeze THEN 'Frozen by cardholder'
        ELSE NULL
      END,
      online_payments_enabled = COALESCE(p_online_enabled, online_payments_enabled),
      international_enabled = COALESCE(p_intl_enabled, international_enabled),
      spending_limit_usd = CASE
        WHEN p_spending_limit_usd IS NULL THEN spending_limit_usd
        ELSE LEAST(GREATEST(p_spending_limit_usd, 100), 10000)
      END,
      updated_at = now()
  WHERE id = p_card_id
  RETURNING * INTO v_card;

  RETURN to_jsonb(v_card);
END;
$$;

REVOKE ALL ON FUNCTION public.customer_update_card_preferences(uuid, boolean, boolean, boolean, numeric) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.customer_update_card_preferences(uuid, boolean, boolean, boolean, numeric) TO authenticated;

CREATE OR REPLACE FUNCTION public.customer_list_tickets()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_rows jsonb := '[]'::jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = 'P0001';
  END IF;

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_rows
  FROM (
    SELECT jsonb_build_object(
      'id', st.id,
      'ticket_number', st.ticket_number,
      'category', st.category,
      'priority', st.priority,
      'subject', st.subject,
      'description', st.description,
      'status', st.status,
      'admin_reply', st.admin_reply,
      'resolved_at', st.resolved_at,
      'created_at', st.created_at,
      'updated_at', st.updated_at
    ) AS row_obj
    FROM public.support_tickets st
    WHERE st.user_id = v_uid
    ORDER BY st.created_at DESC
    LIMIT 60
  ) sub;

  RETURN v_rows;
END;
$$;

REVOKE ALL ON FUNCTION public.customer_list_tickets() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.customer_list_tickets() TO authenticated;

CREATE OR REPLACE FUNCTION public.customer_create_ticket(
  p_category text DEFAULT 'general',
  p_priority text DEFAULT 'normal',
  p_subject text DEFAULT '',
  p_description text DEFAULT ''
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_ticket_no text := 'TKT-' || to_char(CURRENT_DATE, 'YYYY') || '-' || lpad(floor(random() * 90000 + 10000)::text, 5, '0');
  v_row public.support_tickets%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = 'P0001';
  END IF;

  IF trim(COALESCE(p_subject, '')) = '' THEN
    RAISE EXCEPTION 'SUBJECT_REQUIRED' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.support_tickets (
    ticket_number, user_id, category, priority, subject, description
  )
  VALUES (
    v_ticket_no,
    v_uid,
    CASE WHEN p_category IN ('general', 'transfer_issue', 'account_lock', 'kyc_help', 'card_issue', 'fraud_report') THEN p_category ELSE 'general' END,
    CASE WHEN p_priority IN ('low', 'normal', 'high', 'urgent') THEN p_priority ELSE 'normal' END,
    trim(p_subject),
    COALESCE(NULLIF(trim(p_description), ''), trim(p_subject))
  )
  RETURNING * INTO v_row;

  RETURN to_jsonb(v_row);
END;
$$;

REVOKE ALL ON FUNCTION public.customer_create_ticket(text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.customer_create_ticket(text, text, text, text) TO authenticated;



-- =============================================================================
-- FILE: 00040_web_admin_app_releases.sql
-- =============================================================================
-- ============================================================================
-- 00040_web_admin_app_releases.sql
-- Remote Android App Releases & Force Update Control (Web Admin + Mobile App)
-- Pairs with Shorebird silent OTA patches for Dart/UI updates.
-- ============================================================================

-- 1. Public storage bucket for Android APK releases (admin-only uploads)
INSERT INTO storage.buckets (id, name, public, file_size_limit)
VALUES ('app-releases', 'app-releases', true, 157286400)
ON CONFLICT (id) DO UPDATE
SET public = true,
    file_size_limit = COALESCE(storage.buckets.file_size_limit, 157286400);

DROP POLICY IF EXISTS app_releases_public_read ON storage.objects;
CREATE POLICY app_releases_public_read ON storage.objects
  FOR SELECT TO anon, authenticated
  USING (bucket_id = 'app-releases');

DROP POLICY IF EXISTS app_releases_admin_insert ON storage.objects;
CREATE POLICY app_releases_admin_insert ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'app-releases' AND public.is_admin());

DROP POLICY IF EXISTS app_releases_admin_update ON storage.objects;
CREATE POLICY app_releases_admin_update ON storage.objects
  FOR UPDATE TO authenticated
  USING (bucket_id = 'app-releases' AND public.is_admin())
  WITH CHECK (bucket_id = 'app-releases' AND public.is_admin());

DROP POLICY IF EXISTS app_releases_admin_delete ON storage.objects;
CREATE POLICY app_releases_admin_delete ON storage.objects
  FOR DELETE TO authenticated
  USING (bucket_id = 'app-releases' AND public.is_admin());

-- 2. Releases table
CREATE TABLE IF NOT EXISTS public.app_releases (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  platform text NOT NULL DEFAULT 'android' CHECK (platform IN ('android', 'ios')),
  version_name text NOT NULL,
  build_number integer NOT NULL CHECK (build_number > 0),
  min_supported_build integer NOT NULL DEFAULT 1 CHECK (min_supported_build > 0),
  apk_url text NOT NULL,
  storage_path text,
  ota_patch_tag text,
  release_notes_km text,
  release_notes_en text,
  is_force_update boolean NOT NULL DEFAULT false,
  is_active boolean NOT NULL DEFAULT true,
  published_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_app_releases_platform_build
  ON public.app_releases (platform, is_active, build_number DESC, created_at DESC);

ALTER TABLE public.app_releases ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS app_releases_select_active ON public.app_releases;
CREATE POLICY app_releases_select_active ON public.app_releases
  FOR SELECT TO anon, authenticated
  USING (is_active = true);

DROP POLICY IF EXISTS app_releases_admin_all ON public.app_releases;
CREATE POLICY app_releases_admin_all ON public.app_releases
  FOR ALL TO authenticated
  USING (public.is_admin())
  WITH CHECK (public.is_admin());

-- 3. Admin RPC: list all releases
CREATE OR REPLACE FUNCTION public.admin_list_app_releases()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_rows jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_rows
  FROM (
    SELECT jsonb_build_object(
      'id', r.id,
      'platform', r.platform,
      'version_name', r.version_name,
      'build_number', r.build_number,
      'min_supported_build', r.min_supported_build,
      'apk_url', r.apk_url,
      'storage_path', r.storage_path,
      'ota_patch_tag', r.ota_patch_tag,
      'release_notes_km', r.release_notes_km,
      'release_notes_en', r.release_notes_en,
      'is_force_update', r.is_force_update,
      'is_active', r.is_active,
      'publisher_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, u.email, 'Admin'),
      'created_at', r.created_at
    ) AS row_obj
    FROM public.app_releases r
    LEFT JOIN public.profiles p ON p.id = r.published_by
    LEFT JOIN auth.users u ON u.id = r.published_by
    ORDER BY r.build_number DESC, r.created_at DESC
    LIMIT 60
  ) sub;

  RETURN v_rows;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_app_releases() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_app_releases() TO authenticated;

-- 4. Admin RPC: publish a new app release (optionally broadcast notification)
CREATE OR REPLACE FUNCTION public.admin_publish_app_release(
  p_platform text DEFAULT 'android',
  p_version_name text DEFAULT '1.0.1',
  p_build_number integer DEFAULT 2,
  p_min_supported_build integer DEFAULT 1,
  p_apk_url text DEFAULT '',
  p_storage_path text DEFAULT NULL,
  p_ota_patch_tag text DEFAULT NULL,
  p_release_notes_km text DEFAULT NULL,
  p_release_notes_en text DEFAULT NULL,
  p_is_force_update boolean DEFAULT false,
  p_notify_all boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_row public.app_releases%ROWTYPE;
  v_uid uuid;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF trim(COALESCE(p_version_name, '')) = '' OR trim(COALESCE(p_apk_url, '')) = '' THEN
    RAISE EXCEPTION 'VERSION_AND_URL_REQUIRED' USING ERRCODE = '22023';
  END IF;

  IF p_build_number IS NULL OR p_build_number < 1 THEN
    RAISE EXCEPTION 'INVALID_BUILD_NUMBER' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.app_releases (
    platform,
    version_name,
    build_number,
    min_supported_build,
    apk_url,
    storage_path,
    ota_patch_tag,
    release_notes_km,
    release_notes_en,
    is_force_update,
    is_active,
    published_by
  )
  VALUES (
    CASE WHEN lower(COALESCE(p_platform, 'android')) = 'ios' THEN 'ios' ELSE 'android' END,
    trim(p_version_name),
    p_build_number,
    GREATEST(1, LEAST(COALESCE(p_min_supported_build, 1), p_build_number)),
    trim(p_apk_url),
    NULLIF(trim(COALESCE(p_storage_path, '')), ''),
    NULLIF(trim(COALESCE(p_ota_patch_tag, '')), ''),
    NULLIF(trim(COALESCE(p_release_notes_km, '')), ''),
    NULLIF(trim(COALESCE(p_release_notes_en, '')), ''),
    COALESCE(p_is_force_update, false),
    true,
    v_admin_id
  )
  RETURNING * INTO v_row;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_admin_id,
    'ADMIN_APP_RELEASE_PUBLISHED',
    'app_releases',
    v_row.id::text,
    jsonb_build_object(
      'version_name', v_row.version_name,
      'build_number', v_row.build_number,
      'min_supported_build', v_row.min_supported_build,
      'is_force_update', v_row.is_force_update
    ),
    '{}'::jsonb
  );

  IF COALESCE(p_notify_all, false) AND EXISTS (
    SELECT 1 FROM pg_proc pr
    JOIN pg_namespace n ON n.oid = pr.pronamespace
    WHERE n.nspname = 'public' AND pr.proname = 'create_notification'
  ) THEN
    FOR v_uid IN
      SELECT id FROM public.profiles WHERE COALESCE(role, 'customer') = 'customer'
    LOOP
      PERFORM public.create_notification(
        p_user_id := v_uid,
        p_type := 'system_announcement',
        p_title_key := 'notif.app_update.title',
        p_body_key := 'notif.app_update.body',
        p_params := jsonb_build_object('version', v_row.version_name, 'build', v_row.build_number),
        p_priority := CASE WHEN v_row.is_force_update THEN 'high' ELSE 'normal' END,
        p_category := 'system',
        p_rendered_title := 'áž€áŸ†ážŽáŸ‚áž¢áž¶áž”áŸ‹ážŠáŸážážáŸ’áž˜áž¸ v' || v_row.version_name,
        p_rendered_body := COALESCE(v_row.release_notes_km, v_row.release_notes_en, 'áž˜áž¶áž“áž€áŸ†ážŽáŸ‚áž€áž˜áŸ’áž˜ážœáž·áž’áž¸ážáŸ’áž˜áž¸ážŸáž˜áŸ’ážšáž¶áž”áŸ‹ Demo Bank AppáŸ”')
      );
    END LOOP;
  END IF;

  RETURN to_jsonb(v_row);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_publish_app_release(text, text, integer, integer, text, text, text, text, text, boolean, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_publish_app_release(text, text, integer, integer, text, text, text, text, text, boolean, boolean) TO authenticated;

-- 5. Admin RPC: toggle active or force update flag
CREATE OR REPLACE FUNCTION public.admin_toggle_app_release(
  p_release_id uuid,
  p_is_active boolean DEFAULT NULL,
  p_is_force_update boolean DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_row public.app_releases%ROWTYPE;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  UPDATE public.app_releases
  SET is_active = COALESCE(p_is_active, is_active),
      is_force_update = COALESCE(p_is_force_update, is_force_update)
  WHERE id = p_release_id
  RETURNING * INTO v_row;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'RELEASE_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_admin_id,
    'ADMIN_APP_RELEASE_UPDATED',
    'app_releases',
    p_release_id::text,
    jsonb_build_object('is_active', v_row.is_active, 'is_force_update', v_row.is_force_update),
    '{}'::jsonb
  );

  RETURN to_jsonb(v_row);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_toggle_app_release(uuid, boolean, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_toggle_app_release(uuid, boolean, boolean) TO authenticated;

-- 6. Public/Mobile App RPC: fetch latest active release metadata
CREATE OR REPLACE FUNCTION public.get_latest_app_release(
  p_platform text DEFAULT 'android'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_plat text := CASE WHEN lower(COALESCE(p_platform, 'android')) = 'ios' THEN 'ios' ELSE 'android' END;
  v_row public.app_releases%ROWTYPE;
BEGIN
  SELECT * INTO v_row
  FROM public.app_releases
  WHERE platform = v_plat
    AND is_active = true
  ORDER BY build_number DESC, created_at DESC
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  RETURN to_jsonb(v_row);
END;
$$;

REVOKE ALL ON FUNCTION public.get_latest_app_release(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_latest_app_release(text) TO anon, authenticated;



-- =============================================================================
-- FILE: 00041_realtime_notifications_upgrade.sql
-- =============================================================================
-- ============================================================================
-- 00041_realtime_notifications_upgrade.sql
-- Real-time Notification Pipeline (Web Admin + Transfers + Cards + Support -> Mobile App)
-- Self-contained: works whether or not 00018 was previously applied.
-- ============================================================================

-- 1. Ensure public.notifications has full Module 7 columns & Realtime enabled
CREATE TABLE IF NOT EXISTS public.notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  title text NOT NULL DEFAULT '',
  body text NOT NULL DEFAULT '',
  category text NOT NULL DEFAULT 'transaction',
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  is_read boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.notifications ALTER COLUMN title SET DEFAULT '';
ALTER TABLE public.notifications ALTER COLUMN body SET DEFAULT '';
ALTER TABLE public.notifications ALTER COLUMN metadata SET DEFAULT '{}'::jsonb;

ALTER TABLE public.notifications
  ADD COLUMN IF NOT EXISTS type text NOT NULL DEFAULT 'general',
  ADD COLUMN IF NOT EXISTS priority text NOT NULL DEFAULT 'normal',
  ADD COLUMN IF NOT EXISTS title_key text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS body_key text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS params jsonb NOT NULL DEFAULT '{}'::jsonb,
  ADD COLUMN IF NOT EXISTS rendered_title text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS rendered_body text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS related_entity_type text,
  ADD COLUMN IF NOT EXISTS related_entity_id text,
  ADD COLUMN IF NOT EXISTS dedupe_key text,
  ADD COLUMN IF NOT EXISTS read_at timestamptz,
  ADD COLUMN IF NOT EXISTS is_hidden boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS hidden_at timestamptz;

UPDATE public.notifications
SET category = CASE
  WHEN category IN ('transaction', 'security', 'reminder', 'promotion') THEN category
  WHEN category IN ('system', 'budget', 'bill', 'support') THEN 'reminder'
  WHEN category IN ('auth', 'fraud') THEN 'security'
  WHEN category IN ('promo', 'marketing') THEN 'promotion'
  ELSE 'transaction'
END
WHERE category NOT IN ('transaction', 'security', 'reminder', 'promotion');

ALTER TABLE public.notifications DROP CONSTRAINT IF EXISTS notifications_category_check;
ALTER TABLE public.notifications ADD CONSTRAINT notifications_category_check
  CHECK (category IN ('transaction', 'security', 'reminder', 'promotion'));

ALTER TABLE public.notifications DROP CONSTRAINT IF EXISTS notifications_priority_check;
ALTER TABLE public.notifications ADD CONSTRAINT notifications_priority_check
  CHECK (priority IN ('low', 'normal', 'high', 'critical'));

CREATE UNIQUE INDEX IF NOT EXISTS uq_notifications_user_dedupe
  ON public.notifications (user_id, dedupe_key)
  WHERE dedupe_key IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_notifications_user_created_id
  ON public.notifications (user_id, created_at DESC, id DESC)
  WHERE is_hidden = false;

ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.notifications TO authenticated;

DROP POLICY IF EXISTS notifications_select_own ON public.notifications;
CREATE POLICY notifications_select_own ON public.notifications
  FOR SELECT TO authenticated USING (auth.uid() = user_id);

DO $$
BEGIN
  BEGIN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications;
  EXCEPTION WHEN duplicate_object THEN
    NULL;
  END;
  IF to_regclass('public.bank_cards') IS NOT NULL THEN
    BEGIN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.bank_cards;
    EXCEPTION WHEN duplicate_object THEN
      NULL;
    END;
  END IF;
  IF to_regclass('public.support_tickets') IS NOT NULL THEN
    BEGIN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.support_tickets;
    EXCEPTION WHEN duplicate_object THEN
      NULL;
    END;
  END IF;
END $$;

-- 2. Fallback customer read/mark RPCs if 00018 was not applied on live DB
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'get_notifications_page'
  ) THEN
    EXECUTE $fn$
      CREATE FUNCTION public.get_notifications_page(
        p_category text DEFAULT NULL,
        p_limit integer DEFAULT 20,
        p_before_created_at timestamptz DEFAULT NULL,
        p_before_id uuid DEFAULT NULL
      ) RETURNS TABLE(
        id uuid, type text, category text, priority text, title_key text, body_key text,
        params jsonb, rendered_title text, rendered_body text, related_entity_type text,
        related_entity_id text, dedupe_key text, is_read boolean, read_at timestamptz, created_at timestamptz
      )
      LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, extensions AS $body$
      DECLARE
        v_uid uuid := auth.uid();
        v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 20), 1), 100);
      BEGIN
        IF v_uid IS NULL THEN RAISE EXCEPTION 'UNAUTHENTICATED'; END IF;
        RETURN QUERY
        SELECT n.id, n.type, n.category, n.priority, n.title_key, n.body_key, n.params,
               NULLIF(n.rendered_title, '') AS rendered_title,
               NULLIF(n.rendered_body, '') AS rendered_body,
               n.related_entity_type, n.related_entity_id, n.dedupe_key,
               n.is_read, n.read_at, n.created_at
        FROM public.notifications n
        WHERE n.user_id = v_uid
          AND COALESCE(n.is_hidden, false) = false
          AND (p_category IS NULL OR n.category = p_category)
          AND (p_before_created_at IS NULL OR (n.created_at, n.id) < (p_before_created_at, COALESCE(p_before_id, 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid)))
        ORDER BY n.created_at DESC, n.id DESC
        LIMIT v_limit;
      END;
      $body$;
      REVOKE ALL ON FUNCTION public.get_notifications_page(text, integer, timestamptz, uuid) FROM PUBLIC, anon;
      GRANT EXECUTE ON FUNCTION public.get_notifications_page(text, integer, timestamptz, uuid) TO authenticated;
    $fn$;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'get_unread_count'
  ) THEN
    EXECUTE $fn$
      CREATE FUNCTION public.get_unread_count()
      RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, extensions AS $body$
      DECLARE v_uid uuid := auth.uid(); v_cnt integer := 0;
      BEGIN
        IF v_uid IS NULL THEN RAISE EXCEPTION 'UNAUTHENTICATED'; END IF;
        SELECT COUNT(*)::integer INTO v_cnt FROM public.notifications
        WHERE user_id = v_uid AND is_read = false AND COALESCE(is_hidden, false) = false;
        RETURN v_cnt;
      END;
      $body$;
      REVOKE ALL ON FUNCTION public.get_unread_count() FROM PUBLIC, anon;
      GRANT EXECUTE ON FUNCTION public.get_unread_count() TO authenticated;
    $fn$;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'mark_read'
  ) THEN
    EXECUTE $fn$
      CREATE FUNCTION public.mark_read(p_ids uuid[])
      RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, extensions AS $body$
      DECLARE v_uid uuid := auth.uid(); v_rows integer := 0;
      BEGIN
        IF v_uid IS NULL THEN RAISE EXCEPTION 'UNAUTHENTICATED'; END IF;
        UPDATE public.notifications SET is_read = true, read_at = COALESCE(read_at, now())
        WHERE user_id = v_uid AND id = ANY(p_ids) AND is_read = false;
        GET DIAGNOSTICS v_rows = ROW_COUNT;
        RETURN v_rows;
      END;
      $body$;
      REVOKE ALL ON FUNCTION public.mark_read(uuid[]) FROM PUBLIC, anon;
      GRANT EXECUTE ON FUNCTION public.mark_read(uuid[]) TO authenticated;
    $fn$;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'mark_all_read'
  ) THEN
    EXECUTE $fn$
      CREATE FUNCTION public.mark_all_read(p_category text DEFAULT NULL)
      RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, extensions AS $body$
      DECLARE v_uid uuid := auth.uid(); v_rows integer := 0;
      BEGIN
        IF v_uid IS NULL THEN RAISE EXCEPTION 'UNAUTHENTICATED'; END IF;
        UPDATE public.notifications SET is_read = true, read_at = COALESCE(read_at, now())
        WHERE user_id = v_uid AND is_read = false AND (p_category IS NULL OR category = p_category);
        GET DIAGNOSTICS v_rows = ROW_COUNT;
        RETURN v_rows;
      END;
      $body$;
      REVOKE ALL ON FUNCTION public.mark_all_read(text) FROM PUBLIC, anon;
      GRANT EXECUTE ON FUNCTION public.mark_all_read(text) TO authenticated;
    $fn$;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'hide_notification'
  ) THEN
    EXECUTE $fn$
      CREATE FUNCTION public.hide_notification(p_id uuid)
      RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, extensions AS $body$
      DECLARE v_uid uuid := auth.uid(); v_cat text;
      BEGIN
        IF v_uid IS NULL THEN RAISE EXCEPTION 'UNAUTHENTICATED'; END IF;
        SELECT category INTO v_cat FROM public.notifications WHERE id = p_id AND user_id = v_uid;
        IF NOT FOUND THEN RETURN false; END IF;
        IF v_cat = 'security' THEN RAISE EXCEPTION 'SECURITY_NOTIFICATION_CANNOT_BE_DELETED'; END IF;
        UPDATE public.notifications SET is_hidden = true, hidden_at = now() WHERE id = p_id AND user_id = v_uid;
        RETURN true;
      END;
      $body$;
      REVOKE ALL ON FUNCTION public.hide_notification(uuid) FROM PUBLIC, anon;
      GRANT EXECUTE ON FUNCTION public.hide_notification(uuid) TO authenticated;
    $fn$;
  END IF;
END $$;

-- 3. Unified self-contained helper for server-side Realtime notifications
CREATE OR REPLACE FUNCTION public._emit_realtime_notification(
  p_user_id uuid,
  p_type text,
  p_title text,
  p_body text,
  p_category text DEFAULT 'reminder',
  p_priority text DEFAULT 'normal',
  p_related_entity_type text DEFAULT NULL,
  p_related_entity_id text DEFAULT NULL,
  p_dedupe_key text DEFAULT NULL,
  p_params jsonb DEFAULT '{}'::jsonb,
  p_title_key text DEFAULT '',
  p_body_key text DEFAULT ''
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_cat text := CASE lower(COALESCE(p_category, 'reminder'))
    WHEN 'security' THEN 'security'
    WHEN 'promotion' THEN 'promotion'
    WHEN 'transaction' THEN 'transaction'
    ELSE 'reminder'
  END;
  v_prio text := CASE lower(COALESCE(p_priority, 'normal'))
    WHEN 'low' THEN 'low'
    WHEN 'high' THEN 'high'
    WHEN 'critical' THEN 'critical'
    ELSE 'normal'
  END;
  v_notif_id uuid;
  v_has_create_notif boolean;
BEGIN
  IF p_user_id IS NULL THEN
    RETURN NULL;
  END IF;

  IF p_dedupe_key IS NOT NULL THEN
    SELECT id INTO v_notif_id
    FROM public.notifications
    WHERE user_id = p_user_id AND dedupe_key = p_dedupe_key
    LIMIT 1;
    IF FOUND THEN
      RETURN v_notif_id;
    END IF;
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'create_notification'
  ) INTO v_has_create_notif;

  IF v_has_create_notif THEN
    v_notif_id := public.create_notification(
      p_user_id := p_user_id,
      p_type := COALESCE(NULLIF(trim(p_type), ''), 'general'),
      p_title_key := COALESCE(NULLIF(trim(p_title_key), ''), 'notif.admin_message.title'),
      p_body_key := COALESCE(NULLIF(trim(p_body_key), ''), 'notif.admin_message.body'),
      p_params := COALESCE(p_params, '{}'::jsonb),
      p_priority := v_prio,
      p_dedupe_key := p_dedupe_key,
      p_related_entity_type := p_related_entity_type,
      p_related_entity_id := p_related_entity_id,
      p_category := v_cat,
      p_rendered_title := COALESCE(trim(p_title), ''),
      p_rendered_body := COALESCE(trim(p_body), '')
    );
    RETURN v_notif_id;
  END IF;

  INSERT INTO public.notifications (
    user_id, title, body, category, metadata,
    type, priority, title_key, body_key, params,
    rendered_title, rendered_body, related_entity_type, related_entity_id, dedupe_key
  )
  VALUES (
    p_user_id,
    COALESCE(trim(p_title), ''),
    COALESCE(trim(p_body), ''),
    v_cat,
    COALESCE(p_params, '{}'::jsonb),
    COALESCE(NULLIF(trim(p_type), ''), 'general'),
    v_prio,
    COALESCE(trim(p_title_key), ''),
    COALESCE(trim(p_body_key), ''),
    COALESCE(p_params, '{}'::jsonb),
    COALESCE(trim(p_title), ''),
    COALESCE(trim(p_body), ''),
    p_related_entity_type,
    p_related_entity_id,
    p_dedupe_key
  )
  RETURNING id INTO v_notif_id;

  RETURN v_notif_id;
END;
$$;

-- 4. Upgrade admin_send_notification to ALWAYS deliver to public.notifications + support deep link
DROP FUNCTION IF EXISTS public.admin_send_notification(uuid, text, text, text, text);
CREATE OR REPLACE FUNCTION public.admin_send_notification(
  p_target_user_id uuid DEFAULT NULL,
  p_title text DEFAULT '',
  p_body text DEFAULT '',
  p_priority text DEFAULT 'normal',
  p_category text DEFAULT 'system',
  p_related_entity_type text DEFAULT 'admin_notification'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_title text := trim(COALESCE(p_title, ''));
  v_body text := trim(COALESCE(p_body, ''));
  v_priority text := CASE
    WHEN lower(COALESCE(p_priority, 'normal')) IN ('low', 'normal', 'high', 'critical')
    THEN lower(p_priority)
    ELSE 'normal'
  END;
  v_raw_cat text := lower(COALESCE(NULLIF(trim(p_category), ''), 'system'));
  v_notif_cat text := CASE v_raw_cat
    WHEN 'security' THEN 'security'
    WHEN 'promotion' THEN 'promotion'
    WHEN 'transaction' THEN 'transaction'
    ELSE 'reminder'
  END;
  v_entity_type text := COALESCE(NULLIF(trim(p_related_entity_type), ''), 'admin_notification');
  v_sent_count integer := 0;
  v_rec record;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF v_title = '' OR v_body = '' THEN
    RAISE EXCEPTION 'TITLE_AND_BODY_REQUIRED' USING ERRCODE = '22023';
  END IF;

  IF p_target_user_id IS NOT NULL THEN
    IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = p_target_user_id) THEN
      RAISE EXCEPTION 'USER_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;

    PERFORM public._emit_realtime_notification(
      p_user_id := p_target_user_id,
      p_type := CASE WHEN v_notif_cat = 'security' THEN 'security_alert' ELSE 'system_announcement' END,
      p_title := v_title,
      p_body := v_body,
      p_category := v_notif_cat,
      p_priority := v_priority,
      p_related_entity_type := v_entity_type,
      p_related_entity_id := v_admin_id::text,
      p_params := jsonb_build_object('admin_id', v_admin_id),
      p_title_key := 'notif.admin_message.title',
      p_body_key := 'notif.admin_message.body'
    );
    v_sent_count := 1;
  ELSE
    FOR v_rec IN
      SELECT id FROM public.profiles WHERE COALESCE(role, 'customer') = 'customer'
    LOOP
      PERFORM public._emit_realtime_notification(
        p_user_id := v_rec.id,
        p_type := CASE WHEN v_notif_cat = 'security' THEN 'security_alert' ELSE 'system_announcement' END,
        p_title := v_title,
        p_body := v_body,
        p_category := v_notif_cat,
        p_priority := v_priority,
        p_related_entity_type := v_entity_type,
        p_related_entity_id := v_admin_id::text,
        p_params := jsonb_build_object('admin_id', v_admin_id),
        p_title_key := 'notif.admin_broadcast.title',
        p_body_key := 'notif.admin_broadcast.body'
      );
      v_sent_count := v_sent_count + 1;
    END LOOP;
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    COALESCE(p_target_user_id, v_admin_id),
    CASE WHEN p_target_user_id IS NOT NULL THEN 'ADMIN_SEND_NOTIFICATION' ELSE 'ADMIN_BROADCAST_NOTIFICATION' END,
    'notifications',
    COALESCE(p_target_user_id::text, 'ALL_CUSTOMERS'),
    jsonb_build_object(
      'admin_id', v_admin_id,
      'target_user_id', p_target_user_id,
      'title', v_title,
      'body', v_body,
      'priority', v_priority,
      'category', v_raw_cat,
      'related_entity_type', v_entity_type,
      'sent_count', v_sent_count,
      'delivered_to_notifications_table', true
    ),
    '{}'::jsonb
  );

  RETURN jsonb_build_object(
    'success', true,
    'sent_count', v_sent_count,
    'delivered_to_notifications_table', true
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_send_notification(uuid, text, text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_send_notification(uuid, text, text, text, text, text) TO authenticated;

-- 5. Emit Realtime notifications on Card issuance, Card control changes, and Support replies
CREATE OR REPLACE FUNCTION public.admin_issue_demo_card(
  p_user_id uuid,
  p_card_label text DEFAULT 'Demo Virtual Visa',
  p_card_brand text DEFAULT 'VISA',
  p_card_type text DEFAULT 'virtual',
  p_spending_limit_usd numeric DEFAULT 1000.00
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_acc_id uuid;
  v_last4 text := lpad(floor(random() * 10000)::text, 4, '0');
  v_card public.bank_cards%ROWTYPE;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = p_user_id) THEN
    RAISE EXCEPTION 'USER_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  SELECT id INTO v_acc_id
  FROM public.accounts
  WHERE user_id = p_user_id AND COALESCE(status, 'active') = 'active'
  ORDER BY (currency = 'USD') DESC, created_at ASC
  LIMIT 1;

  INSERT INTO public.bank_cards (
    user_id, account_id, card_label, card_brand, card_type, card_last4,
    expiry_month, expiry_year, spending_limit_usd
  )
  VALUES (
    p_user_id,
    v_acc_id,
    COALESCE(NULLIF(trim(p_card_label), ''), 'Demo Virtual Visa'),
    CASE WHEN upper(p_card_brand) IN ('VISA', 'MASTERCARD', 'CSS') THEN upper(p_card_brand) ELSE 'VISA' END,
    CASE WHEN lower(p_card_type) IN ('virtual', 'physical') THEN lower(p_card_type) ELSE 'virtual' END,
    v_last4,
    extract(month FROM CURRENT_DATE)::smallint,
    (extract(year FROM CURRENT_DATE) + 4)::smallint,
    GREATEST(0, COALESCE(p_spending_limit_usd, 1000.00))
  )
  RETURNING * INTO v_card;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    p_user_id,
    'ADMIN_CARD_ISSUED',
    'bank_cards',
    v_card.id::text,
    jsonb_build_object('admin_id', v_admin_id, 'brand', v_card.card_brand, 'last4', v_last4),
    '{}'::jsonb
  );

  PERFORM public._emit_realtime_notification(
    p_user_id := p_user_id,
    p_type := 'card_issued',
    p_title := 'áž”áž¶áž“áž…áŸáž‰áž€áž¶ážážáŸ’áž˜áž¸ â€¢â€¢â€¢â€¢ ' || v_last4,
    p_body := v_card.card_brand || ' (' || v_card.card_label || ') ážáŸ’ážšáž¼ážœáž”áž¶áž“áž”áž„áŸ’áž€áž¾áž áž“áž·áž„áž”áž¾áž€áž”áŸ’ážšáž¾áž‡áž¼áž“áž¢áŸ’áž“áž€áŸ”',
    p_category := 'security',
    p_priority := 'normal',
    p_related_entity_type := 'bank_cards',
    p_related_entity_id := v_card.id::text,
    p_params := jsonb_build_object('card_last4', v_last4, 'brand', v_card.card_brand),
    p_title_key := 'notif.card_issued.title',
    p_body_key := 'notif.card_issued.body'
  );

  RETURN to_jsonb(v_card);
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_update_card_control(
  p_card_id uuid,
  p_status text DEFAULT NULL,
  p_reason text DEFAULT NULL,
  p_online_enabled boolean DEFAULT NULL,
  p_intl_enabled boolean DEFAULT NULL,
  p_spending_limit_usd numeric DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_card public.bank_cards%ROWTYPE;
  v_next_status text := NULLIF(lower(trim(COALESCE(p_status, ''))), '');
  v_title text;
  v_body text;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_card FROM public.bank_cards WHERE id = p_card_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'CARD_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.bank_cards
  SET status = COALESCE(v_next_status, status),
      locked_by_admin = CASE
        WHEN v_next_status IN ('frozen', 'blocked') THEN true
        WHEN v_next_status = 'active' THEN false
        ELSE locked_by_admin
      END,
      frozen_reason = CASE
        WHEN v_next_status IN ('frozen', 'blocked') THEN COALESCE(NULLIF(trim(p_reason), ''), 'Updated by Admin')
        WHEN v_next_status = 'active' THEN NULL
        ELSE frozen_reason
      END,
      online_payments_enabled = COALESCE(p_online_enabled, online_payments_enabled),
      international_enabled = COALESCE(p_intl_enabled, international_enabled),
      spending_limit_usd = COALESCE(p_spending_limit_usd, spending_limit_usd),
      updated_at = now()
  WHERE id = p_card_id
  RETURNING * INTO v_card;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_card.user_id,
    'ADMIN_CARD_UPDATED',
    'bank_cards',
    p_card_id::text,
    jsonb_build_object(
      'admin_id', v_admin_id,
      'status', v_card.status,
      'locked_by_admin', v_card.locked_by_admin,
      'online_payments_enabled', v_card.online_payments_enabled,
      'international_enabled', v_card.international_enabled,
      'spending_limit_usd', v_card.spending_limit_usd,
      'reason', p_reason
    ),
    '{}'::jsonb
  );

  v_title := CASE
    WHEN v_next_status = 'blocked' THEN 'áž€áž¶áž â€¢â€¢â€¢â€¢ ' || v_card.card_last4 || ' ážáŸ’ážšáž¼ážœáž”áž¶áž“áž”áž·áž‘'
    WHEN v_next_status = 'frozen' THEN 'áž€áž¶áž â€¢â€¢â€¢â€¢ ' || v_card.card_last4 || ' ážáŸ’ážšáž¼ážœáž”áž¶áž“áž”áž„áŸ’áž€áž€'
    WHEN v_next_status = 'active' THEN 'áž€áž¶áž â€¢â€¢â€¢â€¢ ' || v_card.card_last4 || ' ážŠáŸ†ážŽáž¾ážšáž€áž¶ážšážœáž·áž‰'
    ELSE 'áž€áž¶ážšáž€áŸ†ážŽážáŸ‹áž€áž¶áž â€¢â€¢â€¢â€¢ ' || v_card.card_last4 || ' ážáŸ’ážšáž¼ážœáž”áž¶áž“áž€áŸ‚áž”áŸ’ážšáŸ‚'
  END;

  v_body := CASE
    WHEN v_next_status IN ('blocked', 'frozen') THEN COALESCE(NULLIF(trim(p_reason), ''), 'Admin áž”áž¶áž“áž€áŸ‚áž”áŸ’ážšáŸ‚ážŸáŸ’ážáž¶áž“áž—áž¶áž–ážŸáž»ážœážáŸ’ážáž·áž—áž¶áž–áž€áž¶ážážšáž”ážŸáŸ‹áž¢áŸ’áž“áž€áŸ”')
    ELSE 'ážŸáŸ’ážáž¶áž“áž—áž¶áž–áž€áž¶áž áž“áž·áž„áž€áž˜áŸ’ážšáž·ážáž”áŸ’ážšáž¾áž”áŸ’ážšáž¶ážŸáŸ‹ážáŸ’ážšáž¼ážœáž”áž¶áž“áž’áŸ’ážœáž¾áž”áž…áŸ’áž…áž»áž”áŸ’áž”áž“áŸ’áž“áž—áž¶áž–ážŠáŸ„áž™ AdmináŸ”'
  END;

  PERFORM public._emit_realtime_notification(
    p_user_id := v_card.user_id,
    p_type := CASE WHEN v_next_status IN ('frozen', 'blocked') THEN 'card_frozen' ELSE 'card_updated' END,
    p_title := v_title,
    p_body := v_body,
    p_category := 'security',
    p_priority := CASE WHEN v_next_status IN ('frozen', 'blocked') THEN 'high' ELSE 'normal' END,
    p_related_entity_type := 'bank_cards',
    p_related_entity_id := v_card.id::text,
    p_params := jsonb_build_object('card_last4', v_card.card_last4, 'status', v_card.status),
    p_title_key := 'notif.card_updated.title',
    p_body_key := 'notif.card_updated.body'
  );

  RETURN to_jsonb(v_card);
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_reply_ticket(
  p_ticket_id uuid,
  p_status text,
  p_reply text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_status text := lower(trim(COALESCE(p_status, 'in_progress')));
  v_row public.support_tickets%ROWTYPE;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF v_status NOT IN ('open', 'in_progress', 'resolved', 'closed') THEN
    RAISE EXCEPTION 'INVALID_TICKET_STATUS' USING ERRCODE = '22023';
  END IF;

  UPDATE public.support_tickets
  SET status = v_status,
      admin_reply = COALESCE(NULLIF(trim(p_reply), ''), admin_reply),
      assigned_to = v_admin_id,
      resolved_at = CASE WHEN v_status IN ('resolved', 'closed') THEN now() ELSE resolved_at END,
      updated_at = now()
  WHERE id = p_ticket_id
  RETURNING * INTO v_row;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'TICKET_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_row.user_id,
    'ADMIN_TICKET_UPDATED',
    'support_tickets',
    p_ticket_id::text,
    jsonb_build_object('admin_id', v_admin_id, 'ticket_number', v_row.ticket_number, 'status', v_status),
    '{}'::jsonb
  );

  PERFORM public._emit_realtime_notification(
    p_user_id := v_row.user_id,
    p_type := 'support_reply',
    p_title := 'áž†áŸ’áž›áž¾áž™ážáž”ážŸáŸ†ážŽáž¾áž‡áŸ†áž“áž½áž™ ' || v_row.ticket_number,
    p_body := COALESCE(NULLIF(trim(p_reply), ''), 'ážŸáŸ’ážáž¶áž“áž—áž¶áž–ážŸáŸ†ážŽáž¾áŸ– ' || upper(v_status)),
    p_category := 'reminder',
    p_priority := 'normal',
    p_related_entity_type := 'support_tickets',
    p_related_entity_id := v_row.id::text,
    p_params := jsonb_build_object('ticket_number', v_row.ticket_number, 'status', v_status),
    p_title_key := 'notif.support_reply.title',
    p_body_key := 'notif.support_reply.body'
  );

  RETURN to_jsonb(v_row);
END;
$$;

-- 6. Real-time notification trigger on transfers (sender & receiver, deduped)
CREATE OR REPLACE FUNCTION public._trg_notify_transfer_realtime()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_j jsonb := to_jsonb(NEW);
  v_from_acc_id uuid := NULLIF(v_j->>'from_account_id', '')::uuid;
  v_to_acc_id uuid := NULLIF(v_j->>'to_account_id', '')::uuid;
  v_sender_uid uuid := NULLIF(v_j->>'user_id', '')::uuid;
  v_receiver_uid uuid;
  v_amount numeric := COALESCE((v_j->>'amount')::numeric, 0);
  v_currency text := COALESCE(NULLIF(v_j->>'currency', ''), 'USD');
  v_to_name text := COALESCE(NULLIF(v_j->>'to_name', ''), NULLIF(v_j->>'counterparty_name', ''), 'Recipient');
  v_amount_fmt text;
BEGIN
  IF v_sender_uid IS NULL AND v_from_acc_id IS NOT NULL THEN
    SELECT user_id INTO v_sender_uid FROM public.accounts WHERE id = v_from_acc_id;
  END IF;

  IF v_to_acc_id IS NOT NULL THEN
    SELECT user_id INTO v_receiver_uid FROM public.accounts WHERE id = v_to_acc_id;
  END IF;

  IF upper(v_currency) = 'KHR' THEN
    v_amount_fmt := round(v_amount)::text || ' KHR';
  ELSE
    v_amount_fmt := '$' || trim(to_char(v_amount, 'FM999,999,990.00'));
  END IF;

  IF v_sender_uid IS NOT NULL THEN
    PERFORM public._emit_realtime_notification(
      p_user_id := v_sender_uid,
      p_type := 'money_sent',
      p_title := 'áž•áŸ’áž‘áŸážšáž”áŸ’ážšáž¶áž€áŸ‹áž‡áŸ„áž‚áž‡áŸáž™ ' || v_amount_fmt,
      p_body := 'áž¢áŸ’áž“áž€áž”áž¶áž“áž•áŸ’áž‘áŸážšáž”áŸ’ážšáž¶áž€áŸ‹ ' || v_amount_fmt || ' áž‘áŸ…áž€áž¶áž“áŸ‹ ' || v_to_name,
      p_category := 'transaction',
      p_priority := 'normal',
      p_related_entity_type := 'transaction',
      p_related_entity_id := NEW.id::text,
      p_dedupe_key := 'tr_out_' || NEW.id::text,
      p_params := jsonb_build_object('amount_formatted', v_amount_fmt, 'counterparty', v_to_name),
      p_title_key := 'notif.money_sent.title',
      p_body_key := 'notif.money_sent.body'
    );
  END IF;

  IF v_receiver_uid IS NOT NULL AND v_receiver_uid <> COALESCE(v_sender_uid, '00000000-0000-0000-0000-000000000000'::uuid) THEN
    PERFORM public._emit_realtime_notification(
      p_user_id := v_receiver_uid,
      p_type := 'money_received',
      p_title := 'áž‘áž‘áž½áž›áž”áž¶áž“áž”áŸ’ážšáž¶áž€áŸ‹ ' || v_amount_fmt,
      p_body := 'áž¢áŸ’áž“áž€áž”áž¶áž“áž‘áž‘áž½áž›áž”áŸ’ážšáž¶áž€áŸ‹áž…áŸ†áž“áž½áž“ ' || v_amount_fmt || ' áž…áž¼áž›áž‚ážŽáž“áž¸ážšáž”ážŸáŸ‹áž¢áŸ’áž“áž€áŸ”',
      p_category := 'transaction',
      p_priority := 'high',
      p_related_entity_type := 'transaction',
      p_related_entity_id := NEW.id::text,
      p_dedupe_key := 'tr_in_' || NEW.id::text,
      p_params := jsonb_build_object('amount_formatted', v_amount_fmt),
      p_title_key := 'notif.money_received.title',
      p_body_key := 'notif.money_received.body'
    );
  END IF;

  RETURN NEW;
END;
$$;

DO $$
BEGIN
  IF to_regclass('public.transfers') IS NOT NULL THEN
    DROP TRIGGER IF EXISTS trg_notify_transfer_realtime ON public.transfers;
    CREATE TRIGGER trg_notify_transfer_realtime
      AFTER INSERT ON public.transfers
      FOR EACH ROW
      EXECUTE FUNCTION public._trg_notify_transfer_realtime();
  END IF;
END $$;



-- =============================================================================
-- FILE: 00042_fcm_background_push_dispatch.sql
-- =============================================================================
-- ============================================================================
-- 00042_fcm_background_push_dispatch.sql
-- Ensures FCM Background & Lock-Screen Push Delivery Works End-to-End:
--   1. Idempotently ensures device_tokens, notification_deliveries, and
--      notification_settings tables + push RPCs exist.
--   2. Guarantees every INSERT into public.notifications enqueues a 'push'
--      delivery row in public.notification_deliveries (even fallback inserts).
--   3. Adds pg_net auto-dispatch trigger to Edge Function `send_push` when
--      configured (plus compatible with Supabase Dashboard Database Webhooks).
-- ============================================================================

-- 1. Ensure device_tokens, notification_settings, and notification_deliveries exist
CREATE TABLE IF NOT EXISTS public.notification_settings (
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  type text NOT NULL,
  category text NOT NULL DEFAULT 'transaction'
    CHECK (category IN ('transaction', 'security', 'reminder', 'promotion')),
  in_app_enabled boolean NOT NULL DEFAULT true,
  push_enabled boolean NOT NULL DEFAULT true,
  sms_enabled boolean NOT NULL DEFAULT false,
  email_enabled boolean NOT NULL DEFAULT false,
  show_amount_in_push boolean NOT NULL DEFAULT false,
  quiet_hours_start time,
  quiet_hours_end time,
  timezone text NOT NULL DEFAULT 'Asia/Phnom_Penh',
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, type)
);

CREATE TABLE IF NOT EXISTS public.device_tokens (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  device_id text NOT NULL,
  fcm_token text NOT NULL,
  platform text NOT NULL CHECK (platform IN ('android', 'ios', 'web', 'macos', 'windows', 'linux')),
  app_version text NOT NULL DEFAULT '1.0.0',
  last_seen_at timestamptz NOT NULL DEFAULT now(),
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, device_id)
);

CREATE INDEX IF NOT EXISTS idx_device_tokens_user_active
  ON public.device_tokens (user_id, is_active)
  WHERE is_active = true;

CREATE INDEX IF NOT EXISTS idx_device_tokens_fcm_token
  ON public.device_tokens (fcm_token);

ALTER TABLE public.device_tokens ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS device_tokens_select_own ON public.device_tokens;
CREATE POLICY device_tokens_select_own ON public.device_tokens
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS device_tokens_insert_own ON public.device_tokens;
CREATE POLICY device_tokens_insert_own ON public.device_tokens
  FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS device_tokens_update_own ON public.device_tokens;
CREATE POLICY device_tokens_update_own ON public.device_tokens
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS device_tokens_delete_own ON public.device_tokens;
CREATE POLICY device_tokens_delete_own ON public.device_tokens
  FOR DELETE TO authenticated
  USING (user_id = auth.uid());

CREATE TABLE IF NOT EXISTS public.notification_deliveries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  notification_id uuid NOT NULL REFERENCES public.notifications(id) ON DELETE CASCADE,
  channel text NOT NULL CHECK (channel IN ('in_app', 'push', 'sms', 'email')),
  status text NOT NULL DEFAULT 'queued' CHECK (status IN ('queued', 'sent', 'failed', 'skipped')),
  attempts integer NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  last_error text,
  scheduled_for timestamptz NOT NULL DEFAULT now(),
  sent_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (notification_id, channel)
);

CREATE INDEX IF NOT EXISTS idx_notification_deliveries_outbox
  ON public.notification_deliveries (status, scheduled_for)
  WHERE status = 'queued';

CREATE INDEX IF NOT EXISTS idx_notification_deliveries_notification
  ON public.notification_deliveries (notification_id);

ALTER TABLE public.notification_deliveries ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.notification_deliveries FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.notification_deliveries TO authenticated;
GRANT ALL ON public.notification_deliveries TO service_role;

DROP POLICY IF EXISTS notification_deliveries_select_own ON public.notification_deliveries;
CREATE POLICY notification_deliveries_select_own ON public.notification_deliveries
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.notifications n
      WHERE n.id = notification_deliveries.notification_id
        AND n.user_id = auth.uid()
    )
  );

-- 2. Ensure push sanitizer & client/outbox RPCs exist (idempotent safe guards)
CREATE OR REPLACE FUNCTION public._sanitize_push_params(
  p_params jsonb,
  p_show_amount_in_push boolean DEFAULT false
) RETURNS jsonb
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public, extensions
AS $$
DECLARE
  v_clean jsonb := COALESCE(p_params, '{}'::jsonb);
BEGIN
  v_clean := v_clean
    - 'pin'
    - 'otp'
    - 'token'
    - 'fcm_token'
    - 'password'
    - 'cvv'
    - 'card_number'
    - 'full_card_number'
    - 'full_account_no'
    - 'account_no'
    - 'balance'
    - 'balance_minor';

  IF NOT COALESCE(p_show_amount_in_push, false) THEN
    v_clean := v_clean - 'amount_formatted' - 'amount' - 'amount_minor';
  END IF;

  RETURN v_clean;
END;
$$;

CREATE OR REPLACE FUNCTION public.register_device_token(
  p_device_id text,
  p_fcm_token text,
  p_platform text,
  p_app_version text DEFAULT '1.0.0'
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_platform text := lower(trim(COALESCE(p_platform, 'android')));
  v_token_id uuid;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED';
  END IF;

  IF NULLIF(trim(COALESCE(p_device_id, '')), '') IS NULL THEN
    RAISE EXCEPTION 'INVALID_DEVICE_ID: device_id is required.';
  END IF;

  IF NULLIF(trim(COALESCE(p_fcm_token, '')), '') IS NULL THEN
    RAISE EXCEPTION 'INVALID_FCM_TOKEN: fcm_token is required.';
  END IF;

  IF v_platform NOT IN ('android', 'ios', 'web', 'macos', 'windows', 'linux') THEN
    v_platform := 'android';
  END IF;

  UPDATE public.device_tokens
  SET is_active = false,
      last_seen_at = now()
  WHERE fcm_token = trim(p_fcm_token)
    AND (user_id <> v_uid OR device_id <> trim(p_device_id))
    AND is_active = true;

  INSERT INTO public.device_tokens (
    user_id, device_id, fcm_token, platform, app_version, last_seen_at, is_active
  ) VALUES (
    v_uid,
    trim(p_device_id),
    trim(p_fcm_token),
    v_platform,
    COALESCE(NULLIF(trim(p_app_version), ''), '1.0.0'),
    now(),
    true
  )
  ON CONFLICT (user_id, device_id)
  DO UPDATE SET
    fcm_token = EXCLUDED.fcm_token,
    platform = EXCLUDED.platform,
    app_version = EXCLUDED.app_version,
    last_seen_at = now(),
    is_active = true
  RETURNING id INTO v_token_id;

  RETURN v_token_id;
END;
$$;

REVOKE ALL ON FUNCTION public.register_device_token(text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.register_device_token(text, text, text, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.unregister_device_token(
  p_device_id text DEFAULT NULL,
  p_fcm_token text DEFAULT NULL
) RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_updated integer := 0;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED';
  END IF;

  IF NULLIF(trim(COALESCE(p_device_id, '')), '') IS NULL
     AND NULLIF(trim(COALESCE(p_fcm_token, '')), '') IS NULL THEN
    UPDATE public.device_tokens
    SET is_active = false, last_seen_at = now()
    WHERE user_id = v_uid AND is_active = true;
  ELSE
    UPDATE public.device_tokens
    SET is_active = false, last_seen_at = now()
    WHERE user_id = v_uid
      AND is_active = true
      AND (
        (p_device_id IS NOT NULL AND device_id = trim(p_device_id))
        OR (p_fcm_token IS NOT NULL AND fcm_token = trim(p_fcm_token))
      );
  END IF;

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  RETURN v_updated;
END;
$$;

REVOKE ALL ON FUNCTION public.unregister_device_token(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.unregister_device_token(text, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.claim_pending_push_deliveries(
  p_notification_id uuid DEFAULT NULL,
  p_limit integer DEFAULT 50
) RETURNS TABLE(
  delivery_id uuid,
  notification_id uuid,
  user_id uuid,
  type text,
  category text,
  priority text,
  title_key text,
  body_key text,
  rendered_title text,
  rendered_body text,
  safe_params jsonb,
  related_entity_type text,
  related_entity_id text,
  show_amount_in_push boolean,
  attempts integer,
  tokens jsonb
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 50), 1), 200);
BEGIN
  RETURN QUERY
  WITH due_deliveries AS (
    SELECT d.id, d.notification_id, d.attempts
    FROM public.notification_deliveries d
    WHERE d.channel = 'push'
      AND d.status = 'queued'
      AND d.scheduled_for <= now()
      AND d.attempts < 5
      AND (p_notification_id IS NULL OR d.notification_id = p_notification_id)
    ORDER BY d.scheduled_for ASC
    LIMIT v_limit
    FOR UPDATE OF d SKIP LOCKED
  )
  SELECT
    dd.id AS delivery_id,
    n.id AS notification_id,
    n.user_id,
    n.type,
    n.category,
    n.priority,
    n.title_key,
    n.body_key,
    COALESCE(NULLIF(n.rendered_title, ''), NULLIF(n.title, ''), 'Demo Bank Alert') AS rendered_title,
    COALESCE(NULLIF(n.rendered_body, ''), NULLIF(n.body, ''), 'Open Demo Bank to view details.') AS rendered_body,
    public._sanitize_push_params(
      n.params,
      COALESCE(ns_type.show_amount_in_push, ns_global.show_amount_in_push, false)
    ) AS safe_params,
    n.related_entity_type,
    n.related_entity_id,
    COALESCE(ns_type.show_amount_in_push, ns_global.show_amount_in_push, false) AS show_amount_in_push,
    dd.attempts,
    COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'id', dt.id,
            'device_id', dt.device_id,
            'fcm_token', dt.fcm_token,
            'platform', dt.platform
          )
        )
        FROM public.device_tokens dt
        WHERE dt.user_id = n.user_id
          AND dt.is_active = true
      ),
      '[]'::jsonb
    ) AS tokens
  FROM due_deliveries dd
  JOIN public.notifications n ON n.id = dd.notification_id
  LEFT JOIN public.notification_settings ns_type
    ON ns_type.user_id = n.user_id AND ns_type.type = n.type
  LEFT JOIN public.notification_settings ns_global
    ON ns_global.user_id = n.user_id AND ns_global.type = '__global__';
END;
$$;

REVOKE ALL ON FUNCTION public.claim_pending_push_deliveries(uuid, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_pending_push_deliveries(uuid, integer) TO service_role;

CREATE OR REPLACE FUNCTION public.record_push_delivery_result(
  p_delivery_id uuid,
  p_status text,
  p_error text DEFAULT NULL,
  p_retry_after_seconds integer DEFAULT NULL
) RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_status text := lower(trim(COALESCE(p_status, 'failed')));
BEGIN
  IF v_status NOT IN ('queued', 'sent', 'failed', 'skipped') THEN
    RAISE EXCEPTION 'INVALID_DELIVERY_STATUS: %', v_status;
  END IF;

  UPDATE public.notification_deliveries
  SET
    status = v_status,
    attempts = attempts + 1,
    last_error = left(COALESCE(p_error, ''), 500),
    sent_at = CASE WHEN v_status = 'sent' THEN now() ELSE sent_at END,
    scheduled_for = CASE
      WHEN v_status = 'queued' AND p_retry_after_seconds IS NOT NULL AND p_retry_after_seconds > 0
        THEN now() + make_interval(secs => p_retry_after_seconds)
      ELSE scheduled_for
    END
  WHERE id = p_delivery_id;
END;
$$;

REVOKE ALL ON FUNCTION public.record_push_delivery_result(uuid, text, text, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_push_delivery_result(uuid, text, text, integer) TO service_role;

CREATE OR REPLACE FUNCTION public.deactivate_invalid_fcm_token(
  p_fcm_token text,
  p_reason text DEFAULT 'UNREGISTERED'
) RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_updated integer := 0;
BEGIN
  UPDATE public.device_tokens
  SET is_active = false,
      last_seen_at = now()
  WHERE fcm_token = trim(COALESCE(p_fcm_token, ''))
    AND is_active = true;

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  RETURN v_updated;
END;
$$;

REVOKE ALL ON FUNCTION public.deactivate_invalid_fcm_token(text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.deactivate_invalid_fcm_token(text, text) TO service_role;

-- 3. Ensure EVERY notification insert queues a 'push' delivery row
CREATE OR REPLACE FUNCTION public._trg_ensure_push_delivery_queued()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_push_enabled boolean := true;
BEGIN
  IF NEW.category <> 'security' THEN
    SELECT COALESCE(ns.push_enabled, true)
    INTO v_push_enabled
    FROM public.notification_settings ns
    WHERE ns.user_id = NEW.user_id
      AND ns.type = NEW.type
    LIMIT 1;

    IF NOT FOUND THEN
      v_push_enabled := true;
    END IF;
  END IF;

  INSERT INTO public.notification_deliveries (
    notification_id, channel, status, attempts, scheduled_for
  )
  VALUES (
    NEW.id,
    'push',
    CASE WHEN v_push_enabled THEN 'queued' ELSE 'skipped' END,
    0,
    now()
  )
  ON CONFLICT (notification_id, channel) DO NOTHING;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- Never block notification inserts
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_ensure_push_delivery_queued ON public.notifications;
CREATE TRIGGER trg_ensure_push_delivery_queued
  AFTER INSERT ON public.notifications
  FOR EACH ROW
  EXECUTE FUNCTION public._trg_ensure_push_delivery_queued();

-- 4. Private Push Webhook Config + Auto-Dispatch via pg_net (non-blocking)
DO $$
BEGIN
  CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA extensions;
EXCEPTION WHEN OTHERS THEN
  NULL;
END $$;

CREATE TABLE IF NOT EXISTS public._push_dispatch_config (
  id integer PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  supabase_url text NOT NULL DEFAULT '',
  push_dispatch_secret text NOT NULL DEFAULT '',
  enabled boolean NOT NULL DEFAULT false,
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public._push_dispatch_config ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public._push_dispatch_config FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public._push_dispatch_config TO service_role;

CREATE OR REPLACE FUNCTION public.admin_set_push_webhook_config(
  p_supabase_url text,
  p_push_dispatch_secret text,
  p_enabled boolean DEFAULT true
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  IF current_user <> 'postgres' AND auth.role() <> 'service_role' THEN
    PERFORM public._require_admin_role(ARRAY['super_admin', 'ops_admin']);
  END IF;

  INSERT INTO public._push_dispatch_config (
    id, supabase_url, push_dispatch_secret, enabled, updated_at
  ) VALUES (
    1,
    rtrim(trim(COALESCE(p_supabase_url, '')), '/'),
    trim(COALESCE(p_push_dispatch_secret, '')),
    COALESCE(p_enabled, true),
    now()
  )
  ON CONFLICT (id)
  DO UPDATE SET
    supabase_url = EXCLUDED.supabase_url,
    push_dispatch_secret = EXCLUDED.push_dispatch_secret,
    enabled = EXCLUDED.enabled,
    updated_at = now();

  RETURN jsonb_build_object(
    'ok', true,
    'enabled', COALESCE(p_enabled, true),
    'has_pg_net', EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_net')
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_set_push_webhook_config(text, text, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_set_push_webhook_config(text, text, boolean) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public._trg_dispatch_push_notification()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_cfg record;
  v_has_pg_net boolean;
BEGIN
  IF NEW.channel <> 'push' OR NEW.status <> 'queued' THEN
    RETURN NEW;
  END IF;

  SELECT supabase_url, push_dispatch_secret, enabled
  INTO v_cfg
  FROM public._push_dispatch_config
  WHERE id = 1
  LIMIT 1;

  IF NOT FOUND OR v_cfg.enabled IS NOT TRUE OR COALESCE(v_cfg.supabase_url, '') = '' THEN
    RETURN NEW;
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'net' AND p.proname = 'http_post'
  ) INTO v_has_pg_net;

  IF v_has_pg_net THEN
    PERFORM net.http_post(
      url := rtrim(v_cfg.supabase_url, '/') || '/functions/v1/send_push',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-push-secret', v_cfg.push_dispatch_secret
      ),
      body := jsonb_build_object('notification_id', NEW.notification_id)
    );
  END IF;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- Never roll back financial or admin operations if async HTTP dispatch fails
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_dispatch_push_notification ON public.notification_deliveries;
CREATE TRIGGER trg_dispatch_push_notification
  AFTER INSERT ON public.notification_deliveries
  FOR EACH ROW
  EXECUTE FUNCTION public._trg_dispatch_push_notification();



-- =============================================================================
-- FILE: 00043_customer_add_card_rpc.sql
-- =============================================================================
-- ============================================================================
-- 00043_customer_add_card_rpc.sql
-- Allows authenticated customers to add/issue a card from the mobile app
-- after confirming with their 6-digit PIN.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.customer_issue_card(
  p_card_brand text DEFAULT 'VISA',
  p_card_label text DEFAULT 'Virtual Visa Card',
  p_card_type text DEFAULT 'virtual',
  p_card_last4 text DEFAULT NULL,
  p_spending_limit_usd numeric DEFAULT 2500.00
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_brand text := upper(COALESCE(NULLIF(trim(p_card_brand), ''), 'VISA'));
  v_type text := lower(COALESCE(NULLIF(trim(p_card_type), ''), 'virtual'));
  v_label text := COALESCE(NULLIF(trim(p_card_label), ''), 'Virtual ' || v_brand || ' Card');
  v_last4 text := CASE
    WHEN COALESCE(trim(p_card_last4), '') ~ '^[0-9]{4}$' THEN trim(p_card_last4)
    ELSE lpad((1000 + floor(random() * 9000))::int::text, 4, '0')
  END;
  v_limit numeric := LEAST(GREATEST(COALESCE(p_spending_limit_usd, 2500.00), 100), 10000);
  v_holder text;
  v_account_id uuid;
  v_account_no text;
  v_card_id uuid;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = '42501';
  END IF;

  IF v_brand NOT IN ('VISA', 'MASTERCARD', 'CSS') THEN
    v_brand := 'VISA';
  END IF;
  IF v_type NOT IN ('virtual', 'physical') THEN
    v_type := 'virtual';
  END IF;

  SELECT COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'DEMO USER')
  INTO v_holder
  FROM public.profiles p
  WHERE p.id = v_uid
  LIMIT 1;

  SELECT a.id, COALESCE(to_jsonb(a)->>'account_number', a.account_no)
  INTO v_account_id, v_account_no
  FROM public.accounts a
  WHERE a.user_id = v_uid
    AND COALESCE(a.status, 'active') = 'active'
  ORDER BY COALESCE(a.is_primary, false) DESC, a.created_at ASC
  LIMIT 1;

  INSERT INTO public.bank_cards (
    user_id,
    account_id,
    card_label,
    card_brand,
    card_type,
    card_last4,
    expiry_month,
    expiry_year,
    spending_limit_usd,
    online_payments_enabled,
    international_enabled,
    status,
    frozen_reason
  ) VALUES (
    v_uid,
    v_account_id,
    v_label,
    v_brand,
    v_type,
    v_last4,
    EXTRACT(MONTH FROM now())::smallint,
    (EXTRACT(YEAR FROM now())::int + 4)::smallint,
    v_limit,
    true,
    true,
    'active',
    NULL
  )
  RETURNING id INTO v_card_id;

  PERFORM public._emit_realtime_notification(
    p_user_id := v_uid,
    p_type := 'card_issued',
    p_title := v_brand || ' Card Added',
    p_body := format('Your %s â€¢â€¢â€¢â€¢ %s card has been added successfully.', v_brand, v_last4),
    p_category := 'security',
    p_priority := 'normal',
    p_related_entity_type := 'bank_cards',
    p_related_entity_id := v_card_id::text,
    p_params := jsonb_build_object('card_id', v_card_id, 'card_brand', v_brand, 'card_last4', v_last4)
  );

  RETURN jsonb_build_object(
    'id', v_card_id,
    'account_id', v_account_id,
    'account_no', v_account_no,
    'holder_name', COALESCE(v_holder, 'DEMO USER'),
    'card_label', v_label,
    'card_brand', v_brand,
    'card_type', v_type,
    'card_last4', v_last4,
    'expiry_month', EXTRACT(MONTH FROM now())::int,
    'expiry_year', (EXTRACT(YEAR FROM now())::int + 4),
    'spending_limit_usd', v_limit,
    'online_payments_enabled', true,
    'international_enabled', true,
    'status', 'active',
    'locked_by_admin', false,
    'frozen_reason', NULL
  );
END;
$$;

REVOKE ALL ON FUNCTION public.customer_issue_card(text, text, text, text, numeric) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.customer_issue_card(text, text, text, text, numeric) TO authenticated;



-- ============================================================================
-- 00044_app_releases_delete_and_fix.sql
-- ============================================================================

CREATE OR REPLACE FUNCTION public.admin_delete_app_release(
  p_release_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_row public.app_releases%ROWTYPE;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  DELETE FROM public.app_releases
  WHERE id = p_release_id
  RETURNING * INTO v_row;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'RELEASE_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_admin_id,
    'ADMIN_APP_RELEASE_DELETED',
    'app_releases',
    p_release_id::text,
    jsonb_build_object(
      'version_name', v_row.version_name,
      'build_number', v_row.build_number
    ),
    '{}'::jsonb
  );

  RETURN jsonb_build_object(
    'deleted', true,
    'id', v_row.id,
    'storage_path', v_row.storage_path
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_delete_app_release(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_delete_app_release(uuid) TO authenticated;

-- ============================================================================
-- 00045_devices_registry_and_real_names.sql
-- Ensures public.devices, public.login_events, and device RPCs exist on live
-- Supabase (idempotent & safe without requiring missing optional helpers), and
-- fixes admin_get_user_detail to return real device names, model, OS & status.
-- ============================================================================

-- 1. Devices table (1 active device per user enforced by partial unique index)
CREATE TABLE IF NOT EXISTS public.devices (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  device_id text NOT NULL,
  name text NOT NULL DEFAULT 'Mobile Device',
  platform text NOT NULL DEFAULT 'android'
    CHECK (platform IN ('android', 'ios', 'web', 'macos', 'windows', 'linux')),
  os_version text NOT NULL DEFAULT '',
  app_version text NOT NULL DEFAULT '1.0.0',
  model text NOT NULL DEFAULT '',
  push_token_ref uuid REFERENCES public.device_tokens(id) ON DELETE SET NULL,
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'trusted', 'blocked', 'removed')),
  is_current_active boolean NOT NULL DEFAULT false,
  active_session_nonce text,
  session_revoked_at timestamptz,
  trusted_at timestamptz,
  cooling_off_until timestamptz,
  first_seen_at timestamptz NOT NULL DEFAULT now(),
  last_seen_at timestamptz NOT NULL DEFAULT now(),
  last_ip text,
  last_location text DEFAULT 'Phnom Penh, KH',
  is_rooted_flag boolean NOT NULL DEFAULT false,
  UNIQUE (user_id, device_id)
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_devices_single_active_per_user
  ON public.devices (user_id)
  WHERE is_current_active = true;

CREATE INDEX IF NOT EXISTS idx_devices_user_last_seen
  ON public.devices (user_id, last_seen_at DESC);

ALTER TABLE public.devices ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.devices FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.devices TO authenticated;
GRANT ALL ON public.devices TO service_role;

DROP POLICY IF EXISTS devices_select_own ON public.devices;
CREATE POLICY devices_select_own ON public.devices
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DO $$
BEGIN
  BEGIN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.devices;
  EXCEPTION WHEN duplicate_object THEN
    NULL;
  END;
END;
$$;

-- 2. Immutable login_events table
CREATE TABLE IF NOT EXISTS public.login_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  device_id text,
  device_name text,
  event_type text NOT NULL CHECK (event_type IN (
    'login_success',
    'login_failed',
    'logout',
    'session_kicked_other_device',
    'pin_lockout',
    'pin_reset_otp',
    'password_changed',
    'mfa_enrolled',
    'mfa_disabled',
    'mfa_recovery_used',
    'device_added',
    'device_trusted',
    'device_removed',
    'device_blocked',
    'account_frozen',
    'account_unfrozen'
  )),
  ip_address text,
  coarse_location text DEFAULT 'Phnom Penh, KH',
  user_agent text,
  success boolean NOT NULL DEFAULT true,
  failure_reason text,
  risk_score integer NOT NULL DEFAULT 0 CHECK (risk_score BETWEEN 0 AND 100),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_login_events_user_created
  ON public.login_events (user_id, created_at DESC);

CREATE OR REPLACE FUNCTION public._guard_login_events_immutable()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, extensions
AS $$
BEGIN
  IF current_setting('app.allow_login_events_retention', true) = 'on' THEN
    RETURN OLD;
  END IF;
  RAISE EXCEPTION 'LOGIN_EVENTS_IMMUTABLE: login_events records cannot be modified or deleted.';
END;
$$;

DROP TRIGGER IF EXISTS trg_login_events_immutable ON public.login_events;
CREATE TRIGGER trg_login_events_immutable
  BEFORE UPDATE OR DELETE ON public.login_events
  FOR EACH ROW
  EXECUTE FUNCTION public._guard_login_events_immutable();

ALTER TABLE public.login_events ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.login_events FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.login_events TO authenticated;
GRANT ALL ON public.login_events TO service_role;

DROP POLICY IF EXISTS login_events_select_own ON public.login_events;
CREATE POLICY login_events_select_own ON public.login_events
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

-- 3. RPC: register_device (records real device name/model & enforces single active device)
CREATE OR REPLACE FUNCTION public.register_device(
  p_device_id text,
  p_name text DEFAULT 'Mobile Device',
  p_platform text DEFAULT 'android',
  p_os_version text DEFAULT '',
  p_app_version text DEFAULT '1.0.0',
  p_model text DEFAULT '',
  p_coarse_location text DEFAULT 'Phnom Penh, KH',
  p_is_rooted boolean DEFAULT false
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_dev_id text := trim(COALESCE(p_device_id, ''));
  v_platform text := lower(trim(COALESCE(p_platform, 'android')));
  v_existing public.devices%ROWTYPE;
  v_kicked_count integer := 0;
  v_had_any_device boolean := false;
  v_is_new_device boolean := false;
  v_new_status text;
  v_cooling_until timestamptz;
  v_nonce text;
  v_device public.devices%ROWTYPE;
  v_risk integer := 0;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF v_dev_id = '' THEN
    RAISE EXCEPTION 'INVALID_DEVICE_ID' USING ERRCODE = '22023';
  END IF;

  IF v_platform NOT IN ('android', 'ios', 'web', 'macos', 'windows', 'linux') THEN
    v_platform := 'android';
  END IF;

  PERFORM 1 FROM public.devices WHERE user_id = v_uid FOR UPDATE;

  SELECT EXISTS (
    SELECT 1 FROM public.devices
    WHERE user_id = v_uid AND status IN ('trusted', 'pending')
  ) INTO v_had_any_device;

  SELECT * INTO v_existing
  FROM public.devices
  WHERE user_id = v_uid
    AND device_id = v_dev_id;

  IF FOUND AND v_existing.status = 'blocked' THEN
    INSERT INTO public.login_events (
      user_id, device_id, device_name, event_type, coarse_location,
      success, failure_reason, risk_score
    ) VALUES (
      v_uid, v_dev_id, COALESCE(NULLIF(trim(p_name), ''), NULLIF(trim(p_model), ''), v_existing.name),
      'login_failed', COALESCE(NULLIF(trim(p_coarse_location), ''), 'Phnom Penh, KH'),
      false, 'DEVICE_BLOCKED', 85
    );
    RAISE EXCEPTION 'DEVICE_BLOCKED: This device has been blocked by the account owner.'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.devices
  SET
    is_current_active = false,
    active_session_nonce = NULL,
    session_revoked_at = now()
  WHERE user_id = v_uid
    AND device_id <> v_dev_id
    AND is_current_active = true;

  GET DIAGNOSTICS v_kicked_count = ROW_COUNT;

  IF v_kicked_count > 0 THEN
    UPDATE public.device_tokens
    SET is_active = false,
        last_seen_at = now()
    WHERE user_id = v_uid
      AND device_id <> v_dev_id
      AND is_active = true;

    INSERT INTO public.login_events (
      user_id, device_id, device_name, event_type, coarse_location,
      success, failure_reason, risk_score
    ) VALUES (
      v_uid, v_dev_id, COALESCE(NULLIF(trim(p_name), ''), NULLIF(trim(p_model), ''), 'Mobile Device'),
      'session_kicked_other_device',
      COALESCE(NULLIF(trim(p_coarse_location), ''), 'Phnom Penh, KH'),
      true, NULL, 30
    );
  END IF;

  v_nonce := encode(extensions.gen_random_bytes(24), 'hex');
  v_is_new_device := (NOT FOUND OR v_existing.status = 'removed');

  IF v_is_new_device THEN
    IF NOT v_had_any_device THEN
      v_new_status := 'trusted';
      v_cooling_until := NULL;
    ELSE
      v_new_status := 'pending';
      v_cooling_until := now() + interval '24 hours';
    END IF;
  ELSE
    v_new_status := v_existing.status;
    v_cooling_until := v_existing.cooling_off_until;
  END IF;

  INSERT INTO public.devices (
    user_id, device_id, name, platform, os_version, app_version, model,
    status, is_current_active, active_session_nonce, session_revoked_at,
    trusted_at, cooling_off_until, first_seen_at, last_seen_at,
    last_location, is_rooted_flag
  ) VALUES (
    v_uid,
    v_dev_id,
    COALESCE(NULLIF(trim(p_name), ''), NULLIF(trim(p_model), ''), 'Mobile Device'),
    v_platform,
    COALESCE(trim(p_os_version), ''),
    COALESCE(NULLIF(trim(p_app_version), ''), '1.0.0'),
    COALESCE(trim(p_model), ''),
    v_new_status,
    true,
    v_nonce,
    NULL,
    CASE WHEN v_new_status = 'trusted' THEN now() ELSE NULL END,
    v_cooling_until,
    now(),
    now(),
    COALESCE(NULLIF(trim(p_coarse_location), ''), 'Phnom Penh, KH'),
    COALESCE(p_is_rooted, false)
  )
  ON CONFLICT (user_id, device_id)
  DO UPDATE SET
    name = EXCLUDED.name,
    platform = EXCLUDED.platform,
    os_version = EXCLUDED.os_version,
    app_version = EXCLUDED.app_version,
    model = EXCLUDED.model,
    status = CASE
      WHEN public.devices.status = 'removed' THEN EXCLUDED.status
      ELSE public.devices.status
    END,
    is_current_active = true,
    active_session_nonce = EXCLUDED.active_session_nonce,
    session_revoked_at = NULL,
    last_seen_at = now(),
    last_location = EXCLUDED.last_location,
    is_rooted_flag = EXCLUDED.is_rooted_flag
  RETURNING * INTO v_device;

  v_risk := (CASE WHEN v_is_new_device AND v_had_any_device THEN 45 ELSE 5 END)
    + (CASE WHEN COALESCE(p_is_rooted, false) THEN 25 ELSE 0 END)
    + (CASE WHEN v_kicked_count > 0 THEN 15 ELSE 0 END);
  v_risk := LEAST(v_risk, 100);

  INSERT INTO public.login_events (
    user_id, device_id, device_name, event_type, coarse_location,
    success, risk_score
  ) VALUES (
    v_uid,
    v_dev_id,
    v_device.name,
    CASE WHEN v_is_new_device AND v_had_any_device THEN 'device_added' ELSE 'login_success' END,
    v_device.last_location,
    true,
    v_risk
  );

  IF ((v_is_new_device AND v_had_any_device) OR v_kicked_count > 0) AND EXISTS (
    SELECT 1 FROM pg_proc pr
    JOIN pg_namespace n ON n.oid = pr.pronamespace
    WHERE n.nspname = 'public' AND pr.proname = 'create_notification'
  ) THEN
    EXECUTE $n$
      SELECT public.create_notification(
        p_user_id := $1,
        p_type := 'new_device_login',
        p_title_key := 'notif.new_device_login.title',
        p_body_key := 'notif.new_device_login.body',
        p_params := $2,
        p_priority := 'critical',
        p_dedupe_key := $3,
        p_related_entity_type := 'security',
        p_related_entity_id := $4,
        p_category := 'security'
      )
    $n$ USING
      v_uid,
      jsonb_build_object(
        'device_name', v_device.name,
        'platform', v_device.platform,
        'location', v_device.last_location,
        'kicked_other_devices', v_kicked_count
      ),
      'new_dev:' || v_device.id::text || ':' || to_char(now(), 'YYYYMMDDHH24MI'),
      v_device.id::text;
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'DEVICE_REGISTERED_ACTIVE',
    'devices',
    v_device.id::text,
    jsonb_build_object(
      'device_id', v_dev_id,
      'device_name', v_device.name,
      'model', v_device.model,
      'status', v_device.status,
      'kicked_other_devices', v_kicked_count,
      'is_rooted', v_device.is_rooted_flag
    ),
    '{}'::jsonb
  );

  RETURN jsonb_build_object(
    'device', to_jsonb(v_device),
    'session_nonce', v_nonce,
    'is_new_device', v_is_new_device,
    'requires_trust_verification', (v_device.status = 'pending'),
    'kicked_other_devices', v_kicked_count
  );
END;
$$;

REVOKE ALL ON FUNCTION public.register_device(text, text, text, text, text, text, text, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.register_device(text, text, text, text, text, text, text, boolean) TO authenticated;

-- 4. RPC: verify_active_device_session
CREATE OR REPLACE FUNCTION public.verify_active_device_session(
  p_device_id text,
  p_session_nonce text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_dev public.devices%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('valid', false, 'reason', 'UNAUTHORIZED');
  END IF;

  SELECT * INTO v_dev
  FROM public.devices
  WHERE user_id = v_uid AND device_id = trim(COALESCE(p_device_id, ''));

  IF NOT FOUND THEN
    RETURN jsonb_build_object('valid', false, 'reason', 'DEVICE_NOT_REGISTERED');
  END IF;

  IF v_dev.status = 'blocked' THEN
    RETURN jsonb_build_object('valid', false, 'reason', 'DEVICE_BLOCKED');
  END IF;

  IF v_dev.status = 'removed' THEN
    RETURN jsonb_build_object('valid', false, 'reason', 'DEVICE_REMOVED');
  END IF;

  IF NOT v_dev.is_current_active THEN
    RETURN jsonb_build_object('valid', false, 'reason', 'SIGNED_IN_ON_ANOTHER_DEVICE');
  END IF;

  IF p_session_nonce IS NOT NULL AND v_dev.active_session_nonce IS DISTINCT FROM p_session_nonce THEN
    RETURN jsonb_build_object('valid', false, 'reason', 'SESSION_REPLACED');
  END IF;

  UPDATE public.devices SET last_seen_at = now() WHERE id = v_dev.id;

  RETURN jsonb_build_object(
    'valid', true,
    'status', v_dev.status,
    'cooling_off_until', v_dev.cooling_off_until
  );
END;
$$;

REVOKE ALL ON FUNCTION public.verify_active_device_session(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.verify_active_device_session(text, text) TO authenticated;

-- 5. Read RPCs for mobile app
CREATE OR REPLACE FUNCTION public.get_my_devices()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_rows jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(to_jsonb(d) ORDER BY d.is_current_active DESC, d.last_seen_at DESC), '[]'::jsonb)
  INTO v_rows
  FROM public.devices d
  WHERE d.user_id = v_uid
    AND d.status <> 'removed';

  RETURN v_rows;
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_devices() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_devices() TO authenticated;

CREATE OR REPLACE FUNCTION public.get_my_login_activity(
  p_filter text DEFAULT 'all',
  p_limit integer DEFAULT 40
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_filter text := lower(trim(COALESCE(p_filter, 'all')));
  v_lim integer := LEAST(GREATEST(COALESCE(p_limit, 40), 1), 100);
  v_rows jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(to_jsonb(e) ORDER BY e.created_at DESC), '[]'::jsonb)
  INTO v_rows
  FROM (
    SELECT *
    FROM public.login_events le
    WHERE le.user_id = v_uid
      AND (
        v_filter = 'all'
        OR (v_filter = 'failed' AND le.success = false)
        OR (v_filter = 'alerts' AND (le.risk_score >= 30 OR le.event_type IN ('session_kicked_other_device', 'device_added', 'pin_lockout', 'device_blocked')))
      )
    ORDER BY le.created_at DESC
    LIMIT v_lim
  ) e;

  RETURN v_rows;
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_login_activity(text, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_login_activity(text, integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_last_login_info()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_row public.login_events%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT * INTO v_row
  FROM public.login_events
  WHERE user_id = v_uid
    AND success = true
    AND event_type IN ('login_success', 'device_added')
  ORDER BY created_at DESC
  OFFSET 1
  LIMIT 1;

  IF NOT FOUND THEN
    SELECT * INTO v_row
    FROM public.login_events
    WHERE user_id = v_uid
      AND success = true
    ORDER BY created_at DESC
    LIMIT 1;
  END IF;

  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  RETURN to_jsonb(v_row);
END;
$$;

REVOKE ALL ON FUNCTION public.get_last_login_info() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_last_login_info() TO authenticated;

CREATE OR REPLACE FUNCTION public.record_login_event(
  p_device_id text DEFAULT NULL,
  p_device_name text DEFAULT NULL,
  p_event_type text DEFAULT 'login_success',
  p_coarse_location text DEFAULT 'Phnom Penh, KH',
  p_success boolean DEFAULT true,
  p_failure_reason text DEFAULT NULL,
  p_user_agent text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_row public.login_events%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.login_events (
    user_id, device_id, device_name, event_type, coarse_location,
    user_agent, success, failure_reason, risk_score
  ) VALUES (
    v_uid,
    NULLIF(trim(COALESCE(p_device_id, '')), ''),
    COALESCE(NULLIF(trim(COALESCE(p_device_name, '')), ''), 'Mobile Device'),
    p_event_type,
    COALESCE(NULLIF(trim(COALESCE(p_coarse_location, '')), ''), 'Phnom Penh, KH'),
    p_user_agent,
    COALESCE(p_success, true),
    p_failure_reason,
    CASE WHEN COALESCE(p_success, true) = false THEN 40 ELSE 5 END
  )
  RETURNING * INTO v_row;

  RETURN to_jsonb(v_row);
END;
$$;

REVOKE ALL ON FUNCTION public.record_login_event(text, text, text, text, boolean, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_login_event(text, text, text, text, boolean, text, text) TO authenticated;

-- 6. Fix admin_get_user_detail so devices query uses last_seen_at & exposes real device names
CREATE OR REPLACE FUNCTION public.admin_get_user_detail(p_user_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_prof record;
  v_auth record;
  v_sec public.user_security%ROWTYPE;
  v_kyc jsonb := jsonb_build_object('level', 0, 'status', 'not_started', 'risk_rating', 'low');
  v_accounts jsonb := '[]'::jsonb;
  v_devices jsonb := '[]'::jsonb;
  v_login_events jsonb := '[]'::jsonb;
  v_transfers jsonb := '[]'::jsonb;
  v_audit_logs jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT
    p.id,
    p.full_name,
    to_jsonb(p)->>'display_name' AS display_name,
    COALESCE(NULLIF(to_jsonb(p)->>'phone_e164', ''), p.phone) AS phone,
    p.role,
    COALESCE(to_jsonb(p)->>'language', 'km') AS language,
    to_jsonb(p)->>'customer_id' AS customer_id,
    p.created_at
  INTO v_prof
  FROM public.profiles p
  WHERE p.id = p_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'USER_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  SELECT email, email_confirmed_at, last_sign_in_at
  INTO v_auth
  FROM auth.users
  WHERE id = p_user_id;

  PERFORM public._ensure_user_security(p_user_id);
  SELECT * INTO v_sec FROM public.user_security WHERE user_id = p_user_id;

  IF to_regclass('public.kyc_profiles') IS NOT NULL THEN
    EXECUTE $q$
      SELECT COALESCE(
        (SELECT jsonb_build_object(
          'level', k.level,
          'status', k.status,
          'risk_rating', k.risk_rating,
          'document_type', k.document_type,
          'submitted_at', k.submitted_at,
          'reviewed_at', k.reviewed_at
        )
        FROM public.kyc_profiles k WHERE k.user_id = $1),
        '{"level":0,"status":"not_started","risk_rating":"low"}'::jsonb
      )
    $q$ INTO v_kyc USING p_user_id;
  END IF;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', a.id,
    'account_no', COALESCE(to_jsonb(a)->>'account_number', a.account_no),
    'currency', a.currency,
    'type', COALESCE(to_jsonb(a)->>'type', 'savings'),
    'nickname', to_jsonb(a)->>'nickname',
    'balance', a.balance,
    'status', COALESCE(a.status, 'active'),
    'is_primary', COALESCE((to_jsonb(a)->>'is_primary')::boolean, false),
    'created_at', a.created_at
  ) ORDER BY a.created_at ASC), '[]'::jsonb)
  INTO v_accounts
  FROM public.accounts a
  WHERE a.user_id = p_user_id;

  IF to_regclass('public.devices') IS NOT NULL THEN
    EXECUTE $d$
      SELECT COALESCE(jsonb_agg(jsonb_build_object(
        'id', d.id,
        'device_id', d.device_id,
        'device_name', COALESCE(NULLIF(d.name, ''), NULLIF(d.model, ''), d.platform, 'Mobile Device'),
        'name', d.name,
        'model', d.model,
        'platform', d.platform,
        'os_version', d.os_version,
        'app_version', d.app_version,
        'status', d.status,
        'is_active', d.is_current_active,
        'is_current_active', d.is_current_active,
        'is_trusted', (d.status = 'trusted'),
        'last_active_at', d.last_seen_at,
        'last_seen_at', d.last_seen_at,
        'last_location', d.last_location
      ) ORDER BY d.is_current_active DESC, d.last_seen_at DESC), '[]'::jsonb)
      FROM public.devices d
      WHERE d.user_id = $1
    $d$ INTO v_devices USING p_user_id;
  END IF;

  IF to_regclass('public.login_events') IS NOT NULL THEN
    EXECUTE $l$
      SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb)
      FROM (
        SELECT jsonb_build_object(
          'id', le.id,
          'event_type', le.event_type,
          'device_id', le.device_id,
          'device_name', le.device_name,
          'ip_address', le.ip_address,
          'coarse_location', le.coarse_location,
          'success', le.success,
          'created_at', le.created_at
        ) AS row_obj
        FROM public.login_events le
        WHERE le.user_id = $1
        ORDER BY le.created_at DESC
        LIMIT 10
      ) s
    $l$ INTO v_login_events USING p_user_id;
  END IF;

  IF to_regclass('public.transfers') IS NOT NULL THEN
    EXECUTE $t$
      SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb)
      FROM (
        SELECT jsonb_build_object(
          'id', t.id,
          'recipient_name', COALESCE(to_jsonb(t)->>'recipient_name', to_jsonb(t)->>'to_name', '-'),
          'to_account', COALESCE(to_jsonb(t)->>'to_account_no', to_jsonb(t)->>'to_account_number', '-'),
          'transfer_type', COALESCE(to_jsonb(t)->>'transfer_type', to_jsonb(t)->>'type', 'internal'),
          'amount_minor', t.amount_minor,
          'currency', t.currency,
          'status', t.status,
          'note', t.note,
          'created_at', t.created_at
        ) AS row_obj
        FROM public.transfers t
        WHERE t.user_id = $1
        ORDER BY t.created_at DESC
        LIMIT 10
      ) s
    $t$ INTO v_transfers USING p_user_id;
  END IF;

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb)
  INTO v_audit_logs
  FROM (
    SELECT jsonb_build_object(
      'id', al.id,
      'action', al.action,
      'entity_type', al.entity_type,
      'details', COALESCE(al.details, al.metadata, '{}'::jsonb),
      'created_at', al.created_at
    ) AS row_obj
    FROM public.audit_logs al
    WHERE al.user_id = p_user_id
    ORDER BY al.created_at DESC
    LIMIT 15
  ) sub;

  RETURN jsonb_build_object(
    'profile', jsonb_build_object(
      'id', v_prof.id,
      'email', v_auth.email,
      'full_name', v_prof.full_name,
      'display_name', v_prof.display_name,
      'phone', v_prof.phone,
      'role', v_prof.role,
      'language', v_prof.language,
      'customer_id', v_prof.customer_id,
      'created_at', v_prof.created_at,
      'email_confirmed_at', v_auth.email_confirmed_at,
      'last_sign_in_at', v_auth.last_sign_in_at
    ),
    'security', jsonb_build_object(
      'account_status', v_sec.account_status,
      'frozen_at', v_sec.frozen_at,
      'frozen_reason', v_sec.frozen_reason,
      'frozen_by', v_sec.frozen_by,
      'pin_set', (v_sec.pin_hash IS NOT NULL),
      'pin_attempts', v_sec.pin_attempts,
      'pin_lockout_level', v_sec.pin_lockout_level,
      'pin_locked_until', v_sec.pin_locked_until,
      'biometric_enabled', v_sec.biometric_enabled,
      'mfa_enabled', v_sec.mfa_enabled,
      'security_level', v_sec.security_level,
      'risk_score', v_sec.risk_score,
      'fraud_flags_count', v_sec.fraud_flags_count
    ),
    'kyc', v_kyc,
    'accounts', v_accounts,
    'devices', v_devices,
    'login_events', v_login_events,
    'recent_transfers', v_transfers,
    'audit_logs', v_audit_logs
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_get_user_detail(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_get_user_detail(uuid) TO authenticated;


-- ============================================================================
-- 00046_transfer_internal_double_entry_fix.sql
-- Ensures atomic double-entry accounting on internal transfers:
--   1. Backfills out-of-sync balance_minor / available_balance_minor / account_number
--      and ensures transactions schema & constraints support transfer_in/transfer_out.
--   2. Publishes accounts, transactions & transfers to supabase_realtime.
--   3. Deducts balance_minor, available_balance_minor & balance from Account 1.
--   4. Credits balance_minor, available_balance_minor & balance to Account 2.
--   5. Inserts BOTH `transfer_out` (Sender) and `transfer_in` (Recipient)
--      immutable transaction rows into public.transactions.
--   6. Notifies Recipient via create_notification if transaction-alert trigger is absent.
-- ============================================================================

-- A. Ensure required columns exist & repair any out-of-sync accounts rows
ALTER TABLE public.accounts
  ADD COLUMN IF NOT EXISTS account_number text,
  ADD COLUMN IF NOT EXISTS nickname text,
  ADD COLUMN IF NOT EXISTS type text DEFAULT 'savings',
  ADD COLUMN IF NOT EXISTS balance_minor bigint NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS available_balance_minor bigint NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS status text DEFAULT 'active',
  ADD COLUMN IF NOT EXISTS is_primary boolean NOT NULL DEFAULT false;

UPDATE public.accounts
SET account_number = account_no
WHERE account_number IS NULL AND account_no IS NOT NULL;

UPDATE public.accounts
SET account_no = account_number
WHERE account_no IS NULL AND account_number IS NOT NULL;

-- Sync balance_minor whenever an older migration updated `balance` without `balance_minor`
-- or when both were updated out of order.
UPDATE public.accounts
SET balance_minor = round(COALESCE(balance, 0) * 100)::bigint
WHERE balance_minor = 0 AND COALESCE(balance, 0) > 0;

UPDATE public.accounts
SET available_balance_minor = balance_minor
WHERE available_balance_minor IS NULL
   OR (available_balance_minor = 0 AND balance_minor > 0);

UPDATE public.accounts
SET balance = (balance_minor::numeric / 100.0)
WHERE balance_minor IS NOT NULL
  AND balance IS DISTINCT FROM (balance_minor::numeric / 100.0);

-- B. Ensure public.transactions has double-entry columns & type constraint
ALTER TABLE public.transactions
  ADD COLUMN IF NOT EXISTS account_id uuid REFERENCES public.accounts(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS amount_minor bigint,
  ADD COLUMN IF NOT EXISTS counterparty_name text,
  ADD COLUMN IF NOT EXISTS counterparty_account text,
  ADD COLUMN IF NOT EXISTS reference text,
  ADD COLUMN IF NOT EXISTS balance_after_minor bigint;

ALTER TABLE public.transactions
  DROP CONSTRAINT IF EXISTS transactions_type_check;

ALTER TABLE public.transactions
  ADD CONSTRAINT transactions_type_check
  CHECK (type IN (
    'deposit', 'withdraw', 'transfer_in', 'transfer_out',
    'payment', 'qr_payment', 'top_up', 'interest', 'transfer'
  ));

-- C. Ensure Realtime broadcasts balance & ledger changes to Recipient immediately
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
      ALTER PUBLICATION supabase_realtime ADD TABLE public.transfers;
    EXCEPTION WHEN duplicate_object THEN NULL;
    END;
  END IF;
END
$$;

-- D. Hardened atomic transfer_internal RPC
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
  v_from_owner_name text;
  v_from_cur_minor bigint;
  v_from_avail_minor bigint;
  v_to_cur_minor bigint;
  v_to_avail_minor bigint;
  v_new_from_minor bigint;
  v_new_from_avail_minor bigint;
  v_new_to_minor bigint;
  v_new_to_avail_minor bigint;
  v_from_no text;
  v_to_no text;
  v_ref text;
  v_formatted_amount text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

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

  IF p_amount_minor IS NULL OR p_amount_minor <= 0 THEN
    RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = '22023';
  END IF;
  v_amount := (p_amount_minor::numeric / 100.0);

  v_clean_to_no := regexp_replace(COALESCE(p_to_account_no, ''), '\s+', '', 'g');
  IF v_clean_to_no = '' THEN
    RAISE EXCEPTION 'INVALID_ACCOUNT' USING ERRCODE = '22023';
  END IF;

  -- Lock source account
  SELECT * INTO v_from_acc
  FROM public.accounts
  WHERE id = p_from_account_id
    AND user_id = v_uid
  FOR UPDATE;

  IF v_from_acc.id IS NULL THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;
  IF COALESCE(v_from_acc.status, 'active') <> 'active' THEN
    RAISE EXCEPTION 'ACCOUNT_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  v_from_cur_minor := CASE
    WHEN COALESCE(v_from_acc.balance_minor, 0) = 0 AND COALESCE(v_from_acc.balance, 0) > 0
      THEN round(v_from_acc.balance * 100)::bigint
    ELSE COALESCE(v_from_acc.balance_minor, 0)
  END;
  v_from_avail_minor := CASE
    WHEN v_from_acc.available_balance_minor IS NULL
      OR (v_from_acc.available_balance_minor = 0 AND v_from_cur_minor > 0)
      THEN v_from_cur_minor
    ELSE v_from_acc.available_balance_minor
  END;

  IF v_from_avail_minor < p_amount_minor THEN
    RAISE EXCEPTION 'INSUFFICIENT_FUNDS' USING ERRCODE = 'P0001';
  END IF;

  -- Lock destination account (match either account_no or account_number)
  SELECT * INTO v_to_acc
  FROM public.accounts
  WHERE account_no = v_clean_to_no
     OR account_number = v_clean_to_no
  FOR UPDATE;

  IF v_to_acc.id IS NULL THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;
  IF v_to_acc.id = v_from_acc.id THEN
    RAISE EXCEPTION 'SAME_ACCOUNT' USING ERRCODE = 'P0001';
  END IF;
  IF COALESCE(v_to_acc.status, 'active') <> 'active' THEN
    RAISE EXCEPTION 'RECIPIENT_FROZEN' USING ERRCODE = 'P0001';
  END IF;
  IF v_from_acc.currency <> v_to_acc.currency THEN
    RAISE EXCEPTION 'CURRENCY_MISMATCH' USING ERRCODE = 'P0001';
  END IF;

  -- Enforce daily and per-transaction limits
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

  -- Optional KYC tier limit check if deployed
  IF EXISTS (
    SELECT 1 FROM pg_proc pr
    JOIN pg_namespace n ON n.oid = pr.pronamespace
    WHERE n.nspname = 'public' AND pr.proname = 'check_kyc_transfer_limit'
  ) THEN
    PERFORM public.check_kyc_transfer_limit(v_uid, p_amount_minor, v_from_acc.currency);
  END IF;

  SELECT full_name INTO v_from_owner_name FROM public.profiles WHERE id = v_uid;
  SELECT full_name INTO v_to_owner_name FROM public.profiles WHERE id = v_to_acc.user_id;

  v_from_no := COALESCE(v_from_acc.account_no, v_from_acc.account_number);
  v_to_no := COALESCE(v_to_acc.account_no, v_to_acc.account_number, v_clean_to_no);

  -- Compute defensive minor balances so un-backfilled recipient balances are preserved
  v_to_cur_minor := CASE
    WHEN COALESCE(v_to_acc.balance_minor, 0) = 0 AND COALESCE(v_to_acc.balance, 0) > 0
      THEN round(v_to_acc.balance * 100)::bigint
    ELSE COALESCE(v_to_acc.balance_minor, 0)
  END;
  v_to_avail_minor := CASE
    WHEN v_to_acc.available_balance_minor IS NULL
      OR (v_to_acc.available_balance_minor = 0 AND v_to_cur_minor > 0)
      THEN v_to_cur_minor
    ELSE v_to_acc.available_balance_minor
  END;

  v_new_from_minor := v_from_cur_minor - p_amount_minor;
  v_new_from_avail_minor := GREATEST(0, v_from_avail_minor - p_amount_minor);
  v_new_to_minor := v_to_cur_minor + p_amount_minor;
  v_new_to_avail_minor := v_to_avail_minor + p_amount_minor;

  -- Atomic debit on Account 1 & credit on Account 2
  UPDATE public.accounts
  SET balance_minor = v_new_from_minor,
      available_balance_minor = v_new_from_avail_minor,
      balance = (v_new_from_minor::numeric / 100.0)
  WHERE id = v_from_acc.id;

  UPDATE public.accounts
  SET balance_minor = v_new_to_minor,
      available_balance_minor = v_new_to_avail_minor,
      balance = (v_new_to_minor::numeric / 100.0)
  WHERE id = v_to_acc.id;

  INSERT INTO public.transfers (
    user_id, from_account_id, type, to_account_number, to_bank_code, to_name,
    amount_minor, fee_minor, currency, note, status, idempotency_key
  ) VALUES (
    v_uid, v_from_acc.id, 'internal', v_to_no, 'DEMO',
    COALESCE(v_to_owner_name, v_to_no),
    p_amount_minor, 0, v_from_acc.currency, p_note, 'success', p_idempotency_key
  ) RETURNING id INTO v_transfer_id;

  v_ref := 'TRF-' || upper(substring(v_transfer_id::text, 1, 8));

  -- Sender debit ledger row
  INSERT INTO public.transactions (
    account_id, from_account, to_account, amount, amount_minor, currency,
    type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
  ) VALUES (
    v_from_acc.id, v_from_acc.id, v_to_acc.id, v_amount, p_amount_minor, v_from_acc.currency,
    'transfer_out', 'success', COALESCE(v_to_owner_name, v_to_no), v_to_no,
    v_ref, p_note, v_new_from_minor
  );

  -- Recipient credit ledger row
  INSERT INTO public.transactions (
    account_id, from_account, to_account, amount, amount_minor, currency,
    type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
  ) VALUES (
    v_to_acc.id, v_from_acc.id, v_to_acc.id, v_amount, p_amount_minor, v_to_acc.currency,
    'transfer_in', 'success', COALESCE(v_from_owner_name, v_from_no),
    v_from_no, v_ref, p_note, v_new_to_minor
  );

  -- Notify recipient manually ONLY if 00020 transaction alert trigger is not installed
  IF v_to_acc.user_id IS DISTINCT FROM v_uid
     AND NOT EXISTS (
       SELECT 1 FROM pg_proc pr
       JOIN pg_namespace n ON n.oid = pr.pronamespace
       WHERE n.nspname = 'public' AND pr.proname = '_emit_transaction_notification'
     )
     AND EXISTS (
       SELECT 1 FROM pg_proc pr
       JOIN pg_namespace n ON n.oid = pr.pronamespace
       WHERE n.nspname = 'public' AND pr.proname = 'create_notification'
     ) THEN
    v_formatted_amount := CASE
      WHEN v_from_acc.currency = 'KHR' THEN to_char(v_amount, 'FM999,999,999,990') || ' áŸ›'
      ELSE '$' || to_char(v_amount, 'FM999,999,990.00')
    END;

    EXECUTE $n$
      SELECT public.create_notification(
        p_user_id := $1,
        p_type := 'money_received',
        p_title_key := 'notif.money_received.title',
        p_body_key := 'notif.money_received.body',
        p_params := $2,
        p_priority := 'high',
        p_dedupe_key := $3,
        p_related_entity_type := 'transfer',
        p_related_entity_id := $4,
        p_category := 'transaction',
        p_rendered_title := 'áž”áž¶áž“áž‘áž‘áž½áž›áž”áŸ’ážšáž¶áž€áŸ‹ ' || $5,
        p_rendered_body := 'áž‚ážŽáž“áž¸ážšáž”ážŸáŸ‹áž¢áŸ’áž“áž€áž”áž¶áž“áž‘áž‘áž½áž›áž”áŸ’ážšáž¶áž€áŸ‹ ' || $5 || ' áž–áž¸ ' || $6 || 'áŸ”'
      )
    $n$ USING
      v_to_acc.user_id,
      jsonb_build_object(
        'amount', v_formatted_amount,
        'sender_name', COALESCE(v_from_owner_name, v_from_no),
        'account_no', v_to_no
      ),
      'tx_in:' || v_transfer_id::text,
      v_transfer_id::text,
      v_formatted_amount,
      COALESCE(v_from_owner_name, v_from_no);
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'TRANSFER_INTERNAL',
    'transfers',
    v_transfer_id::text,
    jsonb_build_object(
      'from_account', v_from_no,
      'to_account', v_to_no,
      'amount_minor', p_amount_minor,
      'currency', v_from_acc.currency,
      'from_balance_after_minor', v_new_from_minor,
      'to_balance_after_minor', v_new_to_minor,
      'idempotency_key', p_idempotency_key
    ),
    jsonb_build_object('transfer_id', v_transfer_id)
  );

  RETURN v_transfer_id;
END;
$$;

REVOKE ALL ON FUNCTION public.transfer_internal(uuid, text, bigint, text, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.transfer_internal(uuid, text, bigint, text, uuid) TO authenticated;

-- ============================================================================
-- 00047_bill_payment_inquiry_and_sync.sql
-- Ensures `pay_bill_or_topup` RPC exists and atomically updates:
--   1. balance_minor, available_balance_minor & balance on public.accounts
--   2. Inserts `payment` or `top_up` immutable ledger row in public.transactions
--   3. Records audit_logs entry
-- ============================================================================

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
  v_uid uuid := auth.uid();
  v_acc public.accounts%ROWTYPE;
  v_amount_minor bigint;
  v_cur_minor bigint;
  v_cur_avail_minor bigint;
  v_new_minor bigint;
  v_new_avail_minor bigint;
  v_tx_type text;
  v_tx_id uuid;
  v_now timestamptz := now();
  v_ref text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_amount IS NULL OR p_amount <= 0 THEN
    RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = '22023';
  END IF;

  PERFORM public.verify_pin(p_pin);

  SELECT * INTO v_acc
  FROM public.accounts
  WHERE id = p_from_account
    AND user_id = v_uid
  FOR UPDATE;

  IF v_acc.id IS NULL THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;
  IF COALESCE(v_acc.status, 'active') <> 'active' THEN
    RAISE EXCEPTION 'ACCOUNT_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  v_amount_minor := round(p_amount * 100)::bigint;
  v_cur_minor := CASE
    WHEN COALESCE(v_acc.balance_minor, 0) = 0 AND COALESCE(v_acc.balance, 0) > 0
      THEN round(v_acc.balance * 100)::bigint
    ELSE COALESCE(v_acc.balance_minor, 0)
  END;
  v_cur_avail_minor := CASE
    WHEN v_acc.available_balance_minor IS NULL
      OR (v_acc.available_balance_minor = 0 AND v_cur_minor > 0)
      THEN v_cur_minor
    ELSE v_acc.available_balance_minor
  END;

  IF v_cur_avail_minor < v_amount_minor THEN
    RAISE EXCEPTION 'INSUFFICIENT_FUNDS' USING ERRCODE = 'P0001';
  END IF;

  v_new_minor := v_cur_minor - v_amount_minor;
  v_new_avail_minor := GREATEST(0, v_cur_avail_minor - v_amount_minor);

  UPDATE public.accounts
  SET balance_minor = v_new_minor,
      available_balance_minor = v_new_avail_minor,
      balance = (v_new_minor::numeric / 100.0)
  WHERE id = v_acc.id;

  v_tx_type := CASE
    WHEN lower(COALESCE(p_type, '')) IN ('top_up', 'topup') THEN 'top_up'
    ELSE 'payment'
  END;
  v_ref := 'PAY-' || upper(substring(gen_random_uuid()::text, 1, 8));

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
    balance_after_minor
  ) VALUES (
    v_acc.id,
    v_acc.id,
    NULL,
    (v_amount_minor::numeric / 100.0),
    v_amount_minor,
    v_acc.currency,
    v_tx_type,
    'success',
    COALESCE(NULLIF(trim(p_biller), ''), 'Utility Biller'),
    NULLIF(trim(p_reference), ''),
    v_ref,
    COALESCE(NULLIF(trim(p_biller), ''), 'Bill') || ': ' || COALESCE(trim(p_reference), ''),
    v_new_minor
  ) RETURNING id INTO v_tx_id;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    upper(v_tx_type),
    'transactions',
    v_tx_id::text,
    jsonb_build_object(
      'account_id', v_acc.id,
      'biller', p_biller,
      'reference', p_reference,
      'amount_minor', v_amount_minor,
      'currency', v_acc.currency
    ),
    jsonb_build_object('transaction_id', v_tx_id)
  );

  RETURN jsonb_build_object(
    'transaction_id', v_tx_id::text,
    'reference', v_ref,
    'timestamp', v_now
  );
END;
$$;

REVOKE ALL ON FUNCTION public.pay_bill_or_topup(uuid, numeric, text, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.pay_bill_or_topup(uuid, numeric, text, text, text, text) TO authenticated;

-- ============================================================================
-- 00048_interbank_mybank_gateway.sql
-- Bi-directional Interbank Bridge between DEMOBANK (Supabase) & MYBANK (Firebase)
--   1. Adds `khqr_gui` and `gateway_url` to public.banks & seeds DEMOBANK + MYBANK.
--   2. Creates `public.interbank_idempotency` for exactly-once cross-bank credit/debit.
--   3. Exposes service-role RPCs for the `interbank_gateway` Edge Function:
--        - interbank_inbound_lookup
--        - interbank_inbound_credit
--        - interbank_outbound_prepare
--        - interbank_outbound_finalize
--        - interbank_outbound_refund
-- ============================================================================

-- 1. Extend public.banks with KHQR GUI and Partner Gateway URL
ALTER TABLE public.banks
  ADD COLUMN IF NOT EXISTS khqr_gui text,
  ADD COLUMN IF NOT EXISTS gateway_url text;

UPDATE public.banks
SET khqr_gui = 'demobank@khqr',
    gateway_url = 'https://rxlluffdibfoclobmsne.supabase.co/functions/v1/interbank_gateway'
WHERE code = 'DEMO';

INSERT INTO public.banks (code, name_km, name_en, khqr_gui, gateway_url, is_active)
VALUES
  (
    'DEMOBANK',
    'áž’áž“áž¶áž‚áž¶ážšážŸáž¶áž€áž›áŸ’áž”áž„ (Demo Bank)',
    'Demo Bank',
    'demobank@khqr',
    'https://rxlluffdibfoclobmsne.supabase.co/functions/v1/interbank_gateway',
    true
  ),
  (
    'MYBANK',
    'áž’áž“áž¶áž‚áž¶ážš áž˜áŸ‰áž¶áž™ áž”áŸŠáŸ‚áž„ (My Bank)',
    'My Bank',
    'mybank@khqr',
    'firestore://my-bank-app-600ec',
    true
  )
ON CONFLICT (code) DO UPDATE
SET name_km = EXCLUDED.name_km,
    name_en = EXCLUDED.name_en,
    khqr_gui = EXCLUDED.khqr_gui,
    gateway_url = COALESCE(NULLIF(public.banks.gateway_url, ''), EXCLUDED.gateway_url),
    is_active = true;

-- 2. Interbank idempotency & saga ledger
CREATE TABLE IF NOT EXISTS public.interbank_idempotency (
  idempotency_key text PRIMARY KEY,
  direction text NOT NULL CHECK (direction IN ('inbound', 'outbound')),
  from_bank_code text NOT NULL,
  to_bank_code text NOT NULL,
  transfer_id uuid REFERENCES public.transfers(id),
  transaction_id uuid REFERENCES public.transactions(id),
  status text NOT NULL CHECK (status IN ('pending', 'success', 'failed')) DEFAULT 'pending',
  amount_minor bigint NOT NULL CHECK (amount_minor > 0),
  currency text NOT NULL CHECK (currency IN ('USD', 'KHR')),
  response_json jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.interbank_idempotency ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.interbank_idempotency FROM anon, authenticated;

-- 3. Inbound lookup RPC (called by service_role Edge Function)
CREATE OR REPLACE FUNCTION public.interbank_inbound_lookup(
  p_account_no text,
  p_currency text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_clean_no text := regexp_replace(COALESCE(p_account_no, ''), '\s+', '', 'g');
  v_acc public.accounts%ROWTYPE;
  v_owner_name text;
BEGIN
  IF v_clean_no !~ '^[0-9]{8,10}$' THEN
    RETURN jsonb_build_object(
      'exists', false,
      'http_status', 404,
      'error', 'ACCOUNT_NOT_FOUND'
    );
  END IF;

  SELECT * INTO v_acc
  FROM public.accounts
  WHERE (account_no = v_clean_no OR account_number = v_clean_no)
    AND COALESCE(status, 'active') = 'active'
  LIMIT 1;

  IF v_acc.id IS NULL THEN
    RETURN jsonb_build_object(
      'exists', false,
      'http_status', 404,
      'error', 'ACCOUNT_NOT_FOUND'
    );
  END IF;

  IF p_currency IS NOT NULL AND trim(p_currency) <> '' AND upper(trim(p_currency)) <> v_acc.currency THEN
    RETURN jsonb_build_object(
      'exists', false,
      'http_status', 400,
      'error', 'CURRENCY_MISMATCH'
    );
  END IF;

  SELECT COALESCE(NULLIF(trim(full_name), ''), 'Demo Bank Customer')
  INTO v_owner_name
  FROM public.profiles
  WHERE id = v_acc.user_id;

  RETURN jsonb_build_object(
    'exists', true,
    'http_status', 200,
    'bankCode', 'DEMOBANK',
    'accountNo', COALESCE(v_acc.account_no, v_acc.account_number),
    'ownerName', v_owner_name,
    'currency', v_acc.currency
  );
END;
$$;

-- 4. Inbound atomic & idempotent credit RPC (MYBANK -> DEMOBANK)
CREATE OR REPLACE FUNCTION public.interbank_inbound_credit(
  p_idempotency_key text,
  p_from_bank_code text,
  p_from_account_no text,
  p_from_owner_name text,
  p_to_account_no text,
  p_amount_minor bigint,
  p_currency text,
  p_note text DEFAULT NULL,
  p_reference text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_key text := trim(COALESCE(p_idempotency_key, ''));
  v_clean_to text := regexp_replace(COALESCE(p_to_account_no, ''), '\s+', '', 'g');
  v_curr text := upper(trim(COALESCE(p_currency, '')));
  v_from_bank text := upper(trim(COALESCE(p_from_bank_code, 'MYBANK')));
  v_existing public.interbank_idempotency%ROWTYPE;
  v_to_acc public.accounts%ROWTYPE;
  v_to_owner_name text;
  v_cur_minor bigint;
  v_cur_avail bigint;
  v_new_minor bigint;
  v_new_avail bigint;
  v_amount numeric(18,2);
  v_tx_id uuid;
  v_ref text;
  v_formatted_amount text;
  v_resp jsonb;
BEGIN
  IF v_key = '' THEN
    RETURN jsonb_build_object('status', 'failed', 'http_status', 400, 'error', 'IDEMPOTENCY_KEY_REQUIRED');
  END IF;
  IF p_amount_minor IS NULL OR p_amount_minor <= 0 THEN
    RETURN jsonb_build_object('status', 'failed', 'http_status', 400, 'error', 'INVALID_AMOUNT');
  END IF;
  IF v_curr NOT IN ('USD', 'KHR') THEN
    RETURN jsonb_build_object('status', 'failed', 'http_status', 400, 'error', 'UNSUPPORTED_CURRENCY');
  END IF;

  -- Exactly-once idempotency lock check
  SELECT * INTO v_existing
  FROM public.interbank_idempotency
  WHERE idempotency_key = v_key
  FOR UPDATE;

  IF v_existing.idempotency_key IS NOT NULL AND v_existing.status = 'success' THEN
    RETURN v_existing.response_json || jsonb_build_object('duplicate', true, 'http_status', 200);
  END IF;

  SELECT * INTO v_to_acc
  FROM public.accounts
  WHERE account_no = v_clean_to OR account_number = v_clean_to
  FOR UPDATE;

  IF v_to_acc.id IS NULL THEN
    RETURN jsonb_build_object('status', 'failed', 'http_status', 404, 'error', 'ACCOUNT_NOT_FOUND');
  END IF;
  IF COALESCE(v_to_acc.status, 'active') <> 'active' THEN
    RETURN jsonb_build_object('status', 'failed', 'http_status', 400, 'error', 'RECIPIENT_FROZEN');
  END IF;
  IF v_to_acc.currency <> v_curr THEN
    RETURN jsonb_build_object('status', 'failed', 'http_status', 400, 'error', 'CURRENCY_MISMATCH');
  END IF;

  v_cur_minor := CASE
    WHEN COALESCE(v_to_acc.balance_minor, 0) = 0 AND COALESCE(v_to_acc.balance, 0) > 0
      THEN round(v_to_acc.balance * 100)::bigint
    ELSE COALESCE(v_to_acc.balance_minor, 0)
  END;
  v_cur_avail := CASE
    WHEN v_to_acc.available_balance_minor IS NULL
      OR (v_to_acc.available_balance_minor = 0 AND v_cur_minor > 0)
      THEN v_cur_minor
    ELSE v_to_acc.available_balance_minor
  END;

  v_new_minor := v_cur_minor + p_amount_minor;
  v_new_avail := v_cur_avail + p_amount_minor;
  v_amount := (p_amount_minor::numeric / 100.0);

  UPDATE public.accounts
  SET balance_minor = v_new_minor,
      available_balance_minor = v_new_avail,
      balance = (v_new_minor::numeric / 100.0)
  WHERE id = v_to_acc.id;

  SELECT COALESCE(NULLIF(trim(full_name), ''), 'Demo Bank Customer')
  INTO v_to_owner_name
  FROM public.profiles
  WHERE id = v_to_acc.user_id;

  v_ref := COALESCE(NULLIF(trim(p_reference), ''), 'IBK-' || upper(substring(gen_random_uuid()::text, 1, 8)));

  INSERT INTO public.transactions (
    account_id, from_account, to_account, amount, amount_minor, currency,
    type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
  ) VALUES (
    v_to_acc.id, NULL, v_to_acc.id, v_amount, p_amount_minor, v_curr,
    'transfer_in', 'success',
    COALESCE(NULLIF(trim(p_from_owner_name), ''), v_from_bank),
    COALESCE(NULLIF(trim(p_from_account_no), ''), v_from_bank),
    v_ref,
    COALESCE(NULLIF(trim(p_note), ''), 'Interbank transfer from ' || v_from_bank),
    v_new_minor
  ) RETURNING id INTO v_tx_id;

  v_resp := jsonb_build_object(
    'status', 'success',
    'transactionId', v_tx_id::text,
    'reference', v_ref,
    'recipientName', v_to_owner_name,
    'balanceAfterMinor', v_new_minor,
    'duplicate', false
  );

  INSERT INTO public.interbank_idempotency (
    idempotency_key, direction, from_bank_code, to_bank_code,
    transaction_id, status, amount_minor, currency, response_json
  ) VALUES (
    v_key, 'inbound', v_from_bank, 'DEMOBANK',
    v_tx_id, 'success', p_amount_minor, v_curr, v_resp
  )
  ON CONFLICT (idempotency_key) DO UPDATE
  SET transaction_id = EXCLUDED.transaction_id,
      status = 'success',
      response_json = EXCLUDED.response_json,
      updated_at = now();

  -- Notify recipient if trigger from 00020 is absent
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc pr
    JOIN pg_namespace n ON n.oid = pr.pronamespace
    WHERE n.nspname = 'public' AND pr.proname = '_emit_transaction_notification'
  ) AND EXISTS (
    SELECT 1 FROM pg_proc pr
    JOIN pg_namespace n ON n.oid = pr.pronamespace
    WHERE n.nspname = 'public' AND pr.proname = 'create_notification'
  ) THEN
    v_formatted_amount := CASE
      WHEN v_curr = 'KHR' THEN to_char(v_amount, 'FM999,999,999,990') || ' áŸ›'
      ELSE '$' || to_char(v_amount, 'FM999,999,990.00')
    END;

    EXECUTE $n$
      SELECT public.create_notification(
        p_user_id := $1,
        p_type := 'money_received',
        p_title_key := 'notif.money_received.title',
        p_body_key := 'notif.money_received.body',
        p_params := $2,
        p_priority := 'high',
        p_dedupe_key := $3,
        p_related_entity_type := 'transfer',
        p_related_entity_id := $4,
        p_category := 'transaction',
        p_rendered_title := 'áž”áž¶áž“áž‘áž‘áž½áž›áž”áŸ’ážšáž¶áž€áŸ‹áž†áŸ’áž›áž„áž’áž“áž¶áž‚áž¶ážš ' || $5,
        p_rendered_body := 'áž‚ážŽáž“áž¸ážšáž”ážŸáŸ‹áž¢áŸ’áž“áž€áž”áž¶áž“áž‘áž‘áž½áž›áž”áŸ’ážšáž¶áž€áŸ‹ ' || $5 || ' áž–áž¸ ' || $6 || ' (' || $7 || ')áŸ”'
      )
    $n$ USING
      v_to_acc.user_id,
      jsonb_build_object(
        'amount', v_formatted_amount,
        'sender_name', COALESCE(NULLIF(trim(p_from_owner_name), ''), v_from_bank),
        'from_bank', v_from_bank
      ),
      'ibk_in:' || v_key,
      v_tx_id::text,
      v_formatted_amount,
      COALESCE(NULLIF(trim(p_from_owner_name), ''), v_from_bank),
      v_from_bank;
  END IF;

  RETURN v_resp || jsonb_build_object('http_status', 200);
END;
$$;

-- 5. Outbound prepare: verifies PIN & debits sender atomically as pending (DEMOBANK -> MYBANK)
CREATE OR REPLACE FUNCTION public.interbank_outbound_prepare(
  p_user_id uuid,
  p_from_account_id uuid,
  p_to_bank_code text,
  p_to_account_no text,
  p_to_name text,
  p_amount_minor bigint,
  p_note text,
  p_idempotency_key text,
  p_pin text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_profile public.profiles%ROWTYPE;
  v_from_acc public.accounts%ROWTYPE;
  v_existing public.interbank_idempotency%ROWTYPE;
  v_clean_to text := regexp_replace(COALESCE(p_to_account_no, ''), '\s+', '', 'g');
  v_to_bank text := upper(trim(COALESCE(p_to_bank_code, 'MYBANK')));
  v_key text := trim(COALESCE(p_idempotency_key, ''));
  v_cur_minor bigint;
  v_cur_avail bigint;
  v_new_minor bigint;
  v_new_avail bigint;
  v_amount numeric(18,2);
  v_transfer_id uuid;
  v_tx_id uuid;
  v_ref text;
BEGIN
  IF p_user_id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'http_status', 401, 'error', 'UNAUTHORIZED');
  END IF;
  IF v_key = '' THEN
    RETURN jsonb_build_object('ok', false, 'http_status', 400, 'error', 'IDEMPOTENCY_KEY_REQUIRED');
  END IF;
  IF p_amount_minor IS NULL OR p_amount_minor <= 0 THEN
    RETURN jsonb_build_object('ok', false, 'http_status', 400, 'error', 'INVALID_AMOUNT');
  END IF;

  -- Check PIN against profiles.pin_hash
  SELECT * INTO v_profile FROM public.profiles WHERE id = p_user_id FOR UPDATE;
  IF v_profile.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'http_status', 401, 'error', 'UNAUTHORIZED');
  END IF;
  IF v_profile.pin_locked_until IS NOT NULL AND v_profile.pin_locked_until > now() THEN
    RETURN jsonb_build_object('ok', false, 'http_status', 423, 'error', 'PIN_LOCKED');
  END IF;
  IF v_profile.pin_hash IS NULL OR extensions.crypt(COALESCE(p_pin, ''), v_profile.pin_hash) <> v_profile.pin_hash THEN
    UPDATE public.profiles
    SET pin_failed_attempts = COALESCE(pin_failed_attempts, 0) + 1,
        pin_locked_until = CASE
          WHEN COALESCE(pin_failed_attempts, 0) + 1 >= 5 THEN now() + interval '15 minutes'
          ELSE NULL
        END
    WHERE id = p_user_id;
    RETURN jsonb_build_object('ok', false, 'http_status', 400, 'error', 'INVALID_PIN');
  END IF;

  UPDATE public.profiles
  SET pin_failed_attempts = 0, pin_locked_until = NULL
  WHERE id = p_user_id;

  -- Check idempotency
  SELECT * INTO v_existing
  FROM public.interbank_idempotency
  WHERE idempotency_key = v_key
  FOR UPDATE;
  IF v_existing.idempotency_key IS NOT NULL AND v_existing.status = 'success' THEN
    RETURN jsonb_build_object(
      'ok', true,
      'alreadyCompleted', true,
      'transferId', v_existing.transfer_id::text,
      'transactionId', v_existing.transaction_id::text
    );
  END IF;

  SELECT * INTO v_from_acc
  FROM public.accounts
  WHERE id = p_from_account_id AND user_id = p_user_id
  FOR UPDATE;

  IF v_from_acc.id IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'http_status', 404, 'error', 'ACCOUNT_NOT_FOUND');
  END IF;
  IF COALESCE(v_from_acc.status, 'active') <> 'active' THEN
    RETURN jsonb_build_object('ok', false, 'http_status', 400, 'error', 'ACCOUNT_FROZEN');
  END IF;

  v_cur_minor := CASE
    WHEN COALESCE(v_from_acc.balance_minor, 0) = 0 AND COALESCE(v_from_acc.balance, 0) > 0
      THEN round(v_from_acc.balance * 100)::bigint
    ELSE COALESCE(v_from_acc.balance_minor, 0)
  END;
  v_cur_avail := CASE
    WHEN v_from_acc.available_balance_minor IS NULL
      OR (v_from_acc.available_balance_minor = 0 AND v_cur_minor > 0)
      THEN v_cur_minor
    ELSE v_from_acc.available_balance_minor
  END;

  IF v_cur_avail < p_amount_minor THEN
    RETURN jsonb_build_object('ok', false, 'http_status', 400, 'error', 'INSUFFICIENT_FUNDS');
  END IF;

  v_new_minor := v_cur_minor - p_amount_minor;
  v_new_avail := GREATEST(0, v_cur_avail - p_amount_minor);
  v_amount := (p_amount_minor::numeric / 100.0);

  UPDATE public.accounts
  SET balance_minor = v_new_minor,
      available_balance_minor = v_new_avail,
      balance = (v_new_minor::numeric / 100.0)
  WHERE id = v_from_acc.id;

  INSERT INTO public.transfers (
    user_id, from_account_id, type, to_account_number, to_bank_code, to_name,
    amount_minor, fee_minor, currency, note, status, idempotency_key
  ) VALUES (
    p_user_id, v_from_acc.id, 'interbank', v_clean_to, v_to_bank,
    COALESCE(NULLIF(trim(p_to_name), ''), v_clean_to),
    p_amount_minor, 0, v_from_acc.currency, p_note, 'pending',
    COALESCE(NULLIF(v_key, '')::uuid, gen_random_uuid())
  ) RETURNING id INTO v_transfer_id;

  v_ref := 'IBK-' || upper(substring(v_transfer_id::text, 1, 8));

  INSERT INTO public.transactions (
    account_id, from_account, to_account, amount, amount_minor, currency,
    type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
  ) VALUES (
    v_from_acc.id, v_from_acc.id, NULL, v_amount, p_amount_minor, v_from_acc.currency,
    'transfer_out', 'pending',
    COALESCE(NULLIF(trim(p_to_name), ''), v_clean_to) || ' (' || v_to_bank || ')',
    v_clean_to, v_ref, p_note, v_new_minor
  ) RETURNING id INTO v_tx_id;

  INSERT INTO public.interbank_idempotency (
    idempotency_key, direction, from_bank_code, to_bank_code,
    transfer_id, transaction_id, status, amount_minor, currency
  ) VALUES (
    v_key, 'outbound', 'DEMOBANK', v_to_bank,
    v_transfer_id, v_tx_id, 'pending', p_amount_minor, v_from_acc.currency
  )
  ON CONFLICT (idempotency_key) DO UPDATE
  SET transfer_id = EXCLUDED.transfer_id,
      transaction_id = EXCLUDED.transaction_id,
      status = 'pending',
      updated_at = now();

  RETURN jsonb_build_object(
    'ok', true,
    'alreadyCompleted', false,
    'transferId', v_transfer_id::text,
    'transactionId', v_tx_id::text,
    'reference', v_ref,
    'fromAccountNo', COALESCE(v_from_acc.account_no, v_from_acc.account_number),
    'fromOwnerName', COALESCE(NULLIF(trim(v_profile.full_name), ''), 'Demo Bank User'),
    'currency', v_from_acc.currency,
    'balanceAfterMinor', v_new_minor
  );
END;
$$;

-- 6. Outbound finalize (after partner MYBANK returns 200 OK)
CREATE OR REPLACE FUNCTION public.interbank_outbound_finalize(
  p_idempotency_key text,
  p_transfer_id uuid,
  p_transaction_id uuid,
  p_partner_tx_id text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  UPDATE public.transfers
  SET status = 'success'
  WHERE id = p_transfer_id;

  UPDATE public.transactions
  SET status = 'success'
  WHERE id = p_transaction_id;

  UPDATE public.interbank_idempotency
  SET status = 'success',
      response_json = jsonb_build_object('partnerTransactionId', p_partner_tx_id),
      updated_at = now()
  WHERE idempotency_key = p_idempotency_key;
END;
$$;

-- 7. Outbound compensating refund (Saga rollback if partner MYBANK fails / times out)
CREATE OR REPLACE FUNCTION public.interbank_outbound_refund(
  p_idempotency_key text,
  p_transfer_id uuid,
  p_transaction_id uuid,
  p_reason text DEFAULT 'PARTNER_CREDIT_FAILED'
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_trf public.transfers%ROWTYPE;
  v_acc public.accounts%ROWTYPE;
  v_new_minor bigint;
  v_new_avail bigint;
BEGIN
  SELECT * INTO v_trf FROM public.transfers WHERE id = p_transfer_id FOR UPDATE;
  IF v_trf.id IS NULL OR v_trf.status = 'failed' THEN
    RETURN;
  END IF;

  SELECT * INTO v_acc FROM public.accounts WHERE id = v_trf.from_account_id FOR UPDATE;
  IF v_acc.id IS NOT NULL THEN
    v_new_minor := COALESCE(v_acc.balance_minor, 0) + v_trf.amount_minor;
    v_new_avail := COALESCE(v_acc.available_balance_minor, 0) + v_trf.amount_minor;

    UPDATE public.accounts
    SET balance_minor = v_new_minor,
        available_balance_minor = v_new_avail,
        balance = (v_new_minor::numeric / 100.0)
    WHERE id = v_acc.id;
  END IF;

  UPDATE public.transfers
  SET status = 'failed',
      failure_reason = left(COALESCE(p_reason, 'PARTNER_CREDIT_FAILED'), 200)
  WHERE id = p_transfer_id;

  UPDATE public.transactions
  SET status = 'failed'
  WHERE id = p_transaction_id;

  UPDATE public.interbank_idempotency
  SET status = 'failed',
      response_json = jsonb_build_object('error', p_reason),
      updated_at = now()
  WHERE idempotency_key = p_idempotency_key;
END;
$$;

REVOKE ALL ON FUNCTION public.interbank_inbound_lookup(text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.interbank_inbound_credit(text, text, text, text, text, bigint, text, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.interbank_outbound_prepare(uuid, uuid, text, text, text, bigint, text, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.interbank_outbound_finalize(text, uuid, uuid, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.interbank_outbound_refund(text, uuid, uuid, text) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.interbank_inbound_lookup(text, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.interbank_inbound_credit(text, text, text, text, text, bigint, text, text, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.interbank_outbound_prepare(uuid, uuid, text, text, text, bigint, text, text, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.interbank_outbound_finalize(text, uuid, uuid, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.interbank_outbound_refund(text, uuid, uuid, text) TO service_role;
