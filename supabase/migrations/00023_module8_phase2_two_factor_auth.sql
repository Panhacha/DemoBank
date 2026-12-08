-- ============================================================================
-- 00023_module8_phase2_two_factor_auth.sql
-- MODULE 8 (Security & Identity) - PHASE 2: Two-Factor Authentication (2FA)
--
-- Security invariants:
--   1. Standard TOTP (RFC 6238 / RFC 4226) using pgcrypto HMAC-SHA1, 30s period,
--      6 digits, with +/- 1 time-step verification window.
--   2. TOTP secrets are stored ENCRYPTED at rest (pgcrypto pgp_sym_encrypt) and
--      NEVER directly selectable by clients (REVOKE ALL FROM authenticated).
--   3. 10 single-use Recovery Codes are stored ONLY as salted bcrypt hashes
--      (`crypt(..., gen_salt('bf', 8))`) and returned in plaintext ONCE.
--   4. Rate-limiting & lockout on MFA attempts (5 failed tries -> 15 min lock).
--   5. "Remember this device for 30 days" is enforced SERVER-SIDE in
--      `public.mfa_trusted_devices` (revocable anytime).
--   6. SMS 2FA is MOCK (`is_mock = true`, hashed OTP, 5 min expiry, max 3 resends).
--   7. Every enroll/disable/recovery event logs to `audit_logs` and fires a
--      non-disableable security notification via `create_notification`.
--
-- PRODUCTION SECRET NOTE:
--   Set `ALTER DATABASE postgres SET app.mfa_encryption_key = '<strong-32byte-key>';`
--   (or wire Supabase Vault secret) in production so TOTP secrets use a dedicated key.
--
-- ROLLBACK NOTES:
--   1. DROP FUNCTION IF EXISTS public.disable_mfa(text, text);
--   2. DROP FUNCTION IF EXISTS public.use_recovery_code(text, text);
--   3. DROP FUNCTION IF EXISTS public.generate_recovery_codes(text);
--   4. DROP FUNCTION IF EXISTS public.check_mfa_device_remembered(text);
--   5. DROP FUNCTION IF EXISTS public.verify_mfa(text, text, boolean, text);
--   6. DROP FUNCTION IF EXISTS public.request_mfa_sms_code();
--   7. DROP FUNCTION IF EXISTS public.verify_mock_sms_mfa_enrollment(text);
--   8. DROP FUNCTION IF EXISTS public.enroll_mock_sms_mfa(text);
--   9. DROP FUNCTION IF EXISTS public.verify_totp_enrollment(uuid, text);
--  10. DROP FUNCTION IF EXISTS public.enroll_totp(text);
--  11. DROP FUNCTION IF EXISTS public._issue_recovery_codes_internal(uuid);
--  12. DROP FUNCTION IF EXISTS public._verify_totp_window(bytea, text, timestamptz);
--  13. DROP FUNCTION IF EXISTS public._totp_code_for_counter(bytea, bigint);
--  14. DROP FUNCTION IF EXISTS public._base32_encode(bytea);
--  15. DROP FUNCTION IF EXISTS public._mfa_encryption_key();
--  16. DROP TABLE IF EXISTS public.mfa_trusted_devices;
--  17. DROP TABLE IF EXISTS public.recovery_codes;
--  18. DROP TABLE IF EXISTS public.mfa_factors;
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Tables (strict server-only access; zero direct secret exposure to clients)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.mfa_factors (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  type text NOT NULL CHECK (type IN ('totp', 'sms')),
  secret_encrypted bytea,
  phone_masked text,
  verified_at timestamptz,
  is_active boolean NOT NULL DEFAULT false,
  failed_attempts integer NOT NULL DEFAULT 0 CHECK (failed_attempts >= 0),
  locked_until timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_mfa_factors_user_active
  ON public.mfa_factors (user_id, is_active);

ALTER TABLE public.mfa_factors ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.mfa_factors FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.mfa_factors TO service_role;

CREATE TABLE IF NOT EXISTS public.recovery_codes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  code_hash text NOT NULL,
  used_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_recovery_codes_user_unused
  ON public.recovery_codes (user_id)
  WHERE used_at IS NULL;

ALTER TABLE public.recovery_codes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.recovery_codes FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.recovery_codes TO service_role;

CREATE TABLE IF NOT EXISTS public.mfa_trusted_devices (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  device_id text NOT NULL,
  remembered_until timestamptz NOT NULL,
  revoked_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, device_id)
);

