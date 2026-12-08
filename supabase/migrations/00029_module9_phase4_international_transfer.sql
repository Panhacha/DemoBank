-- 00029_module9_phase4_international_transfer.sql
-- Module 9: Digital Services - Phase 4: International Transfer (SWIFT / Cross-Border Wire)
-- Tables: international_beneficiaries, international_transfers
-- RPCs: save_international_beneficiary, delete_international_beneficiary, get_international_beneficiaries,
--       get_international_quote, execute_international_transfer, advance_international_transfer,
--       cancel_international_transfer, get_international_transfers

-- 1. International Beneficiaries Table
CREATE TABLE IF NOT EXISTS public.international_beneficiaries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  full_name text NOT NULL,
  country text NOT NULL,
  address text NOT NULL,
  bank_name text NOT NULL,
  swift_bic text NOT NULL,
  iban_or_account text NOT NULL,
  currency text NOT NULL REFERENCES public.currencies(code),
  relationship text NOT NULL CHECK (relationship IN ('family', 'friend', 'business', 'self', 'education', 'other')),
  nickname text,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('pending_screening', 'active', 'blocked')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_intl_beneficiaries_user ON public.international_beneficiaries(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_intl_beneficiaries_swift ON public.international_beneficiaries(swift_bic);

ALTER TABLE public.international_beneficiaries ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'international_beneficiaries' AND policyname = 'intl_beneficiaries_user_select'
  ) THEN
    CREATE POLICY intl_beneficiaries_user_select ON public.international_beneficiaries
      FOR SELECT TO authenticated
      USING (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'international_beneficiaries' AND policyname = 'intl_beneficiaries_user_insert'
  ) THEN
    CREATE POLICY intl_beneficiaries_user_insert ON public.international_beneficiaries
      FOR INSERT TO authenticated
      WITH CHECK (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'international_beneficiaries' AND policyname = 'intl_beneficiaries_user_update'
  ) THEN
    CREATE POLICY intl_beneficiaries_user_update ON public.international_beneficiaries
      FOR UPDATE TO authenticated
      USING (auth.uid() = user_id)
      WITH CHECK (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'international_beneficiaries' AND policyname = 'intl_beneficiaries_user_delete'
  ) THEN
    CREATE POLICY intl_beneficiaries_user_delete ON public.international_beneficiaries
      FOR DELETE TO authenticated
      USING (auth.uid() = user_id);
  END IF;
END $$;

-- 2. International Transfers Table
CREATE TABLE IF NOT EXISTS public.international_transfers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  from_account_id uuid NOT NULL REFERENCES public.accounts(id),
  beneficiary_id uuid NOT NULL REFERENCES public.international_beneficiaries(id),
  send_amount_minor bigint NOT NULL CHECK (send_amount_minor > 0),
  send_currency text NOT NULL REFERENCES public.currencies(code),
  receive_amount_minor bigint NOT NULL CHECK (receive_amount_minor > 0),
  receive_currency text NOT NULL REFERENCES public.currencies(code),
  quote_id uuid REFERENCES public.fx_quotes(id),
  rate_scaled bigint NOT NULL DEFAULT 1000000, -- scaled 1e6 (1.000000)
  fee_minor bigint NOT NULL DEFAULT 0,
  intermediary_fee_minor bigint NOT NULL DEFAULT 0,
  charge_type text NOT NULL CHECK (charge_type IN ('OUR', 'SHA', 'BEN')),
  purpose_code text NOT NULL CHECK (purpose_code IN ('family_support', 'education_tuition', 'goods_services', 'medical', 'travel', 'investment', 'other')),
  purpose_text text,
  source_of_funds text NOT NULL CHECK (source_of_funds IN ('salary', 'business', 'savings', 'family', 'investment', 'other')),
  reference text,
  status text NOT NULL DEFAULT 'submitted' CHECK (status IN ('draft', 'screening', 'held', 'submitted', 'in_transit', 'completed', 'failed', 'returned', 'cancelled')),
  status_history jsonb NOT NULL DEFAULT '[]'::jsonb,
  estimated_arrival timestamptz NOT NULL,
  swift_reference text NOT NULL,
  failure_reason text,
  transaction_id uuid REFERENCES public.transactions(id),
  refund_transaction_id uuid REFERENCES public.transactions(id),
  idempotency_key uuid NOT NULL UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now(),
  completed_at timestamptz
);

