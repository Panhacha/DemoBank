-- 00028_module9_phase3_account_opening.sql
-- Module 9: Digital Services - Phase 3: Digital Account Opening Applications & Terms
-- Tables: terms_documents, account_opening_applications
-- RPCs: get_terms_document, submit_account_opening_application, get_account_applications, admin_review_account_application

-- 1. Terms Documents Table
CREATE TABLE IF NOT EXISTS public.terms_documents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  type text NOT NULL CHECK (type IN ('account_terms', 'privacy', 'fx_terms', 'intl_transfer_terms')),
  version text NOT NULL,
  language text NOT NULL DEFAULT 'km' CHECK (language IN ('km', 'en')),
  title text NOT NULL,
  content_markdown text NOT NULL,
  storage_path text,
  effective_from timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(type, version, language)
);

ALTER TABLE public.terms_documents ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'terms_documents' AND policyname = 'terms_documents_public_select'
  ) THEN
    CREATE POLICY terms_documents_public_select ON public.terms_documents
      FOR SELECT TO authenticated, anon
      USING (true);
  END IF;
END $$;

-- Seed Default Terms Documents
INSERT INTO public.terms_documents (type, version, language, title, content_markdown)
VALUES
  (
    'account_terms',
    'v1.0',
    'km',
    'លក្ខខណ្ឌទូទៅសម្រាប់ការបើក និងប្រើប្រាស់គណនីធនាគារឌីជីថល',
    '# លក្ខខណ្ឌទូទៅនៃគណនីធនាគារ (General Terms & Conditions)\n\n' ||
    '១. **ការបើកគណនី**៖ អតិថិជនត្រូវផ្តល់ព័ត៌មានពិតប្រាកដ និងមានសុពលភាពស្របតាមច្បាប់ស្ដីពីការប្រឆាំងការលាងលុយកខ្វក់ (AML/CFT)។\n\n' ||
    '២. **ការរក្សាសុវត្ថិភាព**៖ អតិថិជនត្រូវរក្សាការសម្ងាត់នៃលេខកូដសម្ងាត់ (PIN), លេខសម្ងាត់គណនី និងមិនត្រូវចែករំលែក OTP ជាមួយជនណាម្នាក់ឡើយ។\n\n' ||
    '៣. **សមតុល្យ និងប្រតិបត្តិការ**៖ រាល់ប្រតិបត្តិការទាំងអស់នឹងត្រូវកត់ត្រាជាអចិន្ត្រៃយ៍ក្នុងប្រព័ន្ធធនាគារ។ ធនាគាររក្សាសិទ្ធិក្នុងការផ្អាកគណនីប្រសិនបើមានសកម្មភាពគួរឱ្យសង្ស័យ។\n\n' ||
    '៤. **ការការពារទិន្នន័យ**៖ ព័ត៌មានផ្ទាល់ខ្លួនរបស់អតិថិជនត្រូវបានរក្សាទុកដោយសុវត្ថិភាពខ្ពស់បំផុត។'
  ),
  (
    'account_terms',
    'v1.0',
    'en',
    'General Terms & Conditions for Digital Bank Accounts',
    '# General Terms & Conditions\n\n' ||
    '1. **Account Opening**: Customers must provide authentic and verified information in compliance with AML/CFT regulations.\n\n' ||
    '2. **Security**: Customers are responsible for safeguarding their PIN, credentials, and must never share one-time passcodes (OTP).\n\n' ||
    '3. **Balances & Transactions**: All entries are immutable. The bank reserves the right to freeze accounts upon suspicious fraud detection.\n\n' ||
    '4. **Privacy**: Personal data is protected in accordance with international banking data protection standards.'
  )
ON CONFLICT (type, version, language) DO UPDATE
SET title = EXCLUDED.title,
    content_markdown = EXCLUDED.content_markdown;

