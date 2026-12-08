-- ============================================================================
-- 00022_module8_phase1_pin_security_core.sql
-- MODULE 8 (Security & Identity) - PHASE 1: PIN, Password & Biometric Security Core
--
-- Security invariants:
--   1. Never store plaintext PINs, OTPs, or step-up tokens. PINs & OTPs use
--      pgcrypto bcrypt (`gen_salt('bf', 10)`). Step-up tokens store SHA-256 hashes.
--   2. `public.user_security` is NOT directly selectable by authenticated clients
--      so `pin_hash` can never leak. Safe fields are returned via `get_my_security_status()`.
--   3. Escalating server-side PIN lockout after 5 wrong attempts:
--      1st lockout: 5 min -> 2nd: 15 min -> 3rd: 30 min -> 4th+: 60 min.
--   4. Rejects weak/trivial PINs (repeated, sequential, birth-year patterns).
--   5. Short-lived step-up tokens (5 minutes) verified server-side via `verify_step_up(...)`.
--   6. Every security event writes to `public.audit_logs` and critical changes
--      notify via `public.create_notification(..., category := 'security')`.
--   7. SMS/Email OTP for forgot-PIN recovery is MOCK (`is_mock = true`).
--
-- ROLLBACK NOTES:
--   1. Unschedule cron job if pg_cron is enabled:
--      SELECT cron.unschedule('m8_expire_security_tokens_hourly');
--   2. DROP FUNCTION IF EXISTS public.cleanup_expired_security_tokens();
--   3. DROP FUNCTION IF EXISTS public.reset_pin_with_mock_otp(text, text, text);
--   4. DROP FUNCTION IF EXISTS public.request_mock_pin_reset_otp(text);
--   5. DROP FUNCTION IF EXISTS public.record_password_changed(text);
--   6. DROP FUNCTION IF EXISTS public.set_biometric_preference(boolean, text);
--   7. DROP FUNCTION IF EXISTS public.verify_step_up(text, text, boolean);
--   8. DROP FUNCTION IF EXISTS public.verify_pin_with_step_up(text, text);
--   9. DROP FUNCTION IF EXISTS public.change_pin(text, text, text);
--  10. DROP FUNCTION IF EXISTS public.get_my_security_status();
--  11. DROP FUNCTION IF EXISTS public._is_weak_pin(text);
--  12. DROP TABLE IF EXISTS public.mock_otp_challenges;
--  13. DROP TABLE IF EXISTS public.step_up_tokens;
--  14. DROP TABLE IF EXISTS public.user_security;
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. user_security table (central security state; pin_hash NEVER client-readable)
-- ----------------------------------------------------------------------------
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
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- Backfill existing profiles seamlessly so existing users keep their PIN hashes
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

-- Strict protection: clients NEVER query user_security directly (prevents pin_hash exposure).
-- Clients read only safe non-secret fields via get_my_security_status() RPC.
REVOKE ALL ON public.user_security FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.user_security TO service_role;

-- ----------------------------------------------------------------------------
-- 2. Short-lived Step-Up Tokens table (5 min TTL, SHA-256 hashed at rest)
-- ----------------------------------------------------------------------------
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

