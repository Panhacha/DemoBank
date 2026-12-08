-- ============================================================================
-- 00014_module4_phase2_savings_goals.sql
-- MODULE 4 (Savings & Financial Management) - PHASE 2: Savings Goals
--
-- Core Invariants:
--   1. Goal money is held inside the linked savings account as a virtual bucket
--      (earmarked amount).
--   2. SUM(saved_minor) of all non-cancelled goals on an account MUST NEVER
--      exceed accounts.balance_minor. Enforced atomically with FOR UPDATE locks.
--   3. Every money-moving RPC takes an idempotency_key (uuid). Same key returns
--      the same response without double movement.
--   4. goal_entries is immutable (SELECT-only RLS + trigger blocking UPDATE/DELETE).
--   5. goal_withdraw to an external/current account blocks if it would drop the
--      savings account below savings_products.min_balance_minor.
--
-- ROLLBACK NOTES:
--   1. DROP FUNCTION IF EXISTS public.complete_or_cancel_goal(uuid, text);
--   2. DROP FUNCTION IF EXISTS public.goal_withdraw(uuid, uuid, bigint, uuid, text);
--   3. DROP FUNCTION IF EXISTS public.goal_deposit(uuid, uuid, bigint, uuid, text);
--   4. DROP FUNCTION IF EXISTS public.create_goal(uuid, text, bigint, date, text, text);
--   5. DROP TRIGGER IF EXISTS trg_goal_entries_immutable ON public.goal_entries;
--   6. DROP FUNCTION IF EXISTS public.prevent_goal_entries_mutation();
--   7. DROP TABLE IF EXISTS public.goal_entries;
--   8. DROP TABLE IF EXISTS public.savings_goals;
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. savings_goals table + RLS
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.savings_goals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  account_id uuid NOT NULL REFERENCES public.accounts(id) ON DELETE CASCADE,
  name text NOT NULL CHECK (length(trim(name)) > 0 AND length(name) <= 80),
  icon text NOT NULL DEFAULT 'savings',
  color text NOT NULL DEFAULT '#10B981',
  target_minor bigint NOT NULL CHECK (target_minor > 0),
  saved_minor bigint NOT NULL DEFAULT 0 CHECK (saved_minor >= 0),
  currency text NOT NULL CHECK (currency IN ('USD', 'KHR')),
  deadline date,
  status text NOT NULL DEFAULT 'active'
    CHECK (status IN ('active', 'completed', 'paused', 'cancelled')),
  created_at timestamptz NOT NULL DEFAULT now(),
  completed_at timestamptz
);

