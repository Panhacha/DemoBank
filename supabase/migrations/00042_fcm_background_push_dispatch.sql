-- ============================================================================
-- 00042_fcm_background_push_dispatch.sql
-- Ensures FCM Background & Lock-Screen Push Delivery Works End-to-End:
--   1. Idempotently ensures device_tokens, notification_deliveries, and
--      notification_settings tables + push RPCs exist.
--   2. Guarantees every INSERT into public.notifications enqueues a 'push'
--      delivery row in public.notification_deliveries (even fallback inserts).
--   3. Adds pg_net auto-dispatch trigger to Edge Function `send_push` when
--      configured (plus compatible with Supabase Dashboard Database Webhooks).
-- ============================================================================

-- 1. Ensure device_tokens, notification_settings, and notification_deliveries exist
CREATE TABLE IF NOT EXISTS public.notification_settings (
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  type text NOT NULL,
  category text NOT NULL DEFAULT 'transaction'
    CHECK (category IN ('transaction', 'security', 'reminder', 'promotion')),
  in_app_enabled boolean NOT NULL DEFAULT true,
  push_enabled boolean NOT NULL DEFAULT true,
  sms_enabled boolean NOT NULL DEFAULT false,
  email_enabled boolean NOT NULL DEFAULT false,
  show_amount_in_push boolean NOT NULL DEFAULT false,
  quiet_hours_start time,
  quiet_hours_end time,
  timezone text NOT NULL DEFAULT 'Asia/Phnom_Penh',
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, type)
);

CREATE TABLE IF NOT EXISTS public.device_tokens (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  device_id text NOT NULL,
  fcm_token text NOT NULL,
  platform text NOT NULL CHECK (platform IN ('android', 'ios', 'web', 'macos', 'windows', 'linux')),
  app_version text NOT NULL DEFAULT '1.0.0',
  last_seen_at timestamptz NOT NULL DEFAULT now(),
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, device_id)
);

CREATE INDEX IF NOT EXISTS idx_device_tokens_user_active
  ON public.device_tokens (user_id, is_active)
  WHERE is_active = true;

CREATE INDEX IF NOT EXISTS idx_device_tokens_fcm_token
  ON public.device_tokens (fcm_token);

ALTER TABLE public.device_tokens ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS device_tokens_select_own ON public.device_tokens;
CREATE POLICY device_tokens_select_own ON public.device_tokens
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS device_tokens_insert_own ON public.device_tokens;
CREATE POLICY device_tokens_insert_own ON public.device_tokens
  FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS device_tokens_update_own ON public.device_tokens;
CREATE POLICY device_tokens_update_own ON public.device_tokens
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS device_tokens_delete_own ON public.device_tokens;
CREATE POLICY device_tokens_delete_own ON public.device_tokens
  FOR DELETE TO authenticated
  USING (user_id = auth.uid());

CREATE TABLE IF NOT EXISTS public.notification_deliveries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  notification_id uuid NOT NULL REFERENCES public.notifications(id) ON DELETE CASCADE,
  channel text NOT NULL CHECK (channel IN ('in_app', 'push', 'sms', 'email')),
  status text NOT NULL DEFAULT 'queued' CHECK (status IN ('queued', 'sent', 'failed', 'skipped')),
  attempts integer NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  last_error text,
  scheduled_for timestamptz NOT NULL DEFAULT now(),
  sent_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (notification_id, channel)
);

CREATE INDEX IF NOT EXISTS idx_notification_deliveries_outbox
  ON public.notification_deliveries (status, scheduled_for)
  WHERE status = 'queued';

CREATE INDEX IF NOT EXISTS idx_notification_deliveries_notification
  ON public.notification_deliveries (notification_id);

ALTER TABLE public.notification_deliveries ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.notification_deliveries FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.notification_deliveries TO authenticated;
GRANT ALL ON public.notification_deliveries TO service_role;

DROP POLICY IF EXISTS notification_deliveries_select_own ON public.notification_deliveries;
CREATE POLICY notification_deliveries_select_own ON public.notification_deliveries
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.notifications n
      WHERE n.id = notification_deliveries.notification_id
        AND n.user_id = auth.uid()
    )
  );

-- 2. Ensure push sanitizer & client/outbox RPCs exist (idempotent safe guards)
CREATE OR REPLACE FUNCTION public._sanitize_push_params(
  p_params jsonb,
  p_show_amount_in_push boolean DEFAULT false
) RETURNS jsonb
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public, extensions
AS $$
DECLARE
  v_clean jsonb := COALESCE(p_params, '{}'::jsonb);
BEGIN
  v_clean := v_clean
    - 'pin'
    - 'otp'
    - 'token'
    - 'fcm_token'
    - 'password'
    - 'cvv'
    - 'card_number'
    - 'full_card_number'
    - 'full_account_no'
    - 'account_no'
    - 'balance'
    - 'balance_minor';

  IF NOT COALESCE(p_show_amount_in_push, false) THEN
    v_clean := v_clean - 'amount_formatted' - 'amount' - 'amount_minor';
  END IF;

  RETURN v_clean;