-- ----------------------------------------------------------------------------
-- 3. MOCK OTP Challenges table (hashed OTP, 5 min expiry, max 3 resends, max 5 attempts)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.mock_otp_challenges (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  purpose text NOT NULL CHECK (purpose IN ('pin_reset', 'password_reset', 'mfa_sms', 'unfreeze')),
  channel text NOT NULL CHECK (channel IN ('sms', 'email')) DEFAULT 'sms',
  destination_masked text NOT NULL,
  otp_hash text NOT NULL,
  attempts integer NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  resend_count integer NOT NULL DEFAULT 0 CHECK (resend_count >= 0),
  expires_at timestamptz NOT NULL,
  consumed_at timestamptz,
  is_mock boolean NOT NULL DEFAULT true CHECK (is_mock = true),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_mock_otp_user_purpose
  ON public.mock_otp_challenges (user_id, purpose, created_at DESC);

ALTER TABLE public.mock_otp_challenges ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.mock_otp_challenges FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.mock_otp_challenges TO service_role;

-- ----------------------------------------------------------------------------
-- 4. Weak / Trivial PIN Validator (Server-Side Enforcement)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._is_weak_pin(p_pin text)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public, extensions
AS $$
DECLARE
  v_asc text := '0123456789012345';
  v_desc text := '9876543210987654';
  v_first4 integer;
  v_last4 integer;
BEGIN
  IF p_pin IS NULL OR p_pin !~ '^[0-9]{6}$' THEN
    RETURN true;
  END IF;

  -- All identical digits (000000..999999)
  IF p_pin ~ '^([0-9])\1{5}$' THEN
    RETURN true;
  END IF;

  -- 4+ repeated consecutive digits (e.g. 000012, 999911)
  IF p_pin ~ '([0-9])\1{3}' THEN
    RETURN true;
  END IF;

  -- Simple 2-digit or 3-digit repeating pattern (121212, 123123, 112233)
  IF p_pin ~ '^([0-9]{2})\1\1$' OR p_pin ~ '^([0-9]{3})\1$' THEN
    RETURN true;
  END IF;

  IF p_pin IN (
    '112233', '223344', '334455', '445566', '556677', '667788', '778899',
    '111222', '000111', '123321', '102030', '202020', '123400', '001234'
  ) THEN
    RETURN true;
  END IF;

  -- Sequential ascending or descending (012345, 123456, 654321, 987654, etc.)
  IF position(p_pin IN v_asc) > 0 OR position(p_pin IN v_desc) > 0 THEN
    RETURN true;
  END IF;

  -- Starts or ends with 1234 / 4321 / 0000
  IF left(p_pin, 4) IN ('0000', '1234', '4321')
     OR right(p_pin, 4) IN ('0000', '1234', '4321') THEN
    RETURN true;
  END IF;

  -- Birth-year patterns: YYYYMM (1950..2029) or DDYYYY / MMYYYY
  v_first4 := left(p_pin, 4)::integer;
  v_last4 := right(p_pin, 4)::integer;
  IF (v_first4 BETWEEN 1950 AND 2029) OR (v_last4 BETWEEN 1950 AND 2029) THEN
    RETURN true;
  END IF;

  RETURN false;
END;
$$;

-- Helper: Ensure a user_security row exists for a user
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

-- ----------------------------------------------------------------------------
-- 5. Safe Status RPC: get_my_security_status() (NEVER exposes pin_hash)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_my_security_status()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_sec public.user_security%ROWTYPE;
  v_rem_secs integer := 0;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED' USING ERRCODE = '42501';
  END IF;

  v_sec := public._ensure_user_security(v_uid);

  IF v_sec.pin_locked_until IS NOT NULL AND v_sec.pin_locked_until > now() THEN
    v_rem_secs := GREATEST(ceil(extract(epoch FROM (v_sec.pin_locked_until - now())))::integer, 1);
  END IF;

  RETURN jsonb_build_object(
    'has_pin', (v_sec.pin_hash IS NOT NULL),
    'pin_set_at', v_sec.pin_set_at,
    'pin_attempts', v_sec.pin_attempts,
    'pin_locked_until', v_sec.pin_locked_until,
    'lockout_remaining_seconds', v_rem_secs,
    'password_changed_at', v_sec.password_changed_at,
    'biometric_enabled', v_sec.biometric_enabled,
    'mfa_enabled', v_sec.mfa_enabled,
    'mfa_method', v_sec.mfa_method,
    'mfa_enrolled_at', v_sec.mfa_enrolled_at,
    'security_level', v_sec.security_level,
    'account_status', v_sec.account_status,
    'frozen_at', v_sec.frozen_at,
    'frozen_reason', v_sec.frozen_reason
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_security_status() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_security_status() TO authenticated;

-- ----------------------------------------------------------------------------
-- 6. Upgraded set_pin(p_pin) — enforces strong PIN policy & syncs user_security
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.set_pin(p_pin text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_sec public.user_security%ROWTYPE;
  v_hash text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_pin IS NULL OR p_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'INVALID_PIN_FORMAT' USING ERRCODE = '22023';
  END IF;

  IF public._is_weak_pin(p_pin) THEN
    RAISE EXCEPTION 'WEAK_PIN: Choose a stronger 6-digit PIN (avoid repeated, sequential, or birth-year patterns).'
      USING ERRCODE = '22023';
  END IF;

  v_sec := public._ensure_user_security(v_uid);
  v_hash := extensions.crypt(p_pin, extensions.gen_salt('bf', 10));

  UPDATE public.user_security
  SET
    pin_hash = v_hash,
    pin_set_at = now(),
    pin_attempts = 0,
    pin_lockout_level = 0,
    pin_locked_until = NULL,
    updated_at = now()
  WHERE user_id = v_uid;

  -- Keep legacy profiles columns synchronized for Modules 1-4 RPCs
  UPDATE public.profiles
  SET
    pin_hash = v_hash,
    pin_failed_attempts = 0,
    pin_locked_until = NULL
  WHERE id = v_uid;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    CASE WHEN v_sec.pin_hash IS NULL THEN 'PIN_SET' ELSE 'PIN_UPDATED' END,
    'user_security',
    v_uid::text,
    jsonb_build_object('initial_setup', (v_sec.pin_hash IS NULL)),
    '{}'::jsonb
  );
END;
$$;

REVOKE ALL ON FUNCTION public.set_pin(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_pin(text) TO authenticated;

-- ----------------------------------------------------------------------------
-- 7. verify_pin_with_step_up(p_pin, p_action) -> returns 5-min step-up token
-- ----------------------------------------------------------------------------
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
    -- Valid PIN: reset attempts & issue short-lived 5-minute step-up token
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

  -- Wrong PIN: increment attempts & apply escalating lockout after 5 failures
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

    -- Fire non-disableable security alert via Module 7 create_notification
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

REVOKE ALL ON FUNCTION public.verify_pin_with_step_up(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.verify_pin_with_step_up(text, text) TO authenticated;

-- ----------------------------------------------------------------------------
-- 8. Backwards-compatible verify_pin(p_pin) -> delegates to user_security engine
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.verify_pin(p_pin text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_res jsonb;
BEGIN
  v_res := public.verify_pin_with_step_up(p_pin, 'any');
  IF (v_res->>'locked')::boolean = true THEN
    RAISE EXCEPTION 'PIN_LOCKED:%', COALESCE(v_res->>'remaining_seconds', '300')
      USING ERRCODE = 'P0001';
  END IF;
  RETURN COALESCE((v_res->>'verified')::boolean, false);
END;
$$;

REVOKE ALL ON FUNCTION public.verify_pin(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.verify_pin(text) TO authenticated;

-- ----------------------------------------------------------------------------
-- 9. verify_step_up(p_token, p_required_action, p_consume) -> central guard
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.verify_step_up(
  p_token text,
  p_required_action text DEFAULT 'any',
  p_consume boolean DEFAULT false
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_hash text;
  v_row public.step_up_tokens%ROWTYPE;
BEGIN
  IF v_uid IS NULL OR NULLIF(trim(COALESCE(p_token, '')), '') IS NULL THEN
    RETURN false;
  END IF;

  v_hash := encode(extensions.digest(trim(p_token), 'sha256'), 'hex');

  SELECT * INTO v_row
  FROM public.step_up_tokens
  WHERE user_id = v_uid
    AND token_hash = v_hash
    AND used_at IS NULL
    AND expires_at > now()
    AND (action_scope = 'any' OR action_scope = COALESCE(NULLIF(trim(p_required_action), ''), 'any'))
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  IF COALESCE(p_consume, false) THEN
    UPDATE public.step_up_tokens
    SET used_at = now()
    WHERE id = v_row.id;
  END IF;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.verify_step_up(text, text, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.verify_step_up(text, text, boolean) TO authenticated;

-- ----------------------------------------------------------------------------
-- 10. change_pin(p_old_pin, p_new_pin, p_step_up_token)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.change_pin(
  p_old_pin text,
  p_new_pin text,
  p_step_up_token text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_sec public.user_security%ROWTYPE;
  v_verify jsonb;
  v_new_hash text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_new_pin IS NULL OR p_new_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'INVALID_PIN_FORMAT' USING ERRCODE = '22023';
  END IF;

  IF public._is_weak_pin(p_new_pin) THEN
    RAISE EXCEPTION 'WEAK_PIN: Choose a stronger 6-digit PIN.' USING ERRCODE = '22023';
  END IF;

  -- Require valid old PIN (also enforces lockout)
  v_verify := public.verify_pin_with_step_up(p_old_pin, 'change_pin');
  IF (v_verify->>'locked')::boolean = true THEN
    RAISE EXCEPTION 'PIN_LOCKED:%', COALESCE(v_verify->>'remaining_seconds', '300')
      USING ERRCODE = 'P0001';
  END IF;
  IF (v_verify->>'verified')::boolean IS NOT TRUE THEN
    RAISE EXCEPTION 'INVALID_PIN:%', COALESCE(v_verify->>'attempts_remaining', '0')
      USING ERRCODE = 'P0001';
  END IF;

  -- Reject reusing the exact same PIN
  IF p_old_pin = p_new_pin THEN
    RAISE EXCEPTION 'PIN_SAME_AS_OLD' USING ERRCODE = '22023';
  END IF;

  v_new_hash := extensions.crypt(p_new_pin, extensions.gen_salt('bf', 10));

  UPDATE public.user_security
  SET pin_hash = v_new_hash,
      pin_set_at = now(),
      pin_attempts = 0,
      pin_lockout_level = 0,
      pin_locked_until = NULL,
      updated_at = now()
  WHERE user_id = v_uid
  RETURNING * INTO v_sec;

  UPDATE public.profiles
  SET pin_hash = v_new_hash,
      pin_failed_attempts = 0,
      pin_locked_until = NULL
  WHERE id = v_uid;

  -- Invalidate previous step-up tokens after PIN change
  UPDATE public.step_up_tokens
  SET used_at = now()
  WHERE user_id = v_uid AND used_at IS NULL;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'PIN_CHANGED',
    'user_security',
    v_uid::text,
    jsonb_build_object('changed_at', now()),
    '{}'::jsonb
  );

  PERFORM public.create_notification(
    p_user_id := v_uid,
    p_type := 'pin_changed',
    p_title_key := 'notif.pin_changed.title',
    p_body_key := 'notif.pin_changed.body',
    p_params := jsonb_build_object('changed_at', now()),
    p_priority := 'critical',
    p_dedupe_key := 'pin_changed:' || v_uid::text || ':' || to_char(now(), 'YYYYMMDDHH24MISS'),
    p_related_entity_type := 'security',
    p_related_entity_id := v_uid::text,
    p_category := 'security'
  );

  RETURN jsonb_build_object('ok', true, 'pin_set_at', v_sec.pin_set_at);
END;
$$;

REVOKE ALL ON FUNCTION public.change_pin(text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.change_pin(text, text, text) TO authenticated;

-- ----------------------------------------------------------------------------
-- 11. Biometric Preference & Password Change Audit RPCs (Require Step-Up)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.set_biometric_preference(
  p_enabled boolean,
  p_step_up_token text DEFAULT NULL
) RETURNS jsonb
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

  -- Enabling biometrics requires fresh step-up PIN verification
  IF COALESCE(p_enabled, false) THEN
    IF NOT public.verify_step_up(p_step_up_token, 'enable_biometric', false) THEN
      RAISE EXCEPTION 'STEP_UP_REQUIRED' USING ERRCODE = '42501';
    END IF;
  END IF;

  PERFORM public._ensure_user_security(v_uid);

  UPDATE public.user_security
  SET biometric_enabled = COALESCE(p_enabled, false),
      updated_at = now()
  WHERE user_id = v_uid;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    CASE WHEN COALESCE(p_enabled, false) THEN 'BIOMETRIC_ENABLED' ELSE 'BIOMETRIC_DISABLED' END,
    'user_security',
    v_uid::text,
    jsonb_build_object('biometric_enabled', COALESCE(p_enabled, false)),
    '{}'::jsonb
  );

  RETURN jsonb_build_object('ok', true, 'biometric_enabled', COALESCE(p_enabled, false));
END;
$$;

REVOKE ALL ON FUNCTION public.set_biometric_preference(boolean, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_biometric_preference(boolean, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.record_password_changed(p_step_up_token text)
RETURNS jsonb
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

  IF NOT public.verify_step_up(p_step_up_token, 'change_password', true) THEN
    RAISE EXCEPTION 'STEP_UP_REQUIRED' USING ERRCODE = '42501';
  END IF;

  PERFORM public._ensure_user_security(v_uid);

  UPDATE public.user_security
  SET password_changed_at = now(),
      updated_at = now()
  WHERE user_id = v_uid;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'PASSWORD_CHANGED',
    'user_security',
    v_uid::text,
    jsonb_build_object('changed_at', now()),
    '{}'::jsonb
  );

  PERFORM public.create_notification(
    p_user_id := v_uid,
    p_type := 'security_alert',
    p_title_key := 'notif.suspicious_activity.title',
    p_body_key := 'notif.pin_changed.body',
    p_params := jsonb_build_object('event', 'password_changed'),
    p_priority := 'critical',
    p_dedupe_key := 'pwd_changed:' || v_uid::text || ':' || to_char(now(), 'YYYYMMDDHH24MISS'),
    p_related_entity_type := 'security',
    p_related_entity_id := v_uid::text,
    p_category := 'security'
  );

  RETURN jsonb_build_object('ok', true, 'password_changed_at', now());
END;
$$;

REVOKE ALL ON FUNCTION public.record_password_changed(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_password_changed(text) TO authenticated;

-- ----------------------------------------------------------------------------
-- 12. MOCK OTP Forgot-PIN Recovery RPCs (6 digits, 5 min, max 3 resends, max 5 tries)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.request_mock_pin_reset_otp(
  p_channel text DEFAULT 'sms'
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_chan text := CASE WHEN lower(trim(COALESCE(p_channel, 'sms'))) = 'email' THEN 'email' ELSE 'sms' END;
  v_recent_count integer := 0;
  v_phone text;
  v_email text;
  v_masked text;
  v_code text;
  v_challenge_id uuid;
  v_expires_at timestamptz := now() + interval '5 minutes';
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  -- Enforce max 3 resends within a 15-minute window
  SELECT count(*)::integer INTO v_recent_count
  FROM public.mock_otp_challenges
  WHERE user_id = v_uid
    AND purpose = 'pin_reset'
    AND created_at >= now() - interval '15 minutes';

  IF v_recent_count >= 3 THEN
    RAISE EXCEPTION 'OTP_RATE_LIMITED: Maximum 3 OTP requests per 15 minutes.'
      USING ERRCODE = 'P0001';
  END IF;

  SELECT phone INTO v_phone FROM public.profiles WHERE id = v_uid;
  SELECT email INTO v_email FROM auth.users WHERE id = v_uid;

  IF v_chan = 'email' THEN
    v_masked := CASE
      WHEN position('@' IN COALESCE(v_email, '')) > 1
        THEN left(v_email, 2) || '***' || substring(v_email FROM position('@' IN v_email))
      ELSE '***@demo.local'
    END;
  ELSE
    v_masked := CASE
      WHEN COALESCE(v_phone, '') <> '' THEN '***' || right(v_phone, 4)
      ELSE '***0000'
    END;
  END IF;

  -- Generate 6-digit OTP and store ONLY bcrypt hash
  v_code := lpad((floor(random() * 1000000))::integer::text, 6, '0');

  INSERT INTO public.mock_otp_challenges (
    user_id, purpose, channel, destination_masked, otp_hash, resend_count, expires_at, is_mock
  ) VALUES (
    v_uid,
    'pin_reset',
    v_chan,
    v_masked,
    extensions.crypt(v_code, extensions.gen_salt('bf', 8)),
    v_recent_count,
    v_expires_at,
    true
  )
  RETURNING id INTO v_challenge_id;

  -- Log to mock_gateway_logs WITHOUT logging raw OTP code
  INSERT INTO public.mock_gateway_logs (
    user_id, channel, recipient_masked, payload_preview, is_mock
  ) VALUES (
    v_uid, v_chan, v_masked, '[MOCK] PIN reset verification code issued (valid 5 min)', true
  );

  RETURN jsonb_build_object(
    'challenge_id', v_challenge_id,
    'channel', v_chan,
    'destination_masked', v_masked,
    'expires_at', v_expires_at,
    'is_mock', true,
    -- Returned ONLY because this is a DEMO/MOCK SMS gateway (never in production)
    'demo_mock_code', v_code
  );
END;
$$;

REVOKE ALL ON FUNCTION public.request_mock_pin_reset_otp(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.request_mock_pin_reset_otp(text) TO authenticated;

CREATE OR REPLACE FUNCTION public.reset_pin_with_mock_otp(
  p_otp text,
  p_new_pin text,
  p_kyc_name_confirm text
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_challenge public.mock_otp_challenges%ROWTYPE;
  v_profile_name text;
  v_new_hash text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_new_pin IS NULL OR p_new_pin !~ '^[0-9]{6}$' OR public._is_weak_pin(p_new_pin) THEN
    RAISE EXCEPTION 'WEAK_PIN' USING ERRCODE = '22023';
  END IF;

  -- KYC-lite check: verify registered full name matches
  SELECT lower(trim(COALESCE(full_name, ''))) INTO v_profile_name
  FROM public.profiles
  WHERE id = v_uid;

  IF v_profile_name = '' OR lower(trim(COALESCE(p_kyc_name_confirm, ''))) <> v_profile_name THEN
    RAISE EXCEPTION 'KYC_NAME_MISMATCH' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_challenge
  FROM public.mock_otp_challenges
  WHERE user_id = v_uid
    AND purpose = 'pin_reset'
    AND consumed_at IS NULL
  ORDER BY created_at DESC
  LIMIT 1
  FOR UPDATE;

  IF NOT FOUND OR v_challenge.expires_at <= now() THEN
    RAISE EXCEPTION 'OTP_EXPIRED' USING ERRCODE = 'P0001';
  END IF;

  IF v_challenge.attempts >= 5 THEN
    RAISE EXCEPTION 'OTP_LOCKED' USING ERRCODE = 'P0001';
  END IF;

  IF extensions.crypt(COALESCE(trim(p_otp), ''), v_challenge.otp_hash) <> v_challenge.otp_hash THEN
    UPDATE public.mock_otp_challenges
    SET attempts = attempts + 1
    WHERE id = v_challenge.id;
    RAISE EXCEPTION 'INVALID_OTP' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.mock_otp_challenges
  SET consumed_at = now()
  WHERE id = v_challenge.id;

  PERFORM public._ensure_user_security(v_uid);
  v_new_hash := extensions.crypt(p_new_pin, extensions.gen_salt('bf', 10));

  UPDATE public.user_security
  SET pin_hash = v_new_hash,
      pin_set_at = now(),
      pin_attempts = 0,
      pin_lockout_level = 0,
      pin_locked_until = NULL,
      updated_at = now()
  WHERE user_id = v_uid;

  UPDATE public.profiles
  SET pin_hash = v_new_hash,
      pin_failed_attempts = 0,
      pin_locked_until = NULL
  WHERE id = v_uid;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'PIN_RESET_VIA_OTP',
    'user_security',
    v_uid::text,
    jsonb_build_object('is_mock_otp', true),
    '{}'::jsonb
  );

  PERFORM public.create_notification(
    p_user_id := v_uid,
    p_type := 'pin_changed',
    p_title_key := 'notif.pin_changed.title',
    p_body_key := 'notif.pin_changed.body',
    p_params := jsonb_build_object('reset_via', 'mock_otp'),
    p_priority := 'critical',
    p_dedupe_key := 'pin_reset:' || v_challenge.id::text,
    p_related_entity_type := 'security',
    p_related_entity_id := v_uid::text,
    p_category := 'security'
  );

  RETURN jsonb_build_object('ok', true);
END;
$$;

REVOKE ALL ON FUNCTION public.reset_pin_with_mock_otp(text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reset_pin_with_mock_otp(text, text, text) TO authenticated;

-- ----------------------------------------------------------------------------
-- 13. Scheduled Cleanup Job for Expired Step-Up Tokens & Pending OTPs
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.cleanup_expired_security_tokens()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_step_up_deleted integer := 0;
  v_otp_deleted integer := 0;
BEGIN
  DELETE FROM public.step_up_tokens
  WHERE expires_at < now() - interval '1 hour'
     OR (used_at IS NOT NULL AND used_at < now() - interval '1 hour');
  GET DIAGNOSTICS v_step_up_deleted = ROW_COUNT;

  DELETE FROM public.mock_otp_challenges
  WHERE expires_at < now() - interval '24 hours';
  GET DIAGNOSTICS v_otp_deleted = ROW_COUNT;

  RETURN jsonb_build_object(
    'deleted_step_up_tokens', v_step_up_deleted,
    'deleted_otp_challenges', v_otp_deleted,
    'ran_at', now()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.cleanup_expired_security_tokens() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cleanup_expired_security_tokens() TO service_role;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    BEGIN
      PERFORM cron.unschedule('m8_expire_security_tokens_hourly');
    EXCEPTION WHEN OTHERS THEN
      NULL;
    END;
    PERFORM cron.schedule(
      'm8_expire_security_tokens_hourly',
      '15 * * * *',
      $cron$SELECT public.cleanup_expired_security_tokens();$cron$
    );
  END IF;
END;
$$;

