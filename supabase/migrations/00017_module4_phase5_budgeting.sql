-- ============================================================================
-- 00017_module4_phase5_budgeting.sql
-- MODULE 4 (Savings & Financial Management) - PHASE 5: Budgeting
--
-- Features:
--   - budgets table (overall when category_id IS NULL, or per-category) + RLS
--   - budget_alerts table (warning | exceeded, UNIQUE(budget_id, level)) + RLS
--   - check_budget_alerts() trigger on new expenses & category overrides:
--       * Recomputes month spend vs effective budget (including rollover)
--       * Inserts alert ONCE per level per month + creates in-app notification
--       * Excludes internal own-account transfers & savings/goal movements
--   - RPCs: upsert_budget, delete_budget, copy_last_month_budgets,
--           get_budget_overview, get_budget_history
--
-- ROLLBACK NOTES:
--   1. DROP TRIGGER IF EXISTS trg_tx_cat_check_budget_alerts ON public.transaction_categories;
--   2. DROP TRIGGER IF EXISTS trg_tx_check_budget_alerts ON public.transactions;
--   3. DROP FUNCTION IF EXISTS public.check_budget_alerts();
--   4. DROP FUNCTION IF EXISTS public.check_budget_alerts_for_user(uuid, date, text);
--   5. DROP FUNCTION IF EXISTS public.get_budget_history(text, integer);
--   6. DROP FUNCTION IF EXISTS public.get_budget_overview(date, text);
--   7. DROP FUNCTION IF EXISTS public.copy_last_month_budgets(date, text);
--   8. DROP FUNCTION IF EXISTS public.delete_budget(uuid);
--   9. DROP FUNCTION IF EXISTS public.upsert_budget(date, text, bigint, uuid, integer, boolean);
--  10. DROP FUNCTION IF EXISTS public._compute_budget_spend_minor(uuid, date, text, uuid);
--  11. DROP TABLE IF EXISTS public.budget_alerts;
--  12. DROP TABLE IF EXISTS public.budgets;
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. budgets table + RLS
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.budgets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  category_id uuid REFERENCES public.categories(id) ON DELETE CASCADE,
  month date NOT NULL CHECK (EXTRACT(DAY FROM month) = 1),
  limit_minor bigint NOT NULL CHECK (limit_minor > 0),
  currency text NOT NULL CHECK (currency IN ('USD', 'KHR')),
  alert_percent integer NOT NULL DEFAULT 80 CHECK (alert_percent >= 1 AND alert_percent <= 100),
  rollover boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_budgets_overall
  ON public.budgets(user_id, month, currency)
  WHERE category_id IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uq_budgets_category
  ON public.budgets(user_id, category_id, month, currency)
  WHERE category_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_budgets_user_month
  ON public.budgets(user_id, month DESC, currency);

ALTER TABLE public.budgets ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS budgets_select_own ON public.budgets;
CREATE POLICY budgets_select_own ON public.budgets
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

-- ----------------------------------------------------------------------------
-- 2. budget_alerts table (prevents duplicate alerts per level per month) + RLS
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.budget_alerts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  budget_id uuid NOT NULL REFERENCES public.budgets(id) ON DELETE CASCADE,
  level text NOT NULL CHECK (level IN ('warning', 'exceeded')),
  sent_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (budget_id, level)
);

CREATE INDEX IF NOT EXISTS idx_budget_alerts_budget_id
  ON public.budget_alerts(budget_id);

ALTER TABLE public.budget_alerts ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS budget_alerts_select_own ON public.budget_alerts;
CREATE POLICY budget_alerts_select_own ON public.budget_alerts
  FOR SELECT TO authenticated
  USING (
    budget_id IN (SELECT id FROM public.budgets WHERE user_id = auth.uid())
  );

-- ----------------------------------------------------------------------------
-- 3. Internal helper: compute monthly expense minor units for user/currency/(category)
--    Excludes internal self-transfers and savings/goal movements (SAV-/GOAL-/GWD-/ASV-).
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public._compute_budget_spend_minor(
  p_uid uuid,
  p_month date,
  p_currency text,
  p_category_id uuid DEFAULT NULL
)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_month_start date := date_trunc('month', p_month::timestamp)::date;
  v_start timestamptz := (v_month_start::timestamp AT TIME ZONE 'Asia/Phnom_Penh');
  v_end timestamptz := v_start + interval '1 month';
  v_spent bigint := 0;
