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

