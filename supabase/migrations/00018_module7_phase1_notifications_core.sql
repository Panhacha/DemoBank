-- ============================================================================
-- 00018_module7_phase1_notifications_core.sql
-- MODULE 7 (Notifications & Alerts) - PHASE 1: Notification Center & Infrastructure
--
-- Core security & design invariants:
--   1. Notifications are created ONLY on the server via public.create_notification(...)
--      (or DB triggers / SECURITY DEFINER functions / service_role Edge Functions).
--      Clients can NEVER insert or delete notifications (revoked + RLS).
--   2. public.notifications rows are immutable except (is_read, read_at, is_hidden, hidden_at),
--      and security-category notifications can NEVER be hidden/deleted.
--   3. public.notification_settings enforces security rows always stay enabled
--      (CHECK + BEFORE INSERT/UPDATE trigger).
--   4. Outbox pattern via public.notification_deliveries (idempotent per channel)
--      with quiet-hours scheduling (critical/security always immediate).
--   5. SMS and Email gateways are MOCK-ONLY here and log to public.mock_gateway_logs.
--
-- ROLLBACK NOTES:
--   1. Unschedule cron job if pg_cron is enabled:
--      SELECT cron.unschedule('m7_cleanup_notifications_daily');
--   2. DROP FUNCTION IF EXISTS public.cleanup_notifications();
--   3. DROP FUNCTION IF EXISTS public.get_notifications_page(text, integer, timestamptz, uuid);
--   4. DROP FUNCTION IF EXISTS public.get_unread_count();
--   5. DROP FUNCTION IF EXISTS public.hide_notification(uuid);
--   6. DROP FUNCTION IF EXISTS public.mark_all_read(text);
--   7. DROP FUNCTION IF EXISTS public.mark_read(uuid[]);
--   8. DROP FUNCTION IF EXISTS public.create_notification(
--        uuid, text, text, text, jsonb, text, text[], text, text, text, text, text, text
--      );
--   9. DROP FUNCTION IF EXISTS public._render_notification_fallback(text, text, jsonb, boolean);
--  10. DROP FUNCTION IF EXISTS public._sanitize_push_params(jsonb, boolean);
--  11. DROP FUNCTION IF EXISTS public._compute_quiet_hours_release(timestamptz, time, time, text);
--  12. DROP TABLE IF EXISTS public.mock_gateway_logs;
--  13. DROP TABLE IF EXISTS public.notification_deliveries;
--  14. DROP TABLE IF EXISTS public.device_tokens;
--  15. DROP TABLE IF EXISTS public.notification_settings;
--  16. DROP TRIGGER IF EXISTS trg_notifications_immutable ON public.notifications;
--  17. DROP TRIGGER IF EXISTS trg_notifications_normalize ON public.notifications;
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Upgrade public.notifications table (backwards-compatible with Modules 1-4)
-- ----------------------------------------------------------------------------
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

-- Ensure legacy columns have safe defaults so server inserts using new columns work cleanly
ALTER TABLE public.notifications ALTER COLUMN title SET DEFAULT '';
ALTER TABLE public.notifications ALTER COLUMN body SET DEFAULT '';
ALTER TABLE public.notifications ALTER COLUMN metadata SET DEFAULT '{}'::jsonb;

-- Add Module 7 columns idempotently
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

-- Normalize any pre-existing legacy rows from Modules 1-4 before adding CHECK constraints
UPDATE public.notifications
SET
  category = CASE
    WHEN category IN ('transaction', 'security', 'reminder', 'promotion') THEN category
    WHEN category IN ('budget', 'bill', 'reminder') THEN 'reminder'
    WHEN category IN ('security', 'auth', 'fraud') THEN 'security'
    WHEN category IN ('promo', 'promotion', 'marketing') THEN 'promotion'
    ELSE 'transaction'
  END,
  rendered_title = CASE
    WHEN COALESCE(rendered_title, '') = '' THEN COALESCE(title, '')
    ELSE rendered_title
  END,
  rendered_body = CASE
    WHEN COALESCE(rendered_body, '') = '' THEN COALESCE(body, '')
    ELSE rendered_body
  END,
  params = CASE
    WHEN params = '{}'::jsonb AND metadata IS NOT NULL AND metadata <> '{}'::jsonb THEN metadata
    ELSE params
  END,
  type = CASE
    WHEN COALESCE(type, '') IN ('', 'general') AND category = 'budget' THEN 'budget_alert'
    WHEN COALESCE(type, '') IN ('', 'general') AND category = 'savings' THEN 'savings_activity'
    ELSE COALESCE(NULLIF(type, ''), 'general')
  END,
  read_at = CASE
    WHEN is_read = true AND read_at IS NULL THEN created_at
    ELSE read_at
  END
WHERE category NOT IN ('transaction', 'security', 'reminder', 'promotion')
   OR rendered_title = ''
   OR rendered_body = ''
   OR (is_read = true AND read_at IS NULL);

