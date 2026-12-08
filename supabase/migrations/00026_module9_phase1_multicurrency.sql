-- 00026_module9_phase1_multicurrency.sql
-- Module 9: Digital Services - Phase 1: Multi-Currency Account & Rates Core
-- Tables: currencies, fx_rates, user_currency_preferences
-- Update accounts table to allow all active currencies
-- RPCs: get_fx_rates, get_rate_history, get_multicurrency_overview, open_currency_account, set_user_currency_preference

-- 1. Currencies Table
CREATE TABLE IF NOT EXISTS public.currencies (
  code text PRIMARY KEY,
  name_km text NOT NULL,
  name_en text NOT NULL,
  symbol text NOT NULL,
  minor_unit_exponent smallint NOT NULL DEFAULT 2,
  is_active boolean NOT NULL DEFAULT true,
  flag_emoji text,
  sort_order int NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- Enable RLS for currencies (Public read-only for active currencies)
ALTER TABLE public.currencies ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'currencies' AND policyname = 'currencies_public_select'
  ) THEN
    CREATE POLICY currencies_public_select ON public.currencies
      FOR SELECT TO authenticated, anon
      USING (is_active = true);
  END IF;
END $$;

-- Seed Demo Currencies
INSERT INTO public.currencies (code, name_km, name_en, symbol, minor_unit_exponent, is_active, flag_emoji, sort_order)
VALUES
  ('USD', 'ដុល្លារអាមេរិក', 'US Dollar', '$', 2, true, '🇺🇸', 1),
  ('KHR', 'រៀលខ្មែរ', 'Khmer Riel', '៛', 0, true, '🇰🇭', 2),
  ('THB', 'បាតថៃ', 'Thai Baht', '฿', 2, true, '🇹🇭', 3),
  ('EUR', 'អឺរ៉ូ', 'Euro', '€', 2, true, '🇪🇺', 4),
  ('CNY', 'យ័នចិន', 'Chinese Yuan', '¥', 2, true, '🇨🇳', 5),
  ('SGD', 'ដុល្លារសិង្ហបុរី', 'Singapore Dollar', 'S$', 2, true, '🇸🇬', 6),
  ('GBP', 'ផោនអង់គ្លេស', 'British Pound', '£', 2, true, '🇬🇧', 7),
  ('JPY', 'យ៉េនជប៉ុន', 'Japanese Yen', '¥', 0, true, '🇯🇵', 8)
ON CONFLICT (code) DO UPDATE
SET name_km = EXCLUDED.name_km,
    name_en = EXCLUDED.name_en,
    symbol = EXCLUDED.symbol,
    minor_unit_exponent = EXCLUDED.minor_unit_exponent,
    is_active = EXCLUDED.is_active,
    flag_emoji = EXCLUDED.flag_emoji,
    sort_order = EXCLUDED.sort_order;

-- 2. FX Rates Table (Immutable rate history, rate scaled by 1,000,000)
CREATE TABLE IF NOT EXISTS public.fx_rates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  base_currency text NOT NULL REFERENCES public.currencies(code),
  quote_currency text NOT NULL REFERENCES public.currencies(code),
  mid_rate_scaled bigint NOT NULL, -- Scaled by 1e6 (e.g. 1 USD = 4,050.00 KHR => 4050000000)
  buy_spread_bp int NOT NULL DEFAULT 50, -- 50 basis points = 0.50%
  sell_spread_bp int NOT NULL DEFAULT 50, -- 50 basis points = 0.50%
  source text NOT NULL DEFAULT 'mock',
  valid_from timestamptz NOT NULL DEFAULT now(),
  valid_to timestamptz,
  created_by uuid REFERENCES public.profiles(id),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_fx_rates_pair_valid ON public.fx_rates (base_currency, quote_currency, valid_from DESC);

ALTER TABLE public.fx_rates ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'fx_rates' AND policyname = 'fx_rates_public_select'
  ) THEN
    CREATE POLICY fx_rates_public_select ON public.fx_rates
      FOR SELECT TO authenticated, anon
      USING (valid_to IS NULL OR valid_to > now());
  END IF;
END $$;

