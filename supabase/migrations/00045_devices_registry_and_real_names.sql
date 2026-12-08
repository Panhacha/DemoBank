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