ALTER TABLE public.notifications DROP CONSTRAINT IF EXISTS notifications_category_check;
ALTER TABLE public.notifications ADD CONSTRAINT notifications_category_check
  CHECK (category IN ('transaction', 'security', 'reminder', 'promotion'));

ALTER TABLE public.notifications DROP CONSTRAINT IF EXISTS notifications_priority_check;
ALTER TABLE public.notifications ADD CONSTRAINT notifications_priority_check
  CHECK (priority IN ('low', 'normal', 'high', 'critical'));

-- Performance & deduplication indexes (unread count < 50ms)
CREATE INDEX IF NOT EXISTS idx_notifications_user_created_id
  ON public.notifications (user_id, created_at DESC, id DESC)
  WHERE is_hidden = false;

CREATE INDEX IF NOT EXISTS idx_notifications_user_category_created
  ON public.notifications (user_id, category, created_at DESC, id DESC)
  WHERE is_hidden = false;

CREATE INDEX IF NOT EXISTS idx_notifications_user_unread
  ON public.notifications (user_id, is_read)
  WHERE is_read = false AND is_hidden = false;

CREATE UNIQUE INDEX IF NOT EXISTS uq_notifications_user_dedupe
  ON public.notifications (user_id, dedupe_key)
  WHERE dedupe_key IS NOT NULL;

-- Backwards-compatible BEFORE INSERT normalization trigger (keeps Modules 1-4 RPCs working)
CREATE OR REPLACE FUNCTION public._normalize_notification_row()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, extensions
AS $$
BEGIN
  -- Map legacy categories cleanly into Module 7 canonical set
  IF NEW.category IS NULL OR NEW.category NOT IN ('transaction', 'security', 'reminder', 'promotion') THEN
    IF NEW.category IN ('budget', 'bill') THEN
      NEW.category := 'reminder';
    ELSIF NEW.category IN ('auth', 'fraud', 'card_security') THEN
      NEW.category := 'security';
    ELSIF NEW.category IN ('promo', 'marketing') THEN
      NEW.category := 'promotion';
    ELSE
      NEW.category := 'transaction';
    END IF;
  END IF;

  -- Keep legacy and Module 7 text/json columns synchronized
  IF COALESCE(NEW.rendered_title, '') = '' AND COALESCE(NEW.title, '') <> '' THEN
    NEW.rendered_title := NEW.title;
  ELSIF COALESCE(NEW.title, '') = '' AND COALESCE(NEW.rendered_title, '') <> '' THEN
    NEW.title := NEW.rendered_title;
  END IF;

  IF COALESCE(NEW.rendered_body, '') = '' AND COALESCE(NEW.body, '') <> '' THEN
    NEW.rendered_body := NEW.body;
  ELSIF COALESCE(NEW.body, '') = '' AND COALESCE(NEW.rendered_body, '') <> '' THEN
    NEW.body := NEW.rendered_body;
  END IF;

  IF (NEW.params IS NULL OR NEW.params = '{}'::jsonb)
     AND NEW.metadata IS NOT NULL
     AND NEW.metadata <> '{}'::jsonb THEN
    NEW.params := NEW.metadata;
  ELSIF (NEW.metadata IS NULL OR NEW.metadata = '{}'::jsonb)
        AND NEW.params IS NOT NULL
        AND NEW.params <> '{}'::jsonb THEN
    NEW.metadata := NEW.params;
  END IF;

  -- Ensure security types always carry security category
  IF NEW.type IN (
    'security_alert', 'suspicious_activity', 'new_device_login',
    'pin_changed', 'card_frozen'
  ) THEN
    NEW.category := 'security';
  END IF;

  IF NEW.is_read = true AND NEW.read_at IS NULL THEN
    NEW.read_at := now();
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notifications_normalize ON public.notifications;
CREATE TRIGGER trg_notifications_normalize
  BEFORE INSERT ON public.notifications
  FOR EACH ROW
  EXECUTE FUNCTION public._normalize_notification_row();