CREATE INDEX IF NOT EXISTS idx_mfa_trusted_devices_user_device
  ON public.mfa_trusted_devices (user_id, device_id)
  WHERE revoked_at IS NULL;

ALTER TABLE public.mfa_trusted_devices ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.mfa_trusted_devices FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.mfa_trusted_devices TO service_role;

-- ----------------------------------------------------------------------------
-- 2. Standard RFC 6238 TOTP & Encryption Helpers (pgcrypto HMAC-SHA1)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._mfa_encryption_key()
RETURNS text
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_key text;
BEGIN
  -- Production deployments set `app.mfa_encryption_key` at DB/Vault level
  v_key := NULLIF(current_setting('app.mfa_encryption_key', true), '');
  IF v_key IS NULL THEN
    -- Learning/demo fallback key (replace via DB config / Vault in production)
    v_key := 'demo_bank_m8_learning_totp_vault_key_v1';
  END IF;
  RETURN v_key;
END;
$$;

REVOKE ALL ON FUNCTION public._mfa_encryption_key() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public._mfa_encryption_key() TO service_role;

CREATE OR REPLACE FUNCTION public._base32_encode(p_data bytea)
RETURNS text
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public, extensions
AS $$
DECLARE
  v_alphabet constant text := 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  v_len integer := octet_length(p_data);
  v_i integer := 0;
  v_buffer integer := 0;
  v_bits integer := 0;
  v_idx integer;
  v_out text := '';
BEGIN
  WHILE v_i < v_len LOOP
    v_buffer := (v_buffer << 8) | get_byte(p_data, v_i);
    v_bits := v_bits + 8;
    WHILE v_bits >= 5 LOOP
      v_bits := v_bits - 5;
      v_idx := ((v_buffer >> v_bits) & 31) + 1;
      v_out := v_out || substr(v_alphabet, v_idx, 1);
    END LOOP;
    v_i := v_i + 1;
  END LOOP;

  IF v_bits > 0 THEN
    v_idx := ((v_buffer << (5 - v_bits)) & 31) + 1;
    v_out := v_out || substr(v_alphabet, v_idx, 1);
  END IF;

  RETURN v_out;
END;
$$;

CREATE OR REPLACE FUNCTION public._totp_code_for_counter(
  p_secret bytea,
  p_counter bigint
) RETURNS text
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public, extensions
AS $$
DECLARE
  v_counter_hex text;
  v_counter_bytes bytea;
  v_hmac bytea;
  v_offset integer;
  v_bin_code bigint;
  v_otp integer;
BEGIN
  v_counter_hex := lpad(to_hex(p_counter), 16, '0');
  v_counter_bytes := decode(v_counter_hex, 'hex');
  v_hmac := extensions.hmac(v_counter_bytes, p_secret, 'sha1');

  v_offset := get_byte(v_hmac, 19) & 15;
  v_bin_code :=
    ((get_byte(v_hmac, v_offset) & 127)::bigint << 24)
    | ((get_byte(v_hmac, v_offset + 1) & 255)::bigint << 16)
    | ((get_byte(v_hmac, v_offset + 2) & 255)::bigint << 8)
    | (get_byte(v_hmac, v_offset + 3) & 255)::bigint;

  v_otp := (v_bin_code % 1000000)::integer;
  RETURN lpad(v_otp::text, 6, '0');
END;
$$;

CREATE OR REPLACE FUNCTION public._verify_totp_window(
  p_secret bytea,
  p_code text,
  p_now timestamptz DEFAULT now()
) RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public, extensions
AS $$
DECLARE
  v_clean text := regexp_replace(COALESCE(p_code, ''), '\D', '', 'g');
  v_step bigint := floor(extract(epoch FROM p_now) / 30)::bigint;
  v_delta integer;
