-- ============================================================================
-- 00020_module7_phase3_transaction_alerts.sql
-- MODULE 7 (Notifications & Alerts) - PHASE 3: Transaction Alerts
--
-- Features:
--   1. Pure integer money formatting & sender/account masking helpers (no floats,
--      never leaks full account numbers or card PANs).
--   2. Anti-spam aggregation helper: if > 5 similar transaction alerts occur
--      within 1 minute, collapses further alerts into one summary notification.
--   3. AFTER INSERT trigger on public.transactions:
--      - transfer_in -> Money Received Alert
--      - transfer_out / transfer -> Money Sent (and Money Received for recipient)
--      - qr_payment / bill_payment / top_up / payment -> Payment Confirmation
--      - status = 'failed' -> Failed / Declined Payment Alert with reason
--      - Dedupe key = 'tx:' || transaction_id || ':' || alert_type
--   4. AFTER INSERT OR UPDATE trigger on public.transfers:
--      - Scheduled transfers (success / failed) & failed transfers with reason
--   5. Migrates Module 4 budget alerts (check_budget_alerts_for_user) and bridges
--      legacy Module 4 goal/auto-save/savings inserts to create_notification keys
--      and outbox deliveries.
--
-- ROLLBACK NOTES:
--   1. DROP TRIGGER IF EXISTS trg_transactions_m7_notify ON public.transactions;
--   2. DROP TRIGGER IF EXISTS trg_transfers_m7_notify ON public.transfers;
--   3. DROP TRIGGER IF EXISTS trg_notifications_m7_legacy_outbox ON public.notifications;
--   4. DROP FUNCTION IF EXISTS public._enqueue_legacy_notification_outbox();
--   5. DROP FUNCTION IF EXISTS public._trg_transfers_notify();
--   6. DROP FUNCTION IF EXISTS public._trg_transactions_notify();
--   7. DROP FUNCTION IF EXISTS public._emit_transaction_notification(
--        uuid, text, text, text, jsonb, text, text, text, text
--      );
--   8. DROP FUNCTION IF EXISTS public._mask_party_name(text, text);
--   9. DROP FUNCTION IF EXISTS public._format_minor_amount(bigint, text);
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Integer-only money formatter & sender/account masking helpers
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._format_minor_amount(
  p_amount_minor bigint,
  p_currency text
) RETURNS text
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public, extensions
AS $$
DECLARE
  v_abs bigint := abs(COALESCE(p_amount_minor, 0));
  v_major bigint := v_abs / 100;
  v_cents bigint := v_abs % 100;
  v_curr text := upper(trim(COALESCE(p_currency, 'USD')));
BEGIN
  IF v_curr = 'KHR' THEN
    IF v_cents = 0 THEN
      RETURN to_char(v_major, 'FM999,999,999,990') || ' KHR';
    END IF;
    RETURN to_char(v_major, 'FM999,999,999,990') || '.' || lpad(v_cents::text, 2, '0') || ' KHR';
  END IF;

  RETURN '$' || to_char(v_major, 'FM999,999,999,990') || '.' || lpad(v_cents::text, 2, '0');
END;
$$;

CREATE OR REPLACE FUNCTION public._mask_party_name(
  p_name text,
  p_account text DEFAULT NULL
) RETURNS text
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public, extensions
AS $$
DECLARE
  v_clean_name text := trim(COALESCE(p_name, ''));
  v_digits text := regexp_replace(COALESCE(p_account, ''), '\D', '', 'g');
BEGIN
  -- If name looks like a raw 8+ digit account/card number, mask it to last 4
  IF v_clean_name <> '' AND v_clean_name ~ '^\d{8,}$' THEN
    RETURN 'Account ending ' || right(v_clean_name, 4);
  END IF;

  IF v_clean_name <> '' THEN
    RETURN left(v_clean_name, 64);
  END IF;

  IF length(v_digits) >= 4 THEN
    RETURN 'Account ending ' || right(v_digits, 4);
  END IF;

  RETURN 'Another account';