-- 2. Account Opening Applications Table
CREATE TABLE IF NOT EXISTS public.account_opening_applications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  product_type text NOT NULL CHECK (product_type IN ('current', 'savings', 'fixed_deposit')),
  currency text NOT NULL REFERENCES public.currencies(code),
  purpose text NOT NULL CHECK (purpose IN ('salary', 'savings', 'business', 'travel', 'investment', 'daily_expenses')),
  expected_monthly_volume_band text NOT NULL CHECK (expected_monthly_volume_band IN ('under_1k', '1k_to_5k', '5k_to_20k', 'over_20k')),
  source_of_funds text NOT NULL CHECK (source_of_funds IN ('salary', 'business_revenue', 'savings', 'family_support', 'investment_returns', 'other')),
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'submitted', 'auto_approved', 'pending_review', 'approved', 'rejected', 'cancelled')),
  kyc_level_required smallint NOT NULL DEFAULT 1,
  kyc_level_at_submit smallint NOT NULL DEFAULT 0,
  terms_version_accepted text NOT NULL DEFAULT 'v1.0',
  terms_accepted_at timestamptz,
  signature_hash text,
  reviewed_by uuid REFERENCES public.profiles(id),
  decision_reason text,
  resulting_account_id uuid REFERENCES public.accounts(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_acc_opening_user ON public.account_opening_applications(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_acc_opening_status ON public.account_opening_applications(status);

ALTER TABLE public.account_opening_applications ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'account_opening_applications' AND policyname = 'acc_opening_user_select'
  ) THEN
    CREATE POLICY acc_opening_user_select ON public.account_opening_applications
      FOR SELECT TO authenticated
      USING (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'account_opening_applications' AND policyname = 'acc_opening_user_insert'
  ) THEN
    CREATE POLICY acc_opening_user_insert ON public.account_opening_applications
      FOR INSERT TO authenticated
      WITH CHECK (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'account_opening_applications' AND policyname = 'acc_opening_user_update'
  ) THEN
    CREATE POLICY acc_opening_user_update ON public.account_opening_applications
      FOR UPDATE TO authenticated
      USING (auth.uid() = user_id)
      WITH CHECK (auth.uid() = user_id);
  END IF;
END $$;

-- 3. RPC: get_terms_document
CREATE OR REPLACE FUNCTION public.get_terms_document(
  p_type text DEFAULT 'account_terms',
  p_language text DEFAULT 'km'
)
RETURNS TABLE (
  id uuid,
  type text,
  version text,
  language text,
  title text,
  content_markdown text,
  effective_from timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  RETURN QUERY
  SELECT
    t.id,
    t.type,
    t.version,
    t.language,
    t.title,
    t.content_markdown,
    t.effective_from
  FROM public.terms_documents t
  WHERE t.type = p_type
    AND t.language = p_language
  ORDER BY t.effective_from DESC
  LIMIT 1;
END;
$$;

-- 4. RPC: submit_account_opening_application
CREATE OR REPLACE FUNCTION public.submit_account_opening_application(
  p_product_type text,
  p_currency text,
  p_purpose text,
  p_expected_monthly_volume_band text,
  p_source_of_funds text,
  p_terms_version text DEFAULT 'v1.0',
  p_signature_token text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_kyc_limits jsonb;
  v_kyc_level int := 0;
  v_status text;
  v_app_id uuid;
  v_account_no text;
  v_resulting_account_id uuid := NULL;
  v_account_name text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  -- 1. Verify KYC Level
  v_kyc_limits := public.get_kyc_limits(v_uid);
  v_kyc_level := COALESCE((v_kyc_limits->>'level')::int, 0);

  IF v_kyc_level < 1 THEN
    RAISE EXCEPTION 'KYC_LEVEL_REQUIRED: Digital account opening requires identity verification (KYC Level 1 or 2).'
      USING ERRCODE = 'P0001';
  END IF;

  -- 2. Determine Approval Route:
  -- Level 2: Auto-approved for all standard products
  -- Level 1: Auto-approved for savings in USD/KHR; pending review for Fixed Deposit or foreign currencies
  IF v_kyc_level >= 2 THEN
    v_status := 'auto_approved';
  ELSIF v_kyc_level = 1 THEN
    IF p_product_type = 'savings' AND p_currency IN ('USD', 'KHR') THEN
      v_status := 'auto_approved';
    ELSE
      v_status := 'pending_review';
    END IF;
  ELSE
    v_status := 'pending_review';
  END IF;

  -- 3. If auto-approved, create the account immediately
  IF v_status = 'auto_approved' THEN
    LOOP
      v_account_no := lpad(floor(random() * 900000000 + 100000000)::text, 9, '0');
      EXIT WHEN NOT EXISTS (SELECT 1 FROM public.accounts WHERE account_no = v_account_no);
    END LOOP;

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
      p_product_type,
      'active'
    )
    RETURNING id INTO v_resulting_account_id;
  END IF;

  -- 4. Insert Application Record
  INSERT INTO public.account_opening_applications (
    user_id,
    product_type,
    currency,
    purpose,
    expected_monthly_volume_band,
    source_of_funds,
    status,
    kyc_level_required,
    kyc_level_at_submit,
    terms_version_accepted,
    terms_accepted_at,
    signature_hash,
    resulting_account_id
  )
  VALUES (
    v_uid,
    p_product_type,
    p_currency,
    p_purpose,
    p_expected_monthly_volume_band,
    p_source_of_funds,
    v_status,
    1,
    v_kyc_level,
    p_terms_version,
    now(),
    p_signature_token,
    v_resulting_account_id
  )
  RETURNING id INTO v_app_id;

  -- 5. Audit Log
  INSERT INTO public.audit_logs (user_id, action, details)
  VALUES (
    v_uid,
    'submit_account_opening',
    jsonb_build_object(
      'application_id', v_app_id,
      'product_type', p_product_type,
      'currency', p_currency,
      'status', v_status,
      'kyc_level', v_kyc_level,
      'resulting_account_id', v_resulting_account_id
    )
  );

  -- 6. Notifications
  IF v_status = 'auto_approved' THEN
    PERFORM public.create_notification(
      v_uid,
      'account_activity',
      'គណនី ' || p_product_type || ' (' || p_currency || ') ត្រូវបានបើកជោគជ័យ!',
      'គណនីថ្មីលេខ ' || v_account_no || ' ត្រូវបានអនុម័ត និងបើកដំណើរការរួចរាល់ហើយ។',
      jsonb_build_object(
        'application_id', v_app_id,
        'account_id', v_resulting_account_id,
        'account_no', v_account_no,
        'currency', p_currency
      )
    );
  ELSE
    PERFORM public.create_notification(
      v_uid,
      'security_alert',
      'ពាក្យស្នើសុំបើកគណនីកំពុងត្រួតពិនិត្យ / Application Under Review',
      'ពាក្យស្នើសុំបើកគណនី ' || p_product_type || ' (' || p_currency || ') ត្រូវបានទទួល និងកំពុងស្ថិតក្នុងការត្រួតពិនិត្យ។',
      jsonb_build_object('application_id', v_app_id, 'currency', p_currency)
    );
  END IF;

  RETURN jsonb_build_object(
    'application_id', v_app_id,
    'status', v_status,
    'product_type', p_product_type,
    'currency', p_currency,
    'resulting_account_id', v_resulting_account_id,
    'account_no', v_account_no,
    'created_at', now()
  );
END;
$$;

-- 5. RPC: get_account_applications
CREATE OR REPLACE FUNCTION public.get_account_applications()
RETURNS TABLE (
  id uuid,
  product_type text,
  currency text,
  purpose text,
  expected_monthly_volume_band text,
  source_of_funds text,
  status text,
  kyc_level_at_submit smallint,
  terms_version_accepted text,
  resulting_account_id uuid,
  account_no text,
  created_at timestamptz
)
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

  RETURN QUERY
  SELECT
    a.id,
    a.product_type,
    a.currency,
    a.purpose,
    a.expected_monthly_volume_band,
    a.source_of_funds,
    a.status,
    a.kyc_level_at_submit,
    a.terms_version_accepted,
    a.resulting_account_id,
    acc.account_no,
    a.created_at
  FROM public.account_opening_applications a
  LEFT JOIN public.accounts acc ON acc.id = a.resulting_account_id
  WHERE a.user_id = v_uid
  ORDER BY a.created_at DESC;
END;
$$;

-- 6. RPC: admin_review_account_application
CREATE OR REPLACE FUNCTION public.admin_review_account_application(
  p_application_id uuid,
  p_decision text, -- 'approved' or 'rejected'
  p_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_app public.account_opening_applications%ROWTYPE;
  v_account_no text;
  v_acc_id uuid := NULL;
BEGIN
  SELECT * INTO v_app
  FROM public.account_opening_applications
  WHERE id = p_application_id
  FOR UPDATE;

  IF v_app.id IS NULL THEN
    RAISE EXCEPTION 'APPLICATION_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_app.status NOT IN ('pending_review', 'submitted') THEN
    RAISE EXCEPTION 'INVALID_APPLICATION_STATUS: Application is already %', v_app.status
      USING ERRCODE = 'P0001';
  END IF;

  IF p_decision = 'approved' THEN
    -- Generate Account
    LOOP
      v_account_no := lpad(floor(random() * 900000000 + 100000000)::text, 9, '0');
      EXIT WHEN NOT EXISTS (SELECT 1 FROM public.accounts WHERE account_no = v_account_no);
    END LOOP;

    INSERT INTO public.accounts (
      user_id,
      account_no,
      currency,
      balance,
      type,
      status
    )
    VALUES (
      v_app.user_id,
      v_account_no,
      v_app.currency,
      0.00,
      v_app.product_type,
      'active'
    )
    RETURNING id INTO v_acc_id;

    UPDATE public.account_opening_applications
    SET status = 'approved',
        resulting_account_id = v_acc_id,
        decision_reason = p_reason,
        reviewed_by = auth.uid(),
        updated_at = now()
    WHERE id = p_application_id;

    PERFORM public.create_notification(
      v_app.user_id,
      'account_activity',
      'ពាក្យស្នើសុំបើកគណនីត្រូវបានអនុម័ត! / Application Approved',
      'គណនីលេខ ' || v_account_no || ' (' || v_app.currency || ') ត្រូវបានបើកដំណើរការរួចរាល់ហើយ។',
      jsonb_build_object('account_id', v_acc_id, 'account_no', v_account_no, 'currency', v_app.currency)
    );
  ELSE
    UPDATE public.account_opening_applications
    SET status = 'rejected',
        decision_reason = p_reason,
        reviewed_by = auth.uid(),
        updated_at = now()
    WHERE id = p_application_id;

    PERFORM public.create_notification(
      v_app.user_id,
      'security_alert',
      'ពាក្យស្នើសុំបើកគណនីត្រូវបានបដិសេធ / Application Rejected',
      'មូលហេតុ៖ ' || COALESCE(p_reason, 'មិនស្របតាមលក្ខខណ្ឌតម្រូវរបស់ធនាគារ។'),
      jsonb_build_object('application_id', p_application_id)
    );
  END IF;

  RETURN jsonb_build_object(
    'application_id', p_application_id,
    'status', p_decision,
    'resulting_account_id', v_acc_id,
    'account_no', v_account_no
  );
END;
$$;