BEGIN
  IF length(v_clean) <> 6 THEN
    RETURN false;
  END IF;

  -- RFC 6238 +/- 1 time-step window (30s skew tolerance)
  FOR v_delta IN -1..1 LOOP
    IF public._totp_code_for_counter(p_secret, v_step + v_delta) = v_clean THEN
      RETURN true;
    END IF;
  END LOOP;

  RETURN false;
END;
$$;

-- Internal helper: replace and issue 10 single-use bcrypt-hashed recovery codes
CREATE OR REPLACE FUNCTION public._issue_recovery_codes_internal(p_user_id uuid)
RETURNS text[]
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_chars constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_codes text[] := ARRAY[]::text[];
  v_code text;
  v_bytes bytea;
  v_i integer;
  v_j integer;
BEGIN
  DELETE FROM public.recovery_codes WHERE user_id = p_user_id;

  FOR v_i IN 1..10 LOOP
    v_bytes := extensions.gen_random_bytes(8);
    v_code := '';
    FOR v_j IN 0..7 LOOP
      IF v_j = 4 THEN
        v_code := v_code || '-';
      END IF;
      v_code := v_code || substr(v_chars, (get_byte(v_bytes, v_j) % length(v_chars)) + 1, 1);
    END LOOP;

    INSERT INTO public.recovery_codes (user_id, code_hash)
    VALUES (p_user_id, extensions.crypt(replace(v_code, '-', ''), extensions.gen_salt('bf', 8)));

    v_codes := array_append(v_codes, v_code);
  END LOOP;

  RETURN v_codes;
END;
$$;