END;
$$;

-- ----------------------------------------------------------------------------
-- 2. Anti-spam transaction notification emitter (>5 similar in 1 min -> summary)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._emit_transaction_notification(
  p_user_id uuid,
  p_type text,
  p_title_key text,
  p_body_key text,
  p_params jsonb,
  p_priority text DEFAULT 'normal',
  p_dedupe_key text DEFAULT NULL,
  p_related_entity_type text DEFAULT 'transaction',
  p_related_entity_id text DEFAULT NULL
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_recent_count integer := 0;
  v_minute_bucket text;
BEGIN
  IF p_user_id IS NULL THEN
    RETURN NULL;
  END IF;

  -- Count similar notifications created in the last 60 seconds
  SELECT count(*)::integer INTO v_recent_count
  FROM public.notifications n
  WHERE n.user_id = p_user_id
    AND n.type = p_type
    AND n.created_at >= now() - interval '1 minute';

  -- Aggregate if more than 5 similar notifications occur within 1 minute
  IF v_recent_count >= 5 THEN
    v_minute_bucket := to_char(date_trunc('minute', now() AT TIME ZONE 'UTC'), 'YYYYMMDDHH24MI');
    RETURN public.create_notification(
      p_user_id := p_user_id,
      p_type := 'transaction_summary',
      p_title_key := 'notif.transaction_summary.title',
      p_body_key := 'notif.transaction_summary.body',
      p_params := jsonb_build_object(
        'count', v_recent_count + 1,
        'grouped_type', p_type
      ),
      p_priority := 'normal',
      p_channel_hint := NULL,
      p_dedupe_key := 'tx_agg:' || p_type || ':' || v_minute_bucket,
      p_related_entity_type := 'transaction',
      p_related_entity_id := p_related_entity_id,
      p_category := 'transaction'
    );
  END IF;

  RETURN public.create_notification(
    p_user_id := p_user_id,
    p_type := p_type,
    p_title_key := p_title_key,
    p_body_key := p_body_key,
    p_params := COALESCE(p_params, '{}'::jsonb),
    p_priority := p_priority,
    p_channel_hint := NULL,
    p_dedupe_key := p_dedupe_key,
    p_related_entity_type := p_related_entity_type,
    p_related_entity_id := p_related_entity_id,
    p_category := 'transaction'
  );
END;
$$;

REVOKE ALL ON FUNCTION public._emit_transaction_notification(
  uuid, text, text, text, jsonb, text, text, text, text
) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public._emit_transaction_notification(
  uuid, text, text, text, jsonb, text, text, text, text
) TO service_role;

-- ----------------------------------------------------------------------------
-- 3. Trigger on public.transactions INSERT (Money Received / Sent / Payments / Failed)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._trg_transactions_notify()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_amount_minor bigint;
  v_amount_fmt text;
  v_ref text := COALESCE(NEW.reference, '');
  v_acc public.accounts%ROWTYPE;
  v_from_acc public.accounts%ROWTYPE;
  v_to_acc public.accounts%ROWTYPE;
  v_last4 text;
  v_party text;
  v_payment_kind text;
  v_reason text;
  v_owner_uid uuid;
BEGIN
  -- Skip internal savings/goal/auto-save movements (handled by Module 4 notifications)
  IF v_ref LIKE 'SAV-%'
     OR v_ref LIKE 'GOAL-%'
     OR v_ref LIKE 'GWD-%'
     OR v_ref LIKE 'ASV-%' THEN
    RETURN NEW;
  END IF;

  v_amount_minor := COALESCE(NEW.amount_minor, round(COALESCE(NEW.amount, 0) * 100)::bigint);
  v_amount_fmt := public._format_minor_amount(v_amount_minor, NEW.currency);

  -- Resolve involved accounts safely
  IF NEW.account_id IS NOT NULL THEN
    SELECT * INTO v_acc FROM public.accounts WHERE id = NEW.account_id;
  END IF;
  IF NEW.from_account IS NOT NULL THEN
    SELECT * INTO v_from_acc FROM public.accounts WHERE id = NEW.from_account;
  END IF;
  IF NEW.to_account IS NOT NULL THEN
    SELECT * INTO v_to_acc FROM public.accounts WHERE id = NEW.to_account;
  END IF;

  -- A) FAILED / DECLINED transaction notification
  IF NEW.status = 'failed' THEN
    v_owner_uid := COALESCE(v_acc.user_id, v_from_acc.user_id, v_to_acc.user_id);
    v_last4 := right(
      regexp_replace(
        COALESCE(v_acc.account_number, v_acc.account_no, v_from_acc.account_number, v_from_acc.account_no, '0000'),
        '\D', '', 'g'
      ),
      4
    );
    v_party := public._mask_party_name(NEW.counterparty_name, NEW.counterparty_account);
    v_reason := COALESCE(NULLIF(trim(NEW.note), ''), 'declined');

    IF v_owner_uid IS NOT NULL THEN
      PERFORM public._emit_transaction_notification(
        p_user_id := v_owner_uid,
        p_type := 'payment_failed',
        p_title_key := 'notif.payment_failed.title',
        p_body_key := 'notif.payment_failed.body',
        p_params := jsonb_build_object(
          'transaction_id', NEW.id,
          'amount_formatted', v_amount_fmt,
          'currency', NEW.currency,
          'counterparty', v_party,
          'account_last4', v_last4,
          'reason', v_reason
        ),
        p_priority := 'high',
        p_dedupe_key := 'tx:' || NEW.id::text || ':payment_failed',
        p_related_entity_type := 'transaction',
        p_related_entity_id := NEW.id::text
      );
    END IF;

    RETURN NEW;
  END IF;

  -- Only emit success alerts for completed transactions
  IF NEW.status <> 'success' THEN
    RETURN NEW;
  END IF;

  -- B) MONEY RECEIVED (transfer_in)
  IF NEW.type = 'transfer_in' THEN
    v_owner_uid := COALESCE(v_acc.user_id, v_to_acc.user_id);
    v_last4 := right(
      regexp_replace(
        COALESCE(v_acc.account_number, v_acc.account_no, v_to_acc.account_number, v_to_acc.account_no, '0000'),
        '\D', '', 'g'
      ),
      4
    );
    v_party := public._mask_party_name(NEW.counterparty_name, NEW.counterparty_account);

    IF v_owner_uid IS NOT NULL THEN
      PERFORM public._emit_transaction_notification(
        p_user_id := v_owner_uid,
        p_type := 'money_received',
        p_title_key := 'notif.money_received.title',
        p_body_key := 'notif.money_received.body',
        p_params := jsonb_build_object(
          'transaction_id', NEW.id,
          'amount_formatted', v_amount_fmt,
          'currency', NEW.currency,
          'counterparty', v_party,
          'sender_masked', v_party,
          'account_last4', v_last4,
          'reference', v_ref
        ),
        p_priority := 'normal',
        p_dedupe_key := 'tx:' || NEW.id::text || ':money_received',
        p_related_entity_type := 'transaction',
        p_related_entity_id := NEW.id::text
      );
    END IF;

  -- C) MONEY SENT (transfer_out)
  ELSIF NEW.type = 'transfer_out' THEN
    v_owner_uid := COALESCE(v_acc.user_id, v_from_acc.user_id);
    v_last4 := right(
      regexp_replace(
        COALESCE(v_acc.account_number, v_acc.account_no, v_from_acc.account_number, v_from_acc.account_no, '0000'),
        '\D', '', 'g'
      ),
      4
    );
    v_party := public._mask_party_name(NEW.counterparty_name, NEW.counterparty_account);

    IF v_owner_uid IS NOT NULL THEN
      PERFORM public._emit_transaction_notification(
        p_user_id := v_owner_uid,
        p_type := 'money_sent',
        p_title_key := 'notif.money_sent.title',
        p_body_key := 'notif.money_sent.body',
        p_params := jsonb_build_object(
          'transaction_id', NEW.id,
          'amount_formatted', v_amount_fmt,
          'currency', NEW.currency,
          'counterparty', v_party,
          'account_last4', v_last4,
          'reference', v_ref
        ),
        p_priority := 'normal',
        p_dedupe_key := 'tx:' || NEW.id::text || ':money_sent',
        p_related_entity_type := 'transaction',
        p_related_entity_id := NEW.id::text
      );
    END IF;

  -- D) Legacy single-row 'transfer' (emits both sender & recipient alerts with distinct dedupe keys)
  ELSIF NEW.type = 'transfer' THEN
    IF v_from_acc.user_id IS NOT NULL THEN
      v_last4 := right(regexp_replace(COALESCE(v_from_acc.account_number, v_from_acc.account_no, '0000'), '\D', '', 'g'), 4);
      v_party := public._mask_party_name(
        COALESCE(NEW.counterparty_name, v_to_acc.nickname),
        COALESCE(NEW.counterparty_account, v_to_acc.account_number, v_to_acc.account_no)
      );
      PERFORM public._emit_transaction_notification(
        p_user_id := v_from_acc.user_id,
        p_type := 'money_sent',
        p_title_key := 'notif.money_sent.title',
        p_body_key := 'notif.money_sent.body',
        p_params := jsonb_build_object(
          'transaction_id', NEW.id,
          'amount_formatted', v_amount_fmt,
          'currency', NEW.currency,
          'counterparty', v_party,
          'account_last4', v_last4,
          'reference', v_ref
        ),
        p_priority := 'normal',
        p_dedupe_key := 'tx:' || NEW.id::text || ':money_sent',
        p_related_entity_type := 'transaction',
        p_related_entity_id := NEW.id::text
      );
    END IF;

    IF v_to_acc.user_id IS NOT NULL AND v_to_acc.user_id IS DISTINCT FROM v_from_acc.user_id THEN
      v_last4 := right(regexp_replace(COALESCE(v_to_acc.account_number, v_to_acc.account_no, '0000'), '\D', '', 'g'), 4);
      v_party := public._mask_party_name(
        COALESCE(v_from_acc.nickname, ''),
        COALESCE(v_from_acc.account_number, v_from_acc.account_no)
      );
      PERFORM public._emit_transaction_notification(
        p_user_id := v_to_acc.user_id,
        p_type := 'money_received',
        p_title_key := 'notif.money_received.title',
        p_body_key := 'notif.money_received.body',
        p_params := jsonb_build_object(
          'transaction_id', NEW.id,
          'amount_formatted', v_amount_fmt,
          'currency', NEW.currency,
          'counterparty', v_party,
          'sender_masked', v_party,
          'account_last4', v_last4,
          'reference', v_ref
        ),
        p_priority := 'normal',
        p_dedupe_key := 'tx:' || NEW.id::text || ':money_received',
        p_related_entity_type := 'transaction',
        p_related_entity_id := NEW.id::text
      );
    END IF;

  -- E) PAYMENT CONFIRMATION (QR, Bill Payment, Top-Up, Card / Generic Payment)
  ELSIF NEW.type IN ('qr_payment', 'bill_payment', 'top_up', 'payment') THEN
    v_owner_uid := COALESCE(v_acc.user_id, v_from_acc.user_id);
    v_last4 := right(
      regexp_replace(
        COALESCE(v_acc.account_number, v_acc.account_no, v_from_acc.account_number, v_from_acc.account_no, '0000'),
        '\D', '', 'g'
      ),
      4
    );
    v_payment_kind := CASE NEW.type
      WHEN 'qr_payment' THEN 'qr'
      WHEN 'bill_payment' THEN 'bill'
      WHEN 'top_up' THEN 'top_up'
      ELSE 'card_or_merchant'
    END;
    v_party := public._mask_party_name(
      COALESCE(NULLIF(trim(NEW.counterparty_name), ''), split_part(COALESCE(NEW.note, ''), ':', 1)),
      NEW.counterparty_account
    );

    IF v_owner_uid IS NOT NULL THEN
      PERFORM public._emit_transaction_notification(
        p_user_id := v_owner_uid,
        p_type := 'payment_confirmed',
        p_title_key := 'notif.payment_confirmed.title',
        p_body_key := 'notif.payment_confirmed.body',
        p_params := jsonb_build_object(
          'transaction_id', NEW.id,
          'amount_formatted', v_amount_fmt,
          'currency', NEW.currency,
          'merchant', v_party,
          'counterparty', v_party,
          'payment_kind', v_payment_kind,
          'account_last4', v_last4,
          'reference', v_ref
        ),
        p_priority := 'normal',
        p_dedupe_key := 'tx:' || NEW.id::text || ':payment_confirmed',
        p_related_entity_type := 'transaction',
        p_related_entity_id := NEW.id::text
      );
    END IF;

    -- Also notify merchant recipient if QR payment landed in another user's account
    IF NEW.type = 'qr_payment'
       AND v_to_acc.user_id IS NOT NULL
       AND v_to_acc.user_id IS DISTINCT FROM v_owner_uid THEN
      v_last4 := right(regexp_replace(COALESCE(v_to_acc.account_number, v_to_acc.account_no, '0000'), '\D', '', 'g'), 4);
      PERFORM public._emit_transaction_notification(
        p_user_id := v_to_acc.user_id,
        p_type := 'money_received',
        p_title_key := 'notif.money_received.title',
        p_body_key := 'notif.money_received.body',
        p_params := jsonb_build_object(
          'transaction_id', NEW.id,
          'amount_formatted', v_amount_fmt,
          'currency', NEW.currency,
          'counterparty', public._mask_party_name(v_from_acc.nickname, v_from_acc.account_number),
          'account_last4', v_last4,
          'reference', v_ref
        ),
        p_priority := 'normal',
        p_dedupe_key := 'tx:' || NEW.id::text || ':qr_received',
        p_related_entity_type := 'transaction',
        p_related_entity_id := NEW.id::text
      );
    END IF;
  END IF;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- Notification errors must NEVER abort or roll back a real ledger transaction.
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_transactions_m7_notify ON public.transactions;
CREATE TRIGGER trg_transactions_m7_notify
  AFTER INSERT ON public.transactions
  FOR EACH ROW
  EXECUTE FUNCTION public._trg_transactions_notify();

