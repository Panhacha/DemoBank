-- ============================================================================
-- 00016_module4_phase4_categories_tracking.sql
-- MODULE 4 (Savings & Financial Management) - PHASE 4:
--   Categories & Income/Expense Tracking
--
-- Core Design:
--   1. Categories & totals are computed directly over public.transactions.
--      NO transaction data is duplicated.
--   2. Internal transfers between the user's own accounts and savings/goal
--      movements (SAV-/GOAL-/GWD-/ASV-) are excluded from Income/Expense totals
--      and labeled separately as 'savings' or 'internal'.
--   3. Manual category overrides (source = 'manual') always win over auto rules.
--   4. RLS on every table: users access only their own rows (+ system defaults).
--
-- ROLLBACK NOTES:
--   1. DROP TRIGGER IF EXISTS trg_transactions_auto_categorize ON public.transactions;
--   2. DROP FUNCTION IF EXISTS public.trg_fn_auto_categorize_transaction();
--   3. DROP FUNCTION IF EXISTS public.get_categorized_transactions(date, text, text, uuid, text, boolean, integer);
--   4. DROP FUNCTION IF EXISTS public.get_category_breakdown(date, text, text, text);
--   5. DROP FUNCTION IF EXISTS public.get_monthly_summary(date, text, text);
--   6. DROP FUNCTION IF EXISTS public.set_category_hidden(uuid, boolean);
--   7. DROP FUNCTION IF EXISTS public.upsert_custom_category(uuid, text, text, text, text, text);
--   8. DROP FUNCTION IF EXISTS public.set_transaction_category(uuid, uuid, boolean);
--   9. DROP FUNCTION IF EXISTS public.categorize_transaction(uuid);
--  10. DROP TABLE IF EXISTS public.transaction_categories;
--  11. DROP TABLE IF EXISTS public.category_rules;
--  12. DROP TABLE IF EXISTS public.user_hidden_categories;
--  13. DROP TABLE IF EXISTS public.categories;
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. categories table + system defaults + RLS
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.categories (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code text,
  user_id uuid REFERENCES public.profiles(id) ON DELETE CASCADE,
  name_km text NOT NULL CHECK (length(trim(name_km)) > 0 AND length(name_km) <= 60),
  name_en text NOT NULL CHECK (length(trim(name_en)) > 0 AND length(name_en) <= 60),
  icon text NOT NULL DEFAULT 'category',
  color text NOT NULL DEFAULT '#94A3B8',
  kind text NOT NULL CHECK (kind IN ('expense', 'income')) DEFAULT 'expense',
  is_default boolean NOT NULL DEFAULT false,
  is_hidden boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_categories_system_code
  ON public.categories(code)
  WHERE user_id IS NULL AND code IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_categories_user_id
  ON public.categories(user_id);

ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS categories_select_own_or_default ON public.categories;
CREATE POLICY categories_select_own_or_default ON public.categories
  FOR SELECT TO authenticated
  USING (user_id IS NULL OR user_id = auth.uid());

DROP POLICY IF EXISTS categories_insert_own ON public.categories;
CREATE POLICY categories_insert_own ON public.categories
  FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid() AND is_default = false);

DROP POLICY IF EXISTS categories_update_own ON public.categories;
CREATE POLICY categories_update_own ON public.categories
  FOR UPDATE TO authenticated
  USING (user_id = auth.uid() AND is_default = false)
  WITH CHECK (user_id = auth.uid() AND is_default = false);

DROP POLICY IF EXISTS categories_delete_own ON public.categories;
CREATE POLICY categories_delete_own ON public.categories
  FOR DELETE TO authenticated
  USING (user_id = auth.uid() AND is_default = false);

-- Seed 10 default system categories (idempotent)
INSERT INTO public.categories (code, user_id, name_km, name_en, icon, color, kind, is_default)
VALUES
  ('food',          NULL, 'អាហារ & ភេសជ្ជៈ',   'Food',          'restaurant',       '#F59E0B', 'expense', true),
  ('transport',     NULL, 'ការធ្វើដំណើរ',        'Transport',     'directions_car',   '#3B82F6', 'expense', true),
  ('shopping',      NULL, 'ទិញទំនិញ',            'Shopping',      'shopping_bag',     '#EC4899', 'expense', true),
  ('bills',         NULL, 'វិក្កយបត្រ & ទូរស័ព្ទ', 'Bills',         'receipt_long',     '#8B5CF6', 'expense', true),
  ('health',        NULL, 'សុខភាព',              'Health',        'medical_services', '#EF4444', 'expense', true),
  ('education',     NULL, 'ការសិក្សា',            'Education',     'school',           '#06B6D4', 'expense', true),
  ('entertainment', NULL, 'កម្សាន្ត',             'Entertainment', 'movie',            '#F97316', 'expense', true),
  ('salary',        NULL, 'ប្រាក់ខែ & ចំណូល',    'Salary',        'payments',         '#10B981', 'income',  true),
  ('transfer',      NULL, 'ផ្ទេរប្រាក់',          'Transfer',      'swap_horiz',       '#64748B', 'expense', true),
  ('other',         NULL, 'ផ្សេងៗ',              'Other',         'category',         '#94A3B8', 'expense', true)