BEGIN
  WITH user_accounts AS (
    SELECT id FROM public.accounts WHERE user_id = p_uid AND currency = p_currency
  ),
  scoped_expenses AS (
    SELECT DISTINCT ON (t.id)
      t.id,
      COALESCE(t.amount_minor, round(t.amount * 100)::bigint, 0) AS amt_minor,
      tc.category_id
    FROM public.transactions t
    LEFT JOIN public.transaction_categories tc ON tc.transaction_id = t.id
    WHERE t.status = 'success'
      AND t.currency = p_currency
      AND t.created_at >= v_start
      AND t.created_at < v_end
      AND (
        t.account_id IN (SELECT id FROM user_accounts)
        OR (t.account_id IS NULL AND (t.from_account IN (SELECT id FROM user_accounts) OR t.to_account IN (SELECT id FROM user_accounts)))
      )
      -- Exclude savings & goal movements
      AND COALESCE(t.reference, '') NOT LIKE 'SAV-%'
      AND COALESCE(t.reference, '') NOT LIKE 'GOAL-%'
      AND COALESCE(t.reference, '') NOT LIKE 'GWD-%'
      AND COALESCE(t.reference, '') NOT LIKE 'ASV-%'
      -- Exclude internal own-account transfers
      AND NOT (
        t.from_account IS NOT NULL AND t.to_account IS NOT NULL
        AND t.from_account IN (SELECT id FROM user_accounts)
        AND t.to_account IN (SELECT id FROM user_accounts)
      )
      -- Keep only expenses (not deposits, transfer_in, interest, incoming transfers)
      AND NOT (
        t.type IN ('deposit', 'transfer_in', 'interest')
        OR (
          t.type = 'transfer'
          AND t.to_account IN (SELECT id FROM user_accounts)
          AND (t.from_account IS NULL OR t.from_account NOT IN (SELECT id FROM user_accounts))
        )
      )
    ORDER BY t.id
  )
  SELECT COALESCE(SUM(amt_minor), 0)::bigint INTO v_spent
  FROM scoped_expenses
  WHERE (p_category_id IS NULL OR category_id = p_category_id);

  RETURN v_spent;
END;
$$;

-- ----------------------------------------------------------------------------
-- 4. Budget alert evaluator + triggers on transactions & transaction_categories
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
  v_month_start date := date_trunc('month', p_month::timestamp)::date;
  v_prev_month date := (v_month_start - interval '1 month')::date;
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
  FOR v_b IN
    SELECT
      b.*,
      c.name_km AS cat_name_km,
      c.name_en AS cat_name_en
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

    -- 100% Exceeded Alert (once per month per budget)
    IF v_spent >= v_effective_limit THEN
      v_alert_id := NULL;
      INSERT INTO public.budget_alerts (budget_id, level)
      VALUES (v_b.id, 'exceeded')
      ON CONFLICT (budget_id, level) DO NOTHING
      RETURNING id INTO v_alert_id;

      IF v_alert_id IS NOT NULL THEN
        INSERT INTO public.notifications (user_id, title, body, category, metadata)
        VALUES (
          p_uid,
          'លើសថវិកាប្រចាំខែ! / Budget Exceeded!',
          v_label_km || ' (' || v_label_en || ') បានឈានដល់ 100% នៃថវិកាដែលបានកំណត់។',
          'budget_exceeded',
          jsonb_build_object(
            'budget_id', v_b.id,
            'category_id', v_b.category_id,
            'spent_minor', v_spent,
            'limit_minor', v_effective_limit,
            'currency', p_currency,
            'level', 'exceeded'
          )
        );
        v_alerts_created := v_alerts_created + 1;
      END IF;
    END IF;

    -- Warning Alert at alert_percent (default 80%, once per month per budget)
    IF (v_spent * 100) >= (v_effective_limit * v_b.alert_percent) THEN
      v_alert_id := NULL;
      INSERT INTO public.budget_alerts (budget_id, level)
      VALUES (v_b.id, 'warning')
      ON CONFLICT (budget_id, level) DO NOTHING
      RETURNING id INTO v_alert_id;

      IF v_alert_id IS NOT NULL THEN
        INSERT INTO public.notifications (user_id, title, body, category, metadata)
        VALUES (
          p_uid,
          'ការព្រមានថវិកា (' || v_b.alert_percent || '%) / Budget Warning',
          v_label_km || ' (' || v_label_en || ') បានប្រើដល់ ' || v_b.alert_percent || '% នៃថវិកាខែនេះ។',
          'budget_warning',
          jsonb_build_object(
            'budget_id', v_b.id,
            'category_id', v_b.category_id,
            'spent_minor', v_spent,
            'limit_minor', v_effective_limit,
            'currency', p_currency,
            'level', 'warning'
          )
        );
        v_alerts_created := v_alerts_created + 1;
      END IF;
    END IF;
  END LOOP;

  RETURN v_alerts_created;