CREATE INDEX IF NOT EXISTS idx_savings_goals_user_status
  ON public.savings_goals(user_id, status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_savings_goals_account_status
  ON public.savings_goals(account_id, status);

ALTER TABLE public.savings_goals ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS savings_goals_select_own ON public.savings_goals;
CREATE POLICY savings_goals_select_own ON public.savings_goals
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

-- ----------------------------------------------------------------------------
-- 2. goal_entries table (immutable ledger) + RLS + immutability trigger
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.goal_entries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  goal_id uuid NOT NULL REFERENCES public.savings_goals(id) ON DELETE CASCADE,
  type text NOT NULL
    CHECK (type IN ('deposit', 'withdraw', 'auto_save', 'interest', 'adjustment')),
  amount_minor bigint NOT NULL CHECK (amount_minor > 0),
  balance_after_minor bigint NOT NULL CHECK (balance_after_minor >= 0),
  source_account_id uuid REFERENCES public.accounts(id) ON DELETE SET NULL,
  note text,
  idempotency_key uuid,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_goal_entries_goal_created
  ON public.goal_entries(goal_id, created_at DESC);

CREATE UNIQUE INDEX IF NOT EXISTS uq_goal_entries_idempotency
  ON public.goal_entries(goal_id, idempotency_key)
  WHERE idempotency_key IS NOT NULL;

ALTER TABLE public.goal_entries ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS goal_entries_select_own ON public.goal_entries;
CREATE POLICY goal_entries_select_own ON public.goal_entries
  FOR SELECT TO authenticated
  USING (
    goal_id IN (SELECT id FROM public.savings_goals WHERE user_id = auth.uid())
  );

CREATE OR REPLACE FUNCTION public.prevent_goal_entries_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, extensions
AS $$
BEGIN
  RAISE EXCEPTION 'GOAL_ENTRIES_IMMUTABLE' USING ERRCODE = '42501';
END;
$$;

DROP TRIGGER IF EXISTS trg_goal_entries_immutable ON public.goal_entries;
CREATE TRIGGER trg_goal_entries_immutable
  BEFORE UPDATE OR DELETE ON public.goal_entries
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_goal_entries_mutation();

-- ----------------------------------------------------------------------------
-- 3. RPC: create_goal
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_goal(
  p_account_id uuid,
  p_name text,
  p_target_minor bigint,
  p_deadline date DEFAULT NULL,
  p_icon text DEFAULT 'savings',
  p_color text DEFAULT '#10B981'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_acc public.accounts%ROWTYPE;
  v_goal public.savings_goals%ROWTYPE;
  v_today date := (now() AT TIME ZONE 'Asia/Phnom_Penh')::date;
  v_clean_name text := trim(COALESCE(p_name, ''));
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF length(v_clean_name) = 0 OR length(v_clean_name) > 80 THEN
    RAISE EXCEPTION 'INVALID_GOAL_NAME' USING ERRCODE = '22023';
  END IF;

  IF p_target_minor IS NULL OR p_target_minor <= 0 THEN
    RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = '22023';
  END IF;

  IF p_deadline IS NOT NULL AND p_deadline < v_today THEN
    RAISE EXCEPTION 'INVALID_DEADLINE' USING ERRCODE = '22023';
  END IF;

  -- Lock linked savings account row
  SELECT * INTO v_acc
  FROM public.accounts
  WHERE id = p_account_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'SOURCE_ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_acc.type <> 'savings' THEN
    RAISE EXCEPTION 'NOT_A_SAVINGS_ACCOUNT' USING ERRCODE = 'P0001';
  END IF;

  IF v_acc.status <> 'active' THEN
    RAISE EXCEPTION 'SOURCE_ACCOUNT_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.savings_goals (
    user_id, account_id, name, icon, color, target_minor,
    saved_minor, currency, deadline, status
  ) VALUES (
    v_uid,
    v_acc.id,
    v_clean_name,
    COALESCE(NULLIF(trim(p_icon), ''), 'savings'),
    COALESCE(NULLIF(trim(p_color), ''), '#10B981'),
    p_target_minor,
    0,
    v_acc.currency,
    p_deadline,
    'active'
  )
  RETURNING * INTO v_goal;

  INSERT INTO public.notifications (user_id, title, body, category, metadata)
  VALUES (
    v_uid,
    'បង្កើតគោលដៅសន្សំថ្មី / Savings Goal Created',
    v_goal.name || ' (' || v_acc.account_no || ')',
    'savings_goal',
    jsonb_build_object(
      'goal_id', v_goal.id,
      'account_id', v_acc.id,
      'target_minor', v_goal.target_minor,
      'currency', v_goal.currency
    )
  );

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'CREATE_SAVINGS_GOAL',
    'savings_goals',
    v_goal.id::text,
    jsonb_build_object(
      'account_id', v_acc.id,
      'name', v_goal.name,
      'target_minor', v_goal.target_minor,
      'currency', v_goal.currency,
      'deadline', v_goal.deadline
    ),
    jsonb_build_object('goal_id', v_goal.id, 'account_id', v_acc.id)
  );

  RETURN to_jsonb(v_goal);
END;
$$;