ON CONFLICT (code) WHERE user_id IS NULL AND code IS NOT NULL DO NOTHING;

-- ----------------------------------------------------------------------------
-- 2. user_hidden_categories (allows users to hide/unhide default categories)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.user_hidden_categories (
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  category_id uuid NOT NULL REFERENCES public.categories(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, category_id)
);

ALTER TABLE public.user_hidden_categories ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS user_hidden_categories_own ON public.user_hidden_categories;
CREATE POLICY user_hidden_categories_own ON public.user_hidden_categories
  FOR ALL TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

-- ----------------------------------------------------------------------------
-- 3. category_rules table + RLS
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.category_rules (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  match_type text NOT NULL CHECK (match_type IN ('merchant', 'keyword', 'transaction_type')),
  match_value text NOT NULL CHECK (length(trim(match_value)) > 0),
  category_id uuid NOT NULL REFERENCES public.categories(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, match_type, match_value)
);

CREATE INDEX IF NOT EXISTS idx_category_rules_user
  ON public.category_rules(user_id, match_type);

ALTER TABLE public.category_rules ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS category_rules_own ON public.category_rules;
CREATE POLICY category_rules_own ON public.category_rules
  FOR ALL TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

-- ----------------------------------------------------------------------------
-- 4. transaction_categories table (1 category per tx; manual overrides auto)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.transaction_categories (
  transaction_id uuid PRIMARY KEY REFERENCES public.transactions(id) ON DELETE CASCADE,
  category_id uuid NOT NULL REFERENCES public.categories(id) ON DELETE CASCADE,
  source text NOT NULL CHECK (source IN ('auto', 'manual')) DEFAULT 'auto',
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_transaction_categories_category_id
  ON public.transaction_categories(category_id);

ALTER TABLE public.transaction_categories ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS transaction_categories_select_own ON public.transaction_categories;
CREATE POLICY transaction_categories_select_own ON public.transaction_categories
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.transactions t
      JOIN public.accounts a ON (
        a.id = t.account_id
        OR a.id = t.from_account
        OR a.id = t.to_account
      )
      WHERE t.id = transaction_categories.transaction_id
        AND a.user_id = auth.uid()
    )
  );