END;
$$;

CREATE OR REPLACE FUNCTION public.check_budget_alerts()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_tx public.transactions%ROWTYPE;
  v_uid uuid;
  v_month date;
BEGIN
  BEGIN
    IF TG_TABLE_NAME = 'transactions' THEN
      v_tx := NEW;
    ELSE
      SELECT * INTO v_tx FROM public.transactions WHERE id = NEW.transaction_id;
      IF NOT FOUND THEN
        RETURN NEW;
      END IF;
    END IF;

    IF v_tx.status <> 'success' THEN
      RETURN NEW;
    END IF;

    IF v_tx.type IN ('deposit', 'transfer_in', 'interest') THEN
      RETURN NEW;
    END IF;

    SELECT a.user_id INTO v_uid
    FROM public.accounts a
    WHERE a.id = COALESCE(v_tx.account_id, v_tx.from_account)
    LIMIT 1;

    IF v_uid IS NOT NULL THEN
      v_month := date_trunc('month', v_tx.created_at AT TIME ZONE 'Asia/Phnom_Penh')::date;
      PERFORM public.check_budget_alerts_for_user(v_uid, v_month, v_tx.currency);
    END IF;
  EXCEPTION WHEN OTHERS THEN
    -- Never block a primary transaction if budget alert evaluation fails
    NULL;
  END;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_tx_check_budget_alerts ON public.transactions;
CREATE TRIGGER trg_tx_check_budget_alerts
  AFTER INSERT ON public.transactions
  FOR EACH ROW
  EXECUTE FUNCTION public.check_budget_alerts();

DROP TRIGGER IF EXISTS trg_tx_cat_check_budget_alerts ON public.transaction_categories;
CREATE TRIGGER trg_tx_cat_check_budget_alerts
  AFTER INSERT OR UPDATE ON public.transaction_categories
  FOR EACH ROW
  EXECUTE FUNCTION public.check_budget_alerts();

