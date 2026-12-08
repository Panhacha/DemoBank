-- 00037_web_admin_audit_and_notifications.sql
-- Web Admin Portal - Phase 6: Global Audit Logs Explorer & Admin Targeted / Broadcast Notifications
-- Scope: Supabase backend only (zero changes to Flutter mobile app code)

-- ============================================================================
-- 1. RPC: admin_list_audit_logs(...)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_list_audit_logs(
  p_search text DEFAULT NULL,
  p_action text DEFAULT 'all',
  p_limit integer DEFAULT 100,
  p_offset integer DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_search text := NULLIF(trim(COALESCE(p_search, '')), '');
  v_action text := COALESCE(NULLIF(trim(p_action), ''), 'all');
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 100), 1), 200);
  v_offset integer := GREATEST(COALESCE(p_offset, 0), 0);
  v_total bigint := 0;
  v_logs jsonb := '[]'::jsonb;
  v_actions jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(act ORDER BY act ASC), '[]'::jsonb)
  INTO v_actions
  FROM (
    SELECT DISTINCT action AS act
    FROM public.audit_logs
    WHERE action IS NOT NULL
    ORDER BY action ASC
    LIMIT 100
  ) a;

  SELECT COUNT(*) INTO v_total
  FROM public.audit_logs al
  LEFT JOIN public.profiles p ON p.id = al.user_id
  LEFT JOIN auth.users u ON u.id = al.user_id
  WHERE (
    v_search IS NULL
    OR al.action ILIKE '%' || v_search || '%'
    OR COALESCE(al.entity_type, '') ILIKE '%' || v_search || '%'
    OR COALESCE(al.entity_id, '') ILIKE '%' || v_search || '%'
    OR COALESCE(p.full_name, '') ILIKE '%' || v_search || '%'
    OR COALESCE(u.email, '') ILIKE '%' || v_search || '%'
    OR COALESCE(al.details::text, al.metadata::text, '') ILIKE '%' || v_search || '%'
  )
  AND (lower(v_action) = 'all' OR al.action = v_action);

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_logs
  FROM (
    SELECT jsonb_build_object(
      'id', al.id,
      'user_id', al.user_id,
      'user_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'System'),
      'user_email', u.email,
      'action', al.action,
      'entity_type', al.entity_type,
      'entity_id', al.entity_id,
      'details', COALESCE(al.details, al.metadata, '{}'::jsonb),
      'ip_address', al.ip_address,
      'created_at', al.created_at
    ) AS row_obj
    FROM public.audit_logs al
    LEFT JOIN public.profiles p ON p.id = al.user_id
    LEFT JOIN auth.users u ON u.id = al.user_id
    WHERE (
      v_search IS NULL
      OR al.action ILIKE '%' || v_search || '%'
      OR COALESCE(al.entity_type, '') ILIKE '%' || v_search || '%'
      OR COALESCE(al.entity_id, '') ILIKE '%' || v_search || '%'
      OR COALESCE(p.full_name, '') ILIKE '%' || v_search || '%'
      OR COALESCE(u.email, '') ILIKE '%' || v_search || '%'
      OR COALESCE(al.details::text, al.metadata::text, '') ILIKE '%' || v_search || '%'
    )
    AND (lower(v_action) = 'all' OR al.action = v_action)
    ORDER BY al.created_at DESC
    LIMIT v_limit OFFSET v_offset
  ) sub;

  RETURN jsonb_build_object(
    'total', v_total,
    'actions', v_actions,
    'logs', v_logs
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_audit_logs(text, text, integer, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_audit_logs(text, text, integer, integer) TO authenticated;

-- ============================================================================
-- 2. RPC: admin_send_notification(...) & Sent History
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_send_notification(
  p_target_user_id uuid DEFAULT NULL,
  p_title text DEFAULT '',
  p_body text DEFAULT '',
  p_priority text DEFAULT 'normal',
  p_category text DEFAULT 'system'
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
  v_category text := CASE
    WHEN lower(COALESCE(p_category, 'system')) IN ('security', 'transaction', 'system', 'promotion')
    THEN lower(p_category)
    ELSE 'system'
  END;
  v_has_create_notif boolean;
  v_sent_count integer := 0;
  v_rec record;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF v_title = '' OR v_body = '' THEN
    RAISE EXCEPTION 'TITLE_AND_BODY_REQUIRED' USING ERRCODE = '22023';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'create_notification'
  ) INTO v_has_create_notif;

  IF p_target_user_id IS NOT NULL THEN
    IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = p_target_user_id) THEN
      RAISE EXCEPTION 'USER_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;

    IF v_has_create_notif THEN
      PERFORM public.create_notification(
        p_user_id := p_target_user_id,
        p_type := CASE WHEN v_category = 'security' THEN 'security_alert' ELSE 'system_announcement' END,
        p_title_key := 'notif.admin_message.title',
        p_body_key := 'notif.admin_message.body',
        p_params := jsonb_build_object('admin_id', v_admin_id),
        p_priority := v_priority,
        p_related_entity_type := 'admin_notification',
        p_related_entity_id := v_admin_id::text,
        p_category := v_category,
        p_rendered_title := v_title,
        p_rendered_body := v_body
      );
    END IF;
    v_sent_count := 1;
  ELSE
    -- Broadcast to all customer profiles
    FOR v_rec IN
      SELECT id FROM public.profiles WHERE role = 'customer'
    LOOP
      IF v_has_create_notif THEN
        PERFORM public.create_notification(
          p_user_id := v_rec.id,
          p_type := CASE WHEN v_category = 'security' THEN 'security_alert' ELSE 'system_announcement' END,
          p_title_key := 'notif.admin_broadcast.title',
          p_body_key := 'notif.admin_broadcast.body',
          p_params := jsonb_build_object('admin_id', v_admin_id),
          p_priority := v_priority,
          p_related_entity_type := 'admin_broadcast',
          p_related_entity_id := v_admin_id::text,
          p_category := v_category,
          p_rendered_title := v_title,
          p_rendered_body := v_body
        );
      END IF;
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
      'category', v_category,
      'sent_count', v_sent_count,
      'delivered_to_notifications_table', v_has_create_notif
    ),
    '{}'::jsonb
  );

  RETURN jsonb_build_object(
    'success', true,
    'sent_count', v_sent_count,
    'delivered_to_notifications_table', v_has_create_notif
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_send_notification(uuid, text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_send_notification(uuid, text, text, text, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_list_sent_notifications(
  p_limit integer DEFAULT 30
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 30), 1), 100);
  v_rows jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_rows
  FROM (
    SELECT jsonb_build_object(
      'id', al.id,
      'action', al.action,
      'target_user_id', al.details->>'target_user_id',
      'target_name', CASE
        WHEN (al.details->>'target_user_id') IS NULL THEN 'All Customers (Broadcast)'
        ELSE COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, u.email, 'User')
      END,
      'title', al.details->>'title',
      'body', al.details->>'body',
      'priority', COALESCE(al.details->>'priority', 'normal'),
      'category', COALESCE(al.details->>'category', 'system'),
      'sent_count', COALESCE((al.details->>'sent_count')::integer, 1),
      'created_at', al.created_at
    ) AS row_obj
    FROM public.audit_logs al
    LEFT JOIN public.profiles p ON p.id = al.user_id
    LEFT JOIN auth.users u ON u.id = al.user_id
    WHERE al.action IN ('ADMIN_SEND_NOTIFICATION', 'ADMIN_BROADCAST_NOTIFICATION')
    ORDER BY al.created_at DESC
    LIMIT v_limit
  ) sub;

  RETURN v_rows;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_sent_notifications(integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_sent_notifications(integer) TO authenticated;