-- ----------------------------------------------------------------------------
-- 5. RPC: categorize_transaction(transaction_id)
--    Applies user's category_rules first, then deterministic keyword/type
--    defaults. Never overwrites a 'manual' override.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.categorize_transaction(
  p_transaction_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_tx public.transactions%ROWTYPE;
  v_uid uuid;
  v_existing_source text;
  v_existing_cat uuid;
  v_cat_id uuid;
  v_haystack text;
  v_merchant text;
  v_fallback_code text;
BEGIN
  SELECT * INTO v_tx FROM public.transactions WHERE id = p_transaction_id;
  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  -- Preserve manual overrides
  SELECT category_id, source INTO v_existing_cat, v_existing_source
  FROM public.transaction_categories
  WHERE transaction_id = p_transaction_id;

  IF v_existing_source = 'manual' THEN
    RETURN v_existing_cat;
  END IF;

  -- Determine owner user_id from transaction account
  SELECT a.user_id INTO v_uid
  FROM public.accounts a
  WHERE a.id = COALESCE(v_tx.account_id, v_tx.from_account, v_tx.to_account)
  LIMIT 1;

  v_merchant := lower(trim(COALESCE(v_tx.counterparty_name, '')));
  v_haystack := lower(trim(COALESCE(v_tx.counterparty_name, '') || ' ' || COALESCE(v_tx.note, '')));

  -- 1. User rules: merchant match
  IF v_uid IS NOT NULL AND v_merchant <> '' THEN
    SELECT r.category_id INTO v_cat_id
    FROM public.category_rules r
    WHERE r.user_id = v_uid
      AND r.match_type = 'merchant'
      AND (v_merchant = lower(r.match_value) OR v_merchant LIKE '%' || lower(r.match_value) || '%')
    ORDER BY length(r.match_value) DESC
    LIMIT 1;
  END IF;

  -- 2. User rules: keyword match
  IF v_cat_id IS NULL AND v_uid IS NOT NULL AND v_haystack <> '' THEN
    SELECT r.category_id INTO v_cat_id
    FROM public.category_rules r
    WHERE r.user_id = v_uid
      AND r.match_type = 'keyword'
      AND v_haystack LIKE '%' || lower(r.match_value) || '%'
    ORDER BY length(r.match_value) DESC
    LIMIT 1;
  END IF;

  -- 3. User rules: transaction_type match
  IF v_cat_id IS NULL AND v_uid IS NOT NULL THEN
    SELECT r.category_id INTO v_cat_id
    FROM public.category_rules r
    WHERE r.user_id = v_uid
      AND r.match_type = 'transaction_type'
      AND lower(r.match_value) = lower(v_tx.type)
    LIMIT 1;
  END IF;

  -- 4. Default deterministic heuristic fallback
  IF v_cat_id IS NULL THEN
    IF v_tx.type IN ('bill_payment', 'top_up')
       OR v_haystack ~ '(edc|ppwsa|electric|water|internet|wifi|smart|cellcard|metfone|bill|utility|ភ្លើង|ទឹក|ទូរស័ព្ទ)' THEN
      v_fallback_code := 'bills';
    ELSIF v_haystack ~ '(coffee|cafe|brown|starbucks|kfc|pizza|burger|food|restaurant|noodle|rice|eat|អាហារ|កាហ្វេ|ភោជនីយដ្ឋាន)' THEN
      v_fallback_code := 'food';
    ELSIF v_haystack ~ '(grab|passapp|tada|taxi|tuk|fuel|petrol|total|caltex|tela|ptt|flight|bus|ដឹកជញ្ជូន|សាំង)' THEN
      v_fallback_code := 'transport';
    ELSIF v_haystack ~ '(aeon|mart|mall|shop|store|market|supermarket|chip mong|lucky|amazon|ទិញ|ផ្សារ)' THEN
      v_fallback_code := 'shopping';
    ELSIF v_haystack ~ '(hospital|clinic|pharmacy|doctor|med|dental|health|ពេទ្យ|ឱសថ|សុខភាព)' THEN
      v_fallback_code := 'health';
    ELSIF v_haystack ~ '(school|university|tuition|course|book|study|edu|សាលា|សិក្សា|សៀវភៅ)' THEN
      v_fallback_code := 'education';
    ELSIF v_haystack ~ '(cinema|legend|major|movie|netflix|spotify|game|music|concert|កម្សាន្ត|ភាពយន្ត)' THEN
      v_fallback_code := 'entertainment';
    ELSIF v_tx.type IN ('deposit', 'transfer_in', 'interest')
          OR v_haystack ~ '(salary|payroll|bonus|income|freelance|ប្រាក់ខែ|ចំណូល)' THEN
      v_fallback_code := 'salary';
    ELSIF v_tx.type IN ('transfer', 'transfer_out') THEN
      v_fallback_code := 'transfer';
    ELSE
      v_fallback_code := 'other';
    END IF;

    SELECT id INTO v_cat_id
    FROM public.categories
    WHERE user_id IS NULL AND code = v_fallback_code
    LIMIT 1;
  END IF;

  IF v_cat_id IS NOT NULL THEN
    INSERT INTO public.transaction_categories (transaction_id, category_id, source, updated_at)
    VALUES (p_transaction_id, v_cat_id, 'auto', now())
    ON CONFLICT (transaction_id) DO UPDATE
      SET category_id = EXCLUDED.category_id,
          source = 'auto',
          updated_at = now()
      WHERE public.transaction_categories.source <> 'manual';
  END IF;

  RETURN v_cat_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.trg_fn_auto_categorize_transaction()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  BEGIN
    PERFORM public.categorize_transaction(NEW.id);
  EXCEPTION WHEN OTHERS THEN
    -- Never block transaction inserts on categorization failure
    NULL;
  END;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_transactions_auto_categorize ON public.transactions;
CREATE TRIGGER trg_transactions_auto_categorize
  AFTER INSERT ON public.transactions
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_fn_auto_categorize_transaction();

-- Backfill existing uncategorized transactions safely
DO $$
DECLARE
  v_tx_id uuid;
BEGIN
  FOR v_tx_id IN
    SELECT t.id
    FROM public.transactions t
    LEFT JOIN public.transaction_categories tc ON tc.transaction_id = t.id
    WHERE tc.transaction_id IS NULL
  LOOP
    PERFORM public.categorize_transaction(v_tx_id);
  END LOOP;
END
$$;

-- ----------------------------------------------------------------------------
-- 6. RPC: set_transaction_category(transaction_id, category_id, apply_to_similar)
--    Manual override; optionally creates a category_rule and updates similar
--    non-manual transactions for this user.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.set_transaction_category(
  p_transaction_id uuid,
  p_category_id uuid,
  p_apply_to_similar boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_tx public.transactions%ROWTYPE;
  v_cat public.categories%ROWTYPE;
  v_match_type text;
  v_match_value text;
  v_similar_updated integer := 0;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  -- Verify transaction belongs to user
  SELECT t.* INTO v_tx
  FROM public.transactions t
  JOIN public.accounts a ON (
    a.id = t.account_id OR a.id = t.from_account OR a.id = t.to_account
  )
  WHERE t.id = p_transaction_id AND a.user_id = v_uid
  LIMIT 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'TRANSACTION_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  -- Verify category is visible to user
  SELECT * INTO v_cat
  FROM public.categories
  WHERE id = p_category_id AND (user_id IS NULL OR user_id = v_uid);

  IF NOT FOUND THEN
    RAISE EXCEPTION 'CATEGORY_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.transaction_categories (transaction_id, category_id, source, updated_at)
  VALUES (p_transaction_id, p_category_id, 'manual', now())
  ON CONFLICT (transaction_id) DO UPDATE
    SET category_id = EXCLUDED.category_id,
        source = 'manual',
        updated_at = now();

  IF COALESCE(p_apply_to_similar, false) THEN
    IF NULLIF(trim(COALESCE(v_tx.counterparty_name, '')), '') IS NOT NULL THEN
      v_match_type := 'merchant';
      v_match_value := lower(trim(v_tx.counterparty_name));
    ELSE
      v_match_type := 'transaction_type';
      v_match_value := lower(v_tx.type);
    END IF;

    INSERT INTO public.category_rules (user_id, match_type, match_value, category_id)
    VALUES (v_uid, v_match_type, v_match_value, p_category_id)
    ON CONFLICT (user_id, match_type, match_value) DO UPDATE
      SET category_id = EXCLUDED.category_id;

    -- Re-apply to user's other similar non-manual transactions
    WITH matching_tx AS (
      SELECT DISTINCT t.id
      FROM public.transactions t
      JOIN public.accounts a ON (
        a.id = t.account_id OR a.id = t.from_account OR a.id = t.to_account
      )
      LEFT JOIN public.transaction_categories tc ON tc.transaction_id = t.id
      WHERE a.user_id = v_uid
        AND t.id <> p_transaction_id
        AND COALESCE(tc.source, 'auto') <> 'manual'
        AND (
          (v_match_type = 'merchant' AND lower(trim(COALESCE(t.counterparty_name, ''))) = v_match_value)
          OR (v_match_type = 'transaction_type' AND lower(t.type) = v_match_value)
        )
    )
    INSERT INTO public.transaction_categories (transaction_id, category_id, source, updated_at)
    SELECT id, p_category_id, 'auto', now() FROM matching_tx
    ON CONFLICT (transaction_id) DO UPDATE
      SET category_id = EXCLUDED.category_id,
          source = 'auto',
          updated_at = now()
      WHERE public.transaction_categories.source <> 'manual';

    GET DIAGNOSTICS v_similar_updated = ROW_COUNT;
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'SET_TRANSACTION_CATEGORY',
    'transaction_categories',
    p_transaction_id::text,
    jsonb_build_object(
      'category_id', p_category_id,
      'apply_to_similar', p_apply_to_similar,
      'rule_match_type', v_match_type,
      'rule_match_value', v_match_value,
      'similar_updated', v_similar_updated
    ),
    jsonb_build_object('transaction_id', p_transaction_id)
  );

  RETURN jsonb_build_object(
    'transaction_id', p_transaction_id,
    'category_id', p_category_id,
    'source', 'manual',
    'rule_created', COALESCE(p_apply_to_similar, false),
    'similar_updated', v_similar_updated
  );
END;
$$;

-- ----------------------------------------------------------------------------
-- 7. RPCs: upsert_custom_category & set_category_hidden
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.upsert_custom_category(
  p_category_id uuid DEFAULT NULL,
  p_name_km text DEFAULT NULL,
  p_name_en text DEFAULT NULL,
  p_icon text DEFAULT 'category',
  p_color text DEFAULT '#10B981',
  p_kind text DEFAULT 'expense'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_km text := trim(COALESCE(p_name_km, ''));
  v_en text := trim(COALESCE(p_name_en, ''));
  v_kind text := lower(trim(COALESCE(p_kind, 'expense')));
  v_cat public.categories%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF length(v_km) = 0 THEN v_km := v_en; END IF;
  IF length(v_en) = 0 THEN v_en := v_km; END IF;
  IF length(v_km) = 0 THEN
    RAISE EXCEPTION 'INVALID_CATEGORY_NAME' USING ERRCODE = '22023';
  END IF;

  IF v_kind NOT IN ('expense', 'income') THEN
    RAISE EXCEPTION 'INVALID_CATEGORY_KIND' USING ERRCODE = '22023';
  END IF;

  IF p_category_id IS NULL THEN
    INSERT INTO public.categories (
      user_id, name_km, name_en, icon, color, kind, is_default, is_hidden
    ) VALUES (
      v_uid, v_km, v_en,
      COALESCE(NULLIF(trim(p_icon), ''), 'category'),
      COALESCE(NULLIF(trim(p_color), ''), '#10B981'),
      v_kind, false, false
    )
    RETURNING * INTO v_cat;
  ELSE
    UPDATE public.categories
    SET name_km = v_km,
        name_en = v_en,
        icon = COALESCE(NULLIF(trim(p_icon), ''), icon),
        color = COALESCE(NULLIF(trim(p_color), ''), color),
        kind = v_kind
    WHERE id = p_category_id AND user_id = v_uid AND is_default = false
    RETURNING * INTO v_cat;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'CATEGORY_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;
  END IF;

  RETURN to_jsonb(v_cat);
END;
$$;

CREATE OR REPLACE FUNCTION public.set_category_hidden(
  p_category_id uuid,
  p_hidden boolean
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_cat public.categories%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_cat
  FROM public.categories
  WHERE id = p_category_id AND (user_id IS NULL OR user_id = v_uid);

  IF NOT FOUND THEN
    RAISE EXCEPTION 'CATEGORY_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_cat.user_id = v_uid AND v_cat.is_default = false THEN
    UPDATE public.categories SET is_hidden = COALESCE(p_hidden, true)
    WHERE id = v_cat.id;
  ELSE
    IF COALESCE(p_hidden, true) THEN
      INSERT INTO public.user_hidden_categories (user_id, category_id)
      VALUES (v_uid, v_cat.id)
      ON CONFLICT DO NOTHING;
    ELSE
      DELETE FROM public.user_hidden_categories
      WHERE user_id = v_uid AND category_id = v_cat.id;
    END IF;
  END IF;

  RETURN jsonb_build_object('category_id', v_cat.id, 'is_hidden', COALESCE(p_hidden, true));
END;
$$;

-- ----------------------------------------------------------------------------
-- 8. Read-only RPC: get_monthly_summary(month date, currency text, period text)
--    Overloads cleanly alongside Module 1's get_monthly_summary(int, int).
--    Excludes internal own-account transfers & savings/goal movements from
--    income & expense totals, returning them separately as savings/internal.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_monthly_summary(
  p_month date DEFAULT date_trunc('month', now() AT TIME ZONE 'Asia/Phnom_Penh')::date,
  p_currency text DEFAULT 'USD',
  p_period text DEFAULT 'monthly'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_curr text := upper(trim(COALESCE(p_currency, 'USD')));
  v_period text := lower(trim(COALESCE(p_period, 'monthly')));
  v_start timestamptz;
  v_end timestamptz;
  v_income bigint := 0;
  v_expense bigint := 0;
  v_savings bigint := 0;
  v_internal bigint := 0;
  v_tx_count integer := 0;
  v_buckets jsonb := '[]'::jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF v_period = 'daily' THEN
    v_start := (p_month::timestamp AT TIME ZONE 'Asia/Phnom_Penh');
    v_end := v_start + interval '1 day';
  ELSIF v_period = 'weekly' THEN
    v_start := (date_trunc('week', p_month::timestamp) AT TIME ZONE 'Asia/Phnom_Penh');
    v_end := v_start + interval '7 days';
  ELSE
    v_start := (date_trunc('month', p_month::timestamp) AT TIME ZONE 'Asia/Phnom_Penh');
    v_end := v_start + interval '1 month';
  END IF;

  WITH user_accounts AS (
    SELECT id FROM public.accounts WHERE user_id = v_uid AND currency = v_curr
  ),
  scoped_tx AS (
    SELECT DISTINCT ON (t.id)
      t.id,
      t.created_at,
      COALESCE(t.amount_minor, round(t.amount * 100)::bigint, 0) AS amt_minor,
      CASE
        WHEN COALESCE(t.reference, '') LIKE 'SAV-%'
          OR COALESCE(t.reference, '') LIKE 'GOAL-%'
          OR COALESCE(t.reference, '') LIKE 'GWD-%'
          OR COALESCE(t.reference, '') LIKE 'ASV-%'
          THEN 'savings'
        WHEN t.from_account IS NOT NULL AND t.to_account IS NOT NULL
          AND t.from_account IN (SELECT id FROM user_accounts)
          AND t.to_account IN (SELECT id FROM user_accounts)
          THEN 'internal'
        WHEN t.type IN ('deposit', 'transfer_in', 'interest')
          OR (t.type = 'transfer'
              AND t.to_account IN (SELECT id FROM user_accounts)
              AND (t.from_account IS NULL OR t.from_account NOT IN (SELECT id FROM user_accounts)))
          THEN 'income'
        ELSE 'expense'
      END AS flow_kind
    FROM public.transactions t
    WHERE t.status = 'success'
      AND t.currency = v_curr
      AND t.created_at >= v_start
      AND t.created_at < v_end
      AND (
        t.account_id IN (SELECT id FROM user_accounts)
        OR (t.account_id IS NULL AND (t.from_account IN (SELECT id FROM user_accounts) OR t.to_account IN (SELECT id FROM user_accounts)))
      )
    ORDER BY t.id
  )
  SELECT
    COALESCE(SUM(CASE WHEN flow_kind = 'income' THEN amt_minor ELSE 0 END), 0),
    COALESCE(SUM(CASE WHEN flow_kind = 'expense' THEN amt_minor ELSE 0 END), 0),
    COALESCE(SUM(CASE WHEN flow_kind = 'savings' THEN amt_minor ELSE 0 END), 0),
    COALESCE(SUM(CASE WHEN flow_kind = 'internal' THEN amt_minor ELSE 0 END), 0),
    COUNT(*)::integer
  INTO v_income, v_expense, v_savings, v_internal, v_tx_count
  FROM scoped_tx;

  -- Note: paired internal/savings rows write both transfer_out + deposit on user's accounts;
  -- divide by 2 when paired, or compute distinct references for savings/internal cleanly:
  WITH user_accounts AS (
    SELECT id FROM public.accounts WHERE user_id = v_uid AND currency = v_curr
  ),
  dedup_moved AS (
    SELECT DISTINCT ON (COALESCE(t.reference, t.id::text))
      COALESCE(t.amount_minor, round(t.amount * 100)::bigint, 0) AS amt_minor,
      CASE
        WHEN COALESCE(t.reference, '') LIKE 'SAV-%'
          OR COALESCE(t.reference, '') LIKE 'GOAL-%'
          OR COALESCE(t.reference, '') LIKE 'GWD-%'
          OR COALESCE(t.reference, '') LIKE 'ASV-%'
          THEN 'savings'
        WHEN t.from_account IS NOT NULL AND t.to_account IS NOT NULL
          AND t.from_account IN (SELECT id FROM user_accounts)
          AND t.to_account IN (SELECT id FROM user_accounts)
          THEN 'internal'
        ELSE NULL
      END AS moved_kind
    FROM public.transactions t
    WHERE t.status = 'success'
      AND t.currency = v_curr
      AND t.created_at >= v_start
      AND t.created_at < v_end
      AND (
        t.account_id IN (SELECT id FROM user_accounts)
        OR t.from_account IN (SELECT id FROM user_accounts)
        OR t.to_account IN (SELECT id FROM user_accounts)
      )
    ORDER BY COALESCE(t.reference, t.id::text), t.created_at ASC
  )
  SELECT
    COALESCE(SUM(CASE WHEN moved_kind = 'savings' THEN amt_minor ELSE 0 END), 0),
    COALESCE(SUM(CASE WHEN moved_kind = 'internal' THEN amt_minor ELSE 0 END), 0)
  INTO v_savings, v_internal
  FROM dedup_moved
  WHERE moved_kind IS NOT NULL;

  -- Daily/sub-period buckets for chart visualization
  WITH user_accounts AS (
    SELECT id FROM public.accounts WHERE user_id = v_uid AND currency = v_curr
  ),
  bucketed AS (
    SELECT
      to_char(t.created_at AT TIME ZONE 'Asia/Phnom_Penh', CASE WHEN v_period = 'daily' THEN 'HH24:00' ELSE 'YYYY-MM-DD' END) AS bucket_label,
      COALESCE(SUM(CASE
        WHEN NOT (
          COALESCE(t.reference, '') LIKE 'SAV-%'
          OR COALESCE(t.reference, '') LIKE 'GOAL-%'
          OR COALESCE(t.reference, '') LIKE 'GWD-%'
          OR COALESCE(t.reference, '') LIKE 'ASV-%'
          OR (t.from_account IN (SELECT id FROM user_accounts) AND t.to_account IN (SELECT id FROM user_accounts))
        )
        AND (
          t.type IN ('deposit', 'transfer_in', 'interest')
          OR (t.type = 'transfer' AND t.to_account IN (SELECT id FROM user_accounts) AND (t.from_account IS NULL OR t.from_account NOT IN (SELECT id FROM user_accounts)))
        )
        THEN COALESCE(t.amount_minor, round(t.amount * 100)::bigint, 0) ELSE 0 END), 0) AS income_minor,
      COALESCE(SUM(CASE
        WHEN NOT (
          COALESCE(t.reference, '') LIKE 'SAV-%'
          OR COALESCE(t.reference, '') LIKE 'GOAL-%'
          OR COALESCE(t.reference, '') LIKE 'GWD-%'
          OR COALESCE(t.reference, '') LIKE 'ASV-%'
          OR (t.from_account IN (SELECT id FROM user_accounts) AND t.to_account IN (SELECT id FROM user_accounts))
        )
        AND NOT (
          t.type IN ('deposit', 'transfer_in', 'interest')
          OR (t.type = 'transfer' AND t.to_account IN (SELECT id FROM user_accounts) AND (t.from_account IS NULL OR t.from_account NOT IN (SELECT id FROM user_accounts)))
        )
        THEN COALESCE(t.amount_minor, round(t.amount * 100)::bigint, 0) ELSE 0 END), 0) AS expense_minor
    FROM public.transactions t
    WHERE t.status = 'success'
      AND t.currency = v_curr
      AND t.created_at >= v_start
      AND t.created_at < v_end
      AND (
        t.account_id IN (SELECT id FROM user_accounts)
        OR (t.account_id IS NULL AND (t.from_account IN (SELECT id FROM user_accounts) OR t.to_account IN (SELECT id FROM user_accounts)))
      )
    GROUP BY 1
    ORDER BY 1 ASC
  )
  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'label', bucket_label,
        'income_minor', income_minor,
        'expense_minor', expense_minor
      )
    ),
    '[]'::jsonb
  ) INTO v_buckets
  FROM bucketed;

  RETURN jsonb_build_object(
    'month', p_month,
    'period', v_period,
    'currency', v_curr,
    'income_minor', v_income,
    'expense_minor', v_expense,
    'net_minor', v_income - v_expense,
    'savings_moved_minor', v_savings,
    'internal_moved_minor', v_internal,
    'transaction_count', v_tx_count,
    'buckets', v_buckets
  );
END;
$$;

-- ----------------------------------------------------------------------------
-- 9. Read-only RPC: get_category_breakdown(month, currency, kind, period)
--    Excludes internal & savings transfers from income/expense category totals.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_category_breakdown(
  p_month date DEFAULT date_trunc('month', now() AT TIME ZONE 'Asia/Phnom_Penh')::date,
  p_currency text DEFAULT 'USD',
  p_kind text DEFAULT 'expense',
  p_period text DEFAULT 'monthly'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_curr text := upper(trim(COALESCE(p_currency, 'USD')));
  v_kind text := lower(trim(COALESCE(p_kind, 'expense')));
  v_period text := lower(trim(COALESCE(p_period, 'monthly')));
  v_start timestamptz;
  v_end timestamptz;
  v_other_cat_id uuid;
  v_result jsonb := '[]'::jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF v_period = 'daily' THEN
    v_start := (p_month::timestamp AT TIME ZONE 'Asia/Phnom_Penh');
    v_end := v_start + interval '1 day';
  ELSIF v_period = 'weekly' THEN
    v_start := (date_trunc('week', p_month::timestamp) AT TIME ZONE 'Asia/Phnom_Penh');
    v_end := v_start + interval '7 days';
  ELSE
    v_start := (date_trunc('month', p_month::timestamp) AT TIME ZONE 'Asia/Phnom_Penh');
    v_end := v_start + interval '1 month';
  END IF;

  SELECT id INTO v_other_cat_id
  FROM public.categories
  WHERE user_id IS NULL AND code = CASE WHEN v_kind = 'income' THEN 'salary' ELSE 'other' END
  LIMIT 1;

  WITH user_accounts AS (
    SELECT id FROM public.accounts WHERE user_id = v_uid AND currency = v_curr
  ),
  scoped_tx AS (
    SELECT DISTINCT ON (t.id)
      t.id,
      COALESCE(t.amount_minor, round(t.amount * 100)::bigint, 0) AS amt_minor,
      COALESCE(tc.category_id, v_other_cat_id) AS cat_id,
      CASE
        WHEN COALESCE(t.reference, '') LIKE 'SAV-%'
          OR COALESCE(t.reference, '') LIKE 'GOAL-%'
          OR COALESCE(t.reference, '') LIKE 'GWD-%'
          OR COALESCE(t.reference, '') LIKE 'ASV-%'
          THEN 'savings'
        WHEN t.from_account IS NOT NULL AND t.to_account IS NOT NULL
          AND t.from_account IN (SELECT id FROM user_accounts)
          AND t.to_account IN (SELECT id FROM user_accounts)
          THEN 'internal'
        WHEN t.type IN ('deposit', 'transfer_in', 'interest')
          OR (t.type = 'transfer'
              AND t.to_account IN (SELECT id FROM user_accounts)
              AND (t.from_account IS NULL OR t.from_account NOT IN (SELECT id FROM user_accounts)))
          THEN 'income'
        ELSE 'expense'
      END AS flow_kind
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
    ORDER BY t.id
  ),
  grouped AS (
    SELECT
      st.cat_id,
      SUM(st.amt_minor)::bigint AS total_minor,
      COUNT(*)::integer AS tx_count
    FROM scoped_tx st
    WHERE st.flow_kind = v_kind
    GROUP BY st.cat_id
  ),
  grand AS (
    SELECT COALESCE(SUM(total_minor), 0)::bigint AS grand_total FROM grouped
  )
  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'category_id', c.id,
        'code', c.code,
        'name_km', c.name_km,
        'name_en', c.name_en,
        'icon', c.icon,
        'color', c.color,
        'kind', c.kind,
        'total_minor', g.total_minor,
        'tx_count', g.tx_count,
        'share_bp', CASE
          WHEN grand.grand_total > 0
            THEN ((g.total_minor * 10000) + (grand.grand_total / 2)) / grand.grand_total
          ELSE 0
        END
      )
      ORDER BY g.total_minor DESC
    ),
    '[]'::jsonb
  ) INTO v_result
  FROM grouped g
  CROSS JOIN grand
  JOIN public.categories c ON c.id = g.cat_id;

  RETURN v_result;
