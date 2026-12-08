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
      p_rendered_title := 'បច្ចុប្បន្នភាពផ្ទេរប្រាក់អន្តរជាតិ ' || COALESCE(v_swift_ref, ''),
      p_rendered_body := 'ស្ថានភាព៖ ' || upper(v_status) || CASE WHEN p_reason IS NOT NULL AND trim(p_reason) <> '' THEN ' — ' || trim(p_reason) ELSE '' END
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

