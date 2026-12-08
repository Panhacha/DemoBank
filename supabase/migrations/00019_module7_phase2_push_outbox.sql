-- ============================================================================
-- 00019_module7_phase2_push_outbox.sql
-- MODULE 7 (Notifications & Alerts) - PHASE 2: Push Notifications (FCM) & Outbox
--
-- Features:
--   1. Client RPCs: register_device_token(...) & unregister_device_token(...)
--      with cross-user stale token cleanup (a shared device never receives
--      a previous user's banking pushes).
--   2. Server-only (service_role) outbox RPCs used by Edge Function `send_push`:
--      - claim_pending_push_deliveries(...)
--      - record_push_delivery_result(...) with exponential retry backoff
--      - deactivate_invalid_fcm_token(...) automatic invalid token cleanup
--
-- ROLLBACK NOTES:
--   1. DROP FUNCTION IF EXISTS public.deactivate_invalid_fcm_token(text, text);
--   2. DROP FUNCTION IF EXISTS public.record_push_delivery_result(uuid, text, text, integer);
--   3. DROP FUNCTION IF EXISTS public.claim_pending_push_deliveries(uuid, integer);
--   4. DROP FUNCTION IF EXISTS public.unregister_device_token(text, text);
--   5. DROP FUNCTION IF EXISTS public.register_device_token(text, text, text, text);
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Client RPC: Register / refresh FCM device token
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.register_device_token(
  p_device_id text,
  p_fcm_token text,
  p_platform text,
  p_app_version text DEFAULT '1.0.0'
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_platform text := lower(trim(COALESCE(p_platform, 'android')));
  v_token_id uuid;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED';
  END IF;

  IF NULLIF(trim(COALESCE(p_device_id, '')), '') IS NULL THEN
    RAISE EXCEPTION 'INVALID_DEVICE_ID: device_id is required.';
  END IF;

  IF NULLIF(trim(COALESCE(p_fcm_token, '')), '') IS NULL THEN
    RAISE EXCEPTION 'INVALID_FCM_TOKEN: fcm_token is required.';
  END IF;

  IF v_platform NOT IN ('android', 'ios', 'web', 'macos', 'windows', 'linux') THEN
    v_platform := 'android';
  END IF;

  -- Security: deactivate this FCM token on any other user or stale device row
  -- so a previous account on the same physical phone never receives new pushes.
  UPDATE public.device_tokens
  SET is_active = false,
      last_seen_at = now()
  WHERE fcm_token = trim(p_fcm_token)
    AND (user_id <> v_uid OR device_id <> trim(p_device_id))
    AND is_active = true;

  INSERT INTO public.device_tokens (
    user_id,
    device_id,
    fcm_token,
    platform,
    app_version,
    last_seen_at,
    is_active
  ) VALUES (
    v_uid,
    trim(p_device_id),
    trim(p_fcm_token),
    v_platform,
    COALESCE(NULLIF(trim(p_app_version), ''), '1.0.0'),
    now(),
    true
  )
  ON CONFLICT (user_id, device_id)
  DO UPDATE SET
    fcm_token = EXCLUDED.fcm_token,
    platform = EXCLUDED.platform,
    app_version = EXCLUDED.app_version,
    last_seen_at = now(),
    is_active = true
  RETURNING id INTO v_token_id;

  RETURN v_token_id;
END;
$$;

REVOKE ALL ON FUNCTION public.register_device_token(text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.register_device_token(text, text, text, text) TO authenticated;

-- ----------------------------------------------------------------------------
-- 2. Client RPC: Unregister FCM token on logout
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.unregister_device_token(
  p_device_id text DEFAULT NULL,
  p_fcm_token text DEFAULT NULL
) RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_updated integer := 0;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED';
  END IF;

  IF NULLIF(trim(COALESCE(p_device_id, '')), '') IS NULL
     AND NULLIF(trim(COALESCE(p_fcm_token, '')), '') IS NULL THEN
    UPDATE public.device_tokens
    SET is_active = false,
        last_seen_at = now()
    WHERE user_id = v_uid
      AND is_active = true;
  ELSE
    UPDATE public.device_tokens
    SET is_active = false,
        last_seen_at = now()
    WHERE user_id = v_uid
      AND is_active = true
      AND (
        (p_device_id IS NOT NULL AND device_id = trim(p_device_id))
        OR (p_fcm_token IS NOT NULL AND fcm_token = trim(p_fcm_token))
      );
  END IF;

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  RETURN v_updated;
END;
$$;

REVOKE ALL ON FUNCTION public.unregister_device_token(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.unregister_device_token(text, text) TO authenticated;

-- ----------------------------------------------------------------------------
-- 3. Service-Role RPC: Claim due push deliveries for Edge Function `send_push`
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.claim_pending_push_deliveries(
  p_notification_id uuid DEFAULT NULL,
  p_limit integer DEFAULT 50
) RETURNS TABLE(
  delivery_id uuid,
  notification_id uuid,
  user_id uuid,
  type text,
  category text,
  priority text,
  title_key text,
  body_key text,
  rendered_title text,
  rendered_body text,
  safe_params jsonb,
  related_entity_type text,
  related_entity_id text,
  show_amount_in_push boolean,
  attempts integer,
  tokens jsonb
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 50), 1), 200);
BEGIN
  RETURN QUERY
  WITH due_deliveries AS (
    SELECT d.id, d.notification_id, d.attempts
    FROM public.notification_deliveries d
    WHERE d.channel = 'push'
      AND d.status = 'queued'
      AND d.scheduled_for <= now()
      AND d.attempts < 5
      AND (p_notification_id IS NULL OR d.notification_id = p_notification_id)
    ORDER BY d.scheduled_for ASC
    LIMIT v_limit
    FOR UPDATE OF d SKIP LOCKED
  )
  SELECT
    dd.id AS delivery_id,
    n.id AS notification_id,
    n.user_id,
    n.type,
    n.category,
    n.priority,
    n.title_key,
    n.body_key,
    n.rendered_title,
    n.rendered_body,
    public._sanitize_push_params(
      n.params,
      COALESCE(ns_type.show_amount_in_push, ns_global.show_amount_in_push, false)
    ) AS safe_params,
    n.related_entity_type,
    n.related_entity_id,
    COALESCE(ns_type.show_amount_in_push, ns_global.show_amount_in_push, false) AS show_amount_in_push,
    dd.attempts,
    COALESCE(
      (
        SELECT jsonb_agg(
          jsonb_build_object(
            'id', dt.id,
            'device_id', dt.device_id,
            'fcm_token', dt.fcm_token,
            'platform', dt.platform
          )
        )
        FROM public.device_tokens dt
        WHERE dt.user_id = n.user_id
          AND dt.is_active = true
      ),
      '[]'::jsonb
    ) AS tokens
  FROM due_deliveries dd
  JOIN public.notifications n ON n.id = dd.notification_id
  LEFT JOIN public.notification_settings ns_type
    ON ns_type.user_id = n.user_id AND ns_type.type = n.type
  LEFT JOIN public.notification_settings ns_global
    ON ns_global.user_id = n.user_id AND ns_global.type = '__global__';
END;
$$;

REVOKE ALL ON FUNCTION public.claim_pending_push_deliveries(uuid, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_pending_push_deliveries(uuid, integer) TO service_role;

-- ----------------------------------------------------------------------------
-- 4. Service-Role RPC: Record push delivery outcome with retry/backoff
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.record_push_delivery_result(
  p_delivery_id uuid,
  p_status text,
  p_error text DEFAULT NULL,
  p_retry_after_seconds integer DEFAULT NULL
) RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_status text := lower(trim(COALESCE(p_status, 'failed')));
BEGIN
  IF v_status NOT IN ('queued', 'sent', 'failed', 'skipped') THEN
    RAISE EXCEPTION 'INVALID_DELIVERY_STATUS: %', v_status;
  END IF;

  UPDATE public.notification_deliveries
  SET
    status = v_status,
    attempts = attempts + 1,
    last_error = left(COALESCE(p_error, ''), 500),
    sent_at = CASE WHEN v_status = 'sent' THEN now() ELSE sent_at END,
    scheduled_for = CASE
      WHEN v_status = 'queued' AND p_retry_after_seconds IS NOT NULL AND p_retry_after_seconds > 0
        THEN now() + make_interval(secs => p_retry_after_seconds)
      ELSE scheduled_for
    END
  WHERE id = p_delivery_id;
END;
$$;

REVOKE ALL ON FUNCTION public.record_push_delivery_result(uuid, text, text, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_push_delivery_result(uuid, text, text, integer) TO service_role;

-- ----------------------------------------------------------------------------
-- 5. Service-Role RPC: Deactivate invalid / unregistered FCM tokens
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.deactivate_invalid_fcm_token(
  p_fcm_token text,
  p_reason text DEFAULT 'UNREGISTERED'
) RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_updated integer := 0;
BEGIN
  UPDATE public.device_tokens
  SET is_active = false,
      last_seen_at = now()
  WHERE fcm_token = trim(COALESCE(p_fcm_token, ''))
    AND is_active = true;

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  RETURN v_updated;
END;
$$;

REVOKE ALL ON FUNCTION public.deactivate_invalid_fcm_token(text, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.deactivate_invalid_fcm_token(text, text) TO service_role;