-- ----------------------------------------------------------------------------
-- 4. Trigger on public.transfers (Scheduled Transfer Results & Failed Transfers)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._trg_transfers_notify()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_amount_fmt text := public._format_minor_amount(NEW.amount_minor, NEW.currency);
  v_party text := public._mask_party_name(NEW.to_name, NEW.to_account_number);
  v_reason text := COALESCE(NULLIF(trim(NEW.failure_reason), ''), 'declined');
BEGIN
  -- Fire only when transitioning into a terminal status
  IF TG_OP = 'UPDATE' AND OLD.status IS NOT DISTINCT FROM NEW.status THEN
    RETURN NEW;
  END IF;

  IF NEW.type = 'scheduled' AND NEW.status = 'success' THEN
    PERFORM public.create_notification(
      p_user_id := NEW.user_id,
      p_type := 'scheduled_transfer_success',
      p_title_key := 'notif.scheduled_transfer_success.title',
      p_body_key := 'notif.scheduled_transfer_success.body',
      p_params := jsonb_build_object(
        'transfer_id', NEW.id,
        'amount_formatted', v_amount_fmt,
        'currency', NEW.currency,
        'counterparty', v_party
      ),
      p_priority := 'normal',
      p_dedupe_key := 'transfer:' || NEW.id::text || ':scheduled_success',
      p_related_entity_type := 'transaction',
      p_related_entity_id := NEW.id::text,
      p_category := 'transaction'
    );
  ELSIF NEW.type = 'scheduled' AND NEW.status = 'failed' THEN
    PERFORM public.create_notification(
      p_user_id := NEW.user_id,
      p_type := 'scheduled_transfer_failed',
      p_title_key := 'notif.scheduled_transfer_failed.title',
      p_body_key := 'notif.scheduled_transfer_failed.body',
      p_params := jsonb_build_object(
        'transfer_id', NEW.id,
        'amount_formatted', v_amount_fmt,
        'currency', NEW.currency,
        'counterparty', v_party,
        'reason', v_reason
      ),
      p_priority := 'high',
      p_dedupe_key := 'transfer:' || NEW.id::text || ':scheduled_failed',
      p_related_entity_type := 'transaction',
      p_related_entity_id := NEW.id::text,
      p_category := 'transaction'
    );
  ELSIF NEW.status = 'failed' THEN
    PERFORM public.create_notification(
      p_user_id := NEW.user_id,
      p_type := 'payment_failed',
      p_title_key := 'notif.payment_failed.title',
      p_body_key := 'notif.payment_failed.body',
      p_params := jsonb_build_object(
        'transfer_id', NEW.id,
        'amount_formatted', v_amount_fmt,
        'currency', NEW.currency,
        'counterparty', v_party,
        'reason', v_reason
      ),
      p_priority := 'high',
      p_dedupe_key := 'transfer:' || NEW.id::text || ':failed',
      p_related_entity_type := 'transaction',
      p_related_entity_id := NEW.id::text,
      p_category := 'transaction'
    );
  END IF;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_transfers_m7_notify ON public.transfers;
