-- ============================================================================
-- 00021_module7_phase4_low_balance_alerts.sql
-- MODULE 7 (Notifications & Alerts) - PHASE 4: Low Balance & Large Transaction Alerts
--
-- Features:
--   1. public.alert_rules table (RLS: user accesses only own rows) supporting:
--      - low_balance (per account, currency-aware, with hysteresis re-arm state)
--      - large_transaction (single debit/transfer >= threshold)
--      - bill_due (reserved for Phase 6 bill reminders)
--   2. evaluate_low_balance(account_id):
--      - Fires ONLY when balance crosses BELOW threshold_minor
--      - Never spams on subsequent debits while balance stays low
--      - Re-arms ONLY once balance rises >= threshold_minor + hysteresis_minor
--      - Privacy-safe payload: NEVER includes exact balance or full account no
--   3. Trigger on public.accounts AFTER UPDATE OF balance, balance_minor
--   4. Trigger on public.transactions AFTER INSERT for large_transaction alerts
--   5. Client RPCs: get_alert_rules(), upsert_alert_rule(...), delete_alert_rule(...)
--
-- ROLLBACK NOTES:
--   1. DROP TRIGGER IF EXISTS trg_accounts_evaluate_low_balance ON public.accounts;
--   2. DROP TRIGGER IF EXISTS trg_transactions_large_tx_alert ON public.transactions;
--   3. DROP FUNCTION IF EXISTS public._trg_transactions_large_tx_alert();
--   4. DROP FUNCTION IF EXISTS public._trg_accounts_evaluate_low_balance();
--   5. DROP FUNCTION IF EXISTS public.evaluate_low_balance(uuid);
--   6. DROP FUNCTION IF EXISTS public.delete_alert_rule(uuid);
--   7. DROP FUNCTION IF EXISTS public.upsert_alert_rule(text, uuid, bigint, text, boolean, integer);
--   8. DROP FUNCTION IF EXISTS public.get_alert_rules();
--   9. DROP TABLE IF EXISTS public.alert_rules;
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Alert Rules table
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.alert_rules (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  type text NOT NULL CHECK (type IN ('low_balance', 'large_transaction', 'bill_due')),
  account_id uuid REFERENCES public.accounts(id) ON DELETE CASCADE,
  threshold_minor bigint NOT NULL CHECK (threshold_minor >= 0),
  currency text NOT NULL CHECK (currency IN ('USD', 'KHR')),
  days_before integer CHECK (days_before IS NULL OR (days_before >= 0 AND days_before <= 60)),
  is_active boolean NOT NULL DEFAULT true,
  hysteresis_minor bigint NOT NULL DEFAULT 0 CHECK (hysteresis_minor >= 0),
  is_triggered boolean NOT NULL DEFAULT false,
  last_triggered_at timestamptz,
  trigger_cycle integer NOT NULL DEFAULT 0 CHECK (trigger_cycle >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_alert_rules_user_type_acc_curr
  ON public.alert_rules (
    user_id,
    type,
    COALESCE(account_id, '00000000-0000-0000-0000-000000000000'::uuid),
    currency
  );

CREATE INDEX IF NOT EXISTS idx_alert_rules_account_active
  ON public.alert_rules (account_id, type)
  WHERE is_active = true;

CREATE INDEX IF NOT EXISTS idx_alert_rules_user_type_active
  ON public.alert_rules (user_id, type, currency)
  WHERE is_active = true;

ALTER TABLE public.alert_rules ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS alert_rules_select_own ON public.alert_rules;
CREATE POLICY alert_rules_select_own ON public.alert_rules
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

DROP POLICY IF EXISTS alert_rules_insert_own ON public.alert_rules;
CREATE POLICY alert_rules_insert_own ON public.alert_rules
  FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS alert_rules_update_own ON public.alert_rules;
CREATE POLICY alert_rules_update_own ON public.alert_rules
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

DROP POLICY IF EXISTS alert_rules_delete_own ON public.alert_rules;
CREATE POLICY alert_rules_delete_own ON public.alert_rules
  FOR DELETE TO authenticated
  USING (user_id = auth.uid());

-- ----------------------------------------------------------------------------
-- 2. Hysteresis helper (pure integer math: max(min_buffer, 10% of threshold))
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._default_low_balance_hysteresis(
  p_threshold_minor bigint,
  p_currency text
) RETURNS bigint
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public, extensions
AS $$
DECLARE
  v_ten_pct bigint := GREATEST(COALESCE(p_threshold_minor, 0) / 10, 0);
BEGIN
  IF upper(trim(COALESCE(p_currency, 'USD'))) = 'KHR' THEN
    -- At least 4,000 KHR (400,000 minor units) or 10% of threshold
    RETURN GREATEST(400000::bigint, v_ten_pct);
  END IF;
  -- At least $1.00 (100 minor units) or 10% of threshold
  RETURN GREATEST(100::bigint, v_ten_pct);
END;
$$;

-- ----------------------------------------------------------------------------
-- 3. Server Function: evaluate_low_balance(account_id)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.evaluate_low_balance(p_account_id uuid)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_acc public.accounts%ROWTYPE;
  v_balance_minor bigint;
  v_last4 text;
  v_rule public.alert_rules%ROWTYPE;
  v_hysteresis bigint;
  v_next_cycle integer;
  v_fired integer := 0;
BEGIN
  IF p_account_id IS NULL THEN
    RETURN 0;
  END IF;

  SELECT * INTO v_acc
  FROM public.accounts
  WHERE id = p_account_id;

  IF NOT FOUND THEN
    RETURN 0;
  END IF;

  v_balance_minor := COALESCE(
    v_acc.balance_minor,
    round(COALESCE(v_acc.balance, 0) * 100)::bigint
  );
  v_last4 := right(
    regexp_replace(COALESCE(v_acc.account_number, v_acc.account_no, '0000'), '\D', '', 'g'),
    4
  );

  FOR v_rule IN
    SELECT *
    FROM public.alert_rules r
    WHERE r.account_id = p_account_id
      AND r.user_id = v_acc.user_id
      AND r.type = 'low_balance'
      AND r.is_active = true
    FOR UPDATE
  LOOP
    v_hysteresis := CASE
      WHEN v_rule.hysteresis_minor > 0 THEN v_rule.hysteresis_minor
      ELSE public._default_low_balance_hysteresis(v_rule.threshold_minor, v_rule.currency)
    END;

    -- Case A: Crossed BELOW threshold while armed -> FIRE ONCE
    IF NOT v_rule.is_triggered AND v_balance_minor < v_rule.threshold_minor THEN
      v_next_cycle := v_rule.trigger_cycle + 1;

      UPDATE public.alert_rules
      SET is_triggered = true,
          last_triggered_at = now(),
          trigger_cycle = v_next_cycle,
          hysteresis_minor = v_hysteresis,
          updated_at = now()
      WHERE id = v_rule.id;

      -- Privacy: NEVER include exact account balance or full account number!
      PERFORM public.create_notification(
        p_user_id := v_acc.user_id,
        p_type := 'low_balance',
        p_title_key := 'notif.low_balance.title',
        p_body_key := 'notif.low_balance.body',
        p_params := jsonb_build_object(
          'account_id', v_acc.id,
          'account_last4', v_last4,
          'account_name', COALESCE(NULLIF(trim(v_acc.nickname), ''), 'Account'),
          'currency', v_rule.currency,
          'threshold_formatted', public._format_minor_amount(v_rule.threshold_minor, v_rule.currency),
          'action', 'top_up'
        ),
        p_priority := 'high',
        p_dedupe_key := 'low_bal:' || v_rule.id::text || ':cycle:' || v_next_cycle::text,
        p_related_entity_type := 'account',
        p_related_entity_id := v_acc.id::text,
        p_category := 'reminder'
      );

      v_fired := v_fired + 1;

    -- Case B: Currently triggered and balance recovered above (threshold + hysteresis) -> RE-ARM
    ELSIF v_rule.is_triggered AND v_balance_minor >= (v_rule.threshold_minor + v_hysteresis) THEN
      UPDATE public.alert_rules
      SET is_triggered = false,
          updated_at = now()
      WHERE id = v_rule.id;
    END IF;
  END LOOP;

  RETURN v_fired;
END;
$$;

REVOKE ALL ON FUNCTION public.evaluate_low_balance(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.evaluate_low_balance(uuid) TO service_role;

-- Trigger on accounts balance change -> evaluate_low_balance(account_id)
CREATE OR REPLACE FUNCTION public._trg_accounts_evaluate_low_balance()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  IF NEW.balance_minor IS DISTINCT FROM OLD.balance_minor
     OR NEW.balance IS DISTINCT FROM OLD.balance THEN
    PERFORM public.evaluate_low_balance(NEW.id);
  END IF;
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- Alert evaluation must never break a real balance update
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_accounts_evaluate_low_balance ON public.accounts;
CREATE TRIGGER trg_accounts_evaluate_low_balance
  AFTER UPDATE OF balance, balance_minor ON public.accounts
  FOR EACH ROW
  EXECUTE FUNCTION public._trg_accounts_evaluate_low_balance();

-- ----------------------------------------------------------------------------
-- 4. Large Transaction Alert Trigger (single outflow >= alert_rules threshold)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._trg_transactions_large_tx_alert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_amount_minor bigint;
  v_acc public.accounts%ROWTYPE;
  v_rule public.alert_rules%ROWTYPE;
  v_last4 text;
  v_party text;
BEGIN
  IF NEW.status <> 'success' THEN
    RETURN NEW;
  END IF;

  IF NEW.type NOT IN ('transfer_out', 'transfer', 'payment', 'qr_payment', 'bill_payment', 'top_up', 'withdraw') THEN
    RETURN NEW;
  END IF;

  -- Skip internal savings/goal movements
  IF COALESCE(NEW.reference, '') LIKE 'SAV-%'
     OR COALESCE(NEW.reference, '') LIKE 'GOAL-%'
     OR COALESCE(NEW.reference, '') LIKE 'ASV-%' THEN
    RETURN NEW;
  END IF;

  SELECT * INTO v_acc
  FROM public.accounts
  WHERE id = COALESCE(NEW.account_id, NEW.from_account);

  IF NOT FOUND THEN
    RETURN NEW;
  END IF;

  v_amount_minor := COALESCE(NEW.amount_minor, round(COALESCE(NEW.amount, 0) * 100)::bigint);
  v_last4 := right(
    regexp_replace(COALESCE(v_acc.account_number, v_acc.account_no, '0000'), '\D', '', 'g'),
    4
  );
  v_party := public._mask_party_name(NEW.counterparty_name, NEW.counterparty_account);

  FOR v_rule IN
    SELECT *
    FROM public.alert_rules r
    WHERE r.user_id = v_acc.user_id
      AND r.type = 'large_transaction'
      AND r.is_active = true
      AND r.currency = NEW.currency
      AND (r.account_id IS NULL OR r.account_id = v_acc.id)
      AND v_amount_minor >= r.threshold_minor
  LOOP
    PERFORM public.create_notification(
      p_user_id := v_acc.user_id,
      p_type := 'large_transaction',
      p_title_key := 'notif.large_transaction.title',
      p_body_key := 'notif.large_transaction.body',
      p_params := jsonb_build_object(
        'transaction_id', NEW.id,
        'amount_formatted', public._format_minor_amount(v_amount_minor, NEW.currency),
        'threshold_formatted', public._format_minor_amount(v_rule.threshold_minor, v_rule.currency),
        'counterparty', v_party,
        'account_last4', v_last4,
        'currency', NEW.currency
      ),
      p_priority := 'high',
      p_dedupe_key := 'large_tx:' || NEW.id::text || ':' || v_rule.id::text,
      p_related_entity_type := 'transaction',
      p_related_entity_id := NEW.id::text,
      p_category := 'transaction'
    );
  END LOOP;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_transactions_large_tx_alert ON public.transactions;
CREATE TRIGGER trg_transactions_large_tx_alert
  AFTER INSERT ON public.transactions
  FOR EACH ROW
  EXECUTE FUNCTION public._trg_transactions_large_tx_alert();

-- ----------------------------------------------------------------------------
-- 5. Client RPCs: Manage Alert Rules (RLS-safe, validated)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_alert_rules()
RETURNS SETOF public.alert_rules
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED';
  END IF;

  RETURN QUERY
  SELECT *
  FROM public.alert_rules
  WHERE user_id = v_uid
  ORDER BY type ASC, currency ASC, created_at ASC;
END;
$$;

REVOKE ALL ON FUNCTION public.get_alert_rules() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_alert_rules() TO authenticated;

CREATE OR REPLACE FUNCTION public.upsert_alert_rule(
  p_type text,
  p_account_id uuid,
  p_threshold_minor bigint,
  p_currency text,
  p_is_active boolean DEFAULT true,
  p_days_before integer DEFAULT NULL
) RETURNS public.alert_rules
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_type text := lower(trim(COALESCE(p_type, '')));
  v_curr text := upper(trim(COALESCE(p_currency, 'USD')));
  v_acc public.accounts%ROWTYPE;
  v_current_bal bigint := 0;
  v_hysteresis bigint := 0;
  v_initial_triggered boolean := false;
  v_result public.alert_rules%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED';
  END IF;

  IF v_type NOT IN ('low_balance', 'large_transaction', 'bill_due') THEN
    RAISE EXCEPTION 'INVALID_ALERT_TYPE: %', v_type;
  END IF;

  IF p_threshold_minor IS NULL OR p_threshold_minor < 0 THEN
    RAISE EXCEPTION 'INVALID_THRESHOLD';
  END IF;

  IF v_curr NOT IN ('USD', 'KHR') THEN
    RAISE EXCEPTION 'INVALID_CURRENCY';
  END IF;

  IF v_type = 'low_balance' THEN
    IF p_account_id IS NULL THEN
      RAISE EXCEPTION 'ACCOUNT_REQUIRED_FOR_LOW_BALANCE';
    END IF;
    SELECT * INTO v_acc
    FROM public.accounts
    WHERE id = p_account_id
      AND user_id = v_uid;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'ACCOUNT_NOT_FOUND';
    END IF;
    v_curr := v_acc.currency;
    v_current_bal := COALESCE(
      v_acc.balance_minor,
      round(COALESCE(v_acc.balance, 0) * 100)::bigint
    );
    v_hysteresis := public._default_low_balance_hysteresis(p_threshold_minor, v_curr);
    -- Start triggered if already below threshold so it only fires on a crossing
    v_initial_triggered := (v_current_bal < p_threshold_minor);
  ELSIF p_account_id IS NOT NULL THEN
    SELECT * INTO v_acc
    FROM public.accounts
    WHERE id = p_account_id
      AND user_id = v_uid;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'ACCOUNT_NOT_FOUND';
    END IF;
    v_curr := v_acc.currency;
  END IF;

  -- Upsert matching rule row atomically
  UPDATE public.alert_rules
  SET
    threshold_minor = p_threshold_minor,
    is_active = COALESCE(p_is_active, true),
    days_before = p_days_before,
    hysteresis_minor = v_hysteresis,
    is_triggered = CASE
      WHEN v_type = 'low_balance' THEN v_initial_triggered
      ELSE false
    END,
    updated_at = now()
  WHERE user_id = v_uid
    AND type = v_type
    AND COALESCE(account_id, '00000000-0000-0000-0000-000000000000'::uuid)
        = COALESCE(p_account_id, '00000000-0000-0000-0000-000000000000'::uuid)
    AND currency = v_curr
  RETURNING * INTO v_result;

  IF NOT FOUND THEN
    INSERT INTO public.alert_rules (
      user_id,
      type,
      account_id,
      threshold_minor,
      currency,
      days_before,
      is_active,
      hysteresis_minor,
      is_triggered
    ) VALUES (
      v_uid,
      v_type,
      p_account_id,
      p_threshold_minor,
      v_curr,
      p_days_before,
      COALESCE(p_is_active, true),
      v_hysteresis,
      v_initial_triggered
    )
    RETURNING * INTO v_result;
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'ALERT_RULE_UPSERT',
    'alert_rules',
    v_result.id::text,
    jsonb_build_object(
      'type', v_result.type,
      'account_id', v_result.account_id,
      'threshold_minor', v_result.threshold_minor,
      'currency', v_result.currency,
      'is_active', v_result.is_active
    ),
    jsonb_build_object('rule_id', v_result.id)
  );

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.upsert_alert_rule(text, uuid, bigint, text, boolean, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.upsert_alert_rule(text, uuid, bigint, text, boolean, integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.delete_alert_rule(p_rule_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_deleted integer := 0;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHENTICATED';
  END IF;

  DELETE FROM public.alert_rules
  WHERE id = p_rule_id
    AND user_id = v_uid;

  GET DIAGNOSTICS v_deleted = ROW_COUNT;
  RETURN v_deleted > 0;
END;
$$;

REVOKE ALL ON FUNCTION public.delete_alert_rule(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_alert_rule(uuid) TO authenticated;

