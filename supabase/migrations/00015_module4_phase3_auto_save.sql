-- ============================================================================
-- 00015_module4_phase3_auto_save.sql
-- MODULE 4 (Savings & Financial Management) - PHASE 3: Auto Save
--
-- Features:
--   - auto_save_rules (fixed | percent_of_income | round_up) + RLS
--   - auto_save_runs (immutable execution history: success | skipped | failed) + RLS
--   - upsert_auto_save_rule / set_auto_save_status / run_auto_save /
--     run_my_auto_save_rule / apply_round_up (trigger on transactions)
--   - Safety invariants:
--       * NEVER overdraws source account
--       * NEVER touches savings_products.min_balance_minor
--       * Honors configurable min_source_balance_minor ("don't run if balance below X")
--       * Enforces SUM(non-cancelled goals on account) <= savings_account.balance_minor
--       * Deterministic idempotency keys prevent double movement
--       * Skips cleanly + inserts notification when funds are low or cap reached
--       * Round-up trigger catches unexpected errors so primary payments never fail
--
-- ROLLBACK NOTES:
--   1. Unschedule cron job if pg_cron is enabled:
--      SELECT cron.unschedule('m4_run_auto_save_hourly');
--   2. DROP TRIGGER IF EXISTS trg_transactions_apply_round_up ON public.transactions;
--   3. DROP FUNCTION IF EXISTS public.trg_fn_apply_round_up();
--   4. DROP FUNCTION IF EXISTS public.apply_round_up(uuid);
--   5. DROP FUNCTION IF EXISTS public.run_my_auto_save_rule(uuid);
--   6. DROP FUNCTION IF EXISTS public.run_auto_save(timestamptz);
--   7. DROP FUNCTION IF EXISTS public._execute_auto_save_transfer(public.auto_save_rules, bigint, uuid, uuid, text);
--   8. DROP FUNCTION IF EXISTS public.set_auto_save_status(uuid, text);
--   9. DROP FUNCTION IF EXISTS public.upsert_auto_save_rule(uuid, uuid, uuid, text, bigint, integer, text, timestamptz, bigint, bigint);
--  10. DROP TRIGGER IF EXISTS trg_auto_save_runs_immutable ON public.auto_save_runs;
--  11. DROP FUNCTION IF EXISTS public.prevent_auto_save_runs_mutation();
--  12. DROP TABLE IF EXISTS public.auto_save_runs;
--  13. DROP TABLE IF EXISTS public.auto_save_rules;
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. auto_save_rules table + RLS
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.auto_save_rules (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  goal_id uuid NOT NULL REFERENCES public.savings_goals(id) ON DELETE CASCADE,
  from_account_id uuid NOT NULL REFERENCES public.accounts(id) ON DELETE CASCADE,
  type text NOT NULL CHECK (type IN ('fixed', 'percent_of_income', 'round_up')),
  amount_minor bigint NOT NULL DEFAULT 0 CHECK (amount_minor >= 0),
  percent_bp integer NOT NULL DEFAULT 0 CHECK (percent_bp >= 0 AND percent_bp <= 10000),
  frequency text NOT NULL DEFAULT 'monthly' CHECK (frequency IN ('daily', 'weekly', 'monthly')),
  next_run_at timestamptz,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'paused', 'cancelled')),
  last_run_at timestamptz,
  last_status text CHECK (last_status IS NULL OR last_status IN ('success', 'skipped', 'failed')),
  last_reason text,
  max_per_run_minor bigint CHECK (max_per_run_minor IS NULL OR max_per_run_minor > 0),
  min_source_balance_minor bigint NOT NULL DEFAULT 0 CHECK (min_source_balance_minor >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_auto_save_rules_user_status
  ON public.auto_save_rules(user_id, status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_auto_save_rules_due
  ON public.auto_save_rules(status, type, next_run_at)
  WHERE status = 'active';

CREATE INDEX IF NOT EXISTS idx_auto_save_rules_roundup_lookup
  ON public.auto_save_rules(from_account_id, status, type)
  WHERE status = 'active' AND type = 'round_up';

ALTER TABLE public.auto_save_rules ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS auto_save_rules_select_own ON public.auto_save_rules;
CREATE POLICY auto_save_rules_select_own ON public.auto_save_rules
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

-- ----------------------------------------------------------------------------
-- 2. auto_save_runs (immutable run history) + RLS + immutability trigger
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.auto_save_runs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  rule_id uuid NOT NULL REFERENCES public.auto_save_rules(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  goal_id uuid NOT NULL REFERENCES public.savings_goals(id) ON DELETE CASCADE,
  from_account_id uuid NOT NULL REFERENCES public.accounts(id) ON DELETE CASCADE,
  trigger_tx_id uuid REFERENCES public.transactions(id) ON DELETE SET NULL,
  amount_minor bigint NOT NULL DEFAULT 0 CHECK (amount_minor >= 0),
  currency text NOT NULL CHECK (currency IN ('USD', 'KHR')),
  status text NOT NULL CHECK (status IN ('success', 'skipped', 'failed')),
  reason text,
  idempotency_key uuid,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_auto_save_runs_user_created
  ON public.auto_save_runs(user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_auto_save_runs_rule_created
  ON public.auto_save_runs(rule_id, created_at DESC);

CREATE UNIQUE INDEX IF NOT EXISTS uq_auto_save_runs_idempotency
  ON public.auto_save_runs(idempotency_key)
  WHERE idempotency_key IS NOT NULL;

ALTER TABLE public.auto_save_runs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS auto_save_runs_select_own ON public.auto_save_runs;
CREATE POLICY auto_save_runs_select_own ON public.auto_save_runs
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

CREATE OR REPLACE FUNCTION public.prevent_auto_save_runs_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, extensions
AS $$
BEGIN
  RAISE EXCEPTION 'AUTO_SAVE_RUNS_IMMUTABLE' USING ERRCODE = '42501';
END;
$$;

DROP TRIGGER IF EXISTS trg_auto_save_runs_immutable ON public.auto_save_runs;
CREATE TRIGGER trg_auto_save_runs_immutable
  BEFORE UPDATE OR DELETE ON public.auto_save_runs
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_auto_save_runs_mutation();

-- ----------------------------------------------------------------------------
-- 3. RPC: upsert_auto_save_rule
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.upsert_auto_save_rule(
  p_rule_id uuid DEFAULT NULL,
  p_goal_id uuid DEFAULT NULL,
  p_from_account_id uuid DEFAULT NULL,
  p_type text DEFAULT 'fixed',
  p_amount_minor bigint DEFAULT 0,
  p_percent_bp integer DEFAULT 0,
  p_frequency text DEFAULT 'monthly',
  p_next_run_at timestamptz DEFAULT NULL,
  p_max_per_run_minor bigint DEFAULT NULL,
  p_min_source_balance_minor bigint DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_goal public.savings_goals%ROWTYPE;
  v_from_acc public.accounts%ROWTYPE;
  v_rule public.auto_save_rules%ROWTYPE;
  v_type text := lower(trim(COALESCE(p_type, '')));
  v_freq text := lower(trim(COALESCE(p_frequency, 'monthly')));
  v_next_run timestamptz;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF v_type NOT IN ('fixed', 'percent_of_income', 'round_up') THEN
    RAISE EXCEPTION 'INVALID_AUTO_SAVE_TYPE' USING ERRCODE = '22023';
  END IF;

  IF v_freq NOT IN ('daily', 'weekly', 'monthly') THEN
    RAISE EXCEPTION 'INVALID_FREQUENCY' USING ERRCODE = '22023';
  END IF;

  IF p_min_source_balance_minor IS NULL OR p_min_source_balance_minor < 0 THEN
    RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = '22023';
  END IF;

  IF p_max_per_run_minor IS NOT NULL AND p_max_per_run_minor <= 0 THEN
    RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = '22023';
  END IF;

  -- Type-specific validation
  IF v_type = 'fixed' THEN
    IF p_amount_minor IS NULL OR p_amount_minor <= 0 THEN
      RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = '22023';
    END IF;
  ELSIF v_type = 'percent_of_income' THEN
    IF p_percent_bp IS NULL OR p_percent_bp < 1 OR p_percent_bp > 10000 THEN
      RAISE EXCEPTION 'INVALID_PERCENT' USING ERRCODE = '22023';
    END IF;
  ELSIF v_type = 'round_up' THEN
    -- amount_minor holds the rounding step (e.g. 100 = $1.00, 100000 = 1,000 KHR)
    IF p_amount_minor IS NULL OR p_amount_minor <= 0 THEN
      RAISE EXCEPTION 'INVALID_ROUND_UP_STEP' USING ERRCODE = '22023';
    END IF;
  END IF;

  -- Validate goal ownership & state
  SELECT * INTO v_goal
  FROM public.savings_goals
  WHERE id = p_goal_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'GOAL_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_goal.status IN ('cancelled', 'completed') THEN
    RAISE EXCEPTION 'GOAL_NOT_ACTIVE' USING ERRCODE = 'P0001';
  END IF;

  -- Validate source account ownership & currency match
  SELECT * INTO v_from_acc
  FROM public.accounts
  WHERE id = p_from_account_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SOURCE_ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_from_acc.status <> 'active' THEN
    RAISE EXCEPTION 'SOURCE_ACCOUNT_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  IF v_from_acc.currency <> v_goal.currency THEN
    RAISE EXCEPTION 'CURRENCY_MISMATCH' USING ERRCODE = 'P0001';
  END IF;

  IF v_type = 'round_up' THEN
    v_next_run := NULL;
  ELSE
    v_next_run := COALESCE(p_next_run_at, now() + interval '1 day');
  END IF;

  IF p_rule_id IS NULL THEN
    INSERT INTO public.auto_save_rules (
      user_id, goal_id, from_account_id, type,
      amount_minor, percent_bp, frequency, next_run_at,
      status, max_per_run_minor, min_source_balance_minor
    ) VALUES (
      v_uid, v_goal.id, v_from_acc.id, v_type,
      COALESCE(p_amount_minor, 0),
      CASE WHEN v_type = 'percent_of_income' THEN p_percent_bp ELSE 0 END,
      v_freq,
      v_next_run,
      'active',
      p_max_per_run_minor,
      COALESCE(p_min_source_balance_minor, 0)
    )
    RETURNING * INTO v_rule;

    INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
    VALUES (
      v_uid,
      'CREATE_AUTO_SAVE_RULE',
      'auto_save_rules',
      v_rule.id::text,
      jsonb_build_object(
        'goal_id', v_rule.goal_id,
        'from_account_id', v_rule.from_account_id,
        'type', v_rule.type,
        'amount_minor', v_rule.amount_minor,
        'percent_bp', v_rule.percent_bp,
        'frequency', v_rule.frequency,
        'max_per_run_minor', v_rule.max_per_run_minor,
        'min_source_balance_minor', v_rule.min_source_balance_minor
      ),
      jsonb_build_object('rule_id', v_rule.id)
    );
  ELSE
    SELECT * INTO v_rule
    FROM public.auto_save_rules
    WHERE id = p_rule_id AND user_id = v_uid
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'AUTO_SAVE_RULE_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;

    UPDATE public.auto_save_rules
    SET goal_id = v_goal.id,
        from_account_id = v_from_acc.id,
        type = v_type,
        amount_minor = COALESCE(p_amount_minor, 0),
        percent_bp = CASE WHEN v_type = 'percent_of_income' THEN p_percent_bp ELSE 0 END,
        frequency = v_freq,
        next_run_at = v_next_run,
        max_per_run_minor = p_max_per_run_minor,
        min_source_balance_minor = COALESCE(p_min_source_balance_minor, 0),
        updated_at = now()
    WHERE id = v_rule.id
    RETURNING * INTO v_rule;

    INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
    VALUES (
      v_uid,
      'UPDATE_AUTO_SAVE_RULE',
      'auto_save_rules',
      v_rule.id::text,
      jsonb_build_object(
        'goal_id', v_rule.goal_id,
        'from_account_id', v_rule.from_account_id,
        'type', v_rule.type,
        'amount_minor', v_rule.amount_minor,
        'percent_bp', v_rule.percent_bp,
        'frequency', v_rule.frequency,
        'max_per_run_minor', v_rule.max_per_run_minor,
        'min_source_balance_minor', v_rule.min_source_balance_minor
      ),
      jsonb_build_object('rule_id', v_rule.id)
    );
  END IF;

  RETURN to_jsonb(v_rule);
END;
$$;

-- ----------------------------------------------------------------------------
-- 4. RPC: set_auto_save_status
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.set_auto_save_status(
  p_rule_id uuid,
  p_status text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_status text := lower(trim(COALESCE(p_status, '')));
  v_rule public.auto_save_rules%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF v_status NOT IN ('active', 'paused', 'cancelled') THEN
    RAISE EXCEPTION 'INVALID_STATUS' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_rule
  FROM public.auto_save_rules
  WHERE id = p_rule_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'AUTO_SAVE_RULE_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.auto_save_rules
  SET status = v_status,
      next_run_at = CASE
        WHEN v_status = 'active' AND type <> 'round_up' AND (next_run_at IS NULL OR next_run_at < now())
          THEN now() + interval '1 day'
        ELSE next_run_at
      END,
      updated_at = now()
  WHERE id = v_rule.id
  RETURNING * INTO v_rule;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'AUTO_SAVE_STATUS_' || upper(v_status),
    'auto_save_rules',
    v_rule.id::text,
    jsonb_build_object('rule_id', v_rule.id, 'status', v_status),
    jsonb_build_object('rule_id', v_rule.id)
  );

  RETURN to_jsonb(v_rule);
END;
$$;

-- ----------------------------------------------------------------------------
-- 5. Internal atomic executor: _execute_auto_save_transfer
--    Shared by run_auto_save() and apply_round_up().
--    Locks goal + accounts in deterministic order, checks safety floors,
--    moves funds + earmarks, logs immutable run + goal_entry + notification.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._execute_auto_save_transfer(
  p_rule public.auto_save_rules,
  p_amount_minor bigint,
  p_idempotency_key uuid,
  p_trigger_tx_id uuid DEFAULT NULL,
  p_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_existing public.auto_save_runs%ROWTYPE;
  v_goal public.savings_goals%ROWTYPE;
  v_from_acc public.accounts%ROWTYPE;
  v_sav_acc public.accounts%ROWTYPE;
  v_prod_min_balance bigint := 0;
  v_floor_minor bigint := 0;
  v_total_earmarked bigint := 0;
  v_unallocated bigint := 0;
  v_new_from_balance bigint;
  v_new_sav_balance bigint;
  v_new_saved bigint;
  v_completed_now boolean := false;
  v_ref text;
  v_run public.auto_save_runs%ROWTYPE;
  v_skip_reason text := NULL;
BEGIN
  -- Idempotency check: never double-execute same key
  IF p_idempotency_key IS NOT NULL THEN
    SELECT * INTO v_existing
    FROM public.auto_save_runs
    WHERE idempotency_key = p_idempotency_key;

    IF FOUND THEN
      RETURN jsonb_build_object(
        'status', v_existing.status,
        'reason', v_existing.reason,
        'amount_minor', v_existing.amount_minor,
        'idempotent_replay', true
      );
    END IF;
  END IF;

  -- Lock target goal
  SELECT * INTO v_goal
  FROM public.savings_goals
  WHERE id = p_rule.goal_id AND user_id = p_rule.user_id
  FOR UPDATE;

  IF NOT FOUND OR v_goal.status <> 'active' THEN
    INSERT INTO public.auto_save_runs (
      rule_id, user_id, goal_id, from_account_id, trigger_tx_id,
      amount_minor, currency, status, reason, idempotency_key
    ) VALUES (
      p_rule.id, p_rule.user_id, p_rule.goal_id, p_rule.from_account_id, p_trigger_tx_id,
      0, COALESCE(v_goal.currency, 'USD'), 'skipped', 'GOAL_NOT_ACTIVE', p_idempotency_key
    ) RETURNING * INTO v_run;

    UPDATE public.auto_save_rules
    SET last_run_at = now(), last_status = 'skipped', last_reason = 'GOAL_NOT_ACTIVE', updated_at = now()
    WHERE id = p_rule.id;

    RETURN jsonb_build_object('status', 'skipped', 'reason', 'GOAL_NOT_ACTIVE', 'amount_minor', 0);
  END IF;

  IF p_amount_minor IS NULL OR p_amount_minor <= 0 THEN
    INSERT INTO public.auto_save_runs (
      rule_id, user_id, goal_id, from_account_id, trigger_tx_id,
      amount_minor, currency, status, reason, idempotency_key
    ) VALUES (
      p_rule.id, p_rule.user_id, v_goal.id, p_rule.from_account_id, p_trigger_tx_id,
      0, v_goal.currency, 'skipped', 'ZERO_AMOUNT', p_idempotency_key
    ) RETURNING * INTO v_run;

    UPDATE public.auto_save_rules
    SET last_run_at = now(), last_status = 'skipped', last_reason = 'ZERO_AMOUNT', updated_at = now()
    WHERE id = p_rule.id;

    RETURN jsonb_build_object('status', 'skipped', 'reason', 'ZERO_AMOUNT', 'amount_minor', 0);
  END IF;

  -- Lock account(s) in deterministic UUID order
  IF p_rule.from_account_id = v_goal.account_id THEN
    SELECT * INTO v_sav_acc
    FROM public.accounts
    WHERE id = v_goal.account_id AND user_id = p_rule.user_id
    FOR UPDATE;
    v_from_acc := v_sav_acc;
  ELSE
    PERFORM 1
    FROM public.accounts
    WHERE id IN (p_rule.from_account_id, v_goal.account_id) AND user_id = p_rule.user_id
    ORDER BY id
    FOR UPDATE;

    SELECT * INTO v_from_acc FROM public.accounts WHERE id = p_rule.from_account_id AND user_id = p_rule.user_id;
    SELECT * INTO v_sav_acc FROM public.accounts WHERE id = v_goal.account_id AND user_id = p_rule.user_id;
  END IF;

  IF v_from_acc.id IS NULL OR v_sav_acc.id IS NULL THEN
    v_skip_reason := 'ACCOUNT_NOT_FOUND';
  ELSIF v_from_acc.status <> 'active' OR v_sav_acc.status <> 'active' THEN
    v_skip_reason := 'ACCOUNT_FROZEN';
  ELSIF v_from_acc.currency <> v_goal.currency OR v_sav_acc.currency <> v_goal.currency THEN
    v_skip_reason := 'CURRENCY_MISMATCH';
  END IF;

  IF v_skip_reason IS NULL THEN
    -- Product minimum balance on source account if it is a savings account
    SELECT COALESCE(sp.min_balance_minor, 0) INTO v_prod_min_balance
    FROM public.savings_accounts sa
    JOIN public.savings_products sp ON sp.id = sa.product_id
    WHERE sa.account_id = v_from_acc.id;

    v_floor_minor := GREATEST(COALESCE(p_rule.min_source_balance_minor, 0), COALESCE(v_prod_min_balance, 0));

    -- Lock all non-cancelled goals on destination savings account
    PERFORM 1
    FROM public.savings_goals
    WHERE account_id = v_goal.account_id AND status <> 'cancelled'
    ORDER BY id
    FOR UPDATE;

    SELECT COALESCE(SUM(saved_minor), 0) INTO v_total_earmarked
    FROM public.savings_goals
    WHERE account_id = v_goal.account_id AND status <> 'cancelled';

    IF p_rule.from_account_id = v_goal.account_id THEN
      v_unallocated := v_sav_acc.balance_minor - v_total_earmarked;
      IF v_sav_acc.balance_minor < v_floor_minor THEN
        v_skip_reason := 'BELOW_SAFETY_FLOOR';
      ELSIF v_unallocated < p_amount_minor THEN
        v_skip_reason := 'INSUFFICIENT_FUNDS';
      END IF;
    ELSE
      IF v_from_acc.available_balance_minor < p_amount_minor THEN
        v_skip_reason := 'INSUFFICIENT_FUNDS';
      ELSIF (v_from_acc.available_balance_minor - p_amount_minor) < v_floor_minor THEN
        v_skip_reason := 'BELOW_SAFETY_FLOOR';
      END IF;
    END IF;
  END IF;

  -- Skip gracefully + notify user when safety rule triggers
  IF v_skip_reason IS NOT NULL THEN
    INSERT INTO public.auto_save_runs (
      rule_id, user_id, goal_id, from_account_id, trigger_tx_id,
      amount_minor, currency, status, reason, idempotency_key
    ) VALUES (
      p_rule.id, p_rule.user_id, v_goal.id, p_rule.from_account_id, p_trigger_tx_id,
      0, v_goal.currency, 'skipped', v_skip_reason, p_idempotency_key
    ) RETURNING * INTO v_run;

    UPDATE public.auto_save_rules
    SET last_run_at = now(), last_status = 'skipped', last_reason = v_skip_reason, updated_at = now()
    WHERE id = p_rule.id;

    INSERT INTO public.notifications (user_id, title, body, category, metadata)
    VALUES (
      p_rule.user_id,
      'រំលងការសន្សំស្វ័យប្រវត្តិ / Auto-Save Skipped',
      v_goal.name || ' • ' || v_skip_reason,
      'auto_save_skipped',
      jsonb_build_object(
        'rule_id', p_rule.id,
        'goal_id', v_goal.id,
        'reason', v_skip_reason,
        'currency', v_goal.currency
      )
    );

    RETURN jsonb_build_object('status', 'skipped', 'reason', v_skip_reason, 'amount_minor', 0);
  END IF;

  -- Move funds between accounts if source <> destination savings account
  IF p_rule.from_account_id <> v_goal.account_id THEN
    v_new_from_balance := v_from_acc.balance_minor - p_amount_minor;
    v_new_sav_balance := v_sav_acc.balance_minor + p_amount_minor;

    UPDATE public.accounts
    SET balance_minor = v_new_from_balance,
        available_balance_minor = available_balance_minor - p_amount_minor,
        balance = (v_new_from_balance / 100.0)
    WHERE id = v_from_acc.id;

    UPDATE public.accounts
    SET balance_minor = v_new_sav_balance,
        available_balance_minor = available_balance_minor + p_amount_minor,
        balance = (v_new_sav_balance / 100.0)
    WHERE id = v_sav_acc.id;

    v_ref := 'ASV-' || upper(substring(gen_random_uuid()::text, 1, 8));

    INSERT INTO public.transactions (
      account_id, from_account, to_account, amount, amount_minor, currency,
      type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
    ) VALUES (
      v_from_acc.id, v_from_acc.id, v_sav_acc.id,
      (p_amount_minor / 100.0), p_amount_minor, v_from_acc.currency,
      'transfer_out', 'success', 'Auto-Save: ' || v_goal.name, v_sav_acc.account_no,
      v_ref, COALESCE(p_note, 'Auto-save to ' || v_goal.name), v_new_from_balance
    );

    INSERT INTO public.transactions (
      account_id, from_account, to_account, amount, amount_minor, currency,
      type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
    ) VALUES (
      v_sav_acc.id, v_from_acc.id, v_sav_acc.id,
      (p_amount_minor / 100.0), p_amount_minor, v_sav_acc.currency,
      'deposit', 'success', COALESCE(v_from_acc.nickname, v_from_acc.account_no), v_from_acc.account_no,
      v_ref, COALESCE(p_note, 'Auto-save: ' || v_goal.name), v_new_sav_balance
    );
  ELSE
    v_new_sav_balance := v_sav_acc.balance_minor;
  END IF;

  -- Enforce earmark invariant
  IF (v_total_earmarked + p_amount_minor) > v_new_sav_balance THEN
    RAISE EXCEPTION 'EXCEEDS_ACCOUNT_BALANCE' USING ERRCODE = 'P0001';
  END IF;

  -- Credit goal & auto-complete if 100%
  v_new_saved := v_goal.saved_minor + p_amount_minor;
  IF v_new_saved >= v_goal.target_minor THEN
    v_completed_now := true;
  END IF;

  UPDATE public.savings_goals
  SET saved_minor = v_new_saved,
      status = CASE WHEN v_completed_now THEN 'completed' ELSE status END,
      completed_at = CASE WHEN v_completed_now THEN now() ELSE completed_at END
  WHERE id = v_goal.id
  RETURNING * INTO v_goal;

  INSERT INTO public.goal_entries (
    goal_id, type, amount_minor, balance_after_minor,
    source_account_id, note, idempotency_key
  ) VALUES (
    v_goal.id, 'auto_save', p_amount_minor, v_new_saved,
    v_from_acc.id, COALESCE(p_note, 'Auto-save (' || p_rule.type || ')'), p_idempotency_key
  );

  INSERT INTO public.auto_save_runs (
    rule_id, user_id, goal_id, from_account_id, trigger_tx_id,
    amount_minor, currency, status, reason, idempotency_key
  ) VALUES (
    p_rule.id, p_rule.user_id, v_goal.id, p_rule.from_account_id, p_trigger_tx_id,
    p_amount_minor, v_goal.currency, 'success', NULL, p_idempotency_key
  ) RETURNING * INTO v_run;

  UPDATE public.auto_save_rules
  SET last_run_at = now(), last_status = 'success', last_reason = NULL, updated_at = now()
  WHERE id = p_rule.id;

  INSERT INTO public.notifications (user_id, title, body, category, metadata)
  VALUES (
    p_rule.user_id,
    CASE
      WHEN v_completed_now THEN 'អបអរសាទរ! សម្រេចគោលដៅសន្សំ / Goal Completed!'
      ELSE 'សន្សំស្វ័យប្រវត្តិជោគជ័យ / Auto-Save Completed'
    END,
    v_goal.name,
    CASE WHEN v_completed_now THEN 'savings_goal_completed' ELSE 'auto_save' END,
    jsonb_build_object(
      'rule_id', p_rule.id,
      'goal_id', v_goal.id,
      'amount_minor', p_amount_minor,
      'currency', v_goal.currency,
      'type', p_rule.type
    )
  );

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    p_rule.user_id,
    'AUTO_SAVE_EXECUTED',
    'auto_save_rules',
    p_rule.id::text,
    jsonb_build_object(
      'rule_id', p_rule.id,
      'goal_id', v_goal.id,
      'type', p_rule.type,
      'amount_minor', p_amount_minor,
      'currency', v_goal.currency,
      'trigger_tx_id', p_trigger_tx_id,
      'idempotency_key', p_idempotency_key
    ),
    jsonb_build_object('run_id', v_run.id)
  );

  RETURN jsonb_build_object(
    'status', 'success',
    'amount_minor', p_amount_minor,
    'completed_now', v_completed_now,
    'run_id', v_run.id
  );
END;
$$;

-- ----------------------------------------------------------------------------
-- 6. RPC: run_auto_save (pg_cron hourly scheduler)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.run_auto_save(
  p_as_of timestamptz DEFAULT now()
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_rule public.auto_save_rules%ROWTYPE;
  v_amount bigint;
  v_income_minor bigint;
  v_next_run timestamptz;
  v_idem uuid;
  v_res jsonb;
  v_processed integer := 0;
  v_succeeded integer := 0;
  v_skipped integer := 0;
  v_failed integer := 0;
BEGIN
  FOR v_rule IN
    SELECT *
    FROM public.auto_save_rules
    WHERE status = 'active'
      AND type IN ('fixed', 'percent_of_income')
      AND next_run_at IS NOT NULL
      AND next_run_at <= p_as_of
    FOR UPDATE SKIP LOCKED
  LOOP
    BEGIN
      v_idem := md5('asv:' || v_rule.id::text || ':' || to_char(v_rule.next_run_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS'))::uuid;

      IF v_rule.type = 'fixed' THEN
        v_amount := v_rule.amount_minor;
        IF v_rule.max_per_run_minor IS NOT NULL AND v_amount > v_rule.max_per_run_minor THEN
          v_amount := v_rule.max_per_run_minor;
        END IF;

        v_res := public._execute_auto_save_transfer(
          v_rule, v_amount, v_idem, NULL, 'Scheduled auto-save (fixed)'
        );
      ELSE
        -- percent_of_income: sum qualifying deposits/transfers in since last_run_at (or created_at)
        SELECT COALESCE(SUM(COALESCE(t.amount_minor, round(t.amount * 100)::bigint, 0)), 0)
        INTO v_income_minor
        FROM public.transactions t
        WHERE COALESCE(t.account_id, t.to_account) = v_rule.from_account_id
          AND t.status = 'success'
          AND t.type IN ('deposit', 'transfer_in')
          AND COALESCE(t.reference, '') NOT LIKE 'ASV-%'
          AND COALESCE(t.reference, '') NOT LIKE 'GOAL-%'
          AND COALESCE(t.reference, '') NOT LIKE 'GWD-%'
          AND t.created_at > COALESCE(v_rule.last_run_at, v_rule.created_at)
          AND t.created_at <= p_as_of;

        -- Integer round half up: (income_minor * percent_bp + 5000) / 10000
        v_amount := ((v_income_minor * v_rule.percent_bp::bigint) + 5000) / 10000;
        IF v_rule.max_per_run_minor IS NOT NULL AND v_amount > v_rule.max_per_run_minor THEN
          v_amount := v_rule.max_per_run_minor;
        END IF;

        IF v_amount <= 0 THEN
          INSERT INTO public.auto_save_runs (
            rule_id, user_id, goal_id, from_account_id,
            amount_minor, currency, status, reason, idempotency_key
          )
          SELECT v_rule.id, v_rule.user_id, v_rule.goal_id, v_rule.from_account_id,
                 0, g.currency, 'skipped', 'NO_NEW_INCOME', v_idem
          FROM public.savings_goals g WHERE g.id = v_rule.goal_id
          ON CONFLICT (idempotency_key) WHERE idempotency_key IS NOT NULL DO NOTHING;

          UPDATE public.auto_save_rules
          SET last_run_at = p_as_of, last_status = 'skipped', last_reason = 'NO_NEW_INCOME', updated_at = now()
          WHERE id = v_rule.id;

          v_res := jsonb_build_object('status', 'skipped', 'reason', 'NO_NEW_INCOME');
        ELSE
          v_res := public._execute_auto_save_transfer(
            v_rule, v_amount, v_idem, NULL,
            'Scheduled auto-save (' || to_char(v_rule.percent_bp / 100.0, 'FM990.00') || '% of income)'
          );
        END IF;
      END IF;

      -- Advance next_run_at strictly beyond p_as_of
      v_next_run := v_rule.next_run_at;
      WHILE v_next_run <= p_as_of LOOP
        v_next_run := CASE v_rule.frequency
          WHEN 'daily' THEN v_next_run + interval '1 day'
          WHEN 'weekly' THEN v_next_run + interval '7 days'
          ELSE v_next_run + interval '1 month'
        END;
      END LOOP;

      UPDATE public.auto_save_rules
      SET next_run_at = v_next_run, updated_at = now()
      WHERE id = v_rule.id;

      v_processed := v_processed + 1;
      IF (v_res ->> 'status') = 'success' THEN
        v_succeeded := v_succeeded + 1;
      ELSE
        v_skipped := v_skipped + 1;
      END IF;
    EXCEPTION WHEN OTHERS THEN
      INSERT INTO public.auto_save_runs (
        rule_id, user_id, goal_id, from_account_id,
        amount_minor, currency, status, reason
      )
      SELECT v_rule.id, v_rule.user_id, v_rule.goal_id, v_rule.from_account_id,
             0, g.currency, 'failed', left(SQLERRM, 120)
      FROM public.savings_goals g WHERE g.id = v_rule.goal_id;

      UPDATE public.auto_save_rules
      SET last_run_at = now(), last_status = 'failed', last_reason = left(SQLERRM, 120), updated_at = now()
      WHERE id = v_rule.id;

      v_processed := v_processed + 1;
      v_failed := v_failed + 1;
    END;
  END LOOP;

  RETURN jsonb_build_object(
    'as_of', p_as_of,
    'processed', v_processed,
    'succeeded', v_succeeded,
    'skipped', v_skipped,
    'failed', v_failed
  );
END;
$$;

-- ----------------------------------------------------------------------------
-- 7. RPC: run_my_auto_save_rule (DEMO / manual trigger for user's own rule)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.run_my_auto_save_rule(
  p_rule_id uuid,
  p_idempotency_key uuid DEFAULT gen_random_uuid()
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_rule public.auto_save_rules%ROWTYPE;
  v_amount bigint;
  v_income_minor bigint;
  v_res jsonb;
  v_next_run timestamptz;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_rule
  FROM public.auto_save_rules
  WHERE id = p_rule_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'AUTO_SAVE_RULE_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_rule.status <> 'active' THEN
    RAISE EXCEPTION 'AUTO_SAVE_RULE_NOT_ACTIVE' USING ERRCODE = 'P0001';
  END IF;

  IF v_rule.type = 'round_up' THEN
    RAISE EXCEPTION 'ROUND_UP_RUNS_ON_SPENDING' USING ERRCODE = 'P0001';
  END IF;

  IF v_rule.type = 'fixed' THEN
    v_amount := v_rule.amount_minor;
    IF v_rule.max_per_run_minor IS NOT NULL AND v_amount > v_rule.max_per_run_minor THEN
      v_amount := v_rule.max_per_run_minor;
    END IF;
    v_res := public._execute_auto_save_transfer(
      v_rule, v_amount, p_idempotency_key, NULL, 'Manual auto-save run (fixed)'
    );
  ELSE
    SELECT COALESCE(SUM(COALESCE(t.amount_minor, round(t.amount * 100)::bigint, 0)), 0)
    INTO v_income_minor
    FROM public.transactions t
    WHERE COALESCE(t.account_id, t.to_account) = v_rule.from_account_id
      AND t.status = 'success'
      AND t.type IN ('deposit', 'transfer_in')
      AND COALESCE(t.reference, '') NOT LIKE 'ASV-%'
      AND COALESCE(t.reference, '') NOT LIKE 'GOAL-%'
      AND COALESCE(t.reference, '') NOT LIKE 'GWD-%'
      AND t.created_at > COALESCE(v_rule.last_run_at, v_rule.created_at);

    v_amount := ((v_income_minor * v_rule.percent_bp::bigint) + 5000) / 10000;
    IF v_rule.max_per_run_minor IS NOT NULL AND v_amount > v_rule.max_per_run_minor THEN
      v_amount := v_rule.max_per_run_minor;
    END IF;

    IF v_amount <= 0 THEN
      INSERT INTO public.auto_save_runs (
        rule_id, user_id, goal_id, from_account_id,
        amount_minor, currency, status, reason, idempotency_key
      )
      SELECT v_rule.id, v_rule.user_id, v_rule.goal_id, v_rule.from_account_id,
             0, g.currency, 'skipped', 'NO_NEW_INCOME', p_idempotency_key
      FROM public.savings_goals g WHERE g.id = v_rule.goal_id
      ON CONFLICT (idempotency_key) WHERE idempotency_key IS NOT NULL DO NOTHING;

      UPDATE public.auto_save_rules
      SET last_run_at = now(), last_status = 'skipped', last_reason = 'NO_NEW_INCOME', updated_at = now()
      WHERE id = v_rule.id;

      v_res := jsonb_build_object('status', 'skipped', 'reason', 'NO_NEW_INCOME', 'amount_minor', 0);
    ELSE
      v_res := public._execute_auto_save_transfer(
        v_rule, v_amount, p_idempotency_key, NULL,
        'Manual auto-save run (' || to_char(v_rule.percent_bp / 100.0, 'FM990.00') || '% of income)'
      );
    END IF;
  END IF;

  -- Advance next_run_at from now
  v_next_run := CASE v_rule.frequency
    WHEN 'daily' THEN now() + interval '1 day'
    WHEN 'weekly' THEN now() + interval '7 days'
    ELSE now() + interval '1 month'
  END;

  UPDATE public.auto_save_rules
  SET next_run_at = v_next_run, updated_at = now()
  WHERE id = v_rule.id;

  RETURN v_res;
END;
$$;

-- ----------------------------------------------------------------------------
-- 8. RPC & Trigger: apply_round_up(transaction_id)
--    Rounds spending transactions up to the configured step (e.g. $0.60 -> $1.00
--    saves $0.40; 2,300 KHR -> 3,000 KHR saves 700 KHR), respects daily cap &
--    safety floor, and NEVER fails the parent payment transaction.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.apply_round_up(
  p_transaction_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_tx public.transactions%ROWTYPE;
  v_tx_acc_id uuid;
  v_tx_amount_minor bigint;
  v_rule public.auto_save_rules%ROWTYPE;
  v_step bigint;
  v_rem bigint;
  v_round_up bigint;
  v_today_start timestamptz;
  v_saved_today bigint;
  v_remaining_cap bigint;
  v_to_save bigint;
  v_idem uuid;
  v_res jsonb;
  v_applied integer := 0;
BEGIN
  SELECT * INTO v_tx FROM public.transactions WHERE id = p_transaction_id;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('applied', 0, 'reason', 'TX_NOT_FOUND');
  END IF;

  -- Only round up successful outgoing/spending transactions, NEVER internal auto-save/goal movements
  IF v_tx.status <> 'success' THEN
    RETURN jsonb_build_object('applied', 0, 'reason', 'TX_NOT_SUCCESS');
  END IF;

  IF v_tx.type NOT IN ('payment', 'qr_payment', 'top_up', 'bill_payment', 'withdraw', 'transfer_out') THEN
    RETURN jsonb_build_object('applied', 0, 'reason', 'NOT_SPENDING_TX');
  END IF;

  IF COALESCE(v_tx.reference, '') LIKE 'ASV-%'
     OR COALESCE(v_tx.reference, '') LIKE 'GOAL-%'
     OR COALESCE(v_tx.reference, '') LIKE 'GWD-%' THEN
    RETURN jsonb_build_object('applied', 0, 'reason', 'INTERNAL_SAVINGS_MOVEMENT');
  END IF;

  v_tx_acc_id := COALESCE(v_tx.account_id, v_tx.from_account);
  v_tx_amount_minor := COALESCE(v_tx.amount_minor, round(v_tx.amount * 100)::bigint, 0);
  IF v_tx_acc_id IS NULL OR v_tx_amount_minor <= 0 THEN
    RETURN jsonb_build_object('applied', 0, 'reason', 'INVALID_TX');
  END IF;

  v_today_start := date_trunc('day', now() AT TIME ZONE 'Asia/Phnom_Penh') AT TIME ZONE 'Asia/Phnom_Penh';

  FOR v_rule IN
    SELECT *
    FROM public.auto_save_rules
    WHERE from_account_id = v_tx_acc_id
      AND status = 'active'
      AND type = 'round_up'
    ORDER BY created_at ASC
    FOR UPDATE
  LOOP
    v_step := v_rule.amount_minor;
    IF v_step <= 0 THEN
      CONTINUE;
    END IF;

    v_rem := v_tx_amount_minor % v_step;
    IF v_rem = 0 THEN
      CONTINUE;
    END IF;

    v_round_up := v_step - v_rem;
    v_idem := md5('ru:' || v_rule.id::text || ':' || v_tx.id::text)::uuid;

    -- Check daily cap (stored in max_per_run_minor for round_up rules)
    v_to_save := v_round_up;
    IF v_rule.max_per_run_minor IS NOT NULL THEN
      SELECT COALESCE(SUM(amount_minor), 0) INTO v_saved_today
      FROM public.auto_save_runs
      WHERE rule_id = v_rule.id
        AND status = 'success'
        AND created_at >= v_today_start;

      v_remaining_cap := v_rule.max_per_run_minor - v_saved_today;
      IF v_remaining_cap <= 0 THEN
        INSERT INTO public.auto_save_runs (
          rule_id, user_id, goal_id, from_account_id, trigger_tx_id,
          amount_minor, currency, status, reason, idempotency_key
        ) VALUES (
          v_rule.id, v_rule.user_id, v_rule.goal_id, v_rule.from_account_id, v_tx.id,
          0, v_tx.currency, 'skipped', 'DAILY_CAP_REACHED', v_idem
        )
        ON CONFLICT (idempotency_key) WHERE idempotency_key IS NOT NULL DO NOTHING;

        UPDATE public.auto_save_rules
        SET last_run_at = now(), last_status = 'skipped', last_reason = 'DAILY_CAP_REACHED', updated_at = now()
        WHERE id = v_rule.id;

        CONTINUE;
      END IF;

      v_to_save := LEAST(v_round_up, v_remaining_cap);
    END IF;

    v_res := public._execute_auto_save_transfer(
      v_rule,
      v_to_save,
      v_idem,
      v_tx.id,
      'Round-up from ' || COALESCE(v_tx.counterparty_name, v_tx.type)
    );

    IF (v_res ->> 'status') = 'success' THEN
      v_applied := v_applied + 1;
    END IF;
  END LOOP;

  RETURN jsonb_build_object('applied', v_applied, 'transaction_id', p_transaction_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.trg_fn_apply_round_up()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  IF NEW.status = 'success'
     AND NEW.type IN ('payment', 'qr_payment', 'top_up', 'bill_payment', 'withdraw', 'transfer_out')
     AND COALESCE(NEW.reference, '') NOT LIKE 'ASV-%'
     AND COALESCE(NEW.reference, '') NOT LIKE 'GOAL-%'
     AND COALESCE(NEW.reference, '') NOT LIKE 'GWD-%' THEN
    BEGIN
      PERFORM public.apply_round_up(NEW.id);
    EXCEPTION WHEN OTHERS THEN
      -- Never block a primary spending transaction if round-up encounters an unexpected error
      NULL;
    END;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_transactions_apply_round_up ON public.transactions;
CREATE TRIGGER trg_transactions_apply_round_up
  AFTER INSERT ON public.transactions
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_fn_apply_round_up();

-- ----------------------------------------------------------------------------
-- 9. Grants, pg_cron hourly schedule & Realtime
-- ----------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.upsert_auto_save_rule(uuid, uuid, uuid, text, bigint, integer, text, timestamptz, bigint, bigint) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.upsert_auto_save_rule(uuid, uuid, uuid, text, bigint, integer, text, timestamptz, bigint, bigint) TO authenticated;

REVOKE ALL ON FUNCTION public.set_auto_save_status(uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.set_auto_save_status(uuid, text) TO authenticated;

REVOKE ALL ON FUNCTION public._execute_auto_save_transfer(public.auto_save_rules, bigint, uuid, uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public._execute_auto_save_transfer(public.auto_save_rules, bigint, uuid, uuid, text) TO service_role;

REVOKE ALL ON FUNCTION public.run_auto_save(timestamptz) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.run_auto_save(timestamptz) TO service_role;

REVOKE ALL ON FUNCTION public.run_my_auto_save_rule(uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.run_my_auto_save_rule(uuid, uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.apply_round_up(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.apply_round_up(uuid) TO service_role;

-- Schedule pg_cron hourly auto-save runner if pg_cron extension is enabled
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    PERFORM cron.unschedule(jobid)
    FROM cron.job
    WHERE jobname = 'm4_run_auto_save_hourly';

    PERFORM cron.schedule(
      'm4_run_auto_save_hourly',
      '0 * * * *',
      'SELECT public.run_auto_save();'
    );
  END IF;
END
$$;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.auto_save_rules; EXCEPTION WHEN duplicate_object THEN NULL; END;
    BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.auto_save_runs; EXCEPTION WHEN duplicate_object THEN NULL; END;
  END IF;
END
$$;

NOTIFY pgrst, 'reload schema';