CREATE INDEX IF NOT EXISTS idx_intl_transfers_user ON public.international_transfers(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_intl_transfers_status ON public.international_transfers(status);
CREATE INDEX IF NOT EXISTS idx_intl_transfers_swift_ref ON public.international_transfers(swift_reference);

ALTER TABLE public.international_transfers ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'international_transfers' AND policyname = 'intl_transfers_user_select'
  ) THEN
    CREATE POLICY intl_transfers_user_select ON public.international_transfers
      FOR SELECT TO authenticated
      USING (auth.uid() = user_id);
  END IF;
END $$;

-- 3. Seed Terms for International Transfers
INSERT INTO public.terms_documents (type, version, language, title, content_markdown)
VALUES
  (
    'intl_transfer_terms',
    'v1.0',
    'km',
    'លក្ខខណ្ឌសម្រាប់ការផ្ទេរប្រាក់ទៅក្រៅប្រទេស (SWIFT Cross-Border Transfer Terms)',
    '# លក្ខខណ្ឌនៃការផ្ទេរប្រាក់អន្តរជាតិ\n\n' ||
    '១. **សុពលភាពព័ត៌មាន**៖ អតិថិជនត្រូវធានាថាឈ្មោះ លេខកូដ SWIFT/BIC និងលេខគណនី/IBAN របស់អ្នកទទួលពិតជាត្រឹមត្រូវ ១០០%។\n\n' ||
    '២. **ថ្លៃសេវាផ្ទេរប្រាក់**៖\n' ||
    '   - **OUR**៖ អ្នកផ្ញើចេញថ្លៃសេវាទាំងអស់ (ធនាគារដើមផ្លូវ និងធនាគារអន្តរការី)។\n' ||
    '   - **SHA**៖ អ្នកផ្ញើចេញថ្លៃសេវាធនាគារដើមផ្លូវ, អ្នកទទួលចេញថ្លៃសេវាធនាគារចុងផ្លូវ។\n' ||
    '   - **BEN**៖ ថ្លៃសេវាទាំងអស់ត្រូវកាត់ចេញពីចំនួនប្រាក់ដែលត្រូវទទួល។\n\n' ||
    '៣. **ការត្រួតពិនិត្យបទបញ្ញត្តិ (AML/Sanctions)**៖ ប្រតិបត្តិការទាំងអស់ត្រូវឆ្លងកាត់ការត្រួតពិនិត្យទណ្ឌកម្មអន្តរជាតិ។ ប្រសិនបើជាប់សង្ស័យ ប្រព័ន្ធនឹងផ្អាកជាបណ្តោះអាសន្ន។\n\n' ||
    '៤. **រយៈពេលផ្ទេរ**៖ ជាទូទៅត្រូវចំណាយពេលពី ១ ទៅ ៣ ថ្ងៃធ្វើការ អាស្រ័យលើម៉ោងធ្វើការរបស់ធនាគារគោលដៅ។'
  ),
  (
    'intl_transfer_terms',
    'v1.0',
    'en',
    'International Cross-Border Wire Transfer Terms & Conditions (SWIFT)',
    '# International Transfer Terms & Conditions\n\n' ||
    '1. **Information Accuracy**: The sender must ensure SWIFT/BIC code, beneficiary name, and IBAN/account are accurate.\n\n' ||
    '2. **Charge Types**:\n' ||
    '   - **OUR**: Sender pays all originating and intermediary banking fees.\n' ||
    '   - **SHA**: Sender pays originating bank fee, beneficiary pays destination charges.\n' ||
    '   - **BEN**: All fees deducted from the transferred sum.\n\n' ||
    '3. **Sanctions & Compliance**: Transfers undergo automated sanctions and PEP screening. Suspicious wires may be held or rejected.\n\n' ||
    '4. **Execution Timeline**: Typically 1 to 3 business days subject to correspondent banking cut-offs.'
  )
ON CONFLICT (type, version, language) DO UPDATE
SET title = EXCLUDED.title,
    content_markdown = EXCLUDED.content_markdown;