-- ----------------------------------------------------------------------------
-- 4. RPC: goal_deposit
--    Atomically deposits into a savings goal:
--      - If p_from_account_id = goal.account_id (or NULL): earmarks unallocated
--        balance already held in the savings account.
--      - If p_from_account_id <> goal.account_id: moves money from source account
--        into the linked savings account (inserting immutable transactions rows)
--        AND earmarks it to the goal in ONE DB transaction.
--    Always enforces: SUM(non-cancelled goals on account) <= account.balance_minor.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.goal_deposit(
  p_goal_id uuid,
  p_from_account_id uuid,
  p_amount_minor bigint,
  p_idempotency_key uuid,
  p_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_existing jsonb;
  v_goal public.savings_goals%ROWTYPE;
  v_savings_acc public.accounts%ROWTYPE;
  v_from_acc public.accounts%ROWTYPE;
  v_from_id uuid;
  v_total_earmarked bigint;
  v_new_source_balance bigint;
  v_new_savings_balance bigint;
  v_new_saved bigint;
  v_completed_now boolean := false;
  v_ref text;
  v_entry public.goal_entries%ROWTYPE;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'IDEMPOTENCY_KEY_REQUIRED' USING ERRCODE = '22023';
  END IF;

  IF p_amount_minor IS NULL OR p_amount_minor <= 0 THEN
    RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = '22023';
  END IF;

  -- Idempotency check
  SELECT response INTO v_existing
  FROM public.savings_idempotency
  WHERE user_id = v_uid
    AND operation = 'goal_deposit'
    AND idempotency_key = p_idempotency_key;

  IF v_existing IS NOT NULL THEN
    RETURN v_existing;
  END IF;

  -- Lock target goal
  SELECT * INTO v_goal
  FROM public.savings_goals
  WHERE id = p_goal_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'GOAL_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_goal.status <> 'active' THEN
    RAISE EXCEPTION 'GOAL_NOT_ACTIVE' USING ERRCODE = 'P0001';
  END IF;

  v_from_id := COALESCE(p_from_account_id, v_goal.account_id);

  -- Lock account(s) in deterministic UUID order to prevent deadlocks
  IF v_from_id = v_goal.account_id THEN
    SELECT * INTO v_savings_acc
    FROM public.accounts
    WHERE id = v_goal.account_id AND user_id = v_uid
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'SOURCE_ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;

    IF v_savings_acc.status <> 'active' THEN
      RAISE EXCEPTION 'SOURCE_ACCOUNT_FROZEN' USING ERRCODE = 'P0001';
    END IF;

    v_new_savings_balance := v_savings_acc.balance_minor;
  ELSE
    PERFORM 1
    FROM public.accounts
    WHERE id IN (v_from_id, v_goal.account_id) AND user_id = v_uid
    ORDER BY id
    FOR UPDATE;

    SELECT * INTO v_from_acc
    FROM public.accounts
    WHERE id = v_from_id AND user_id = v_uid;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'SOURCE_ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;

    SELECT * INTO v_savings_acc
    FROM public.accounts
    WHERE id = v_goal.account_id AND user_id = v_uid;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'SOURCE_ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;

    IF v_from_acc.status <> 'active' OR v_savings_acc.status <> 'active' THEN
      RAISE EXCEPTION 'SOURCE_ACCOUNT_FROZEN' USING ERRCODE = 'P0001';
    END IF;

    IF v_from_acc.currency <> v_goal.currency OR v_savings_acc.currency <> v_goal.currency THEN
      RAISE EXCEPTION 'CURRENCY_MISMATCH' USING ERRCODE = 'P0001';
    END IF;

    IF v_from_acc.available_balance_minor < p_amount_minor THEN
      RAISE EXCEPTION 'INSUFFICIENT_FUNDS' USING ERRCODE = 'P0001';
    END IF;

    -- Move funds from source account into linked savings account atomically
    v_new_source_balance := v_from_acc.balance_minor - p_amount_minor;
    v_new_savings_balance := v_savings_acc.balance_minor + p_amount_minor;

    UPDATE public.accounts
    SET balance_minor = v_new_source_balance,
        available_balance_minor = available_balance_minor - p_amount_minor,
        balance = (v_new_source_balance / 100.0)
    WHERE id = v_from_acc.id;

    UPDATE public.accounts
    SET balance_minor = v_new_savings_balance,
        available_balance_minor = available_balance_minor + p_amount_minor,
        balance = (v_new_savings_balance / 100.0)
    WHERE id = v_savings_acc.id;

    v_ref := 'GOAL-' || upper(substring(gen_random_uuid()::text, 1, 8));

    INSERT INTO public.transactions (
      account_id, from_account, to_account, amount, amount_minor, currency,
      type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
    ) VALUES (
      v_from_acc.id, v_from_acc.id, v_savings_acc.id,
      (p_amount_minor / 100.0), p_amount_minor, v_from_acc.currency,
      'transfer_out', 'success', 'Goal: ' || v_goal.name, v_savings_acc.account_no,
      v_ref, COALESCE(NULLIF(trim(p_note), ''), 'Deposit to goal ' || v_goal.name), v_new_source_balance
    );

    INSERT INTO public.transactions (
      account_id, from_account, to_account, amount, amount_minor, currency,
      type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
    ) VALUES (
      v_savings_acc.id, v_from_acc.id, v_savings_acc.id,
      (p_amount_minor / 100.0), p_amount_minor, v_savings_acc.currency,
      'deposit', 'success', COALESCE(v_from_acc.nickname, v_from_acc.account_no), v_from_acc.account_no,
      v_ref, COALESCE(NULLIF(trim(p_note), ''), 'Goal deposit: ' || v_goal.name), v_new_savings_balance
    );
  END IF;

  -- Lock all non-cancelled goals on this savings account and enforce earmark invariant
  PERFORM 1
  FROM public.savings_goals
  WHERE account_id = v_goal.account_id
    AND status <> 'cancelled'
  ORDER BY id
  FOR UPDATE;

  SELECT COALESCE(SUM(saved_minor), 0) INTO v_total_earmarked
  FROM public.savings_goals
  WHERE account_id = v_goal.account_id
    AND status <> 'cancelled';

  IF (v_total_earmarked + p_amount_minor) > v_new_savings_balance THEN
    RAISE EXCEPTION 'EXCEEDS_ACCOUNT_BALANCE' USING ERRCODE = 'P0001';
  END IF;

  -- Update goal progress and auto-complete if target reached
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
    v_goal.id, 'deposit', p_amount_minor, v_new_saved,
    v_from_id, NULLIF(trim(p_note), ''), p_idempotency_key
  )
  RETURNING * INTO v_entry;

  -- Notification (celebration when completed)
  IF v_completed_now THEN
    INSERT INTO public.notifications (user_id, title, body, category, metadata)
    VALUES (
      v_uid,
      'អបអរសាទរ! សម្រេចគោលដៅសន្សំ / Goal Completed!',
      v_goal.name || ' បានឈានដល់គោលដៅ 100% ហើយ!',
      'savings_goal_completed',
      jsonb_build_object(
        'goal_id', v_goal.id,
        'saved_minor', v_goal.saved_minor,
        'target_minor', v_goal.target_minor,
        'currency', v_goal.currency
      )
    );
  ELSE
    INSERT INTO public.notifications (user_id, title, body, category, metadata)
    VALUES (
      v_uid,
      'ដាក់ប្រាក់ចូលគោលដៅជោគជ័យ / Goal Deposit Successful',
      v_goal.name,
      'savings_goal',
      jsonb_build_object(
        'goal_id', v_goal.id,
        'amount_minor', p_amount_minor,
        'balance_after_minor', v_new_saved,
        'currency', v_goal.currency
      )
    );
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'GOAL_DEPOSIT',
    'savings_goals',
    v_goal.id::text,
    jsonb_build_object(
      'goal_id', v_goal.id,
      'from_account_id', v_from_id,
      'amount_minor', p_amount_minor,
      'balance_after_minor', v_new_saved,
      'completed_now', v_completed_now,
      'idempotency_key', p_idempotency_key
    ),
    jsonb_build_object('goal_id', v_goal.id, 'entry_id', v_entry.id)
  );

  v_result := jsonb_build_object(
    'goal', to_jsonb(v_goal),
    'entry', to_jsonb(v_entry),
    'completed_now', v_completed_now,
    'savings_balance_minor', v_new_savings_balance,
    'total_earmarked_minor', v_total_earmarked + p_amount_minor
  );

  INSERT INTO public.savings_idempotency (user_id, operation, idempotency_key, response)
  VALUES (v_uid, 'goal_deposit', p_idempotency_key, v_result);

  RETURN v_result;
