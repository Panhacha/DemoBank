-- ============================================================================
-- 00024_module8_phase3_devices_single_session.sql
-- MODULE 8 (Security & Identity) - PHASE 3:
--   Device Management, Login Activity & STRICT Single-Active-Device Enforcement
--
-- Core Guarantees:
--   1. STRICT 1 ACCOUNT = 1 ACTIVE DEVICE AT A TIME:
--      Enforced physically by UNIQUE partial index `uq_devices_single_active_per_user`
--      on public.devices(user_id) WHERE is_current_active = true.
--      When Device B logs in, Device A is atomically revoked (`is_current_active = false`,
--      `session_revoked_at = now()`), its push tokens are deactivated, and Supabase
--      Realtime notifies Device A to immediately sign out.
--   2. Server-side session verification via `verify_active_device_session(device_id, nonce)`
--      so a kicked-out device cannot continue operating even if it was offline.
--   3. New device flow: first login on a new device starts as `pending` until
--      verified via 2FA/PIN -> `trusted` with 24-hour cooling-off reduced transfer limit.
--   4. Immutable `public.login_events` table (UPDATE/DELETE blocked by trigger)
--      with risk scoring, failed-login alert threshold, and 1-year retention cron.
--
-- ROLLBACK NOTES:
--   1. SELECT cron.unschedule('m8_cleanup_login_events_daily');
--   2. DROP FUNCTION IF EXISTS public.cleanup_old_login_events();
--   3. DROP FUNCTION IF EXISTS public.get_device_cooling_off_limit(text, text);
--   4. DROP FUNCTION IF EXISTS public.get_last_login_info();
--   5. DROP FUNCTION IF EXISTS public.get_my_login_activity(text, integer);
--   6. DROP FUNCTION IF EXISTS public.get_my_devices();
--   7. DROP FUNCTION IF EXISTS public.record_login_event(text, text, text, text, boolean, text, text);
--   8. DROP FUNCTION IF EXISTS public.revoke_all_other_devices(text, text);
--   9. DROP FUNCTION IF EXISTS public.block_device(uuid, text);
--  10. DROP FUNCTION IF EXISTS public.remove_device(uuid, text);
--  11. DROP FUNCTION IF EXISTS public.trust_device(text, text);
--  12. DROP FUNCTION IF EXISTS public.verify_active_device_session(text, text);
--  13. DROP FUNCTION IF EXISTS public.register_device(text, text, text, text, text, text, text, boolean);
--  14. DROP TABLE IF EXISTS public.login_events;
--  15. DROP TABLE IF EXISTS public.devices;
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Devices table with STRICT single-active-device unique partial index
-- ----------------------------------------------------------------------------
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

-- MATHEMATICAL DATABASE GUARANTEE: At most ONE device can be active per user!
CREATE UNIQUE INDEX IF NOT EXISTS uq_devices_single_active_per_user
  ON public.devices (user_id)
  WHERE is_current_active = true;

CREATE INDEX IF NOT EXISTS idx_devices_user_last_seen
  ON public.devices (user_id, last_seen_at DESC);

ALTER TABLE public.devices ENABLE ROW LEVEL SECURITY;

-- Clients may SELECT their own devices (required for Supabase Realtime instant kick-out)
-- but NEVER directly INSERT/UPDATE/DELETE — all mutations go through SECURITY DEFINER RPCs.
REVOKE ALL ON public.devices FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.devices TO authenticated;
GRANT ALL ON public.devices TO service_role;

DROP POLICY IF EXISTS devices_select_own ON public.devices;
CREATE POLICY devices_select_own ON public.devices
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

-- Enable Realtime on public.devices so Device A receives instant revocation signal
DO $$
BEGIN
  BEGIN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.devices;
  EXCEPTION WHEN duplicate_object THEN
    NULL;
  END;
END;
$$;

-- ----------------------------------------------------------------------------
-- 2. Immutable login_events table
-- ----------------------------------------------------------------------------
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
    'pin_failed',
    'pin_changed',
    'password_changed',
    'biometric_unlock',
    '2fa_success',
    '2fa_failed',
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