-- Immutability + non-deletable security guard trigger
CREATE OR REPLACE FUNCTION public._guard_notifications_immutable()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, extensions
AS $$
BEGIN
  IF NEW.id IS DISTINCT FROM OLD.id
     OR NEW.user_id IS DISTINCT FROM OLD.user_id
     OR NEW.type IS DISTINCT FROM OLD.type
     OR NEW.category IS DISTINCT FROM OLD.category
     OR NEW.priority IS DISTINCT FROM OLD.priority
     OR NEW.title_key IS DISTINCT FROM OLD.title_key
     OR NEW.body_key IS DISTINCT FROM OLD.body_key
     OR NEW.params IS DISTINCT FROM OLD.params
     OR NEW.rendered_title IS DISTINCT FROM OLD.rendered_title
     OR NEW.rendered_body IS DISTINCT FROM OLD.rendered_body
     OR NEW.related_entity_type IS DISTINCT FROM OLD.related_entity_type
     OR NEW.related_entity_id IS DISTINCT FROM OLD.related_entity_id
     OR NEW.dedupe_key IS DISTINCT FROM OLD.dedupe_key
     OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
    RAISE EXCEPTION 'NOTIFICATION_IMMUTABLE: Only read/hidden state may be updated.';
  END IF;

  IF OLD.category = 'security' AND NEW.is_hidden = true THEN
    RAISE EXCEPTION 'SECURITY_NOTIFICATION_CANNOT_BE_DELETED: Security notifications cannot be hidden or deleted.';
  END IF;

  IF NEW.is_read = true AND OLD.is_read = false AND NEW.read_at IS NULL THEN
    NEW.read_at := now();
  END IF;

  IF NEW.is_hidden = true AND OLD.is_hidden = false AND NEW.hidden_at IS NULL THEN
    NEW.hidden_at := now();
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notifications_immutable ON public.notifications;
CREATE TRIGGER trg_notifications_immutable
  BEFORE UPDATE ON public.notifications
  FOR EACH ROW
  EXECUTE FUNCTION public._guard_notifications_immutable();

-- Strict RLS & privileges on public.notifications
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.notifications FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.notifications TO authenticated;
GRANT ALL ON public.notifications TO service_role;

DROP POLICY IF EXISTS notifications_select_own ON public.notifications;
CREATE POLICY notifications_select_own ON public.notifications
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() AND is_hidden = false);

DROP POLICY IF EXISTS notifications_update_own ON public.notifications;
-- Intentionally NO INSERT, UPDATE, or DELETE policies for authenticated:
-- Clients read their own notifications and mutate read/hide state ONLY via RPCs.

-- ----------------------------------------------------------------------------
-- 2. Notification Settings table (security rows forced ON by CHECK + trigger)
-- ----------------------------------------------------------------------------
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
  PRIMARY KEY (user_id, type),
  CONSTRAINT notification_settings_security_always_on CHECK (
    category <> 'security'
    OR (
      in_app_enabled = true
      AND (push_enabled = true OR sms_enabled = true OR email_enabled = true)
    )
  )
);

CREATE OR REPLACE FUNCTION public._guard_notification_settings_security()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, extensions
AS $$
BEGIN
  IF NEW.type IN (
    'security_alert', 'suspicious_activity', 'new_device_login',
    'pin_changed', 'card_frozen'
  ) THEN
    NEW.category := 'security';
  END IF;

  IF NEW.category = 'security' THEN
    IF NEW.in_app_enabled = false THEN
      RAISE EXCEPTION 'SECURITY_NOTIFICATION_CANNOT_BE_DISABLED: In-app security notifications cannot be disabled.';
    END IF;
    IF NEW.push_enabled = false AND NEW.sms_enabled = false AND NEW.email_enabled = false THEN
      RAISE EXCEPTION 'SECURITY_NOTIFICATION_CANNOT_BE_DISABLED: At least one external channel must remain enabled for security alerts.';
    END IF;
  END IF;

  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notification_settings_guard ON public.notification_settings;
CREATE TRIGGER trg_notification_settings_guard
  BEFORE INSERT OR UPDATE ON public.notification_settings
  FOR EACH ROW
  EXECUTE FUNCTION public._guard_notification_settings_security();

CREATE OR REPLACE FUNCTION public._guard_notification_settings_delete()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, extensions
AS $$
BEGIN
  IF OLD.category = 'security' THEN
    RAISE EXCEPTION 'SECURITY_NOTIFICATION_CANNOT_BE_DISABLED: Security settings cannot be deleted.';
  END IF;
  RETURN OLD;
END;
$$;

DROP TRIGGER IF EXISTS trg_notification_settings_no_delete_security ON public.notification_settings;
CREATE TRIGGER trg_notification_settings_no_delete_security
  BEFORE DELETE ON public.notification_settings
  FOR EACH ROW
  EXECUTE FUNCTION public._guard_notification_settings_delete();

ALTER TABLE public.notification_settings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS notification_settings_select_own ON public.notification_settings;
CREATE POLICY notification_settings_select_own ON public.notification_settings
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS notification_settings_insert_own ON public.notification_settings;
CREATE POLICY notification_settings_insert_own ON public.notification_settings
  FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS notification_settings_update_own ON public.notification_settings;
CREATE POLICY notification_settings_update_own ON public.notification_settings
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

-- ----------------------------------------------------------------------------
-- 3. Device Tokens table (FCM token registration per device)
-- ----------------------------------------------------------------------------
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

-- ----------------------------------------------------------------------------
-- 4. Notification Deliveries table (Outbox pattern)
-- ----------------------------------------------------------------------------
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

