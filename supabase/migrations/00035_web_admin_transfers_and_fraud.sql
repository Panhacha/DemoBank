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