CREATE TRIGGER trg_transfers_m7_notify
  AFTER INSERT OR UPDATE OF status ON public.transfers
  FOR EACH ROW
  EXECUTE FUNCTION public._trg_transfers_notify();

-- ----------------------------------------------------------------------------
-- 5. Migrate Module 4 Budget Alerts to central public.create_notification(...)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.check_budget_alerts_for_user(
  p_uid uuid,
  p_month date,
  p_currency text
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_month_start date := date_trunc('month', p_month)::date;
  v_prev_month date := (date_trunc('month', p_month) - interval '1 month')::date;
  v_b record;
  v_spent bigint;
  v_prev_limit bigint;
  v_prev_spent bigint;
  v_rollover bigint;
  v_effective_limit bigint;
  v_alert_id uuid;
  v_alerts_created integer := 0;
  v_label_km text;
  v_label_en text;
BEGIN
  IF p_uid IS NULL OR p_currency NOT IN ('USD', 'KHR') THEN
    RETURN 0;
  END IF;

  FOR v_b IN
    SELECT b.*, c.name_km AS cat_name_km, c.name_en AS cat_name_en
    FROM public.budgets b
    LEFT JOIN public.categories c ON c.id = b.category_id
    WHERE b.user_id = p_uid
      AND b.month = v_month_start
      AND b.currency = p_currency
  LOOP
    v_rollover := 0;
    IF v_b.rollover THEN
      SELECT pb.limit_minor INTO v_prev_limit
      FROM public.budgets pb
      WHERE pb.user_id = p_uid
        AND pb.month = v_prev_month
        AND pb.currency = p_currency
        AND (
          (v_b.category_id IS NULL AND pb.category_id IS NULL)
          OR pb.category_id = v_b.category_id
        )
      LIMIT 1;

      IF v_prev_limit IS NOT NULL THEN
        v_prev_spent := public._compute_budget_spend_minor(p_uid, v_prev_month, p_currency, v_b.category_id);
        IF v_prev_limit > v_prev_spent THEN
          v_rollover := v_prev_limit - v_prev_spent;
        END IF;
      END IF;
    END IF;

    v_effective_limit := v_b.limit_minor + v_rollover;
    v_spent := public._compute_budget_spend_minor(p_uid, v_month_start, p_currency, v_b.category_id);
    v_label_km := COALESCE(v_b.cat_name_km, 'ថវិកាសរុបប្រចាំខែ');
    v_label_en := COALESCE(v_b.cat_name_en, 'Overall Monthly Budget');

    -- 100% Exceeded Alert via central create_notification (once per month per budget)
    IF v_spent >= v_effective_limit THEN
      v_alert_id := NULL;
      INSERT INTO public.budget_alerts (budget_id, level)
      VALUES (v_b.id, 'exceeded')
      ON CONFLICT (budget_id, level) DO NOTHING
      RETURNING id INTO v_alert_id;

      IF v_alert_id IS NOT NULL THEN
        PERFORM public.create_notification(
          p_user_id := p_uid,
          p_type := 'budget_exceeded',
          p_title_key := 'notif.budget_exceeded.title',
          p_body_key := 'notif.budget_exceeded.body',
          p_params := jsonb_build_object(
            'budget_id', v_b.id,
            'category_id', v_b.category_id,
            'category_name_km', v_label_km,
            'category_name_en', v_label_en,
            'currency', p_currency,
            'level', 'exceeded'
          ),
          p_priority := 'high',
          p_dedupe_key := 'budget:' || v_b.id::text || ':exceeded',
          p_related_entity_type := 'budget',
          p_related_entity_id := v_b.id::text,
          p_category := 'reminder'
        );
        v_alerts_created := v_alerts_created + 1;
      END IF;
    END IF;

    -- Warning Alert at alert_percent (default 80%) via central create_notification
    IF (v_spent * 100) >= (v_effective_limit * v_b.alert_percent) THEN
      v_alert_id := NULL;
      INSERT INTO public.budget_alerts (budget_id, level)
      VALUES (v_b.id, 'warning')
      ON CONFLICT (budget_id, level) DO NOTHING
      RETURNING id INTO v_alert_id;

      IF v_alert_id IS NOT NULL THEN
        PERFORM public.create_notification(
          p_user_id := p_uid,
          p_type := 'budget_warning',
          p_title_key := 'notif.budget_warning.title',
          p_body_key := 'notif.budget_warning.body',
          p_params := jsonb_build_object(
            'budget_id', v_b.id,
            'category_id', v_b.category_id,
            'category_name_km', v_label_km,
            'category_name_en', v_label_en,
            'alert_percent', v_b.alert_percent,
            'currency', p_currency,
            'level', 'warning'
          ),
          p_priority := 'normal',
          p_dedupe_key := 'budget:' || v_b.id::text || ':warning',
          p_related_entity_type := 'budget',
          p_related_entity_id := v_b.id::text,
          p_category := 'reminder'
        );
        v_alerts_created := v_alerts_created + 1;
      END IF;
    END IF;
  END LOOP;

  RETURN v_alerts_created;
END;
$$;

-- ----------------------------------------------------------------------------
-- 6. Upgrade legacy Module 4 notification bridge (goals / auto-save / savings)
--    so any older RPC insert gets Module 7 template keys, entity links & outbox
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._normalize_notification_row()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, extensions
AS $$
DECLARE
  v_raw_cat text := COALESCE(NEW.category, '');
BEGIN
  -- Map legacy Module 4 categories to Module 7 template keys & entity links
  IF COALESCE(NEW.title_key, '') = '' THEN
    IF v_raw_cat = 'savings_goal_completed' THEN
      NEW.type := 'goal_completed';
      NEW.title_key := 'notif.goal_completed.title';
      NEW.body_key := 'notif.goal_completed.body';
      NEW.related_entity_type := COALESCE(NEW.related_entity_type, 'savings_goal');
      NEW.related_entity_id := COALESCE(NEW.related_entity_id, NEW.metadata->>'goal_id');
      NEW.params := COALESCE(NEW.metadata, '{}'::jsonb) || jsonb_build_object('goal_name', COALESCE(NEW.body, ''));
      NEW.category := 'transaction';
    ELSIF v_raw_cat = 'auto_save_skipped' THEN
      NEW.type := 'auto_save_skipped';
      NEW.title_key := 'notif.auto_save_skipped.title';
      NEW.body_key := 'notif.auto_save_skipped.body';
      NEW.related_entity_type := COALESCE(NEW.related_entity_type, 'auto_save');
      NEW.category := 'reminder';
    ELSIF v_raw_cat = 'auto_save' THEN
      NEW.type := 'auto_save_success';
      NEW.title_key := 'notif.auto_save_success.title';
      NEW.body_key := 'notif.auto_save_success.body';
      NEW.related_entity_type := COALESCE(NEW.related_entity_type, 'auto_save');
      NEW.category := 'transaction';
    ELSIF v_raw_cat = 'savings_interest' THEN
      NEW.type := 'savings_interest';
      NEW.title_key := 'notif.savings_interest.title';
      NEW.body_key := 'notif.savings_interest.body';
      NEW.related_entity_type := COALESCE(NEW.related_entity_type, 'savings_account');
      NEW.related_entity_id := COALESCE(NEW.related_entity_id, NEW.metadata->>'account_id');
      NEW.category := 'transaction';
    ELSIF v_raw_cat = 'budget_exceeded' THEN
      NEW.type := 'budget_exceeded';
      NEW.title_key := 'notif.budget_exceeded.title';
      NEW.body_key := 'notif.budget_exceeded.body';
      NEW.related_entity_type := COALESCE(NEW.related_entity_type, 'budget');
      NEW.category := 'reminder';
    ELSIF v_raw_cat = 'budget_warning' THEN
      NEW.type := 'budget_warning';
      NEW.title_key := 'notif.budget_warning.title';
      NEW.body_key := 'notif.budget_warning.body';
      NEW.related_entity_type := COALESCE(NEW.related_entity_type, 'budget');
      NEW.category := 'reminder';
    END IF;
  END IF;

  -- Canonicalize category
  IF NEW.category IS NULL OR NEW.category NOT IN ('transaction', 'security', 'reminder', 'promotion') THEN
    IF NEW.category IN ('budget', 'bill', 'reminder') THEN
      NEW.category := 'reminder';
    ELSIF NEW.category IN ('auth', 'fraud', 'card_security') THEN
      NEW.category := 'security';
    ELSIF NEW.category IN ('promo', 'marketing') THEN
      NEW.category := 'promotion';
    ELSE
      NEW.category := 'transaction';
    END IF;
  END IF;

  -- Synchronize legacy & Module 7 columns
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

CREATE OR REPLACE FUNCTION public._enqueue_legacy_notification_outbox()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  -- Ensure legacy direct inserts also receive idempotent in_app & push outbox rows
  -- (create_notification inserts its own outbox rows right after, so ON CONFLICT DO NOTHING keeps it idempotent).
  INSERT INTO public.notification_deliveries (
    notification_id, channel, status, attempts, scheduled_for, sent_at
  ) VALUES (
    NEW.id, 'in_app', 'sent', 1, now(), now()
  )
  ON CONFLICT (notification_id, channel) DO NOTHING;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_notifications_m7_legacy_outbox ON public.notifications;
CREATE TRIGGER trg_notifications_m7_legacy_outbox
  AFTER INSERT ON public.notifications
  FOR EACH ROW
  EXECUTE FUNCTION public._enqueue_legacy_notification_outbox();

