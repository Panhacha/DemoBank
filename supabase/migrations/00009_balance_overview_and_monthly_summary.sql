-- 00009_balance_overview_and_monthly_summary.sql
-- Phase 3: Balance Overview & Monthly Summary (USD/KHR separate, Available vs Current balance)

-- 1. Add available_balance_minor to accounts table
ALTER TABLE public.accounts
  ADD COLUMN IF NOT EXISTS available_balance_minor bigint;

-- Backfill available_balance_minor from balance_minor (or balance * 100)
UPDATE public.accounts
SET available_balance_minor = COALESCE(balance_minor, (balance * 100)::bigint, 0)
WHERE available_balance_minor IS NULL;

ALTER TABLE public.accounts
  ALTER COLUMN available_balance_minor SET DEFAULT 0,
  ALTER COLUMN available_balance_minor SET NOT NULL;

-- 2. DB RPC: get_monthly_summary (aggregates income vs expense per currency for given month)
CREATE OR REPLACE FUNCTION public.get_monthly_summary(
  p_year int DEFAULT EXTRACT(YEAR FROM CURRENT_DATE)::int,
  p_month int DEFAULT EXTRACT(MONTH FROM CURRENT_DATE)::int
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
  v_income_usd bigint := 0;
  v_expense_usd bigint := 0;
  v_income_khr bigint := 0;
  v_expense_khr bigint := 0;
  v_result jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  v_start := make_timestamptz(p_year, p_month, 1, 0, 0, 0, 'UTC');
  v_end := (v_start + interval '1 month');

  -- USD totals for transactions belonging to user accounts in this month
  SELECT
    COALESCE(SUM(CASE WHEN t.type IN ('deposit', 'transfer_in') THEN COALESCE(t.amount_minor, (t.amount * 100)::bigint, 0) ELSE 0 END), 0),
    COALESCE(SUM(CASE WHEN t.type IN ('withdraw', 'transfer_out', 'payment', 'fee') THEN COALESCE(t.amount_minor, (t.amount * 100)::bigint, 0) ELSE 0 END), 0)
  INTO v_income_usd, v_expense_usd
  FROM public.transactions t
  JOIN public.accounts a ON (t.account_id = a.id OR t.from_account = a.account_no OR t.to_account = a.account_no)
  WHERE a.user_id = v_uid
    AND a.currency = 'USD'
    AND t.created_at >= v_start
    AND t.created_at < v_end
    AND t.status = 'success';

  -- KHR totals for transactions belonging to user accounts in this month
  SELECT
    COALESCE(SUM(CASE WHEN t.type IN ('deposit', 'transfer_in') THEN COALESCE(t.amount_minor, (t.amount * 100)::bigint, 0) ELSE 0 END), 0),
    COALESCE(SUM(CASE WHEN t.type IN ('withdraw', 'transfer_out', 'payment', 'fee') THEN COALESCE(t.amount_minor, (t.amount * 100)::bigint, 0) ELSE 0 END), 0)
  INTO v_income_khr, v_expense_khr
  FROM public.transactions t
  JOIN public.accounts a ON (t.account_id = a.id OR t.from_account = a.account_no OR t.to_account = a.account_no)
  WHERE a.user_id = v_uid
    AND a.currency = 'KHR'
    AND t.created_at >= v_start
    AND t.created_at < v_end
    AND t.status = 'success';

  v_result := jsonb_build_object(
    'year', p_year,
    'month', p_month,
    'income_usd_minor', v_income_usd,
    'expense_usd_minor', v_expense_usd,
    'income_khr_minor', v_income_khr,
    'expense_khr_minor', v_expense_khr
  );

  RETURN v_result;
END;
$$;

GRANT EXECUTE ON FUNCTION public.get_monthly_summary(int, int) TO authenticated;