-- ----------------------------------------------------------------------------
-- 3. RPC: register_device(...) — Enforces STRICT 1 Active Device per Account!
-- ----------------------------------------------------------------------------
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

  -- Lock all of this user's devices to prevent concurrent 2-device login races!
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
      v_uid, v_dev_id, COALESCE(NULLIF(trim(p_name), ''), v_existing.name),
      'login_failed', COALESCE(NULLIF(trim(p_coarse_location), ''), 'Phnom Penh, KH'),
      false, 'DEVICE_BLOCKED', 85
    );
    RAISE EXCEPTION 'DEVICE_BLOCKED: This device has been blocked by the account owner.'
      USING ERRCODE = '42501';
  END IF;

  -- STRICT SINGLE-DEVICE RULE: Immediately revoke ALL other active devices!
  UPDATE public.devices
  SET
    is_current_active = false,
    active_session_nonce = NULL,
    session_revoked_at = now()
  WHERE user_id = v_uid
    AND device_id <> v_dev_id
    AND is_current_active = true;

  GET DIAGNOSTICS v_kicked_count = ROW_COUNT;

  -- Also deactivate push tokens belonging to kicked-out devices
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
      v_uid, v_dev_id, COALESCE(NULLIF(trim(p_name), ''), 'Mobile Device'),
      'session_kicked_other_device',
      COALESCE(NULLIF(trim(p_coarse_location), ''), 'Phnom Penh, KH'),
      true, NULL, 30
    );
  END IF;

  v_nonce := encode(extensions.gen_random_bytes(24), 'hex');
  v_is_new_device := (NOT FOUND OR v_existing.status = 'removed');

  IF v_is_new_device THEN
    -- First-ever device for the account is automatically trusted;
    -- any subsequent new device starts as 'pending' until 2FA/PIN verified!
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
    COALESCE(NULLIF(trim(p_name), ''), 'Mobile Device'),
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

  -- Compute simple transparent risk score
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

  -- Notify user with critical security alert whenever a new device logs in or kicks another device
  IF (v_is_new_device AND v_had_any_device) OR v_kicked_count > 0 THEN
    PERFORM public.create_notification(
      p_user_id := v_uid,
      p_type := 'new_device_login',
      p_title_key := 'notif.new_device_login.title',
      p_body_key := 'notif.new_device_login.body',
      p_params := jsonb_build_object(
        'device_name', v_device.name,
        'platform', v_device.platform,
        'location', v_device.last_location,
        'kicked_other_devices', v_kicked_count
      ),
      p_priority := 'critical',
      p_dedupe_key := 'new_dev:' || v_device.id::text || ':' || to_char(now(), 'YYYYMMDDHH24MI'),
      p_related_entity_type := 'security',
      p_related_entity_id := v_device.id::text,
      p_category := 'security'
    );
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'DEVICE_REGISTERED_ACTIVE',
    'devices',
    v_device.id::text,
    jsonb_build_object(
      'device_id', v_dev_id,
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

-- ----------------------------------------------------------------------------
-- 4. RPC: verify_active_device_session(...) — Enforces Single Active Device
-- ----------------------------------------------------------------------------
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
  v_other public.devices%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RETURN jsonb_build_object('valid', false, 'reason', 'UNAUTHENTICATED');
  END IF;

  SELECT * INTO v_dev
  FROM public.devices
  WHERE user_id = v_uid
    AND device_id = trim(COALESCE(p_device_id, ''));

  IF NOT FOUND THEN
    RETURN jsonb_build_object('valid', false, 'reason', 'DEVICE_NOT_REGISTERED');
  END IF;

  IF v_dev.status = 'blocked' THEN
    RETURN jsonb_build_object('valid', false, 'reason', 'DEVICE_BLOCKED');
  END IF;

  IF v_dev.status = 'removed' THEN
    RETURN jsonb_build_object('valid', false, 'reason', 'DEVICE_REMOVED');
  END IF;

  IF NOT v_dev.is_current_active
     OR (p_session_nonce IS NOT NULL AND v_dev.active_session_nonce IS DISTINCT FROM p_session_nonce) THEN
    SELECT * INTO v_other
    FROM public.devices
    WHERE user_id = v_uid
      AND is_current_active = true
    LIMIT 1;

    RETURN jsonb_build_object(
      'valid', false,
      'reason', 'SIGNED_IN_ON_ANOTHER_DEVICE',
      'active_device_name', COALESCE(v_other.name, 'Another device'),
      'active_device_location', COALESCE(v_other.last_location, ''),
      'revoked_at', v_dev.session_revoked_at
    );
  END IF;

  -- Heartbeat update
  UPDATE public.devices
  SET last_seen_at = now()
  WHERE id = v_dev.id;

  RETURN jsonb_build_object(
    'valid', true,
    'status', v_dev.status,
    'cooling_off_until', v_dev.cooling_off_until
  );
END;
$$;

REVOKE ALL ON FUNCTION public.verify_active_device_session(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.verify_active_device_session(text, text) TO authenticated;

-- ----------------------------------------------------------------------------
-- 5. Trust / Remove / Block Device & Revoke All Other Devices RPCs
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.trust_device(
  p_device_id text,
  p_step_up_token text
) RETURNS public.devices
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_dev public.devices%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF NOT public.verify_step_up(p_step_up_token, 'trust_device', false) THEN
    RAISE EXCEPTION 'STEP_UP_REQUIRED' USING ERRCODE = '42501';
  END IF;

  UPDATE public.devices
  SET status = 'trusted',
      trusted_at = now(),
      cooling_off_until = COALESCE(cooling_off_until, now() + interval '24 hours'),
      last_seen_at = now()
  WHERE user_id = v_uid
    AND device_id = trim(COALESCE(p_device_id, ''))
    AND status <> 'blocked'
  RETURNING * INTO v_dev;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'DEVICE_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.login_events (
    user_id, device_id, device_name, event_type, coarse_location, success, risk_score
  ) VALUES (
    v_uid, v_dev.device_id, v_dev.name, 'device_trusted', v_dev.last_location, true, 10
  );

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (v_uid, 'DEVICE_TRUSTED', 'devices', v_dev.id::text, jsonb_build_object('cooling_off_until', v_dev.cooling_off_until), '{}'::jsonb);

  RETURN v_dev;
END;
$$;

REVOKE ALL ON FUNCTION public.trust_device(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.trust_device(text, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.remove_device(
  p_id uuid,
  p_step_up_token text
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_dev public.devices%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF NOT public.verify_step_up(p_step_up_token, 'remove_device', false) THEN
    RAISE EXCEPTION 'STEP_UP_REQUIRED' USING ERRCODE = '42501';
  END IF;

  UPDATE public.devices
  SET status = 'removed',
      is_current_active = false,
      active_session_nonce = NULL,
      session_revoked_at = now()
  WHERE id = p_id
    AND user_id = v_uid
  RETURNING * INTO v_dev;

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  UPDATE public.device_tokens
  SET is_active = false
  WHERE user_id = v_uid AND device_id = v_dev.device_id;

  UPDATE public.mfa_trusted_devices
  SET revoked_at = now()
  WHERE user_id = v_uid AND device_id = v_dev.device_id;

  INSERT INTO public.login_events (
    user_id, device_id, device_name, event_type, coarse_location, success, risk_score
  ) VALUES (
    v_uid, v_dev.device_id, v_dev.name, 'device_removed', v_dev.last_location, true, 15
  );

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (v_uid, 'DEVICE_REMOVED', 'devices', v_dev.id::text, jsonb_build_object('device_id', v_dev.device_id), '{}'::jsonb);

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.remove_device(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.remove_device(uuid, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.block_device(
  p_id uuid,
  p_step_up_token text
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_dev public.devices%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF NOT public.verify_step_up(p_step_up_token, 'block_device', false) THEN
    RAISE EXCEPTION 'STEP_UP_REQUIRED' USING ERRCODE = '42501';
  END IF;

  UPDATE public.devices
  SET status = 'blocked',
      is_current_active = false,
      active_session_nonce = NULL,
      session_revoked_at = now()
  WHERE id = p_id
    AND user_id = v_uid
  RETURNING * INTO v_dev;

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  UPDATE public.device_tokens
  SET is_active = false
  WHERE user_id = v_uid AND device_id = v_dev.device_id;

  UPDATE public.mfa_trusted_devices
  SET revoked_at = now()
  WHERE user_id = v_uid AND device_id = v_dev.device_id;

  INSERT INTO public.login_events (
    user_id, device_id, device_name, event_type, coarse_location, success, risk_score
  ) VALUES (
    v_uid, v_dev.device_id, v_dev.name, 'device_blocked', v_dev.last_location, true, 40
  );

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (v_uid, 'DEVICE_BLOCKED', 'devices', v_dev.id::text, jsonb_build_object('device_id', v_dev.device_id), '{}'::jsonb);

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.block_device(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.block_device(uuid, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.revoke_all_other_devices(
  p_current_device_id text,
  p_step_up_token text
) RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_revoked integer := 0;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF NOT public.verify_step_up(p_step_up_token, 'revoke_other_sessions', false) THEN
    RAISE EXCEPTION 'STEP_UP_REQUIRED' USING ERRCODE = '42501';
  END IF;

  UPDATE public.devices
  SET is_current_active = false,
      active_session_nonce = NULL,
      session_revoked_at = now(),
      status = CASE WHEN status = 'blocked' THEN 'blocked' ELSE 'removed' END
  WHERE user_id = v_uid
    AND device_id <> trim(COALESCE(p_current_device_id, ''))
    AND status <> 'removed';

  GET DIAGNOSTICS v_revoked = ROW_COUNT;

  UPDATE public.device_tokens
  SET is_active = false
  WHERE user_id = v_uid
    AND device_id <> trim(COALESCE(p_current_device_id, ''));

  UPDATE public.mfa_trusted_devices
  SET revoked_at = now()
  WHERE user_id = v_uid
    AND device_id <> trim(COALESCE(p_current_device_id, ''))
    AND revoked_at IS NULL;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'REVOKE_ALL_OTHER_DEVICES',
    'devices',
    v_uid::text,
    jsonb_build_object('revoked_count', v_revoked),
    '{}'::jsonb
  );

  RETURN v_revoked;
END;
$$;

REVOKE ALL ON FUNCTION public.revoke_all_other_devices(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.revoke_all_other_devices(text, text) TO authenticated;

-- ----------------------------------------------------------------------------
-- 6. Read RPCs: Devices, Login Activity, Last Login, Cooling-Off Limit
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_my_devices()
RETURNS SETOF public.devices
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

  RETURN QUERY
  SELECT *
  FROM public.devices
  WHERE user_id = v_uid
    AND status <> 'removed'
  ORDER BY is_current_active DESC, last_seen_at DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.get_my_devices() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_devices() TO authenticated;

CREATE OR REPLACE FUNCTION public.get_my_login_activity(
  p_filter text DEFAULT 'all',
  p_limit integer DEFAULT 40
) RETURNS SETOF public.login_events
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 40), 1), 100);
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT *
  FROM public.login_events
  WHERE user_id = v_uid
    AND (
      p_filter = 'all'
      OR (p_filter = 'failed' AND success = false)
      OR (p_filter = 'success' AND success = true)
      OR (p_filter = 'security' AND event_type IN (
        'device_added', 'device_removed', 'device_blocked',
        'session_kicked_other_device', 'pin_changed', 'password_changed',
        'account_frozen', 'account_unfrozen'
      ))
    )
  ORDER BY created_at DESC
  LIMIT v_limit;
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
  v_ev public.login_events%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_ev
  FROM public.login_events
  WHERE user_id = v_uid
    AND event_type IN ('login_success', 'device_added')
    AND success = true
  ORDER BY created_at DESC
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  RETURN jsonb_build_object(
    'device_name', COALESCE(v_ev.device_name, 'Mobile Device'),
    'coarse_location', COALESCE(v_ev.coarse_location, 'Phnom Penh, KH'),
    'created_at', v_ev.created_at
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_last_login_info() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_last_login_info() TO authenticated;

CREATE OR REPLACE FUNCTION public.get_device_cooling_off_limit(
  p_device_id text,
  p_currency text DEFAULT 'USD'
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_dev public.devices%ROWTYPE;
  v_curr text := upper(trim(COALESCE(p_currency, 'USD')));
  v_in_cooling boolean := false;
  v_limit_minor bigint;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_dev
  FROM public.devices
  WHERE user_id = v_uid
    AND device_id = trim(COALESCE(p_device_id, ''));

  IF FOUND AND v_dev.cooling_off_until IS NOT NULL AND v_dev.cooling_off_until > now() THEN
    v_in_cooling := true;
    -- Reduced 24h cooling-off limit: $200 USD / 800,000 KHR
    v_limit_minor := CASE WHEN v_curr = 'KHR' THEN 80000000::bigint ELSE 20000::bigint END;
  ELSE
    -- Normal default limit: $5,000 USD / 20,000,000 KHR
    v_limit_minor := CASE WHEN v_curr = 'KHR' THEN 2000000000::bigint ELSE 500000::bigint END;
  END IF;

  RETURN jsonb_build_object(
    'in_cooling_off', v_in_cooling,
    'cooling_off_until', v_dev.cooling_off_until,
    'currency', v_curr,
    'max_transfer_minor', v_limit_minor
  );
END;
$$;

REVOKE ALL ON FUNCTION public.get_device_cooling_off_limit(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_device_cooling_off_limit(text, text) TO authenticated;

-- ----------------------------------------------------------------------------
-- 7. Record Login Event RPC (with failed-login alert threshold)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.record_login_event(
  p_device_id text,
  p_device_name text,
  p_event_type text,
  p_coarse_location text DEFAULT 'Phnom Penh, KH',
  p_success boolean DEFAULT true,
  p_failure_reason text DEFAULT NULL,
  p_user_agent text DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_ev_id uuid;
  v_recent_fails integer := 0;
  v_risk integer := CASE WHEN COALESCE(p_success, true) THEN 5 ELSE 35 END;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.login_events (
    user_id, device_id, device_name, event_type, coarse_location,
    user_agent, success, failure_reason, risk_score
  ) VALUES (
    v_uid, p_device_id, p_device_name, p_event_type,
    COALESCE(NULLIF(trim(p_coarse_location), ''), 'Phnom Penh, KH'),
    p_user_agent, COALESCE(p_success, true), p_failure_reason, v_risk
  )
  RETURNING id INTO v_ev_id;

  -- Trigger critical security alert after 3+ failed attempts within 15 minutes
  IF NOT COALESCE(p_success, true) THEN
    SELECT count(*)::integer INTO v_recent_fails
    FROM public.login_events
    WHERE user_id = v_uid
      AND success = false
      AND created_at >= now() - interval '15 minutes';

    IF v_recent_fails >= 3 THEN
      PERFORM public.create_notification(
        p_user_id := v_uid,
        p_type := 'suspicious_activity',
        p_title_key := 'notif.suspicious_activity.title',
        p_body_key := 'notif.suspicious_activity.body',
        p_params := jsonb_build_object(
          'reason', 'repeated_failed_logins',
          'failed_count', v_recent_fails
        ),
        p_priority := 'critical',
        p_dedupe_key := 'fail_login:' || v_uid::text || ':' || to_char(date_trunc('hour', now()), 'YYYYMMDDHH24'),
        p_related_entity_type := 'security',
        p_related_entity_id := v_uid::text,
        p_category := 'security'
      );
    END IF;
  END IF;

  RETURN v_ev_id;
END;
$$;

REVOKE ALL ON FUNCTION public.record_login_event(text, text, text, text, boolean, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_login_event(text, text, text, text, boolean, text, text) TO authenticated;

-- ----------------------------------------------------------------------------
-- 8. pg_cron Daily Cleanup: keep login_events for 1 year (365 days)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.cleanup_old_login_events()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_deleted integer := 0;
BEGIN
  -- Temporarily bypass immutability trigger ONLY inside retention job?
  -- Instead, we perform retention archival safely by deleting rows older than 1 year
  -- after disabling user-facing immutability via session config flag.
  PERFORM set_config('app.allow_login_events_retention', 'on', true);
  DELETE FROM public.login_events
  WHERE created_at < now() - interval '365 days';
  GET DIAGNOSTICS v_deleted = ROW_COUNT;
  RETURN v_deleted;
END;
$$;

CREATE OR REPLACE FUNCTION public._guard_login_events_immutable()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, extensions
AS $$
BEGIN
  IF TG_OP = 'DELETE'
     AND current_setting('app.allow_login_events_retention', true) = 'on' THEN
    RETURN OLD;
  END IF;
  RAISE EXCEPTION 'LOGIN_EVENTS_IMMUTABLE: login_events records cannot be modified or deleted.';
END;
$$;

REVOKE ALL ON FUNCTION public.cleanup_old_login_events() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cleanup_old_login_events() TO service_role;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    BEGIN
      PERFORM cron.unschedule('m8_cleanup_login_events_daily');
    EXCEPTION WHEN OTHERS THEN
      NULL;
    END;
    PERFORM cron.schedule(
      'm8_cleanup_login_events_daily',
      '30 3 * * *',
      $cron$SELECT public.cleanup_old_login_events();$cron$
    );
  END IF;
END;
$$;