-- Seed Sample FX Rates (Base = USD)
-- Scale 1e6: 1.000000 = 1000000
INSERT INTO public.fx_rates (base_currency, quote_currency, mid_rate_scaled, buy_spread_bp, sell_spread_bp, source)
VALUES
  ('USD', 'KHR', 4050000000, 40, 40, 'mock'), -- 1 USD = 4,050 KHR
  ('USD', 'THB',   35500000, 50, 50, 'mock'), -- 1 USD = 35.50 THB
  ('USD', 'EUR',     920000, 30, 30, 'mock'), -- 1 USD = 0.92 EUR (1 EUR = 1.087 USD)
  ('USD', 'CNY',    7230000, 40, 40, 'mock'), -- 1 USD = 7.23 CNY
  ('USD', 'SGD',    1340000, 35, 35, 'mock'), -- 1 USD = 1.34 SGD
  ('USD', 'GBP',     780000, 35, 35, 'mock'), -- 1 USD = 0.78 GBP
  ('USD', 'JPY',  155000000, 45, 45, 'mock')  -- 1 USD = 155 JPY
ON CONFLICT DO NOTHING;

-- 3. User Currency Preferences Table
CREATE TABLE IF NOT EXISTS public.user_currency_preferences (
  user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  base_display_currency text NOT NULL REFERENCES public.currencies(code) DEFAULT 'USD',
  default_payment_currency text NOT NULL REFERENCES public.currencies(code) DEFAULT 'USD',
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.user_currency_preferences ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'user_currency_preferences' AND policyname = 'user_currency_pref_select'
  ) THEN
    CREATE POLICY user_currency_pref_select ON public.user_currency_preferences
      FOR SELECT TO authenticated
      USING (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'user_currency_preferences' AND policyname = 'user_currency_pref_upsert'
  ) THEN
    CREATE POLICY user_currency_pref_upsert ON public.user_currency_preferences
      FOR ALL TO authenticated
      USING (auth.uid() = user_id)
      WITH CHECK (auth.uid() = user_id);
  END IF;
END $$;

-- 4. Update accounts table constraint to allow foreign currencies
ALTER TABLE public.accounts DROP CONSTRAINT IF EXISTS accounts_currency_check;

-- Ensure foreign key from accounts.currency to currencies.code
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.table_constraints
    WHERE constraint_name = 'fk_accounts_currency' AND table_name = 'accounts'
  ) THEN
    ALTER TABLE public.accounts
      ADD CONSTRAINT fk_accounts_currency FOREIGN KEY (currency) REFERENCES public.currencies(code);
  END IF;
END $$;