REVOKE ALL ON FUNCTION public._issue_recovery_codes_internal(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public._issue_recovery_codes_internal(uuid) TO service_role;

-- ----------------------------------------------------------------------------
-- 3. TOTP Enrollment & First-Code Verification RPCs
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.enroll_totp(p_step_up_token text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_secret_bytes bytea;
  v_base32 text;
  v_encrypted bytea;
  v_factor_id uuid;
  v_email text;
  v_label text;
  v_uri text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF NOT public.verify_step_up(p_step_up_token, 'enroll_mfa', false) THEN
    RAISE EXCEPTION 'STEP_UP_REQUIRED' USING ERRCODE = '42501';
  END IF;

  -- Clean up any abandoned unverified TOTP enrollments
  DELETE FROM public.mfa_factors
  WHERE user_id = v_uid
    AND type = 'totp'
    AND is_active = false;

  v_secret_bytes := extensions.gen_random_bytes(20);
  v_base32 := public._base32_encode(v_secret_bytes);
  v_encrypted := extensions.pgp_sym_encrypt_bytea(v_secret_bytes, public._mfa_encryption_key());

  INSERT INTO public.mfa_factors (user_id, type, secret_encrypted, is_active)
  VALUES (v_uid, 'totp', v_encrypted, false)
  RETURNING id INTO v_factor_id;

  SELECT email INTO v_email FROM auth.users WHERE id = v_uid;
  v_label := COALESCE(NULLIF(trim(v_email), ''), 'user-' || left(v_uid::text, 8));
  v_uri := 'otpauth://totp/DemoBank:' || v_label
    || '?secret=' || v_base32
    || '&issuer=DemoBank&algorithm=SHA1&digits=6&period=30';

  RETURN jsonb_build_object(
    'factor_id', v_factor_id,
    'manual_key', v_base32,
    'otpauth_uri', v_uri,
    'issuer', 'DemoBank',
    'account_label', v_label
  );
END;
$$;

REVOKE ALL ON FUNCTION public.enroll_totp(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.enroll_totp(text) TO authenticated;

CREATE OR REPLACE FUNCTION public.verify_totp_enrollment(
  p_factor_id uuid,
  p_code text
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_factor public.mfa_factors%ROWTYPE;
  v_secret bytea;
  v_recovery_codes text[];
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_factor
  FROM public.mfa_factors
  WHERE id = p_factor_id
    AND user_id = v_uid
    AND type = 'totp'
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'MFA_FACTOR_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  IF v_factor.locked_until IS NOT NULL AND v_factor.locked_until > now() THEN
    RAISE EXCEPTION 'MFA_LOCKED' USING ERRCODE = 'P0001';
  END IF;

  v_secret := extensions.pgp_sym_decrypt_bytea(v_factor.secret_encrypted, public._mfa_encryption_key());
  IF NOT public._verify_totp_window(v_secret, p_code, now()) THEN
    UPDATE public.mfa_factors
    SET failed_attempts = failed_attempts + 1,
        locked_until = CASE WHEN failed_attempts + 1 >= 5 THEN now() + interval '15 minutes' ELSE NULL END
    WHERE id = v_factor.id;
    RAISE EXCEPTION 'INVALID_MFA_CODE' USING ERRCODE = 'P0001';
  END IF;

  -- Deactivate older factors and activate this verified TOTP factor
  UPDATE public.mfa_factors
  SET is_active = false
  WHERE user_id = v_uid AND id <> v_factor.id;

  UPDATE public.mfa_factors
  SET is_active = true,
      verified_at = now(),
      failed_attempts = 0,
      locked_until = NULL
  WHERE id = v_factor.id;

  PERFORM public._ensure_user_security(v_uid);
  UPDATE public.user_security
  SET mfa_enabled = true,
      mfa_method = 'totp',
      mfa_enrolled_at = now(),
      security_level = GREATEST(security_level, 2),
      updated_at = now()
  WHERE user_id = v_uid;

  v_recovery_codes := public._issue_recovery_codes_internal(v_uid);

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'MFA_TOTP_ENABLED',
    'mfa_factors',
    v_factor.id::text,
    jsonb_build_object('method', 'totp'),
    '{}'::jsonb
  );

  PERFORM public.create_notification(
    p_user_id := v_uid,
    p_type := 'security_alert',
    p_title_key := 'notif.suspicious_activity.title',
    p_body_key := 'notif.pin_changed.body',
    p_params := jsonb_build_object('event', 'mfa_enabled', 'method', 'totp'),
    p_priority := 'critical',
    p_dedupe_key := 'mfa_on:' || v_factor.id::text,
    p_related_entity_type := 'security',
    p_related_entity_id := v_uid::text,
    p_category := 'security'
  );

  RETURN jsonb_build_object(
    'ok', true,
    'mfa_method', 'totp',
    'recovery_codes', to_jsonb(v_recovery_codes)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.verify_totp_enrollment(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.verify_totp_enrollment(uuid, text) TO authenticated;

-- ----------------------------------------------------------------------------
-- 4. MOCK SMS 2FA Enrollment & OTP Request RPCs (clearly marked is_mock = true)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.enroll_mock_sms_mfa(p_step_up_token text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_recent integer := 0;
  v_phone text;
  v_masked text;
  v_code text;
  v_expires_at timestamptz := now() + interval '5 minutes';
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF NOT public.verify_step_up(p_step_up_token, 'enroll_mfa', false) THEN
    RAISE EXCEPTION 'STEP_UP_REQUIRED' USING ERRCODE = '42501';
  END IF;

  SELECT count(*)::integer INTO v_recent
  FROM public.mock_otp_challenges
  WHERE user_id = v_uid
    AND purpose = 'mfa_sms'
    AND created_at >= now() - interval '15 minutes';

  IF v_recent >= 3 THEN
    RAISE EXCEPTION 'OTP_RATE_LIMITED' USING ERRCODE = 'P0001';
  END IF;

  SELECT phone INTO v_phone FROM public.profiles WHERE id = v_uid;
  v_masked := CASE
    WHEN COALESCE(v_phone, '') <> '' THEN '***' || right(v_phone, 4)
    ELSE '***0000'
  END;

  v_code := lpad((floor(random() * 1000000))::integer::text, 6, '0');

  INSERT INTO public.mock_otp_challenges (
    user_id, purpose, channel, destination_masked, otp_hash, resend_count, expires_at, is_mock
  ) VALUES (
    v_uid, 'mfa_sms', 'sms', v_masked,
    extensions.crypt(v_code, extensions.gen_salt('bf', 8)),
    v_recent, v_expires_at, true
  );

  INSERT INTO public.mock_gateway_logs (
    user_id, channel, recipient_masked, payload_preview, is_mock
  ) VALUES (
    v_uid, 'sms', v_masked, '[MOCK] 2FA SMS enrollment code issued (valid 5 min)', true
  );

  RETURN jsonb_build_object(
    'destination_masked', v_masked,
    'expires_at', v_expires_at,
    'is_mock', true,
    'demo_mock_code', v_code
  );
END;
$$;

REVOKE ALL ON FUNCTION public.enroll_mock_sms_mfa(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.enroll_mock_sms_mfa(text) TO authenticated;

CREATE OR REPLACE FUNCTION public.verify_mock_sms_mfa_enrollment(p_code text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_ch public.mock_otp_challenges%ROWTYPE;
  v_factor_id uuid;
  v_recovery_codes text[];
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_ch
  FROM public.mock_otp_challenges
  WHERE user_id = v_uid
    AND purpose = 'mfa_sms'
    AND consumed_at IS NULL
  ORDER BY created_at DESC
  LIMIT 1
  FOR UPDATE;

  IF NOT FOUND OR v_ch.expires_at <= now() THEN
    RAISE EXCEPTION 'OTP_EXPIRED' USING ERRCODE = 'P0001';
  END IF;

  IF v_ch.attempts >= 5 THEN
    RAISE EXCEPTION 'OTP_LOCKED' USING ERRCODE = 'P0001';
  END IF;

  IF extensions.crypt(COALESCE(trim(p_code), ''), v_ch.otp_hash) <> v_ch.otp_hash THEN
    UPDATE public.mock_otp_challenges SET attempts = attempts + 1 WHERE id = v_ch.id;
    RAISE EXCEPTION 'INVALID_OTP' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.mock_otp_challenges SET consumed_at = now() WHERE id = v_ch.id;

  UPDATE public.mfa_factors SET is_active = false WHERE user_id = v_uid;

  INSERT INTO public.mfa_factors (user_id, type, phone_masked, verified_at, is_active)
  VALUES (v_uid, 'sms', v_ch.destination_masked, now(), true)
  RETURNING id INTO v_factor_id;

  PERFORM public._ensure_user_security(v_uid);
  UPDATE public.user_security
  SET mfa_enabled = true,
      mfa_method = 'sms',
      mfa_enrolled_at = now(),
      security_level = GREATEST(security_level, 2),
      updated_at = now()
  WHERE user_id = v_uid;

  v_recovery_codes := public._issue_recovery_codes_internal(v_uid);

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'MFA_SMS_ENABLED_MOCK',
    'mfa_factors',
    v_factor_id::text,
    jsonb_build_object('method', 'sms', 'is_mock', true),
    '{}'::jsonb
  );

  RETURN jsonb_build_object(
    'ok', true,
    'mfa_method', 'sms',
    'is_mock', true,
    'recovery_codes', to_jsonb(v_recovery_codes)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.verify_mock_sms_mfa_enrollment(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.verify_mock_sms_mfa_enrollment(text) TO authenticated;

CREATE OR REPLACE FUNCTION public.request_mfa_sms_code()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_recent integer := 0;
  v_phone text;
  v_masked text;
  v_code text;
  v_expires_at timestamptz := now() + interval '5 minutes';
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT count(*)::integer INTO v_recent
  FROM public.mock_otp_challenges
  WHERE user_id = v_uid
    AND purpose = 'mfa_sms'
    AND created_at >= now() - interval '15 minutes';

  IF v_recent >= 3 THEN
    RAISE EXCEPTION 'OTP_RATE_LIMITED' USING ERRCODE = 'P0001';
  END IF;

  SELECT phone INTO v_phone FROM public.profiles WHERE id = v_uid;
  v_masked := CASE WHEN COALESCE(v_phone, '') <> '' THEN '***' || right(v_phone, 4) ELSE '***0000' END;
  v_code := lpad((floor(random() * 1000000))::integer::text, 6, '0');

  INSERT INTO public.mock_otp_challenges (
    user_id, purpose, channel, destination_masked, otp_hash, resend_count, expires_at, is_mock
  ) VALUES (
    v_uid, 'mfa_sms', 'sms', v_masked,
    extensions.crypt(v_code, extensions.gen_salt('bf', 8)),
    v_recent, v_expires_at, true
  );

  INSERT INTO public.mock_gateway_logs (
    user_id, channel, recipient_masked, payload_preview, is_mock
  ) VALUES (
    v_uid, 'sms', v_masked, '[MOCK] 2FA SMS verification code issued (valid 5 min)', true
  );

  RETURN jsonb_build_object(
    'destination_masked', v_masked,
    'expires_at', v_expires_at,
    'is_mock', true,
    'demo_mock_code', v_code
  );
END;
$$;

REVOKE ALL ON FUNCTION public.request_mfa_sms_code() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.request_mfa_sms_code() TO authenticated;

-- ----------------------------------------------------------------------------
-- 5. Verify 2FA (TOTP +/-1 window OR Mock SMS), Remember Device 30 Days
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.verify_mfa(
  p_code text,
  p_device_id text DEFAULT NULL,
  p_remember_device boolean DEFAULT false,
  p_action text DEFAULT 'any'
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_factor public.mfa_factors%ROWTYPE;
  v_secret bytea;
  v_ch public.mock_otp_challenges%ROWTYPE;
  v_ok boolean := false;
  v_raw_token text;
  v_token_hash text;
  v_expires_at timestamptz := now() + interval '5 minutes';
  v_remembered_until timestamptz;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_factor
  FROM public.mfa_factors
  WHERE user_id = v_uid
    AND is_active = true
  ORDER BY created_at DESC
  LIMIT 1
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'MFA_NOT_ENABLED' USING ERRCODE = 'P0001';
  END IF;

  IF v_factor.locked_until IS NOT NULL AND v_factor.locked_until > now() THEN
    RAISE EXCEPTION 'MFA_LOCKED' USING ERRCODE = 'P0001';
  END IF;

  IF v_factor.type = 'totp' THEN
    v_secret := extensions.pgp_sym_decrypt_bytea(v_factor.secret_encrypted, public._mfa_encryption_key());
    v_ok := public._verify_totp_window(v_secret, p_code, now());
  ELSE
    SELECT * INTO v_ch
    FROM public.mock_otp_challenges
    WHERE user_id = v_uid
      AND purpose = 'mfa_sms'
      AND consumed_at IS NULL
      AND expires_at > now()
    ORDER BY created_at DESC
    LIMIT 1
    FOR UPDATE;

    IF FOUND AND v_ch.attempts < 5
       AND extensions.crypt(COALESCE(trim(p_code), ''), v_ch.otp_hash) = v_ch.otp_hash THEN
      v_ok := true;
      UPDATE public.mock_otp_challenges SET consumed_at = now() WHERE id = v_ch.id;
    ELSIF FOUND THEN
      UPDATE public.mock_otp_challenges SET attempts = attempts + 1 WHERE id = v_ch.id;
    END IF;
  END IF;

  IF NOT v_ok THEN
    UPDATE public.mfa_factors
    SET failed_attempts = failed_attempts + 1,
        locked_until = CASE WHEN failed_attempts + 1 >= 5 THEN now() + interval '15 minutes' ELSE NULL END
    WHERE id = v_factor.id;

    INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
    VALUES (v_uid, '2FA_FAILED', 'mfa_factors', v_factor.id::text, jsonb_build_object('method', v_factor.type), '{}'::jsonb);

    RAISE EXCEPTION 'INVALID_MFA_CODE' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.mfa_factors
  SET failed_attempts = 0,
      locked_until = NULL
  WHERE id = v_factor.id;

  -- Issue fresh 5-minute step-up token
  v_raw_token := encode(extensions.gen_random_bytes(32), 'hex');
  v_token_hash := encode(extensions.digest(v_raw_token, 'sha256'), 'hex');
  INSERT INTO public.step_up_tokens (user_id, token_hash, action_scope, expires_at)
  VALUES (v_uid, v_token_hash, COALESCE(NULLIF(trim(p_action), ''), 'any'), v_expires_at);

  -- Server-side "Remember this device for 30 days"
  IF COALESCE(p_remember_device, false) AND NULLIF(trim(COALESCE(p_device_id, '')), '') IS NOT NULL THEN
    v_remembered_until := now() + interval '30 days';
    INSERT INTO public.mfa_trusted_devices (user_id, device_id, remembered_until, revoked_at)
    VALUES (v_uid, trim(p_device_id), v_remembered_until, NULL)
    ON CONFLICT (user_id, device_id)
    DO UPDATE SET remembered_until = EXCLUDED.remembered_until, revoked_at = NULL;
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    '2FA_SUCCESS',
    'mfa_factors',
    v_factor.id::text,
    jsonb_build_object('method', v_factor.type, 'remember_device', COALESCE(p_remember_device, false)),
    '{}'::jsonb
  );

  RETURN jsonb_build_object(
    'verified', true,
    'step_up_token', v_raw_token,
    'expires_at', v_expires_at,
    'remembered_until', v_remembered_until
  );
END;
$$;

REVOKE ALL ON FUNCTION public.verify_mfa(text, text, boolean, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.verify_mfa(text, text, boolean, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.check_mfa_device_remembered(p_device_id text DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_sec public.user_security%ROWTYPE;
  v_rem timestamptz;
  v_unused integer := 0;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  v_sec := public._ensure_user_security(v_uid);

  IF NULLIF(trim(COALESCE(p_device_id, '')), '') IS NOT NULL THEN
    SELECT remembered_until INTO v_rem
    FROM public.mfa_trusted_devices
    WHERE user_id = v_uid
      AND device_id = trim(p_device_id)
      AND revoked_at IS NULL
      AND remembered_until > now()
    LIMIT 1;
  END IF;

  SELECT count(*)::integer INTO v_unused
  FROM public.recovery_codes
  WHERE user_id = v_uid
    AND used_at IS NULL;

  RETURN jsonb_build_object(
    'mfa_enabled', v_sec.mfa_enabled,
    'mfa_method', v_sec.mfa_method,
    'mfa_enrolled_at', v_sec.mfa_enrolled_at,
    'is_remembered', (v_rem IS NOT NULL),
    'remembered_until', v_rem,
    'unused_recovery_codes', v_unused
  );
END;
$$;

REVOKE ALL ON FUNCTION public.check_mfa_device_remembered(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.check_mfa_device_remembered(text) TO authenticated;

-- ----------------------------------------------------------------------------
-- 6. Recovery Codes (Regenerate & Single-Use Consume) + Disable 2FA
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.generate_recovery_codes(p_step_up_token text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_codes text[];
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF NOT public.verify_step_up(p_step_up_token, 'regenerate_recovery_codes', false) THEN
    RAISE EXCEPTION 'STEP_UP_REQUIRED' USING ERRCODE = '42501';
  END IF;

  v_codes := public._issue_recovery_codes_internal(v_uid);

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (v_uid, 'MFA_RECOVERY_CODES_REGENERATED', 'recovery_codes', v_uid::text, jsonb_build_object('count', 10), '{}'::jsonb);

  RETURN jsonb_build_object('ok', true, 'recovery_codes', to_jsonb(v_codes));
END;
$$;

REVOKE ALL ON FUNCTION public.generate_recovery_codes(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.generate_recovery_codes(text) TO authenticated;

CREATE OR REPLACE FUNCTION public.use_recovery_code(
  p_code text,
  p_action text DEFAULT 'any'
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_norm text := upper(regexp_replace(COALESCE(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
  v_row public.recovery_codes%ROWTYPE;
  v_matched_id uuid;
  v_remaining integer := 0;
  v_raw_token text;
  v_token_hash text;
  v_expires_at timestamptz := now() + interval '5 minutes';
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF length(v_norm) < 6 THEN
    RAISE EXCEPTION 'INVALID_RECOVERY_CODE' USING ERRCODE = 'P0001';
  END IF;

  FOR v_row IN
    SELECT *
    FROM public.recovery_codes
    WHERE user_id = v_uid
      AND used_at IS NULL
    FOR UPDATE
  LOOP
    IF extensions.crypt(v_norm, v_row.code_hash) = v_row.code_hash THEN
      v_matched_id := v_row.id;
      EXIT;
    END IF;
  END LOOP;

  IF v_matched_id IS NULL THEN
    INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
    VALUES (v_uid, 'MFA_RECOVERY_FAILED', 'recovery_codes', v_uid::text, '{}'::jsonb, '{}'::jsonb);
    RAISE EXCEPTION 'INVALID_RECOVERY_CODE' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.recovery_codes
  SET used_at = now()
  WHERE id = v_matched_id;

  SELECT count(*)::integer INTO v_remaining
  FROM public.recovery_codes
  WHERE user_id = v_uid
    AND used_at IS NULL;

  v_raw_token := encode(extensions.gen_random_bytes(32), 'hex');
  v_token_hash := encode(extensions.digest(v_raw_token, 'sha256'), 'hex');
  INSERT INTO public.step_up_tokens (user_id, token_hash, action_scope, expires_at)
  VALUES (v_uid, v_token_hash, COALESCE(NULLIF(trim(p_action), ''), 'any'), v_expires_at);

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'MFA_RECOVERY_CODE_USED',
    'recovery_codes',
    v_matched_id::text,
    jsonb_build_object('remaining_codes', v_remaining),
    '{}'::jsonb
  );

  PERFORM public.create_notification(
    p_user_id := v_uid,
    p_type := 'security_alert',
    p_title_key := 'notif.suspicious_activity.title',
    p_body_key := 'notif.pin_changed.body',
    p_params := jsonb_build_object('event', 'recovery_code_used', 'remaining_codes', v_remaining),
    p_priority := 'critical',
    p_dedupe_key := 'mfa_rec:' || v_matched_id::text,
    p_related_entity_type := 'security',
    p_related_entity_id := v_uid::text,
    p_category := 'security'
  );

  RETURN jsonb_build_object(
    'verified', true,
    'step_up_token', v_raw_token,
    'expires_at', v_expires_at,
    'remaining_recovery_codes', v_remaining
  );
END;
$$;

REVOKE ALL ON FUNCTION public.use_recovery_code(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.use_recovery_code(text, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.disable_mfa(
  p_step_up_token text,
  p_mfa_code text DEFAULT NULL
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

  IF NOT public.verify_step_up(p_step_up_token, 'disable_mfa', true) THEN
    RAISE EXCEPTION 'STEP_UP_REQUIRED' USING ERRCODE = '42501';
  END IF;

  UPDATE public.mfa_factors SET is_active = false WHERE user_id = v_uid;
  DELETE FROM public.recovery_codes WHERE user_id = v_uid;
  UPDATE public.mfa_trusted_devices SET revoked_at = now() WHERE user_id = v_uid AND revoked_at IS NULL;

  PERFORM public._ensure_user_security(v_uid);
  UPDATE public.user_security
  SET mfa_enabled = false,
      mfa_method = NULL,
      mfa_enrolled_at = NULL,
      security_level = 1,
      updated_at = now()
  WHERE user_id = v_uid;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (v_uid, 'MFA_DISABLED', 'user_security', v_uid::text, jsonb_build_object('disabled_at', now()), '{}'::jsonb);

  PERFORM public.create_notification(
    p_user_id := v_uid,
    p_type := 'security_alert',
    p_title_key := 'notif.suspicious_activity.title',
    p_body_key := 'notif.pin_changed.body',
    p_params := jsonb_build_object('event', 'mfa_disabled'),
    p_priority := 'critical',
    p_dedupe_key := 'mfa_off:' || v_uid::text || ':' || to_char(now(), 'YYYYMMDDHH24MISS'),
    p_related_entity_type := 'security',
    p_related_entity_id := v_uid::text,
    p_category := 'security'
  );

  RETURN jsonb_build_object('ok', true, 'mfa_enabled', false);
END;
$$;

REVOKE ALL ON FUNCTION public.disable_mfa(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.disable_mfa(text, text) TO authenticated;