END;
$$;

-- ----------------------------------------------------------------------------
-- 10. Read-only RPC: get_categorized_transactions (drill-down & category search)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_categorized_transactions(
  p_month date DEFAULT NULL,
  p_period text DEFAULT 'monthly',
  p_currency text DEFAULT NULL,
  p_category_id uuid DEFAULT NULL,
  p_search text DEFAULT NULL,
  p_include_internal boolean DEFAULT true,
  p_limit integer DEFAULT 100
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_start timestamptz;
  v_end timestamptz;
  v_curr text := NULLIF(upper(trim(COALESCE(p_currency, ''))), '');
  v_period text := lower(trim(COALESCE(p_period, 'monthly')));
  v_search text := NULLIF(lower(trim(COALESCE(p_search, ''))), '');
  v_result jsonb := '[]'::jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_month IS NOT NULL THEN
    IF v_period = 'daily' THEN
      v_start := (p_month::timestamp AT TIME ZONE 'Asia/Phnom_Penh');
      v_end := v_start + interval '1 day';
    ELSIF v_period = 'weekly' THEN
      v_start := (date_trunc('week', p_month::timestamp) AT TIME ZONE 'Asia/Phnom_Penh');
      v_end := v_start + interval '7 days';
    ELSE
      v_start := (date_trunc('month', p_month::timestamp) AT TIME ZONE 'Asia/Phnom_Penh');
      v_end := v_start + interval '1 month';
    END IF;
  END IF;

  WITH user_accounts AS (
    SELECT id FROM public.accounts
    WHERE user_id = v_uid AND (v_curr IS NULL OR currency = v_curr)
  ),
  enriched AS (
    SELECT DISTINCT ON (t.id)
      t.id,
      t.account_id,
      t.from_account,
      t.to_account,
      COALESCE(t.amount_minor, round(t.amount * 100)::bigint, 0) AS amount_minor,
      t.currency,
      t.type,
      t.status,
      t.counterparty_name,
      t.counterparty_account,
      t.reference,
      t.note,
      t.created_at,
      tc.category_id,
      COALESCE(tc.source, 'auto') AS category_source,
      c.name_km AS category_name_km,
      c.name_en AS category_name_en,
      c.icon AS category_icon,
      c.color AS category_color,
      CASE
        WHEN COALESCE(t.reference, '') LIKE 'SAV-%'
          OR COALESCE(t.reference, '') LIKE 'GOAL-%'
          OR COALESCE(t.reference, '') LIKE 'GWD-%'
          OR COALESCE(t.reference, '') LIKE 'ASV-%'
          THEN 'savings'
        WHEN t.from_account IS NOT NULL AND t.to_account IS NOT NULL
          AND t.from_account IN (SELECT id FROM user_accounts)
          AND t.to_account IN (SELECT id FROM user_accounts)
          THEN 'internal'
        WHEN t.type IN ('deposit', 'transfer_in', 'interest')
          OR (t.type = 'transfer'
              AND t.to_account IN (SELECT id FROM user_accounts)
              AND (t.from_account IS NULL OR t.from_account NOT IN (SELECT id FROM user_accounts)))
          THEN 'income'
        ELSE 'expense'
      END AS flow_kind
    FROM public.transactions t
    LEFT JOIN public.transaction_categories tc ON tc.transaction_id = t.id
    LEFT JOIN public.categories c ON c.id = tc.category_id
    WHERE t.status = 'success'
      AND (v_curr IS NULL OR t.currency = v_curr)
      AND (v_start IS NULL OR (t.created_at >= v_start AND t.created_at < v_end))
      AND (
        t.account_id IN (SELECT id FROM user_accounts)
        OR (t.account_id IS NULL AND (t.from_account IN (SELECT id FROM user_accounts) OR t.to_account IN (SELECT id FROM user_accounts)))
      )
    ORDER BY t.id
  )
  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'id', e.id,
        'account_id', e.account_id,
        'amount_minor', e.amount_minor,
        'currency', e.currency,
        'type', e.type,
        'counterparty_name', e.counterparty_name,
        'counterparty_account', e.counterparty_account,
        'reference', e.reference,
        'note', e.note,
        'created_at', e.created_at,
        'category_id', e.category_id,
        'category_source', e.category_source,
        'category_name_km', e.category_name_km,
        'category_name_en', e.category_name_en,
        'category_icon', e.category_icon,
        'category_color', e.category_color,
        'flow_kind', e.flow_kind
      )
      ORDER BY e.created_at DESC
    ),
    '[]'::jsonb
  ) INTO v_result
  FROM (
    SELECT *
    FROM enriched
    WHERE (p_category_id IS NULL OR category_id = p_category_id)
      AND (p_include_internal = true OR flow_kind IN ('income', 'expense'))
      AND (
        v_search IS NULL
        OR lower(COALESCE(counterparty_name, '') || ' ' || COALESCE(note, '') || ' ' || COALESCE(category_name_en, '') || ' ' || COALESCE(category_name_km, '')) LIKE '%' || v_search || '%'
      )
    ORDER BY created_at DESC
    LIMIT GREATEST(1, LEAST(COALESCE(p_limit, 100), 250))
  ) e;

  RETURN v_result;