END;
$$;

-- ----------------------------------------------------------------------------
-- 5. RPC: goal_withdraw
--    Atomically withdraws from a savings goal:
--      - If p_to_account_id = goal.account_id (or NULL): releases earmarked funds
--        back to unallocated balance inside the same savings account.
--      - If p_to_account_id <> goal.account_id: moves money out of the savings
--        account to the destination account; BLOCKS if it would break
--        savings_products.min_balance_minor.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.goal_withdraw(
  p_goal_id uuid,
  p_to_account_id uuid,
  p_amount_minor bigint,
  p_idempotency_key uuid,
  p_note text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_existing jsonb;
  v_goal public.savings_goals%ROWTYPE;
  v_savings_acc public.accounts%ROWTYPE;
  v_to_acc public.accounts%ROWTYPE;
  v_to_id uuid;
  v_min_balance_minor bigint := 0;
  v_total_earmarked bigint;
  v_new_savings_balance bigint;
  v_new_to_balance bigint;
  v_new_saved bigint;
  v_ref text;
  v_entry public.goal_entries%ROWTYPE;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'IDEMPOTENCY_KEY_REQUIRED' USING ERRCODE = '22023';
  END IF;

  IF p_amount_minor IS NULL OR p_amount_minor <= 0 THEN
    RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = '22023';
  END IF;

  -- Idempotency check
  SELECT response INTO v_existing
  FROM public.savings_idempotency
  WHERE user_id = v_uid
    AND operation = 'goal_withdraw'
    AND idempotency_key = p_idempotency_key;

  IF v_existing IS NOT NULL THEN
    RETURN v_existing;
  END IF;

  -- Lock goal
  SELECT * INTO v_goal
  FROM public.savings_goals
  WHERE id = p_goal_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'GOAL_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_goal.status = 'cancelled' THEN
    RAISE EXCEPTION 'GOAL_NOT_ACTIVE' USING ERRCODE = 'P0001';
  END IF;

  IF v_goal.saved_minor < p_amount_minor THEN
    RAISE EXCEPTION 'INSUFFICIENT_GOAL_BALANCE' USING ERRCODE = 'P0001';
  END IF;

  v_to_id := COALESCE(p_to_account_id, v_goal.account_id);

  IF v_to_id = v_goal.account_id THEN
    -- Release back to unallocated balance inside the same savings account
    SELECT * INTO v_savings_acc
    FROM public.accounts
    WHERE id = v_goal.account_id AND user_id = v_uid
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'SOURCE_ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;

    IF v_savings_acc.status <> 'active' THEN
      RAISE EXCEPTION 'SOURCE_ACCOUNT_FROZEN' USING ERRCODE = 'P0001';
    END IF;

    v_new_savings_balance := v_savings_acc.balance_minor;
  ELSE
    -- Move money from savings account to another user-owned account
    PERFORM 1
    FROM public.accounts
    WHERE id IN (v_goal.account_id, v_to_id) AND user_id = v_uid
    ORDER BY id
    FOR UPDATE;

    SELECT * INTO v_savings_acc
    FROM public.accounts
    WHERE id = v_goal.account_id AND user_id = v_uid;

    SELECT * INTO v_to_acc
    FROM public.accounts
    WHERE id = v_to_id AND user_id = v_uid;

    IF v_savings_acc.id IS NULL OR v_to_acc.id IS NULL THEN
      RAISE EXCEPTION 'SOURCE_ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;

    IF v_savings_acc.status <> 'active' OR v_to_acc.status <> 'active' THEN
      RAISE EXCEPTION 'SOURCE_ACCOUNT_FROZEN' USING ERRCODE = 'P0001';
    END IF;

    IF v_to_acc.currency <> v_goal.currency OR v_savings_acc.currency <> v_goal.currency THEN
      RAISE EXCEPTION 'CURRENCY_MISMATCH' USING ERRCODE = 'P0001';
    END IF;

    IF v_savings_acc.available_balance_minor < p_amount_minor THEN
      RAISE EXCEPTION 'INSUFFICIENT_FUNDS' USING ERRCODE = 'P0001';
    END IF;

    -- Enforce savings product minimum balance rule
    SELECT COALESCE(sp.min_balance_minor, 0) INTO v_min_balance_minor
    FROM public.savings_accounts sa
    JOIN public.savings_products sp ON sp.id = sa.product_id
    WHERE sa.account_id = v_savings_acc.id;

    v_new_savings_balance := v_savings_acc.balance_minor - p_amount_minor;
    IF v_new_savings_balance < COALESCE(v_min_balance_minor, 0) THEN
      RAISE EXCEPTION 'BELOW_MIN_BALANCE' USING ERRCODE = 'P0001';
    END IF;

    -- Verify remaining earmarked goals never exceed the new savings balance
    PERFORM 1
    FROM public.savings_goals
    WHERE account_id = v_goal.account_id AND status <> 'cancelled'
    ORDER BY id
    FOR UPDATE;

    SELECT COALESCE(SUM(saved_minor), 0) INTO v_total_earmarked
    FROM public.savings_goals
    WHERE account_id = v_goal.account_id AND status <> 'cancelled';

    IF (v_total_earmarked - p_amount_minor) > v_new_savings_balance THEN
      RAISE EXCEPTION 'EXCEEDS_ACCOUNT_BALANCE' USING ERRCODE = 'P0001';
    END IF;

    v_new_to_balance := v_to_acc.balance_minor + p_amount_minor;

    UPDATE public.accounts
    SET balance_minor = v_new_savings_balance,
        available_balance_minor = available_balance_minor - p_amount_minor,
        balance = (v_new_savings_balance / 100.0)
    WHERE id = v_savings_acc.id;

    UPDATE public.accounts
    SET balance_minor = v_new_to_balance,
        available_balance_minor = available_balance_minor + p_amount_minor,
        balance = (v_new_to_balance / 100.0)
    WHERE id = v_to_acc.id;

    v_ref := 'GWD-' || upper(substring(gen_random_uuid()::text, 1, 8));

    INSERT INTO public.transactions (
      account_id, from_account, to_account, amount, amount_minor, currency,
      type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
    ) VALUES (
      v_savings_acc.id, v_savings_acc.id, v_to_acc.id,
      (p_amount_minor / 100.0), p_amount_minor, v_savings_acc.currency,
      'transfer_out', 'success', COALESCE(v_to_acc.nickname, v_to_acc.account_no), v_to_acc.account_no,
      v_ref, COALESCE(NULLIF(trim(p_note), ''), 'Withdraw from goal: ' || v_goal.name), v_new_savings_balance
    );

    INSERT INTO public.transactions (
      account_id, from_account, to_account, amount, amount_minor, currency,
      type, status, counterparty_name, counterparty_account, reference, note, balance_after_minor
    ) VALUES (
      v_to_acc.id, v_savings_acc.id, v_to_acc.id,
      (p_amount_minor / 100.0), p_amount_minor, v_to_acc.currency,
      'transfer_in', 'success', 'Goal: ' || v_goal.name, v_savings_acc.account_no,
      v_ref, COALESCE(NULLIF(trim(p_note), ''), 'From goal: ' || v_goal.name), v_new_to_balance
    );
  END IF;

  v_new_saved := v_goal.saved_minor - p_amount_minor;

  UPDATE public.savings_goals
  SET saved_minor = v_new_saved,
      status = CASE
        WHEN status = 'completed' AND v_new_saved < target_minor THEN 'active'
        ELSE status
      END,
      completed_at = CASE
        WHEN status = 'completed' AND v_new_saved < target_minor THEN NULL
        ELSE completed_at
      END
  WHERE id = v_goal.id
  RETURNING * INTO v_goal;

  INSERT INTO public.goal_entries (
    goal_id, type, amount_minor, balance_after_minor,
    source_account_id, note, idempotency_key
  ) VALUES (
    v_goal.id, 'withdraw', p_amount_minor, v_new_saved,
    v_to_id, NULLIF(trim(p_note), ''), p_idempotency_key
  )
  RETURNING * INTO v_entry;

  INSERT INTO public.notifications (user_id, title, body, category, metadata)
  VALUES (
    v_uid,
    'ដកប្រាក់ពីគោលដៅជោគជ័យ / Goal Withdrawal',
    v_goal.name,
    'savings_goal',
    jsonb_build_object(
      'goal_id', v_goal.id,
      'to_account_id', v_to_id,
      'amount_minor', p_amount_minor,
      'balance_after_minor', v_new_saved,
      'currency', v_goal.currency
    )
  );

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'GOAL_WITHDRAW',
    'savings_goals',
    v_goal.id::text,
    jsonb_build_object(
      'goal_id', v_goal.id,
      'to_account_id', v_to_id,
      'amount_minor', p_amount_minor,
      'balance_after_minor', v_new_saved,
      'idempotency_key', p_idempotency_key
    ),
    jsonb_build_object('goal_id', v_goal.id, 'entry_id', v_entry.id)
  );

  v_result := jsonb_build_object(
    'goal', to_jsonb(v_goal),
    'entry', to_jsonb(v_entry),
    'completed_now', false,
    'savings_balance_minor', v_new_savings_balance
  );

  INSERT INTO public.savings_idempotency (user_id, operation, idempotency_key, response)
  VALUES (v_uid, 'goal_withdraw', p_idempotency_key, v_result);

  RETURN v_result;