-- 5. RPC: get_fx_rates
CREATE OR REPLACE FUNCTION public.get_fx_rates(p_base text DEFAULT 'USD')
RETURNS TABLE (
  base_currency text,
  quote_currency text,
  name_km text,
  name_en text,
  symbol text,
  flag_emoji text,
  minor_unit_exponent smallint,
  mid_rate_scaled bigint,
  buy_rate_scaled bigint,
  sell_rate_scaled bigint,
  buy_spread_bp int,
  sell_spread_bp int,
  valid_from timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  RETURN QUERY
  SELECT
    r.base_currency,
    r.quote_currency,
    c.name_km,
    c.name_en,
    c.symbol,
    c.flag_emoji,
    c.minor_unit_exponent,
    r.mid_rate_scaled,
    -- Buy rate: mid * (1 - buy_spread_bp / 10000)
    (r.mid_rate_scaled - (r.mid_rate_scaled * r.buy_spread_bp / 10000)) AS buy_rate_scaled,
    -- Sell rate: mid * (1 + sell_spread_bp / 10000)
    (r.mid_rate_scaled + (r.mid_rate_scaled * r.sell_spread_bp / 10000)) AS sell_rate_scaled,
    r.buy_spread_bp,
    r.sell_spread_bp,
    r.valid_from
  FROM public.fx_rates r
  JOIN public.currencies c ON c.code = r.quote_currency
  WHERE r.base_currency = p_base
    AND (r.valid_to IS NULL OR r.valid_to > now())
  ORDER BY c.sort_order ASC;
END;
$$;

-- 6. RPC: get_rate_history(p_pair, p_days)
CREATE OR REPLACE FUNCTION public.get_rate_history(
  p_base text DEFAULT 'USD',
  p_quote text DEFAULT 'KHR',
  p_days int DEFAULT 30
)
RETURNS TABLE (
  day_date date,
  mid_rate_scaled bigint,
  buy_rate_scaled bigint,
  sell_rate_scaled bigint
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_base_rate bigint := 4050000000;
  v_spread int := 40;
  v_day_offset int;
  v_drift double precision;
BEGIN
  -- Get current mid rate
  SELECT r.mid_rate_scaled, r.buy_spread_bp INTO v_base_rate, v_spread
  FROM public.fx_rates r
  WHERE r.base_currency = p_base AND r.quote_currency = p_quote
  ORDER BY r.valid_from DESC
  LIMIT 1;

  IF v_base_rate IS NULL THEN
    v_base_rate := 4050000000;
  END IF;

  FOR v_day_offset IN REVERSE (p_days - 1)..0 LOOP
    -- Deterministic small random-walk drift for demo chart
    v_drift := 1.0 + (sin(v_day_offset::double precision * 0.7) * 0.015);
    day_date := (now() - (v_day_offset || ' days')::interval)::date;
    mid_rate_scaled := (v_base_rate * v_drift)::bigint;
    buy_rate_scaled := (mid_rate_scaled - (mid_rate_scaled * v_spread / 10000))::bigint;
    sell_rate_scaled := (mid_rate_scaled + (mid_rate_scaled * v_spread / 10000))::bigint;
    RETURN NEXT;
  END LOOP;
END;
$$;

-- 7. RPC: get_multicurrency_overview
CREATE OR REPLACE FUNCTION public.get_multicurrency_overview(
  p_user_id uuid DEFAULT NULL,
  p_estimate_base text DEFAULT 'USD'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := COALESCE(p_user_id, auth.uid());
  v_base_curr text := COALESCE(p_estimate_base, 'USD');
  v_accs jsonb;
  v_currencies jsonb;
  v_approx_total_base_minor bigint := 0;
  v_row record;
  v_rate bigint;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  -- Read user's preferred display currency if not explicitly overridden
  IF p_estimate_base IS NULL THEN
    SELECT base_display_currency INTO v_base_curr
    FROM public.user_currency_preferences
    WHERE user_id = v_uid;
    v_base_curr := COALESCE(v_base_curr, 'USD');
  END IF;

  -- 1. Fetch user accounts with details
  SELECT jsonb_agg(
    jsonb_build_object(
      'id', a.id,
      'account_no', a.account_no,
      'currency', a.currency,
      'currency_name_km', c.name_km,
      'currency_name_en', c.name_en,
      'currency_symbol', c.symbol,
      'currency_flag', c.flag_emoji,
      'minor_unit_exponent', c.minor_unit_exponent,
      'balance', a.balance,
      'balance_minor', (a.balance * 100)::bigint, -- legacy schema balance minor
      'type', a.type,
      'status', a.status,
      'created_at', a.created_at
    ) ORDER BY a.created_at ASC
  ) INTO v_accs
  FROM public.accounts a
  JOIN public.currencies c ON c.code = a.currency
  WHERE a.user_id = v_uid
    AND a.status = 'active';

  -- 2. Compute approximate portfolio total in base currency
  -- (Clearly labeled as estimate, not a conversion!)
  FOR v_row IN
    SELECT a.currency, SUM(a.balance) AS total_bal
    FROM public.accounts a
    WHERE a.user_id = v_uid AND a.status = 'active'
    GROUP BY a.currency
  LOOP
    IF v_row.currency = v_base_curr THEN
      v_approx_total_base_minor := v_approx_total_base_minor + (v_row.total_bal * 100)::bigint;
    ELSE
      -- Find mid rate between v_row.currency and v_base_curr
      SELECT mid_rate_scaled INTO v_rate
      FROM public.fx_rates
      WHERE (base_currency = v_base_curr AND quote_currency = v_row.currency)
         OR (base_currency = v_row.currency AND quote_currency = v_base_curr)
      ORDER BY valid_from DESC
      LIMIT 1;

      IF v_rate IS NOT NULL AND v_rate > 0 THEN
        IF EXISTS (SELECT 1 FROM public.fx_rates WHERE base_currency = v_base_curr AND quote_currency = v_row.currency) THEN
          -- Quote is foreign, Base is USD. e.g. 1 USD = 4050 KHR. So KHR to USD = KHR / 4050
          v_approx_total_base_minor := v_approx_total_base_minor + ((v_row.total_bal * 100 * 1000000) / v_rate)::bigint;
        ELSE
          -- Base is foreign, Quote is USD. e.g. 1 EUR = 1.08 USD. So EUR to USD = EUR * 1.08
          v_approx_total_base_minor := v_approx_total_base_minor + ((v_row.total_bal * 100 * v_rate) / 1000000)::bigint;
        END IF;
      END IF;
    END IF;
  END LOOP;

  RETURN jsonb_build_object(
    'user_id', v_uid,
    'estimate_base_currency', v_base_curr,
    'approx_total_base_minor', v_approx_total_base_minor,
    'estimate_disclaimer_km', 'ការប៉ាន់ស្មានតែប៉ុណ្ណោះ មិនមែនជាការប្តូរប្រាក់ជាក់ស្តែងឡើយ',
    'estimate_disclaimer_en', 'Estimate only, not an actual conversion',
    'accounts', COALESCE(v_accs, '[]'::jsonb)
  );
END;
$$;

-- 8. RPC: open_currency_account
CREATE OR REPLACE FUNCTION public.open_currency_account(
  p_currency text,
  p_account_type text DEFAULT 'savings',
  p_nickname text DEFAULT NULL,
  p_step_up_token text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_account_no text;
  v_account_id uuid;
  v_kyc_limits jsonb;
  v_kyc_level int := 0;
  v_existing_count int;
  v_curr_exists boolean;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  -- Check currency validity
  SELECT is_active INTO v_curr_exists
  FROM public.currencies
  WHERE code = p_currency;

  IF v_curr_exists IS NOT TRUE THEN
    RAISE EXCEPTION 'INVALID_CURRENCY: Currency % is not supported or inactive.', p_currency
      USING ERRCODE = '22023';
  END IF;

  -- KYC Gating
  v_kyc_limits := public.get_kyc_limits(v_uid);
  v_kyc_level := (v_kyc_limits->>'level')::int;

  SELECT count(*) INTO v_existing_count
  FROM public.accounts
  WHERE user_id = v_uid AND status = 'active';

  -- Level 0 users can hold at most 2 accounts (e.g. USD and KHR). Opening additional currencies requires KYC Level 1+.
  IF v_kyc_level < 1 AND v_existing_count >= 2 THEN
    RAISE EXCEPTION 'KYC_LEVEL_REQUIRED: Opening an additional foreign currency account requires KYC Level 1 or higher.'
      USING ERRCODE = 'P0001';
  END IF;

  -- Generate unique 9-digit account number
  LOOP
    v_account_no := lpad(floor(random() * 900000000 + 100000000)::text, 9, '0');
    EXIT WHEN NOT EXISTS (SELECT 1 FROM public.accounts WHERE account_no = v_account_no);
  END LOOP;

  -- Create Account
  INSERT INTO public.accounts (
    user_id,
    account_no,
    currency,
    balance,
    type,
    status
  )
  VALUES (
    v_uid,
    v_account_no,
    p_currency,
    0.00,
    COALESCE(p_account_type, 'savings'),
    'active'
  )
  RETURNING id INTO v_account_id;

  -- Audit log
  INSERT INTO public.audit_logs (user_id, action, details)
  VALUES (
    v_uid,
    'open_currency_account',
    jsonb_build_object(
      'account_id', v_account_id,
      'account_no', v_account_no,
      'currency', p_currency,
      'type', p_account_type
    )
  );

  -- Send notification
  PERFORM public.create_notification(
    v_uid,
    'account_activity',
    'គណនី ' || p_currency || ' ថ្មីត្រូវបានបើកជោគជ័យ / ' || p_currency || ' Account Opened',
    'គណនីលេខ ' || v_account_no || ' (' || p_currency || ') របស់អ្នកបានបើកដំណើរការរួចរាល់ហើយ។ / Your new ' || p_currency || ' account is ready.',
    jsonb_build_object('account_id', v_account_id, 'account_no', v_account_no, 'currency', p_currency)
  );

  RETURN jsonb_build_object(
    'account_id', v_account_id,
    'account_no', v_account_no,
    'currency', p_currency,
    'status', 'active'
  );
END;
$$;

-- 9. RPC: set_user_currency_preference
CREATE OR REPLACE FUNCTION public.set_user_currency_preference(
  p_base_display_currency text DEFAULT 'USD',
  p_default_payment_currency text DEFAULT 'USD'
)
RETURNS jsonb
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

  INSERT INTO public.user_currency_preferences (
    user_id,
    base_display_currency,
    default_payment_currency,
    updated_at
  )
  VALUES (
    v_uid,
    p_base_display_currency,
    p_default_payment_currency,
    now()
  )
  ON CONFLICT (user_id) DO UPDATE
  SET base_display_currency = EXCLUDED.base_display_currency,
      default_payment_currency = EXCLUDED.default_payment_currency,
      updated_at = now();

  RETURN jsonb_build_object(
    'status', 'success',
    'base_display_currency', p_base_display_currency,
    'default_payment_currency', p_default_payment_currency
  );
END;
$$;