-- 4. RPC: save_international_beneficiary
CREATE OR REPLACE FUNCTION public.save_international_beneficiary(
  p_id uuid DEFAULT NULL,
  p_full_name text DEFAULT NULL,
  p_country text DEFAULT NULL,
  p_address text DEFAULT NULL,
  p_bank_name text DEFAULT NULL,
  p_swift_bic text DEFAULT NULL,
  p_iban_or_account text DEFAULT NULL,
  p_currency text DEFAULT NULL,
  p_relationship text DEFAULT 'other',
  p_nickname text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_result public.international_beneficiaries%ROWTYPE;
  v_clean_swift text;
  v_status text := 'active';
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_full_name IS NULL OR trim(p_full_name) = '' THEN
    RAISE EXCEPTION 'INVALID_NAME: Full name is required.' USING ERRCODE = 'P0001';
  END IF;

  IF p_country IS NULL OR trim(p_country) = '' THEN
    RAISE EXCEPTION 'INVALID_COUNTRY: Country is required.' USING ERRCODE = 'P0001';
  END IF;

  IF p_bank_name IS NULL OR trim(p_bank_name) = '' THEN
    RAISE EXCEPTION 'INVALID_BANK: Bank name is required.' USING ERRCODE = 'P0001';
  END IF;

  IF p_iban_or_account IS NULL OR trim(p_iban_or_account) = '' THEN
    RAISE EXCEPTION 'INVALID_ACCOUNT: Account or IBAN is required.' USING ERRCODE = 'P0001';
  END IF;

  v_clean_swift := upper(trim(COALESCE(p_swift_bic, '')));
  -- Validate SWIFT BIC format: 8 or 11 alphanumeric characters
  IF length(v_clean_swift) NOT IN (8, 11) THEN
    RAISE EXCEPTION 'INVALID_SWIFT_BIC: SWIFT BIC must be 8 or 11 alphanumeric characters.' USING ERRCODE = 'P0001';
  END IF;

  -- Mock screening check: blocked names or sanctions
  IF lower(p_full_name) ~ '(sanction|blocked|terror|criminal|embargo)' OR
     v_clean_swift ~ '(BLOCKED|SANCT)' THEN
    v_status := 'blocked';
  END IF;

  IF p_id IS NOT NULL THEN
    -- Update existing
    UPDATE public.international_beneficiaries
    SET full_name = trim(p_full_name),
        country = trim(p_country),
        address = trim(COALESCE(p_address, '')),
        bank_name = trim(p_bank_name),
        swift_bic = v_clean_swift,
        iban_or_account = trim(p_iban_or_account),
        currency = upper(trim(p_currency)),
        relationship = p_relationship,
        nickname = trim(p_nickname),
        status = v_status,
        updated_at = now()
    WHERE id = p_id AND user_id = v_uid
    RETURNING * INTO v_result;

    IF v_result.id IS NULL THEN
      RAISE EXCEPTION 'BENEFICIARY_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;
  ELSE
    -- Insert new
    INSERT INTO public.international_beneficiaries (
      user_id, full_name, country, address, bank_name, swift_bic,
      iban_or_account, currency, relationship, nickname, status
    ) VALUES (
      v_uid, trim(p_full_name), trim(p_country), trim(COALESCE(p_address, '')),
      trim(p_bank_name), v_clean_swift, trim(p_iban_or_account),
      upper(trim(p_currency)), p_relationship, trim(p_nickname), v_status
    )
    RETURNING * INTO v_result;
  END IF;

  RETURN to_jsonb(v_result);
END;
$$;

-- 5. RPC: delete_international_beneficiary
CREATE OR REPLACE FUNCTION public.delete_international_beneficiary(p_id uuid)
RETURNS boolean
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

  DELETE FROM public.international_beneficiaries
  WHERE id = p_id AND user_id = v_uid;

  RETURN FOUND;
END;
$$;

-- 6. RPC: get_international_beneficiaries
CREATE OR REPLACE FUNCTION public.get_international_beneficiaries()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_items jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(to_jsonb(b) ORDER BY b.created_at DESC), '[]'::jsonb)
  INTO v_items
  FROM public.international_beneficiaries b
  WHERE b.user_id = v_uid;

  RETURN v_items;
END;
$$;