END;
$$;

-- ----------------------------------------------------------------------------
-- 11. Grants & Realtime
-- ----------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.categorize_transaction(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.categorize_transaction(uuid) TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.set_transaction_category(uuid, uuid, boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.set_transaction_category(uuid, uuid, boolean) TO authenticated;

REVOKE ALL ON FUNCTION public.upsert_custom_category(uuid, text, text, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.upsert_custom_category(uuid, text, text, text, text, text) TO authenticated;

REVOKE ALL ON FUNCTION public.set_category_hidden(uuid, boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.set_category_hidden(uuid, boolean) TO authenticated;

REVOKE ALL ON FUNCTION public.get_monthly_summary(date, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_monthly_summary(date, text, text) TO authenticated;

REVOKE ALL ON FUNCTION public.get_category_breakdown(date, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_category_breakdown(date, text, text, text) TO authenticated;

REVOKE ALL ON FUNCTION public.get_categorized_transactions(date, text, text, uuid, text, boolean, integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_categorized_transactions(date, text, text, uuid, text, boolean, integer) TO authenticated;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.categories; EXCEPTION WHEN duplicate_object THEN NULL; END;
    BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.transaction_categories; EXCEPTION WHEN duplicate_object THEN NULL; END;
  END IF;
END
$$;

NOTIFY pgrst, 'reload schema';