-- ----------------------------------------------------------------------------
-- 5. RPCs: upsert_budget, delete_budget, copy_last_month_budgets
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.upsert_budget(
  p_month date,
  p_currency text,
  p_limit_minor bigint,
  p_category_id uuid DEFAULT NULL,
  p_alert_percent integer DEFAULT 80,
  p_rollover boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_month date := date_trunc('month', COALESCE(p_month, (now() AT TIME ZONE 'Asia/Phnom_Penh')::date)::timestamp)::date;
  v_curr text := upper(trim(COALESCE(p_currency, 'USD')));
  v_alert integer := COALESCE(p_alert_percent, 80);
  v_budget public.budgets%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF v_curr NOT IN ('USD', 'KHR') THEN
    RAISE EXCEPTION 'INVALID_CURRENCY' USING ERRCODE = '22023';
  END IF;

  IF p_limit_minor IS NULL OR p_limit_minor <= 0 THEN
    RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = '22023';
  END IF;

  IF v_alert < 1 OR v_alert > 100 THEN
    RAISE EXCEPTION 'INVALID_ALERT_PERCENT' USING ERRCODE = '22023';
  END IF;

  IF p_category_id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.categories
      WHERE id = p_category_id AND (user_id IS NULL OR user_id = v_uid)
    ) THEN
      RAISE EXCEPTION 'CATEGORY_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;

    SELECT * INTO v_budget
    FROM public.budgets
    WHERE user_id = v_uid
      AND category_id = p_category_id
      AND month = v_month
      AND currency = v_curr
    FOR UPDATE;
  ELSE
    SELECT * INTO v_budget
    FROM public.budgets
    WHERE user_id = v_uid
      AND category_id IS NULL
      AND month = v_month
      AND currency = v_curr
    FOR UPDATE;
  END IF;

  IF FOUND THEN
    UPDATE public.budgets
    SET limit_minor = p_limit_minor,
        alert_percent = v_alert,
        rollover = COALESCE(p_rollover, false),
        updated_at = now()
    WHERE id = v_budget.id
    RETURNING * INTO v_budget;
  ELSE
    INSERT INTO public.budgets (
      user_id, category_id, month, limit_minor, currency, alert_percent, rollover
    ) VALUES (
      v_uid, p_category_id, v_month, p_limit_minor, v_curr, v_alert, COALESCE(p_rollover, false)
    )
    RETURNING * INTO v_budget;
  END IF;

  PERFORM public.check_budget_alerts_for_user(v_uid, v_month, v_curr);

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'UPSERT_BUDGET',
    'budgets',
    v_budget.id::text,
    jsonb_build_object(
      'category_id', v_budget.category_id,
      'month', v_budget.month,
      'limit_minor', v_budget.limit_minor,
      'currency', v_budget.currency,
      'alert_percent', v_budget.alert_percent,
      'rollover', v_budget.rollover
    ),
    jsonb_build_object('budget_id', v_budget.id)
  );

  RETURN to_jsonb(v_budget);
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_budget(
  p_budget_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  DELETE FROM public.budgets
  WHERE id = p_budget_id AND user_id = v_uid;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'BUDGET_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'DELETE_BUDGET',
    'budgets',
    p_budget_id::text,
    jsonb_build_object('budget_id', p_budget_id),
    jsonb_build_object('budget_id', p_budget_id)
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.copy_last_month_budgets(
  p_target_month date,
  p_currency text DEFAULT 'USD'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_target date := date_trunc('month', COALESCE(p_target_month, (now() AT TIME ZONE 'Asia/Phnom_Penh')::date)::timestamp)::date;
  v_prev date := (v_target - interval '1 month')::date;
  v_curr text := upper(trim(COALESCE(p_currency, 'USD')));
  v_row public.budgets%ROWTYPE;
  v_copied integer := 0;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  FOR v_row IN
    SELECT * FROM public.budgets
    WHERE user_id = v_uid AND month = v_prev AND currency = v_curr
  LOOP
    IF v_row.category_id IS NULL THEN
      IF NOT EXISTS (
        SELECT 1 FROM public.budgets
        WHERE user_id = v_uid AND month = v_target AND currency = v_curr AND category_id IS NULL
      ) THEN
        INSERT INTO public.budgets (user_id, category_id, month, limit_minor, currency, alert_percent, rollover)
        VALUES (v_uid, NULL, v_target, v_row.limit_minor, v_curr, v_row.alert_percent, v_row.rollover);
        v_copied := v_copied + 1;
      END IF;
    ELSE
      IF NOT EXISTS (
        SELECT 1 FROM public.budgets
        WHERE user_id = v_uid AND month = v_target AND currency = v_curr AND category_id = v_row.category_id
      ) THEN
        INSERT INTO public.budgets (user_id, category_id, month, limit_minor, currency, alert_percent, rollover)
        VALUES (v_uid, v_row.category_id, v_target, v_row.limit_minor, v_curr, v_row.alert_percent, v_row.rollover);
        v_copied := v_copied + 1;
      END IF;
    END IF;
  END LOOP;

  IF v_copied > 0 THEN
    PERFORM public.check_budget_alerts_for_user(v_uid, v_target, v_curr);
  END IF;

  RETURN jsonb_build_object(
    'target_month', v_target,
    'source_month', v_prev,
    'currency', v_curr,
    'copied_count', v_copied
  );
END;
$$;

-- ----------------------------------------------------------------------------
-- 6. Read-only RPCs: get_budget_overview & get_budget_history
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_budget_overview(
  p_month date DEFAULT date_trunc('month', now() AT TIME ZONE 'Asia/Phnom_Penh')::date,
  p_currency text DEFAULT 'USD'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_month date := date_trunc('month', COALESCE(p_month, (now() AT TIME ZONE 'Asia/Phnom_Penh')::date)::timestamp)::date;
  v_prev_month date := (v_month - interval '1 month')::date;
  v_curr text := upper(trim(COALESCE(p_currency, 'USD')));
  v_start timestamptz := (v_month::timestamp AT TIME ZONE 'Asia/Phnom_Penh');
  v_end timestamptz := v_start + interval '1 month';
  v_b record;
  v_spent bigint;
  v_prev_limit bigint;
  v_prev_spent bigint;
  v_rollover bigint;
  v_eff_limit bigint;
  v_warn_sent boolean;
  v_exc_sent boolean;
  v_culprits jsonb;
  v_items jsonb := '[]'::jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  FOR v_b IN
    SELECT
      b.*,
      c.name_km AS cat_name_km,
      c.name_en AS cat_name_en,
      c.icon AS cat_icon,
      c.color AS cat_color
    FROM public.budgets b
    LEFT JOIN public.categories c ON c.id = b.category_id
    WHERE b.user_id = v_uid
      AND b.month = v_month
      AND b.currency = v_curr
    ORDER BY (b.category_id IS NOT NULL) ASC, b.limit_minor DESC
  LOOP
    v_rollover := 0;
    IF v_b.rollover THEN
      SELECT pb.limit_minor INTO v_prev_limit
      FROM public.budgets pb
      WHERE pb.user_id = v_uid
        AND pb.month = v_prev_month
        AND pb.currency = v_curr
        AND (
          (v_b.category_id IS NULL AND pb.category_id IS NULL)
          OR pb.category_id = v_b.category_id
        )
      LIMIT 1;

      IF v_prev_limit IS NOT NULL THEN
        v_prev_spent := public._compute_budget_spend_minor(v_uid, v_prev_month, v_curr, v_b.category_id);
        IF v_prev_limit > v_prev_spent THEN
          v_rollover := v_prev_limit - v_prev_spent;
        END IF;
      END IF;
    END IF;

    v_eff_limit := v_b.limit_minor + v_rollover;
    v_spent := public._compute_budget_spend_minor(v_uid, v_month, v_curr, v_b.category_id);

    SELECT
      EXISTS(SELECT 1 FROM public.budget_alerts ba WHERE ba.budget_id = v_b.id AND ba.level = 'warning'),
      EXISTS(SELECT 1 FROM public.budget_alerts ba WHERE ba.budget_id = v_b.id AND ba.level = 'exceeded')
    INTO v_warn_sent, v_exc_sent;

    -- Over-budget handling: fetch top transactions that caused overspend
    v_culprits := '[]'::jsonb;
    IF v_spent > v_eff_limit THEN
      WITH user_accounts AS (
        SELECT id FROM public.accounts WHERE user_id = v_uid AND currency = v_curr
      ),
      culprit_rows AS (
        SELECT DISTINCT ON (t.id)
          t.id,
          COALESCE(t.amount_minor, round(t.amount * 100)::bigint, 0) AS amount_minor,
          t.currency,
          t.counterparty_name,
          t.note,
          t.created_at
        FROM public.transactions t
        LEFT JOIN public.transaction_categories tc ON tc.transaction_id = t.id
        WHERE t.status = 'success'
          AND t.currency = v_curr
          AND t.created_at >= v_start
          AND t.created_at < v_end
          AND (
            t.account_id IN (SELECT id FROM user_accounts)
            OR (t.account_id IS NULL AND (t.from_account IN (SELECT id FROM user_accounts) OR t.to_account IN (SELECT id FROM user_accounts)))
          )
          AND COALESCE(t.reference, '') NOT LIKE 'SAV-%'
          AND COALESCE(t.reference, '') NOT LIKE 'GOAL-%'
          AND COALESCE(t.reference, '') NOT LIKE 'GWD-%'
          AND COALESCE(t.reference, '') NOT LIKE 'ASV-%'
          AND NOT (
            t.from_account IS NOT NULL AND t.to_account IS NOT NULL
            AND t.from_account IN (SELECT id FROM user_accounts)
            AND t.to_account IN (SELECT id FROM user_accounts)
          )
          AND NOT (
            t.type IN ('deposit', 'transfer_in', 'interest')
            OR (t.type = 'transfer' AND t.to_account IN (SELECT id FROM user_accounts) AND (t.from_account IS NULL OR t.from_account NOT IN (SELECT id FROM user_accounts)))
          )
          AND (v_b.category_id IS NULL OR tc.category_id = v_b.category_id)
        ORDER BY t.id
      )
      SELECT COALESCE(
        jsonb_agg(
          jsonb_build_object(
            'id', c.id,
            'amount_minor', c.amount_minor,
            'currency', c.currency,
            'counterparty_name', c.counterparty_name,
            'note', c.note,
            'created_at', c.created_at
          )
          ORDER BY c.amount_minor DESC, c.created_at DESC
        ),
        '[]'::jsonb
      ) INTO v_culprits
      FROM (SELECT * FROM culprit_rows ORDER BY amount_minor DESC, created_at DESC LIMIT 5) c;
    END IF;

    v_items := v_items || jsonb_build_object(
      'id', v_b.id,
      'category_id', v_b.category_id,
      'category_name_km', v_b.cat_name_km,
      'category_name_en', v_b.cat_name_en,
      'category_icon', v_b.cat_icon,
      'category_color', v_b.cat_color,
      'month', v_b.month,
      'currency', v_b.currency,
      'limit_minor', v_b.limit_minor,
      'rollover', v_b.rollover,
      'rollover_minor', v_rollover,
      'effective_limit_minor', v_eff_limit,
      'spent_minor', v_spent,
      'remaining_minor', v_eff_limit - v_spent,
      'alert_percent', v_b.alert_percent,
      'warning_sent', v_warn_sent,
      'exceeded_sent', v_exc_sent,
      'over_budget_transactions', v_culprits
    );
  END LOOP;

  RETURN v_items;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_budget_history(
  p_currency text DEFAULT 'USD',
  p_months integer DEFAULT 6
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_curr text := upper(trim(COALESCE(p_currency, 'USD')));
  v_count integer := GREATEST(1, LEAST(COALESCE(p_months, 6), 24));
  v_this_month date := date_trunc('month', (now() AT TIME ZONE 'Asia/Phnom_Penh')::timestamp)::date;
  v_i integer;
  v_m date;
  v_overall_limit bigint;
  v_cat_limit_sum bigint;
  v_limit bigint;
  v_spent bigint;
  v_b_count integer;
  v_exceeded_count integer;
  v_b record;
  v_b_spent bigint;
  v_result jsonb := '[]'::jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  FOR v_i IN 0..(v_count - 1) LOOP
    v_m := (v_this_month - (v_i || ' months')::interval)::date;

    SELECT COUNT(*)::integer INTO v_b_count
    FROM public.budgets
    WHERE user_id = v_uid AND month = v_m AND currency = v_curr;

    IF v_b_count = 0 THEN
      CONTINUE;
    END IF;

    SELECT limit_minor INTO v_overall_limit
    FROM public.budgets
    WHERE user_id = v_uid AND month = v_m AND currency = v_curr AND category_id IS NULL
    LIMIT 1;

    SELECT COALESCE(SUM(limit_minor), 0)::bigint INTO v_cat_limit_sum
    FROM public.budgets
    WHERE user_id = v_uid AND month = v_m AND currency = v_curr AND category_id IS NOT NULL;

    v_limit := COALESCE(v_overall_limit, v_cat_limit_sum);
    v_spent := public._compute_budget_spend_minor(v_uid, v_m, v_curr, NULL);

    v_exceeded_count := 0;
    FOR v_b IN
      SELECT * FROM public.budgets
      WHERE user_id = v_uid AND month = v_m AND currency = v_curr
    LOOP
      v_b_spent := public._compute_budget_spend_minor(v_uid, v_m, v_curr, v_b.category_id);
      IF v_b_spent > v_b.limit_minor THEN
        v_exceeded_count := v_exceeded_count + 1;
      END IF;
    END LOOP;

    v_result := v_result || jsonb_build_object(
      'month', v_m,
      'currency', v_curr,
      'total_limit_minor', v_limit,
      'total_spent_minor', v_spent,
      'budget_count', v_b_count,
      'exceeded_count', v_exceeded_count
    );
  END LOOP;

  RETURN v_result;
END;
$$;

-- ----------------------------------------------------------------------------
-- 7. Grants & Realtime
-- ----------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public._compute_budget_spend_minor(uuid, date, text, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public._compute_budget_spend_minor(uuid, date, text, uuid) TO service_role;

REVOKE ALL ON FUNCTION public.check_budget_alerts_for_user(uuid, date, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.check_budget_alerts_for_user(uuid, date, text) TO service_role;

REVOKE ALL ON FUNCTION public.upsert_budget(date, text, bigint, uuid, integer, boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.upsert_budget(date, text, bigint, uuid, integer, boolean) TO authenticated;

REVOKE ALL ON FUNCTION public.delete_budget(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.delete_budget(uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.copy_last_month_budgets(date, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.copy_last_month_budgets(date, text) TO authenticated;

REVOKE ALL ON FUNCTION public.get_budget_overview(date, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_budget_overview(date, text) TO authenticated;

REVOKE ALL ON FUNCTION public.get_budget_history(text, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_budget_history(text, integer) TO authenticated;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.budgets; EXCEPTION WHEN duplicate_object THEN NULL; END;
    BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.budget_alerts; EXCEPTION WHEN duplicate_object THEN NULL; END;
  END IF;
END
$$;

NOTIFY pgrst, 'reload schema';

