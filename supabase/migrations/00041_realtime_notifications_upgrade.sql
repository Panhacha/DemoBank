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
    p_title := 'បានចេញកាតថ្មី •••• ' || v_last4,
    p_body := v_card.card_brand || ' (' || v_card.card_label || ') ត្រូវបានបង្កើត និងបើកប្រើជូនអ្នក។',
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
    WHEN v_next_status = 'blocked' THEN 'កាត •••• ' || v_card.card_last4 || ' ត្រូវបានបិទ'
    WHEN v_next_status = 'frozen' THEN 'កាត •••• ' || v_card.card_last4 || ' ត្រូវបានបង្កក'
    WHEN v_next_status = 'active' THEN 'កាត •••• ' || v_card.card_last4 || ' ដំណើរការវិញ'
    ELSE 'ការកំណត់កាត •••• ' || v_card.card_last4 || ' ត្រូវបានកែប្រែ'
  END;

  v_body := CASE
    WHEN v_next_status IN ('blocked', 'frozen') THEN COALESCE(NULLIF(trim(p_reason), ''), 'Admin បានកែប្រែស្ថានភាពសុវត្ថិភាពកាតរបស់អ្នក។')
    ELSE 'ស្ថានភាពកាត និងកម្រិតប្រើប្រាស់ត្រូវបានធ្វើបច្ចុប្បន្នភាពដោយ Admin។'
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
    p_title := 'ឆ្លើយតបសំណើជំនួយ ' || v_row.ticket_number,
    p_body := COALESCE(NULLIF(trim(p_reply), ''), 'ស្ថានភាពសំណើ៖ ' || upper(v_status)),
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
      p_title := 'ផ្ទេរប្រាក់ជោគជ័យ ' || v_amount_fmt,
      p_body := 'អ្នកបានផ្ទេរប្រាក់ ' || v_amount_fmt || ' ទៅកាន់ ' || v_to_name,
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
      p_title := 'ទទួលបានប្រាក់ ' || v_amount_fmt,
      p_body := 'អ្នកបានទទួលប្រាក់ចំនួន ' || v_amount_fmt || ' ចូលគណនីរបស់អ្នក។',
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