END;
$$;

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

  UPDATE public.device_tokens
  SET is_active = false,
      last_seen_at = now()
  WHERE fcm_token = trim(p_fcm_token)
    AND (user_id <> v_uid OR device_id <> trim(p_device_id))
    AND is_active = true;

  INSERT INTO public.device_tokens (
    user_id, device_id, fcm_token, platform, app_version, last_seen_at, is_active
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
    SET is_active = false, last_seen_at = now()
    WHERE user_id = v_uid AND is_active = true;
  ELSE
    UPDATE public.device_tokens
    SET is_active = false, last_seen_at = now()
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
    COALESCE(NULLIF(n.rendered_title, ''), NULLIF(n.title, ''), 'Demo Bank Alert') AS rendered_title,
    COALESCE(NULLIF(n.rendered_body, ''), NULLIF(n.body, ''), 'Open Demo Bank to view details.') AS rendered_body,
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

-- 3. Ensure EVERY notification insert queues a 'push' delivery row
CREATE OR REPLACE FUNCTION public._trg_ensure_push_delivery_queued()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_push_enabled boolean := true;
BEGIN
  IF NEW.category <> 'security' THEN
    SELECT COALESCE(ns.push_enabled, true)
    INTO v_push_enabled
    FROM public.notification_settings ns
    WHERE ns.user_id = NEW.user_id
      AND ns.type = NEW.type
    LIMIT 1;

    IF NOT FOUND THEN
      v_push_enabled := true;
    END IF;
  END IF;

  INSERT INTO public.notification_deliveries (
    notification_id, channel, status, attempts, scheduled_for
  )
  VALUES (
    NEW.id,
    'push',
    CASE WHEN v_push_enabled THEN 'queued' ELSE 'skipped' END,
    0,
    now()
  )
  ON CONFLICT (notification_id, channel) DO NOTHING;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- Never block notification inserts
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_ensure_push_delivery_queued ON public.notifications;
CREATE TRIGGER trg_ensure_push_delivery_queued
  AFTER INSERT ON public.notifications
  FOR EACH ROW
  EXECUTE FUNCTION public._trg_ensure_push_delivery_queued();

-- 4. Private Push Webhook Config + Auto-Dispatch via pg_net (non-blocking)
DO $$
BEGIN
  CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA extensions;
EXCEPTION WHEN OTHERS THEN
  NULL;
END $$;

CREATE TABLE IF NOT EXISTS public._push_dispatch_config (
  id integer PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  supabase_url text NOT NULL DEFAULT '',
  push_dispatch_secret text NOT NULL DEFAULT '',
  enabled boolean NOT NULL DEFAULT false,
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public._push_dispatch_config ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public._push_dispatch_config FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public._push_dispatch_config TO service_role;

CREATE OR REPLACE FUNCTION public.admin_set_push_webhook_config(
  p_supabase_url text,
  p_push_dispatch_secret text,
  p_enabled boolean DEFAULT true
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  IF current_user <> 'postgres' AND auth.role() <> 'service_role' THEN
    PERFORM public._require_admin_role(ARRAY['super_admin', 'ops_admin']);
  END IF;

  INSERT INTO public._push_dispatch_config (
    id, supabase_url, push_dispatch_secret, enabled, updated_at
  ) VALUES (
    1,
    rtrim(trim(COALESCE(p_supabase_url, '')), '/'),
    trim(COALESCE(p_push_dispatch_secret, '')),
    COALESCE(p_enabled, true),
    now()
  )
  ON CONFLICT (id)
  DO UPDATE SET
    supabase_url = EXCLUDED.supabase_url,
    push_dispatch_secret = EXCLUDED.push_dispatch_secret,
    enabled = EXCLUDED.enabled,
    updated_at = now();

  RETURN jsonb_build_object(
    'ok', true,
    'enabled', COALESCE(p_enabled, true),
    'has_pg_net', EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_net')
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_set_push_webhook_config(text, text, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_set_push_webhook_config(text, text, boolean) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public._trg_dispatch_push_notification()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_cfg record;
  v_has_pg_net boolean;
BEGIN
  IF NEW.channel <> 'push' OR NEW.status <> 'queued' THEN
    RETURN NEW;
  END IF;

  SELECT supabase_url, push_dispatch_secret, enabled
  INTO v_cfg
  FROM public._push_dispatch_config
  WHERE id = 1
  LIMIT 1;

  IF NOT FOUND OR v_cfg.enabled IS NOT TRUE OR COALESCE(v_cfg.supabase_url, '') = '' THEN
    RETURN NEW;
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'net' AND p.proname = 'http_post'
  ) INTO v_has_pg_net;

  IF v_has_pg_net THEN
    PERFORM net.http_post(
      url := rtrim(v_cfg.supabase_url, '/') || '/functions/v1/send_push',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'x-push-secret', v_cfg.push_dispatch_secret
      ),
      body := jsonb_build_object('notification_id', NEW.notification_id)
    );
  END IF;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- Never roll back financial or admin operations if async HTTP dispatch fails
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_dispatch_push_notification ON public.notification_deliveries;
CREATE TRIGGER trg_dispatch_push_notification
  AFTER INSERT ON public.notification_deliveries
  FOR EACH ROW
  EXECUTE FUNCTION public._trg_dispatch_push_notification();

