-- 00034_web_admin_users_and_lock.sql
-- Web Admin Portal - Phase 3: User Directory, 360° User Inspection, Real Lock & Unlock RPCs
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
      p_rendered_title := 'គណនីត្រូវបានផ្អាកបណ្តោះអាសន្ន (Account Locked)',
      p_rendered_body := 'គណនីរបស់អ្នកត្រូវបានផ្អាកដោយអ្នកគ្រប់គ្រងប្រព័ន្ធ៖ ' || v_clean_reason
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
      p_rendered_title := 'គណនីត្រូវបានដោះសោវិញ (Account Restored)',
      p_rendered_body := 'គណនីរបស់អ្នកត្រូវបានបើកដំណើរការវិញដោយអ្នកគ្រប់គ្រងប្រព័ន្ធ៖ ' || v_clean_reason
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