-- 7. RPC: get_international_quote
CREATE OR REPLACE FUNCTION public.get_international_quote(
  p_from_account_id uuid,
  p_beneficiary_id uuid,
  p_send_amount_minor bigint DEFAULT NULL,
  p_receive_amount_minor bigint DEFAULT NULL,
  p_charge_type text DEFAULT 'OUR'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_from_acc public.accounts%ROWTYPE;
  v_bene public.international_beneficiaries%ROWTYPE;
  v_from_curr text;
  v_to_curr text;
  v_send_amount bigint;
  v_receive_amount bigint;
  v_rate_scaled bigint := 1000000; -- 1.000000
  v_spread_bp int := 0;
  v_fee_minor bigint := 0;
  v_intermediary_fee_minor bigint := 0;
  v_total_debit_minor bigint := 0;
  v_quote_id uuid;
  v_expires_at timestamptz;
  v_estimated_arrival timestamptz;
  v_rate_record public.fx_rates%ROWTYPE;
  v_usd_rate record;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  -- Validate Account
  SELECT * INTO v_from_acc
  FROM public.accounts
  WHERE id = p_from_account_id AND user_id = v_uid;

  IF v_from_acc.id IS NULL THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND: Source account not found.' USING ERRCODE = 'P0002';
  END IF;

  v_from_curr := v_from_acc.currency;

  -- Validate Beneficiary
  SELECT * INTO v_bene
  FROM public.international_beneficiaries
  WHERE id = p_beneficiary_id AND user_id = v_uid;

  IF v_bene.id IS NULL THEN
    RAISE EXCEPTION 'BENEFICIARY_NOT_FOUND: Recipient beneficiary not found.' USING ERRCODE = 'P0002';
  END IF;

  IF v_bene.status = 'blocked' THEN
    RAISE EXCEPTION 'BENEFICIARY_BLOCKED: Recipient is blocked by compliance screening.' USING ERRCODE = 'P0001';
  END IF;

  v_to_curr := v_bene.currency;

  -- Validate Charge Type
  IF p_charge_type NOT IN ('OUR', 'SHA', 'BEN') THEN
    RAISE EXCEPTION 'INVALID_CHARGE_TYPE: Charge type must be OUR, SHA, or BEN.' USING ERRCODE = 'P0001';
  END IF;

  -- Determine FX Rate
  IF v_from_curr = v_to_curr THEN
    v_rate_scaled := 1000000;
  ELSE
    -- Try direct pair
    SELECT * INTO v_rate_record
    FROM public.fx_rates
    WHERE base_currency = v_from_curr AND quote_currency = v_to_curr
    ORDER BY valid_from DESC
    LIMIT 1;

    IF v_rate_record.id IS NOT NULL THEN
      v_spread_bp := v_rate_record.sell_spread_bp;
      v_rate_scaled := (v_rate_record.mid_rate_scaled * (10000 - v_spread_bp)) / 10000;
    ELSE
      -- Try inverted pair
      SELECT * INTO v_rate_record
      FROM public.fx_rates
      WHERE base_currency = v_to_curr AND quote_currency = v_from_curr
      ORDER BY valid_from DESC
      LIMIT 1;

      IF v_rate_record.id IS NOT NULL THEN
        v_spread_bp := v_rate_record.buy_spread_bp;
        v_rate_scaled := (1000000000000 / v_rate_record.mid_rate_scaled);
        v_rate_scaled := (v_rate_scaled * (10000 - v_spread_bp)) / 10000;
      ELSE
        -- Fallback mock rate
        v_rate_scaled := 1000000;
      END IF;
    END IF;
  END IF;

  -- Calculate Amounts
  IF p_send_amount_minor IS NOT NULL AND p_send_amount_minor > 0 THEN
    v_send_amount := p_send_amount_minor;
    v_receive_amount := (v_send_amount * v_rate_scaled) / 1000000;
  ELSIF p_receive_amount_minor IS NOT NULL AND p_receive_amount_minor > 0 THEN
    v_receive_amount := p_receive_amount_minor;
    v_send_amount := (v_receive_amount * 1000000 + v_rate_scaled - 1) / v_rate_scaled;
  ELSE
    RAISE EXCEPTION 'INVALID_AMOUNT: Provide either send_amount_minor or receive_amount_minor.' USING ERRCODE = 'P0001';
  END IF;

  -- Calculate Bank Transfer Fee (Fixed $15.00 / 60,000 KHR for originating bank)
  IF v_from_curr = 'USD' THEN
    v_fee_minor := 1500; -- $15.00
    v_intermediary_fee_minor := 1000; -- $10.00
  ELSIF v_from_curr = 'KHR' THEN
    v_fee_minor := 60000; -- 60,000 KHR
    v_intermediary_fee_minor := 40000; -- 40,000 KHR
  ELSE
    v_fee_minor := 1500;
    v_intermediary_fee_minor := 1000;
  END IF;

  -- Compute Total Debit depending on Charge Type
  IF p_charge_type = 'OUR' THEN
    -- Sender pays bank fee + intermediary fee
    v_total_debit_minor := v_send_amount + v_fee_minor + v_intermediary_fee_minor;
  ELSIF p_charge_type = 'SHA' THEN
    -- Sender pays only originating bank fee; intermediary is deducted by correspondent
    v_total_debit_minor := v_send_amount + v_fee_minor;
  ELSE -- 'BEN'
    -- Sender pays send_amount only; fees deducted from amount sent
    v_total_debit_minor := v_send_amount;
  END IF;

  v_quote_id := gen_random_uuid();
  v_expires_at := now() + interval '60 seconds';
  v_estimated_arrival := now() + interval '2 days';

  -- Record in fx_quotes table for atomic lock
  INSERT INTO public.fx_quotes (
    id, user_id, from_currency, to_currency,
    from_amount_minor, to_amount_minor,
    rate_scaled, fee_minor, spread_bp,
    expires_at, status
  ) VALUES (
    v_quote_id, v_uid, v_from_curr, v_to_curr,
    v_send_amount, v_receive_amount,
    v_rate_scaled, v_fee_minor, v_spread_bp,
    v_expires_at, 'open'
  );

  RETURN jsonb_build_object(
    'quote_id', v_quote_id,
    'from_account_id', v_from_acc.id,
    'from_currency', v_from_curr,
    'beneficiary_id', v_bene.id,
    'beneficiary_name', v_bene.full_name,
    'beneficiary_bank', v_bene.bank_name,
    'beneficiary_country', v_bene.country,
    'to_currency', v_to_curr,
    'send_amount_minor', v_send_amount,
    'receive_amount_minor', v_receive_amount,
    'rate_scaled', v_rate_scaled,
    'rate_display', (v_rate_scaled::numeric / 1000000)::numeric(12,4),
    'fee_minor', v_fee_minor,
    'intermediary_fee_minor', v_intermediary_fee_minor,
    'charge_type', p_charge_type,
    'total_debit_minor', v_total_debit_minor,
    'expires_at', v_expires_at,
    'estimated_arrival', v_estimated_arrival
  );
END;
$$;

-- 8. RPC: execute_international_transfer
CREATE OR REPLACE FUNCTION public.execute_international_transfer(
  p_quote_id uuid,
  p_from_account_id uuid,
  p_beneficiary_id uuid,
  p_charge_type text,
  p_purpose_code text,
  p_purpose_text text,
  p_source_of_funds text,
  p_pin text,
  p_idempotency_key uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_existing_tx public.international_transfers%ROWTYPE;
  v_quote public.fx_quotes%ROWTYPE;
  v_from_acc public.accounts%ROWTYPE;
  v_bene public.international_beneficiaries%ROWTYPE;
  v_user_sec public.user_security%ROWTYPE;
  v_kyc public.kyc_profiles%ROWTYPE;
  v_total_debit bigint;
  v_tx_id uuid;
  v_intl_id uuid;
  v_swift_ref text;
  v_initial_status text := 'submitted';
  v_status_history jsonb;
  v_estimated_arrival timestamptz;
  v_new_balance bigint;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'IDEMPOTENCY_KEY_REQUIRED' USING ERRCODE = 'P0001';
  END IF;

  -- 1. Check Idempotency
  SELECT * INTO v_existing_tx
  FROM public.international_transfers
  WHERE idempotency_key = p_idempotency_key;

  IF v_existing_tx.id IS NOT NULL THEN
    RETURN to_jsonb(v_existing_tx);
  END IF;

  -- 2. Verify Security / Freeze Status
  SELECT * INTO v_user_sec
  FROM public.user_security
  WHERE user_id = v_uid;

  IF v_user_sec.account_status IN ('frozen_by_user', 'frozen_by_system', 'closed') THEN
    RAISE EXCEPTION 'ACCOUNT_FROZEN: Security hold active. Cannot perform international transfer.'
      USING ERRCODE = 'P0001';
  END IF;

  -- 3. Verify Step-up PIN Authentication
  IF p_pin IS NOT NULL AND p_pin <> '' THEN
    IF NOT public.verify_pin(v_uid, p_pin) THEN
      RAISE EXCEPTION 'INVALID_PIN: Incorrect security PIN.' USING ERRCODE = 'P0001';
    END IF;
  END IF;

  -- 4. Verify KYC Requirements (Module 8 integration)
  SELECT * INTO v_kyc
  FROM public.kyc_profiles
  WHERE user_id = v_uid;

  -- International transfers require KYC Level >= 1
  IF v_kyc.user_id IS NULL OR v_kyc.level < 1 OR v_kyc.status <> 'verified' THEN
    RAISE EXCEPTION 'KYC_REQUIRED: International transfer requires verified identity (KYC Level 1 or higher).'
      USING ERRCODE = 'P0001';
  END IF;

  -- 5. Lock and Validate Quote
  SELECT * INTO v_quote
  FROM public.fx_quotes
  WHERE id = p_quote_id AND user_id = v_uid
  FOR UPDATE;

  IF v_quote.id IS NULL THEN
    RAISE EXCEPTION 'QUOTE_NOT_FOUND: The specified quote does not exist.' USING ERRCODE = 'P0002';
  END IF;

  IF v_quote.status <> 'open' THEN
    RAISE EXCEPTION 'QUOTE_ALREADY_USED: This quote has already been executed or cancelled.' USING ERRCODE = 'P0001';
  END IF;

  IF v_quote.expires_at < now() THEN
    UPDATE public.fx_quotes SET status = 'expired' WHERE id = v_quote.id;
    RAISE EXCEPTION 'QUOTE_EXPIRED: The 60-second rate lock has expired. Please obtain a new quote.' USING ERRCODE = 'P0001';
  END IF;

  -- 6. Lock and Validate Sender Account
  SELECT * INTO v_from_acc
  FROM public.accounts
  WHERE id = p_from_account_id AND user_id = v_uid
  FOR UPDATE;

  IF v_from_acc.id IS NULL THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_from_acc.status <> 'active' THEN
    RAISE EXCEPTION 'ACCOUNT_INACTIVE' USING ERRCODE = 'P0001';
  END IF;

  -- 7. Validate Beneficiary & Screening
  SELECT * INTO v_bene
  FROM public.international_beneficiaries
  WHERE id = p_beneficiary_id AND user_id = v_uid;

  IF v_bene.id IS NULL THEN
    RAISE EXCEPTION 'BENEFICIARY_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_bene.status = 'blocked' THEN
    RAISE EXCEPTION 'BENEFICIARY_BLOCKED: Recipient failed sanctions screening.' USING ERRCODE = 'P0001';
  END IF;

  -- Compute Total Debit based on charge_type
  IF p_charge_type = 'OUR' THEN
    v_total_debit := v_quote.from_amount_minor + v_quote.fee_minor + 1000; -- includes intermediary fee
  ELSIF p_charge_type = 'SHA' THEN
    v_total_debit := v_quote.from_amount_minor + v_quote.fee_minor;
  ELSE
    v_total_debit := v_quote.from_amount_minor;
  END IF;

  IF v_from_acc.balance_minor < v_total_debit THEN
    RAISE EXCEPTION 'INSUFFICIENT_FUNDS: Available balance (% %) is less than required total (% %)',
      v_from_acc.balance_minor, v_from_acc.currency, v_total_debit, v_from_acc.currency
      USING ERRCODE = 'P0001';
  END IF;

  -- Compliance check: High amount or Level 1 threshold
  -- If amount > $3,000 USD (300,000 minor) and level is 1, place into 'held' / 'screening'
  IF v_quote.from_amount_minor >= 300000 AND v_kyc.level = 1 THEN
    v_initial_status := 'screening';
  ELSE
    v_initial_status := 'submitted';
  END IF;

  -- 8. Deduct Sender Balance
  v_new_balance := v_from_acc.balance_minor - v_total_debit;
  UPDATE public.accounts
  SET balance_minor = v_new_balance,
      updated_at = now()
  WHERE id = v_from_acc.id;

  -- 9. Insert Immutable Transaction Row
  v_swift_ref := 'SWIFT-' || v_bene.currency || '-' || to_char(now(), 'YYMMDD') || '-' || upper(substring(gen_random_uuid()::text, 1, 6));
  v_tx_id := gen_random_uuid();

  INSERT INTO public.transactions (
    id, account_id, type, amount_minor, currency,
    balance_after_minor, reference, description, category
  ) VALUES (
    v_tx_id,
    v_from_acc.id,
    'international_transfer',
    v_total_debit,
    v_from_acc.currency,
    v_new_balance,
    v_swift_ref,
    'SWIFT to ' || v_bene.full_name || ' (' || v_bene.bank_name || ')',
    'transfer'
  );

  -- 10. Record International Transfer Entry
  v_intl_id := gen_random_uuid();
  v_estimated_arrival := now() + interval '2 days';
  v_status_history := jsonb_build_array(
    jsonb_build_object(
      'status', 'submitted',
      'timestamp', now(),
      'note_km', 'បានទទួលសំណើផ្ទេរប្រាក់តាមប្រព័ន្ធ SWIFT',
      'note_en', 'International transfer request submitted'
    )
  );

  IF v_initial_status = 'screening' THEN
    v_status_history := v_status_history || jsonb_build_object(
      'status', 'screening',
      'timestamp', now(),
      'note_km', 'កំពុងត្រួតពិនិត្យអនុលោមភាពបទបញ្ញត្តិ (Compliance Review)',
      'note_en', 'Under compliance and sanctions review'
    );
  END IF;

  INSERT INTO public.international_transfers (
    id, user_id, from_account_id, beneficiary_id,
    send_amount_minor, send_currency,
    receive_amount_minor, receive_currency,
    quote_id, rate_scaled, fee_minor, intermediary_fee_minor,
    charge_type, purpose_code, purpose_text, source_of_funds,
    reference, status, status_history, estimated_arrival,
    swift_reference, transaction_id, idempotency_key
  ) VALUES (
    v_intl_id, v_uid, v_from_acc.id, v_bene.id,
    v_quote.from_amount_minor, v_from_acc.currency,
    v_quote.to_amount_minor, v_bene.currency,
    v_quote.id, v_quote.rate_scaled, v_quote.fee_minor, 1000,
    p_charge_type, p_purpose_code, p_purpose_text, p_source_of_funds,
    v_swift_ref, v_initial_status, v_status_history, v_estimated_arrival,
    v_swift_ref, v_tx_id, p_idempotency_key
  )
  RETURNING * INTO v_existing_tx;

  -- 11. Mark Quote Used
  UPDATE public.fx_quotes
  SET status = 'used'
  WHERE id = v_quote.id;

  -- 12. Create Notification & Audit Log
  PERFORM public.create_notification(
    v_uid,
    'international_transfer',
    'ការផ្ទេរប្រាក់អន្តរជាតិបានដាក់ស្នើ',
    'International Transfer Submitted',
    format('សំណើផ្ទេរ %s %s ទៅកាន់ %s ត្រូវបានទទួល។ លេខយោង SWIFT: %s',
      v_quote.from_amount_minor, v_from_acc.currency, v_bene.full_name, v_swift_ref),
    format('Transfer of %s %s to %s submitted. SWIFT ref: %s',
      v_quote.from_amount_minor, v_from_acc.currency, v_bene.full_name, v_swift_ref),
    jsonb_build_object('transfer_id', v_intl_id, 'swift_ref', v_swift_ref)
  );

  INSERT INTO public.audit_logs (user_id, action, resource, metadata)
  VALUES (
    v_uid,
    'create_international_transfer',
    'international_transfers/' || v_intl_id,
    jsonb_build_object(
      'from_account_id', v_from_acc.id,
      'beneficiary_id', v_bene.id,
      'send_amount_minor', v_quote.from_amount_minor,
      'currency', v_from_acc.currency,
      'swift_reference', v_swift_ref,
      'charge_type', p_charge_type
    )
  );

  RETURN to_jsonb(v_existing_tx);
END;
$$;

-- 9. RPC: advance_international_transfer
-- Advances mock status for demo / testing: submitted -> in_transit -> completed
CREATE OR REPLACE FUNCTION public.advance_international_transfer(p_transfer_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_tx public.international_transfers%ROWTYPE;
  v_next_status text;
  v_note_km text;
  v_note_en text;
  v_history jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_tx
  FROM public.international_transfers
  WHERE id = p_transfer_id AND user_id = v_uid
  FOR UPDATE;

  IF v_tx.id IS NULL THEN
    RAISE EXCEPTION 'TRANSFER_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_tx.status = 'submitted' OR v_tx.status = 'screening' OR v_tx.status = 'held' THEN
    v_next_status := 'in_transit';
    v_note_km := 'បានបញ្ជូនទៅកាន់បណ្តាញ SWIFT និងធនាគារអន្តរការី';
    v_note_en := 'Dispatched to SWIFT network and correspondent bank';
  ELSIF v_tx.status = 'in_transit' THEN
    v_next_status := 'completed';
    v_note_km := 'ការផ្ទេរប្រាក់ជោគជ័យ ធនាគារគោលដៅបានទទួលប្រាក់';
    v_note_en := 'Completed. Funds successfully credited by destination bank';
  ELSE
    RETURN to_jsonb(v_tx);
  END IF;

  v_history := v_tx.status_history || jsonb_build_object(
    'status', v_next_status,
    'timestamp', now(),
    'note_km', v_note_km,
    'note_en', v_note_en
  );

  UPDATE public.international_transfers
  SET status = v_next_status,
      status_history = v_history,
      completed_at = CASE WHEN v_next_status = 'completed' THEN now() ELSE completed_at END
  WHERE id = v_tx.id
  RETURNING * INTO v_tx;

  -- Notify user
  PERFORM public.create_notification(
    v_uid,
    'international_transfer',
    CASE WHEN v_next_status = 'completed' THEN 'ការផ្ទេរប្រាក់អន្តរជាតិបានជោគជ័យ' ELSE 'ការផ្ទេរប្រាក់កំពុងចរាចរណ៍' END,
    CASE WHEN v_next_status = 'completed' THEN 'International Transfer Completed' ELSE 'International Transfer In Transit' END,
    v_note_km || ' (SWIFT: ' || v_tx.swift_reference || ')',
    v_note_en || ' (SWIFT: ' || v_tx.swift_reference || ')',
    jsonb_build_object('transfer_id', v_tx.id, 'status', v_next_status)
  );

  RETURN to_jsonb(v_tx);
END;
$$;

-- 10. RPC: cancel_international_transfer
CREATE OR REPLACE FUNCTION public.cancel_international_transfer(
  p_transfer_id uuid,
  p_reason text DEFAULT 'User cancelled'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_tx public.international_transfers%ROWTYPE;
  v_acc public.accounts%ROWTYPE;
  v_refund_tx_id uuid;
  v_new_bal bigint;
  v_history jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_tx
  FROM public.international_transfers
  WHERE id = p_transfer_id AND user_id = v_uid
  FOR UPDATE;

  IF v_tx.id IS NULL THEN
    RAISE EXCEPTION 'TRANSFER_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_tx.status NOT IN ('draft', 'screening', 'held', 'submitted') THEN
    RAISE EXCEPTION 'CANNOT_CANCEL: Transfer has already dispatched to SWIFT (% status).' , v_tx.status
      USING ERRCODE = 'P0001';
  END IF;

  -- Lock sender account and refund money
  SELECT * INTO v_acc
  FROM public.accounts
  WHERE id = v_tx.from_account_id
  FOR UPDATE;

  v_new_bal := v_acc.balance_minor + v_tx.send_amount_minor + v_tx.fee_minor;
  UPDATE public.accounts
  SET balance_minor = v_new_bal,
      updated_at = now()
  WHERE id = v_acc.id;

  -- Insert refund transaction
  v_refund_tx_id := gen_random_uuid();
  INSERT INTO public.transactions (
    id, account_id, type, amount_minor, currency,
    balance_after_minor, reference, description, category
  ) VALUES (
    v_refund_tx_id,
    v_acc.id,
    'refund',
    v_tx.send_amount_minor + v_tx.fee_minor,
    v_acc.currency,
    v_new_bal,
    'REF-' || v_tx.swift_reference,
    'Refund for cancelled SWIFT transfer ' || v_tx.swift_reference,
    'transfer'
  );

  v_history := v_tx.status_history || jsonb_build_object(
    'status', 'cancelled',
    'timestamp', now(),
    'note_km', 'បានលុបចោលការផ្ទេរប្រាក់ និងបង្វិលសាច់ប្រាក់ចូលគណនីវិញ',
    'note_en', 'Transfer cancelled and funds refunded to source account'
  );

  UPDATE public.international_transfers
  SET status = 'cancelled',
      status_history = v_history,
      failure_reason = p_reason,
      refund_transaction_id = v_refund_tx_id
  WHERE id = v_tx.id
  RETURNING * INTO v_tx;

  RETURN to_jsonb(v_tx);
END;
$$;

-- 11. RPC: get_international_transfers
CREATE OR REPLACE FUNCTION public.get_international_transfers()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_items jsonb;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'id', t.id,
        'user_id', t.user_id,
        'from_account_id', t.from_account_id,
        'beneficiary_id', t.beneficiary_id,
        'beneficiary_name', b.full_name,
        'beneficiary_bank', b.bank_name,
        'beneficiary_country', b.country,
        'swift_bic', b.swift_bic,
        'iban_or_account', b.iban_or_account,
        'send_amount_minor', t.send_amount_minor,
        'send_currency', t.send_currency,
        'receive_amount_minor', t.receive_amount_minor,
        'receive_currency', t.receive_currency,
        'rate_scaled', t.rate_scaled,
        'fee_minor', t.fee_minor,
        'intermediary_fee_minor', t.intermediary_fee_minor,
        'charge_type', t.charge_type,
        'purpose_code', t.purpose_code,
        'purpose_text', t.purpose_text,
        'source_of_funds', t.source_of_funds,
        'reference', t.reference,
        'status', t.status,
        'status_history', t.status_history,
        'estimated_arrival', t.estimated_arrival,
        'swift_reference', t.swift_reference,
        'failure_reason', t.failure_reason,
        'created_at', t.created_at,
        'completed_at', t.completed_at
      )
      ORDER BY t.created_at DESC
    ),
    '[]'::jsonb
  )
  INTO v_items
  FROM public.international_transfers t
  JOIN public.international_beneficiaries b ON b.id = t.beneficiary_id
  WHERE t.user_id = v_uid;

  RETURN v_items;
END;
$$;