-- ----------------------------------------------------------------------------
-- 5. MOCK SMS / Email Gateway Logs table (clearly marked is_mock = true)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.mock_gateway_logs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  notification_id uuid REFERENCES public.notifications(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  channel text NOT NULL CHECK (channel IN ('sms', 'email')),
  recipient_masked text NOT NULL,
  payload_preview text NOT NULL,
  is_mock boolean NOT NULL DEFAULT true CHECK (is_mock = true),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_mock_gateway_logs_user_created
  ON public.mock_gateway_logs (user_id, created_at DESC);

ALTER TABLE public.mock_gateway_logs ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.mock_gateway_logs FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.mock_gateway_logs TO authenticated;
GRANT ALL ON public.mock_gateway_logs TO service_role;

DROP POLICY IF EXISTS mock_gateway_logs_select_own ON public.mock_gateway_logs;
CREATE POLICY mock_gateway_logs_select_own ON public.mock_gateway_logs
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

-- ----------------------------------------------------------------------------
-- 6. Helper functions: Quiet Hours, Push Param Sanitizer, Fallback Renderer
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._compute_quiet_hours_release(
  p_now timestamptz,
  p_start time,
  p_end time,
  p_tz text DEFAULT 'Asia/Phnom_Penh'
) RETURNS timestamptz
LANGUAGE plpgsql
STABLE
SET search_path = public, extensions
AS $$
DECLARE
  v_tz text := COALESCE(NULLIF(trim(p_tz), ''), 'Asia/Phnom_Penh');
  v_local timestamp;
  v_local_time time;
  v_local_date date;
  v_release_local timestamp;
BEGIN
  IF p_start IS NULL OR p_end IS NULL OR p_start = p_end THEN
    RETURN p_now;
  END IF;

  BEGIN
    v_local := p_now AT TIME ZONE v_tz;
  EXCEPTION WHEN invalid_parameter_value THEN
    v_tz := 'Asia/Phnom_Penh';
    v_local := p_now AT TIME ZONE v_tz;
  END;

  v_local_time := v_local::time;
  v_local_date := v_local::date;

  -- Overnight window (e.g., 22:00 -> 07:00)
  IF p_start > p_end THEN
    IF v_local_time >= p_start THEN
      v_release_local := (v_local_date + 1) + p_end;
      RETURN v_release_local AT TIME ZONE v_tz;
    ELSIF v_local_time < p_end THEN
      v_release_local := v_local_date + p_end;
      RETURN v_release_local AT TIME ZONE v_tz;
    ELSE
      RETURN p_now;
    END IF;
  ELSE
    -- Same-day window (e.g., 13:00 -> 15:00)
    IF v_local_time >= p_start AND v_local_time < p_end THEN
      v_release_local := v_local_date + p_end;
      RETURN v_release_local AT TIME ZONE v_tz;
    ELSE
      RETURN p_now;
    END IF;
  END IF;
END;
$$;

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
  -- Always strip strictly forbidden sensitive fields from notification params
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

  -- Strip amounts when lock-screen amount display is disabled
  IF NOT COALESCE(p_show_amount_in_push, false) THEN
    v_clean := v_clean - 'amount_formatted' - 'amount' - 'amount_minor';
  END IF;

  RETURN v_clean;
END;
$$;

CREATE OR REPLACE FUNCTION public._render_notification_fallback(
  p_title_key text,
  p_body_key text,
  p_params jsonb DEFAULT '{}'::jsonb,
  p_show_amount_in_push boolean DEFAULT false
) RETURNS TABLE(rendered_title text, rendered_body text)
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public, extensions
AS $$
DECLARE
  v_safe jsonb := public._sanitize_push_params(p_params, p_show_amount_in_push);
  v_amount text := COALESCE(v_safe->>'amount_formatted', '');
  v_counterparty text := COALESCE(v_safe->>'counterparty', v_safe->>'merchant', v_safe->>'biller_name', 'your account');
  v_last4 text := COALESCE(v_safe->>'account_last4', v_safe->>'card_last4', '****');
  v_goal text := COALESCE(v_safe->>'goal_name', 'Savings Goal');
  v_reason text := COALESCE(v_safe->>'reason', 'Declined');
BEGIN
  rendered_title := CASE p_title_key
    WHEN 'notif.money_received.title' THEN 'Money Received'
    WHEN 'notif.money_sent.title' THEN 'Money Sent'
    WHEN 'notif.payment_confirmed.title' THEN 'Payment Confirmed'
    WHEN 'notif.payment_failed.title' THEN 'Payment Failed'
    WHEN 'notif.low_balance.title' THEN 'Low Balance Alert'
    WHEN 'notif.large_transaction.title' THEN 'Large Transaction Alert'
    WHEN 'notif.bill_reminder.title' THEN 'Bill Due Reminder'
    WHEN 'notif.bill_overdue.title' THEN 'Overdue Bill Reminder'
    WHEN 'notif.goal_completed.title' THEN 'Savings Goal Completed'
    WHEN 'notif.budget_warning.title' THEN 'Budget Warning'
    WHEN 'notif.budget_exceeded.title' THEN 'Budget Exceeded'
    WHEN 'notif.suspicious_activity.title' THEN 'Security Alert'
    WHEN 'notif.new_device_login.title' THEN 'New Device Login'
    WHEN 'notif.pin_changed.title' THEN 'PIN Changed'
    WHEN 'notif.card_frozen.title' THEN 'Card Frozen'
    WHEN 'notif.welcome.title' THEN 'Welcome to Demo Bank'
    WHEN 'notif.test.title' THEN 'Test Notification'
    ELSE COALESCE(NULLIF(p_title_key, ''), 'Demo Bank Alert')
  END;

  rendered_body := CASE p_body_key
    WHEN 'notif.money_received.body' THEN
      CASE WHEN p_show_amount_in_push AND v_amount <> ''
        THEN format('You received %s into account ending %s.', v_amount, v_last4)
        ELSE format('You received a deposit into account ending %s. Open app to view.', v_last4)
      END
    WHEN 'notif.money_sent.body' THEN
      CASE WHEN p_show_amount_in_push AND v_amount <> ''
        THEN format('You sent %s to %s.', v_amount, v_counterparty)
        ELSE format('You sent a transfer to %s. Open app to view details.', v_counterparty)
      END
    WHEN 'notif.payment_confirmed.body' THEN
      CASE WHEN p_show_amount_in_push AND v_amount <> ''
        THEN format('Payment of %s to %s confirmed.', v_amount, v_counterparty)
        ELSE format('Payment to %s confirmed. Tap to view receipt.', v_counterparty)
      END
    WHEN 'notif.payment_failed.body' THEN
      format('Payment to %s could not be completed (%s).', v_counterparty, v_reason)
    WHEN 'notif.low_balance.body' THEN
      format('Account ending %s dropped below your configured alert threshold.', v_last4)
    WHEN 'notif.large_transaction.body' THEN
      format('A large transaction occurred on account ending %s.', v_last4)
    WHEN 'notif.bill_reminder.body' THEN
      format('Reminder: %s is due soon.', v_counterparty)
    WHEN 'notif.bill_overdue.body' THEN
      format('Your bill %s is overdue. Tap to pay now.', v_counterparty)
    WHEN 'notif.goal_completed.body' THEN
      format('Your savings goal "%s" has reached 100%%!', v_goal)
    WHEN 'notif.budget_warning.body' THEN
      'You are approaching your monthly budget limit.'
    WHEN 'notif.budget_exceeded.body' THEN
      'Your spending has exceeded your monthly budget limit.'
    WHEN 'notif.suspicious_activity.body' THEN
      'Unusual activity detected on your account. Please review immediately.'
    WHEN 'notif.new_device_login.body' THEN
      'A new device signed in to your account. Tap if this was not you.'
    WHEN 'notif.pin_changed.body' THEN
      'Your security PIN was recently updated.'
    WHEN 'notif.card_frozen.body' THEN
      format('Card ending %s has been frozen for your protection.', v_last4)
    WHEN 'notif.welcome.body' THEN
      'Your demo banking accounts and notifications are active.'
    WHEN 'notif.test.body' THEN
      'Notifications are working properly on this device.'
    ELSE COALESCE(NULLIF(p_body_key, ''), 'Open Demo Bank to view details.')
  END;

  RETURN NEXT;
END;
$$;

-- ----------------------------------------------------------------------------
-- 7. CENTRAL SERVER-ONLY ENTRYPOINT: public.create_notification(...)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_notification(
  p_user_id uuid,
  p_type text,
  p_title_key text,
  p_body_key text,
  p_params jsonb DEFAULT '{}'::jsonb,
  p_priority text DEFAULT 'normal',
  p_channel_hint text[] DEFAULT NULL,
  p_dedupe_key text DEFAULT NULL,
  p_related_entity_type text DEFAULT NULL,
  p_related_entity_id text DEFAULT NULL,
  p_category text DEFAULT NULL,
  p_rendered_title text DEFAULT NULL,
  p_rendered_body text DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_existing_id uuid;
  v_notification_id uuid;
  v_category text;
  v_priority text := COALESCE(NULLIF(p_priority, ''), 'normal');
  v_in_app boolean := true;
  v_push boolean := true;
  v_sms boolean := false;
  v_email boolean := false;
  v_show_amount boolean := false;
  v_qh_start time := NULL;
  v_qh_end time := NULL;
  v_tz text := 'Asia/Phnom_Penh';
  v_scheduled_for timestamptz := now();
  v_safe_params jsonb;
  v_fallback record;
  v_final_title text;
  v_final_body text;
  v_phone text;
  v_email_addr text;
BEGIN
  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'INVALID_USER_ID: user_id is required.';
  END IF;

  IF v_priority NOT IN ('low', 'normal', 'high', 'critical') THEN
    v_priority := 'normal';
  END IF;

  -- Resolve category (security types ALWAYS map to security)
  IF p_type IN (
    'security_alert', 'suspicious_activity', 'new_device_login',
    'pin_changed', 'card_frozen'
  ) OR p_category = 'security' THEN
    v_category := 'security';
  ELSIF p_category IN ('transaction', 'reminder', 'promotion') THEN
    v_category := p_category;
  ELSIF p_type IN ('bill_reminder', 'bill_overdue', 'budget_warning', 'budget_exceeded', 'low_balance') THEN
    v_category := 'reminder';
  ELSIF p_type IN ('promotion', 'offer') THEN
    v_category := 'promotion';
  ELSE
    v_category := 'transaction';
  END IF;

  -- Deduplication check (same user + dedupe_key never notifies twice)
  IF p_dedupe_key IS NOT NULL AND length(trim(p_dedupe_key)) > 0 THEN
    SELECT id INTO v_existing_id
    FROM public.notifications
    WHERE user_id = p_user_id
      AND dedupe_key = p_dedupe_key
    LIMIT 1;

    IF v_existing_id IS NOT NULL THEN
      RETURN v_existing_id;
    END IF;
  END IF;

  -- Load user settings for this notification type (if configured)
  SELECT
    ns.in_app_enabled,
    ns.push_enabled,
    ns.sms_enabled,
    ns.email_enabled,
    ns.show_amount_in_push,
    ns.quiet_hours_start,
    ns.quiet_hours_end,
    ns.timezone
  INTO
    v_in_app,
    v_push,
    v_sms,
    v_email,
    v_show_amount,
    v_qh_start,
    v_qh_end,
    v_tz
  FROM public.notification_settings ns
  WHERE ns.user_id = p_user_id
    AND ns.type = p_type
  LIMIT 1;

  -- Fallback global quiet hours / privacy from user's __global__ row if type row absent
  IF NOT FOUND THEN
    SELECT
      COALESCE(ns.show_amount_in_push, false),
      ns.quiet_hours_start,
      ns.quiet_hours_end,
      COALESCE(ns.timezone, 'Asia/Phnom_Penh')
    INTO
      v_show_amount,
      v_qh_start,
      v_qh_end,
      v_tz
    FROM public.notification_settings ns
    WHERE ns.user_id = p_user_id
      AND ns.type = '__global__'
    LIMIT 1;

    v_in_app := true;
    v_push := true;
    v_sms := false;
    v_email := false;
  END IF;

  -- Security notifications can NEVER be disabled
  IF v_category = 'security' THEN
    v_in_app := true;
    IF NOT v_push AND NOT v_sms AND NOT v_email THEN
      v_push := true;
    END IF;
  END IF;

  -- Quiet hours calculation (critical & security ALWAYS immediate)
  IF v_priority = 'critical' OR v_category = 'security' THEN
    v_scheduled_for := now();
  ELSE
    v_scheduled_for := public._compute_quiet_hours_release(now(), v_qh_start, v_qh_end, v_tz);
  END IF;

  -- Strip forbidden sensitive fields (PAN, PIN, OTP, full account number)
  -- Keep amount_formatted in params for authenticated in-app rendering,
  -- while fallback push text strictly respects show_amount_in_push!
  v_safe_params := COALESCE(p_params, '{}'::jsonb)
    - 'pin'
    - 'otp'
    - 'token'
    - 'fcm_token'
    - 'password'
    - 'cvv'
    - 'card_number'
    - 'full_card_number'
    - 'full_account_no'
    - 'account_no';

  SELECT f.rendered_title, f.rendered_body
  INTO v_fallback
  FROM public._render_notification_fallback(
    p_title_key,
    p_body_key,
    v_safe_params,
    v_show_amount
  ) f;

  v_final_title := COALESCE(NULLIF(p_rendered_title, ''), v_fallback.rendered_title);
  v_final_body := COALESCE(NULLIF(p_rendered_body, ''), v_fallback.rendered_body);

  -- Insert notification (race-safe with ON CONFLICT on dedupe_key)
  INSERT INTO public.notifications (
    user_id,
    type,
    category,
    priority,
    title_key,
    body_key,
    params,
    rendered_title,
    rendered_body,
    title,
    body,
    metadata,
    related_entity_type,
    related_entity_id,
    dedupe_key
  ) VALUES (
    p_user_id,
    p_type,
    v_category,
    v_priority,
    COALESCE(p_title_key, ''),
    COALESCE(p_body_key, ''),
    v_safe_params,
    v_final_title,
    v_final_body,
    v_final_title,
    v_final_body,
    v_safe_params,
    p_related_entity_type,
    p_related_entity_id,
    NULLIF(trim(COALESCE(p_dedupe_key, '')), '')
  )
  ON CONFLICT (user_id, dedupe_key) WHERE dedupe_key IS NOT NULL
  DO NOTHING
  RETURNING id INTO v_notification_id;

  IF v_notification_id IS NULL THEN
    -- Concurrent insert won the dedupe race; return existing notification id
    SELECT id INTO v_notification_id
    FROM public.notifications
    WHERE user_id = p_user_id
      AND dedupe_key = NULLIF(trim(COALESCE(p_dedupe_key, '')), '')
    LIMIT 1;
    RETURN v_notification_id;
  END IF;

  -- Outbox: in_app delivery (always immediate when enabled)
  INSERT INTO public.notification_deliveries (
    notification_id, channel, status, attempts, scheduled_for, sent_at
  ) VALUES (
    v_notification_id,
    'in_app',
    CASE WHEN v_in_app THEN 'sent' ELSE 'skipped' END,
    CASE WHEN v_in_app THEN 1 ELSE 0 END,
    now(),
    CASE WHEN v_in_app THEN now() ELSE NULL END
  )
  ON CONFLICT (notification_id, channel) DO NOTHING;

  -- Outbox: push delivery (queued for Edge Function send_push, respects quiet hours)
  IF v_push AND (p_channel_hint IS NULL OR 'push' = ANY(p_channel_hint)) THEN
    INSERT INTO public.notification_deliveries (
      notification_id, channel, status, attempts, scheduled_for
    ) VALUES (
      v_notification_id, 'push', 'queued', 0, v_scheduled_for
    )
    ON CONFLICT (notification_id, channel) DO NOTHING;
  ELSE
    INSERT INTO public.notification_deliveries (
      notification_id, channel, status, attempts, scheduled_for
    ) VALUES (
      v_notification_id, 'push', 'skipped', 0, now()
    )
    ON CONFLICT (notification_id, channel) DO NOTHING;
  END IF;

  -- Outbox: MOCK SMS / Email channels (clearly logged as mock)
  IF (v_sms AND (p_channel_hint IS NULL OR 'sms' = ANY(p_channel_hint)))
     OR (v_email AND (p_channel_hint IS NULL OR 'email' = ANY(p_channel_hint))) THEN
    SELECT phone INTO v_phone FROM public.profiles WHERE id = p_user_id;
    SELECT email INTO v_email_addr FROM auth.users WHERE id = p_user_id;

    IF v_sms AND (p_channel_hint IS NULL OR 'sms' = ANY(p_channel_hint)) THEN
      INSERT INTO public.notification_deliveries (
        notification_id, channel, status, attempts, scheduled_for, sent_at
      ) VALUES (
        v_notification_id, 'sms', 'sent', 1, v_scheduled_for, now()
      )
      ON CONFLICT (notification_id, channel) DO NOTHING;

      INSERT INTO public.mock_gateway_logs (
        notification_id, user_id, channel, recipient_masked, payload_preview, is_mock
      ) VALUES (
        v_notification_id,
        p_user_id,
        'sms',
        CASE
          WHEN COALESCE(v_phone, '') <> '' THEN '***' || right(v_phone, 4)
          ELSE '***0000'
        END,
        left(v_final_title || ': ' || v_final_body, 160),
        true
      );
    END IF;

    IF v_email AND (p_channel_hint IS NULL OR 'email' = ANY(p_channel_hint)) THEN
      INSERT INTO public.notification_deliveries (
        notification_id, channel, status, attempts, scheduled_for, sent_at
      ) VALUES (
        v_notification_id, 'email', 'sent', 1, v_scheduled_for, now()
      )
      ON CONFLICT (notification_id, channel) DO NOTHING;

      INSERT INTO public.mock_gateway_logs (
        notification_id, user_id, channel, recipient_masked, payload_preview, is_mock
      ) VALUES (
        v_notification_id,
        p_user_id,
        'email',
        CASE
          WHEN position('@' IN COALESCE(v_email_addr, '')) > 1
            THEN left(v_email_addr, 2) || '***' || substring(v_email_addr FROM position('@' IN v_email_addr))
          ELSE '***@demo.local'
        END,
        left(v_final_title || ' - ' || v_final_body, 200),
        true
      );
    END IF;
  END IF;

  RETURN v_notification_id;
END;
$$;

-- Strictly server-only: authenticated clients can NEVER call create_notification
REVOKE ALL ON FUNCTION public.create_notification(
  uuid, text, text, text, jsonb, text, text[], text, text, text, text, text, text
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_notification(
  uuid, text, text, text, jsonb, text, text[], text, text, text, text, text, text
) TO service_role;

-- ----------------------------------------------------------------------------
-- 8. Client-callable RPCs: Read, Mark Read, Mark All Read, Hide, Unread Count
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_notifications_page(
  p_category text DEFAULT NULL,
  p_limit integer DEFAULT 20,
  p_before_created_at timestamptz DEFAULT NULL,
  p_before_id uuid DEFAULT NULL
) RETURNS TABLE(
  id uuid,
  type text,
  category text,
  priority text,
  title_key text,
  body_key text,
  params jsonb,
  rendered_title text,
  rendered_body text,
  related_entity_type text,
  related_entity_id text,
  dedupe_key text,
  is_read boolean,
  read_at timestamptz,
  created_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 20), 1), 100);
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED';
  END IF;

  RETURN QUERY
  SELECT
    n.id,
    n.type,
    n.category,
    n.priority,
    n.title_key,
    n.body_key,
    n.params,
    n.rendered_title,
    n.rendered_body,
    n.related_entity_type,
    n.related_entity_id,
    n.dedupe_key,
    n.is_read,
    n.read_at,
    n.created_at
  FROM public.notifications n
  WHERE n.user_id = v_uid
    AND n.is_hidden = false
    AND (p_category IS NULL OR n.category = p_category)
    AND (
      p_before_created_at IS NULL
      OR (n.created_at, n.id) < (p_before_created_at, COALESCE(p_before_id, 'ffffffff-ffff-ffff-ffff-ffffffffffff'::uuid))
    )
  ORDER BY n.created_at DESC, n.id DESC
  LIMIT v_limit;
END;
$$;

REVOKE ALL ON FUNCTION public.get_notifications_page(text, integer, timestamptz, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_notifications_page(text, integer, timestamptz, uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.mark_read(p_ids uuid[])
RETURNS integer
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

  IF p_ids IS NULL OR array_length(p_ids, 1) IS NULL THEN
    RETURN 0;
  END IF;

  UPDATE public.notifications
  SET is_read = true,
      read_at = COALESCE(read_at, now())
  WHERE user_id = v_uid
    AND id = ANY(p_ids)
    AND is_read = false;

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  RETURN v_updated;
END;
$$;

REVOKE ALL ON FUNCTION public.mark_read(uuid[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_read(uuid[]) TO authenticated;

CREATE OR REPLACE FUNCTION public.mark_all_read(p_category text DEFAULT NULL)
RETURNS integer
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

  UPDATE public.notifications
  SET is_read = true,
      read_at = COALESCE(read_at, now())
  WHERE user_id = v_uid
    AND is_hidden = false
    AND is_read = false
    AND (p_category IS NULL OR category = p_category);

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  RETURN v_updated;
END;
$$;

REVOKE ALL ON FUNCTION public.mark_all_read(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_all_read(text) TO authenticated;

CREATE OR REPLACE FUNCTION public.hide_notification(p_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_category text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED';
  END IF;

  SELECT category INTO v_category
  FROM public.notifications
  WHERE id = p_id
    AND user_id = v_uid
    AND is_hidden = false;

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  IF v_category = 'security' THEN
    RAISE EXCEPTION 'SECURITY_NOTIFICATION_CANNOT_BE_DELETED: Security alerts cannot be hidden or deleted.';
  END IF;

  UPDATE public.notifications
  SET is_hidden = true,
      hidden_at = now(),
      is_read = true,
      read_at = COALESCE(read_at, now())
  WHERE id = p_id
    AND user_id = v_uid;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.hide_notification(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.hide_notification(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_unread_count()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_count integer := 0;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED';
  END IF;

  SELECT count(*)::integer INTO v_count
  FROM public.notifications
  WHERE user_id = v_uid
    AND is_read = false
    AND is_hidden = false;

  RETURN v_count;
END;
$$;

REVOKE ALL ON FUNCTION public.get_unread_count() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_unread_count() TO authenticated;

-- ----------------------------------------------------------------------------
-- 9. Scheduled Cleanup Job (90 days standard / 1 year security)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.cleanup_notifications()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_deleted_standard integer := 0;
  v_deleted_security integer := 0;
BEGIN
  DELETE FROM public.notifications
  WHERE category <> 'security'
    AND created_at < now() - interval '90 days';
  GET DIAGNOSTICS v_deleted_standard = ROW_COUNT;

  DELETE FROM public.notifications
  WHERE category = 'security'
    AND created_at < now() - interval '365 days';
  GET DIAGNOSTICS v_deleted_security = ROW_COUNT;

  RETURN jsonb_build_object(
    'deleted_standard', v_deleted_standard,
    'deleted_security', v_deleted_security,
    'ran_at', now()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.cleanup_notifications() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cleanup_notifications() TO service_role;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    BEGIN
      PERFORM cron.unschedule('m7_cleanup_notifications_daily');
    EXCEPTION WHEN OTHERS THEN
      NULL;
    END;
    PERFORM cron.schedule(
      'm7_cleanup_notifications_daily',
      '0 3 * * *',
      $cron$SELECT public.cleanup_notifications();$cron$
    );
  END IF;
END;
$$;

-- ----------------------------------------------------------------------------
-- 10. Ensure public.notifications is in Supabase Realtime publication
-- ----------------------------------------------------------------------------
DO $$
BEGIN
  BEGIN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications;
  EXCEPTION WHEN duplicate_object THEN
    NULL;
  END;
END;
$$;

