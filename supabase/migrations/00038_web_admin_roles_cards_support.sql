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
      p_rendered_title := 'ឆ្លើយតបសំណើជំនួយ ' || v_row.ticket_number,
      p_rendered_body := COALESCE(NULLIF(trim(p_reply), ''), 'ស្ថានភាពសំណើ៖ ' || v_status)
    );
  END IF;

  RETURN to_jsonb(v_row);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_reply_ticket(uuid, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_reply_ticket(uuid, text, text) TO authenticated;