END;
$$;

-- ----------------------------------------------------------------------------
-- 6. RPC: complete_or_cancel_goal
--    Supports actions: 'complete', 'pause', 'resume', 'cancel'.
--    On 'cancel', any earmarked balance is released back (un-earmarked) to the
--    linked savings account and recorded via an immutable 'adjustment' entry.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.complete_or_cancel_goal(
  p_goal_id uuid,
  p_action text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_goal public.savings_goals%ROWTYPE;
  v_action text := lower(trim(COALESCE(p_action, '')));
  v_released bigint := 0;
  v_entry public.goal_entries%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF v_action NOT IN ('complete', 'pause', 'resume', 'cancel') THEN
    RAISE EXCEPTION 'INVALID_GOAL_ACTION' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_goal
  FROM public.savings_goals
  WHERE id = p_goal_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'GOAL_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  -- Lock linked account row
  PERFORM 1 FROM public.accounts WHERE id = v_goal.account_id FOR UPDATE;

  IF v_action = 'pause' THEN
    IF v_goal.status <> 'active' THEN
      RAISE EXCEPTION 'INVALID_GOAL_ACTION' USING ERRCODE = 'P0001';
    END IF;
    UPDATE public.savings_goals SET status = 'paused'
    WHERE id = v_goal.id RETURNING * INTO v_goal;

  ELSIF v_action = 'resume' THEN
    IF v_goal.status <> 'paused' THEN
      RAISE EXCEPTION 'INVALID_GOAL_ACTION' USING ERRCODE = 'P0001';
    END IF;
    UPDATE public.savings_goals SET status = 'active'
    WHERE id = v_goal.id RETURNING * INTO v_goal;

  ELSIF v_action = 'complete' THEN
    IF v_goal.status NOT IN ('active', 'paused') THEN
      RAISE EXCEPTION 'INVALID_GOAL_ACTION' USING ERRCODE = 'P0001';
    END IF;
    UPDATE public.savings_goals
    SET status = 'completed', completed_at = now()
    WHERE id = v_goal.id RETURNING * INTO v_goal;

    INSERT INTO public.notifications (user_id, title, body, category, metadata)
    VALUES (
      v_uid,
      'អបអរសាទរ! សម្រេចគោលដៅសន្សំ / Goal Completed!',
      v_goal.name,
      'savings_goal_completed',
      jsonb_build_object('goal_id', v_goal.id, 'saved_minor', v_goal.saved_minor, 'currency', v_goal.currency)
    );

  ELSIF v_action = 'cancel' THEN
    IF v_goal.status = 'cancelled' THEN
      RAISE EXCEPTION 'INVALID_GOAL_ACTION' USING ERRCODE = 'P0001';
    END IF;

    v_released := v_goal.saved_minor;

    UPDATE public.savings_goals
    SET status = 'cancelled',
        saved_minor = 0
    WHERE id = v_goal.id RETURNING * INTO v_goal;

    IF v_released > 0 THEN
      INSERT INTO public.goal_entries (
        goal_id, type, amount_minor, balance_after_minor,
        source_account_id, note
      ) VALUES (
        v_goal.id, 'adjustment', v_released, 0,
        v_goal.account_id, 'Goal cancelled — funds released back to savings account'
      )
      RETURNING * INTO v_entry;
    END IF;

    INSERT INTO public.notifications (user_id, title, body, category, metadata)
    VALUES (
      v_uid,
      'បានលុបចោលគោលដៅសន្សំ / Savings Goal Cancelled',
      v_goal.name,
      'savings_goal',
      jsonb_build_object('goal_id', v_goal.id, 'released_minor', v_released, 'currency', v_goal.currency)
    );
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_uid,
    'GOAL_' || upper(v_action),
    'savings_goals',
    v_goal.id::text,
    jsonb_build_object(
      'goal_id', v_goal.id,
      'action', v_action,
      'new_status', v_goal.status,
      'released_minor', v_released
    ),
    jsonb_build_object('goal_id', v_goal.id)
  );

  RETURN jsonb_build_object(
    'goal', to_jsonb(v_goal),
    'released_minor', v_released,
    'completed_now', (v_action = 'complete')
  );
END;
$$;

-- ----------------------------------------------------------------------------
-- 7. Grants & Realtime
-- ----------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.create_goal(uuid, text, bigint, date, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_goal(uuid, text, bigint, date, text, text) TO authenticated;

REVOKE ALL ON FUNCTION public.goal_deposit(uuid, uuid, bigint, uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.goal_deposit(uuid, uuid, bigint, uuid, text) TO authenticated;

REVOKE ALL ON FUNCTION public.goal_withdraw(uuid, uuid, bigint, uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.goal_withdraw(uuid, uuid, bigint, uuid, text) TO authenticated;

REVOKE ALL ON FUNCTION public.complete_or_cancel_goal(uuid, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.complete_or_cancel_goal(uuid, text) TO authenticated;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.savings_goals; EXCEPTION WHEN duplicate_object THEN NULL; END;
    BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.goal_entries; EXCEPTION WHEN duplicate_object THEN NULL; END;
  END IF;
END
$$;

NOTIFY pgrst, 'reload schema';

