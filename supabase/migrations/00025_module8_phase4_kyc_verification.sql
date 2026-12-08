-- 00025_module8_phase4_kyc_verification.sql
-- Module 8: Security & Identity - Phase 4: KYC Verification & Tiered Limits
-- Tables: kyc_profiles, kyc_documents, kyc_audit
-- Storage bucket: kyc-documents (private with RLS)
-- RPCs: get_kyc_limits, submit_kyc, review_kyc, check_kyc_transfer_limit
-- Updated transfer_internal to enforce tiered KYC transfer limits

-- 1. KYC Profiles Table
CREATE TABLE IF NOT EXISTS public.kyc_profiles (
  user_id uuid PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  level smallint NOT NULL DEFAULT 0 CHECK (level IN (0, 1, 2)),
  status text NOT NULL DEFAULT 'not_started' CHECK (status IN ('not_started', 'in_progress', 'pending_review', 'verified', 'rejected', 'expired')),
  document_type text CHECK (document_type IN ('national_id', 'passport', 'driver_license')),
  full_name_km text,
  full_name_en text,
  date_of_birth date,
  id_number text,
  id_expiry_date date,
  nationality text NOT NULL DEFAULT 'Cambodian',
  address text,
  occupation text,
  source_of_funds text,
  risk_rating text NOT NULL DEFAULT 'low' CHECK (risk_rating IN ('low', 'medium', 'high')),
  liveness_score numeric(4,2) DEFAULT 0.00,
  pep_screening_flag boolean NOT NULL DEFAULT false,
  submitted_at timestamptz,
  reviewed_at timestamptz,
  reviewed_by uuid REFERENCES public.profiles(id),
  rejection_reason text,
  expires_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_kyc_profiles_status ON public.kyc_profiles(status);
CREATE INDEX IF NOT EXISTS idx_kyc_profiles_level ON public.kyc_profiles(level);

ALTER TABLE public.kyc_profiles ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'kyc_profiles' AND policyname = 'kyc_profiles_user_select'
  ) THEN
    CREATE POLICY kyc_profiles_user_select ON public.kyc_profiles
      FOR SELECT TO authenticated
      USING (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'kyc_profiles' AND policyname = 'kyc_profiles_user_update'
  ) THEN
    CREATE POLICY kyc_profiles_user_update ON public.kyc_profiles
      FOR UPDATE TO authenticated
      USING (auth.uid() = user_id)
      WITH CHECK (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'kyc_profiles' AND policyname = 'kyc_profiles_user_insert'
  ) THEN
    CREATE POLICY kyc_profiles_user_insert ON public.kyc_profiles
      FOR INSERT TO authenticated
      WITH CHECK (auth.uid() = user_id);
  END IF;
END $$;

-- 2. KYC Documents Table
CREATE TABLE IF NOT EXISTS public.kyc_documents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  type text NOT NULL CHECK (type IN (
    'national_id_front',
    'national_id_back',
    'passport',
    'driver_license_front',
    'driver_license_back',
    'selfie',
    'liveness_video',
    'proof_of_address'
  )),
  storage_path text NOT NULL,
  file_hash text,
  file_size_bytes bigint,
  status text NOT NULL DEFAULT 'uploaded' CHECK (status IN ('uploaded', 'accepted', 'rejected')),
  ocr_data_encrypted text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_kyc_documents_user ON public.kyc_documents(user_id, created_at DESC);

ALTER TABLE public.kyc_documents ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'kyc_documents' AND policyname = 'kyc_documents_user_select'
  ) THEN
    CREATE POLICY kyc_documents_user_select ON public.kyc_documents
      FOR SELECT TO authenticated
      USING (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'kyc_documents' AND policyname = 'kyc_documents_user_insert'
  ) THEN
    CREATE POLICY kyc_documents_user_insert ON public.kyc_documents
      FOR INSERT TO authenticated
      WITH CHECK (auth.uid() = user_id);
  END IF;
END $$;

-- 3. KYC Audit Trail
CREATE TABLE IF NOT EXISTS public.kyc_audit (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  action text NOT NULL,
  actor text NOT NULL CHECK (actor IN ('user', 'system', 'admin')),
  actor_id uuid REFERENCES public.profiles(id),
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_kyc_audit_user ON public.kyc_audit(user_id, created_at DESC);

ALTER TABLE public.kyc_audit ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'kyc_audit' AND policyname = 'kyc_audit_user_select'
  ) THEN
    CREATE POLICY kyc_audit_user_select ON public.kyc_audit
      FOR SELECT TO authenticated
      USING (auth.uid() = user_id);
  END IF;
END $$;

-- 4. Storage Bucket Setup for kyc-documents (Private)
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'kyc-documents',
  'kyc-documents',
  false,
  5242880, -- 5MB limit
  ARRAY['image/jpeg', 'image/png', 'image/webp']
)
ON CONFLICT (id) DO UPDATE
SET public = false,
    file_size_limit = 5242880,
    allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp'];

-- Storage RLS Policies
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE schemaname = 'storage' AND tablename = 'objects' AND policyname = 'kyc_docs_user_insert'
  ) THEN
    CREATE POLICY kyc_docs_user_insert ON storage.objects
      FOR INSERT TO authenticated
      WITH CHECK (
        bucket_id = 'kyc-documents' AND
        (storage.foldername(name))[1] = 'kyc' AND
        (storage.foldername(name))[2] = auth.uid()::text
      );
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE schemaname = 'storage' AND tablename = 'objects' AND policyname = 'kyc_docs_user_select'
  ) THEN
    CREATE POLICY kyc_docs_user_select ON storage.objects
      FOR SELECT TO authenticated
      USING (
        bucket_id = 'kyc-documents' AND
        (storage.foldername(name))[1] = 'kyc' AND
        (storage.foldername(name))[2] = auth.uid()::text
      );
  END IF;
END $$;

-- 5. RPC: get_kyc_limits(p_user_id)
CREATE OR REPLACE FUNCTION public.get_kyc_limits(p_user_id uuid DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := COALESCE(p_user_id, auth.uid());
  v_kyc public.kyc_profiles%ROWTYPE;
  v_level smallint := 0;
  v_status text := 'not_started';
  v_daily_usd bigint;
  v_per_tx_usd bigint;
  v_daily_khr bigint;
  v_per_tx_khr bigint;
  v_allow_virtual boolean;
  v_allow_physical boolean;
  v_allow_international boolean;
  v_spent_today_usd bigint := 0;
  v_spent_today_khr bigint := 0;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  -- Read KYC profile
  SELECT * INTO v_kyc
  FROM public.kyc_profiles
  WHERE user_id = v_uid;

  IF v_kyc.user_id IS NOT NULL THEN
    v_level := v_kyc.level;
    v_status := v_kyc.status;
  END IF;

  -- Tier configurations (All values in integer minor units)
  -- Level 0: None / unverified (max $100/day, $50/tx; 400,000 KHR/day, 200,000 KHR/tx)
  -- Level 1: Basic (max $2,000/day, $1,000/tx; 8,000,000 KHR/day, 4,000,000 KHR/tx)
  -- Level 2: Full (max $10,000/day, $5,000/tx; 40,000,000 KHR/day, 20,000,000 KHR/tx)
  IF v_level = 2 AND v_status = 'verified' THEN
    v_daily_usd := 1000000;    -- $10,000.00
    v_per_tx_usd := 500000;    -- $5,000.00
    v_daily_khr := 40000000;   -- 40,000,000 KHR
    v_per_tx_khr := 20000000;  -- 20,000,000 KHR
    v_allow_virtual := true;
    v_allow_physical := true;
    v_allow_international := true;
  ELSIF v_level >= 1 AND v_status = 'verified' THEN
    v_daily_usd := 200000;     -- $2,000.00
    v_per_tx_usd := 100000;    -- $1,000.00
    v_daily_khr := 8000000;    -- 8,000,000 KHR
    v_per_tx_khr := 4000000;   -- 4,000,000 KHR
    v_allow_virtual := true;
    v_allow_physical := false;
    v_allow_international := false;
  ELSE
    -- Level 0 unverified
    v_daily_usd := 10000;      -- $100.00
    v_per_tx_usd := 5000;      -- $50.00
    v_daily_khr := 400000;     -- 400,000 KHR
    v_per_tx_khr := 200000;    -- 200,000 KHR
    v_allow_virtual := false;
    v_allow_physical := false;
    v_allow_international := false;
  END IF;

  -- Calculate spent today across transfers
  SELECT COALESCE(SUM(amount_minor), 0) INTO v_spent_today_usd
  FROM public.transfers
  WHERE user_id = v_uid
    AND currency = 'USD'
    AND status = 'success'
    AND created_at >= date_trunc('day', now());

  SELECT COALESCE(SUM(amount_minor), 0) INTO v_spent_today_khr
  FROM public.transfers
  WHERE user_id = v_uid
    AND currency = 'KHR'
    AND status = 'success'
    AND created_at >= date_trunc('day', now());

  RETURN jsonb_build_object(
    'user_id', v_uid,
    'level', v_level,
    'status', v_status,
    'daily_limit_usd_minor', v_daily_usd,
    'per_tx_limit_usd_minor', v_per_tx_usd,
    'daily_limit_khr_minor', v_daily_khr,
    'per_tx_limit_khr_minor', v_per_tx_khr,
    'spent_today_usd_minor', v_spent_today_usd,
    'spent_today_khr_minor', v_spent_today_khr,
    'remaining_today_usd_minor', GREATEST(0, v_daily_usd - v_spent_today_usd),
    'remaining_today_khr_minor', GREATEST(0, v_daily_khr - v_spent_today_khr),
    'allow_virtual_card', v_allow_virtual,
    'allow_physical_card', v_allow_physical,
    'allow_international', v_allow_international
  );
END;
$$;

-- 6. RPC: check_kyc_transfer_limit(p_user_id, p_amount_minor, p_currency)
CREATE OR REPLACE FUNCTION public.check_kyc_transfer_limit(
  p_user_id uuid,
  p_amount_minor bigint,
  p_currency text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_limits jsonb;
  v_per_tx_limit bigint;
  v_daily_limit bigint;
  v_spent_today bigint;
  v_level smallint;
  v_status text;
BEGIN
  v_limits := public.get_kyc_limits(p_user_id);
  v_level := (v_limits->>'level')::smallint;
  v_status := v_limits->>'status';

  IF p_currency = 'USD' THEN
    v_per_tx_limit := (v_limits->>'per_tx_limit_usd_minor')::bigint;
    v_daily_limit := (v_limits->>'daily_limit_usd_minor')::bigint;
    v_spent_today := (v_limits->>'spent_today_usd_minor')::bigint;
  ELSE
    v_per_tx_limit := (v_limits->>'per_tx_limit_khr_minor')::bigint;
    v_daily_limit := (v_limits->>'daily_limit_khr_minor')::bigint;
    v_spent_today := (v_limits->>'spent_today_khr_minor')::bigint;
  END IF;

  IF p_amount_minor > v_per_tx_limit THEN
    RAISE EXCEPTION 'KYC_LIMIT_EXCEEDED: Transaction amount % exceeds maximum allowed per-transaction limit % for KYC Level %. Please verify your identity to raise limits.',
      p_amount_minor, v_per_tx_limit, v_level
      USING ERRCODE = 'P0001';
  END IF;

  IF (v_spent_today + p_amount_minor) > v_daily_limit THEN
    RAISE EXCEPTION 'KYC_LIMIT_EXCEEDED: Total daily transfer would exceed your daily limit % for KYC Level %. Please verify your identity to upgrade your daily limit.',
      v_daily_limit, v_level
      USING ERRCODE = 'P0001';
  END IF;
END;
$$;

-- 7. RPC: submit_kyc
CREATE OR REPLACE FUNCTION public.submit_kyc(
  p_target_level int,
  p_document_type text,
  p_full_name_km text,
  p_full_name_en text,
  p_date_of_birth date,
  p_id_number text,
  p_id_expiry_date date,
  p_nationality text DEFAULT 'Cambodian',
  p_address text DEFAULT NULL,
  p_occupation text DEFAULT NULL,
  p_source_of_funds text DEFAULT NULL,
  p_liveness_score numeric DEFAULT 0.95,
  p_pep_flag boolean DEFAULT false,
  p_documents jsonb DEFAULT '[]'::jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_doc jsonb;
  v_profile public.kyc_profiles%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_target_level NOT IN (1, 2) THEN
    RAISE EXCEPTION 'INVALID_TARGET_LEVEL' USING ERRCODE = '22023';
  END IF;

  IF p_document_type NOT IN ('national_id', 'passport', 'driver_license') THEN
    RAISE EXCEPTION 'INVALID_DOCUMENT_TYPE' USING ERRCODE = '22023';
  END IF;

  IF COALESCE(trim(p_full_name_en), '') = '' OR COALESCE(trim(p_id_number), '') = '' THEN
    RAISE EXCEPTION 'MISSING_REQUIRED_KYC_FIELDS' USING ERRCODE = '22023';
  END IF;

  -- Upsert KYC profile
  INSERT INTO public.kyc_profiles (
    user_id,
    level,
    status,
    document_type,
    full_name_km,
    full_name_en,
    date_of_birth,
    id_number,
    id_expiry_date,
    nationality,
    address,
    occupation,
    source_of_funds,
    liveness_score,
    pep_screening_flag,
    submitted_at,
    updated_at
  )
  VALUES (
    v_uid,
    COALESCE((SELECT level FROM public.kyc_profiles WHERE user_id = v_uid), 0),
    'pending_review',
    p_document_type,
    p_full_name_km,
    p_full_name_en,
    p_date_of_birth,
    p_id_number,
    p_id_expiry_date,
    COALESCE(p_nationality, 'Cambodian'),
    p_address,
    p_occupation,
    p_source_of_funds,
    p_liveness_score,
    p_pep_flag,
    now(),
    now()
  )
  ON CONFLICT (user_id) DO UPDATE
  SET status = 'pending_review',
      document_type = EXCLUDED.document_type,
      full_name_km = EXCLUDED.full_name_km,
      full_name_en = EXCLUDED.full_name_en,
      date_of_birth = EXCLUDED.date_of_birth,
      id_number = EXCLUDED.id_number,
      id_expiry_date = EXCLUDED.id_expiry_date,
      nationality = EXCLUDED.nationality,
      address = EXCLUDED.address,
      occupation = EXCLUDED.occupation,
      source_of_funds = EXCLUDED.source_of_funds,
      liveness_score = EXCLUDED.liveness_score,
      pep_screening_flag = EXCLUDED.pep_screening_flag,
      rejection_reason = NULL,
      submitted_at = now(),
      updated_at = now()
  RETURNING * INTO v_profile;

  -- Insert document references
  IF p_documents IS NOT NULL AND jsonb_array_length(p_documents) > 0 THEN
    FOR v_doc IN SELECT * FROM jsonb_array_elements(p_documents) LOOP
      INSERT INTO public.kyc_documents (
        user_id,
        type,
        storage_path,
        file_hash,
        file_size_bytes,
        status,
        ocr_data_encrypted
      )
      VALUES (
        v_uid,
        v_doc->>'type',
        v_doc->>'storage_path',
        v_doc->>'file_hash',
        COALESCE((v_doc->>'file_size_bytes')::bigint, 0),
        'uploaded',
        v_doc->>'ocr_data'
      );
    END LOOP;
  END IF;

  -- Log to KYC audit
  INSERT INTO public.kyc_audit (user_id, action, actor, actor_id, details)
  VALUES (
    v_uid,
    'kyc_submitted',
    'user',
    v_uid,
    jsonb_build_object(
      'target_level', p_target_level,
      'document_type', p_document_type,
      'doc_count', jsonb_array_length(COALESCE(p_documents, '[]'::jsonb)),
      'liveness_score', p_liveness_score,
      'pep_screening_flag', p_pep_flag
    )
  );

  -- Send notification to user
  PERFORM public.create_notification(
    v_uid,
    'security_alert',
    'ឯកសារ KYC ត្រូវបានបញ្ជូនដោយជោគជ័យ / KYC Submitted',
    'ឯកសារផ្ទៀងផ្ទាត់អត្តសញ្ញាណរបស់អ្នកត្រូវបានបញ្ជូន។ យើងនឹងត្រួតពិនិត្យក្នុងរយៈពេលខ្លី។ / Your KYC submission is pending review.',
    jsonb_build_object('type', 'kyc_submitted', 'target_level', p_target_level)
  );

  RETURN jsonb_build_object(
    'status', 'pending_review',
    'submitted_at', v_profile.submitted_at,
    'target_level', p_target_level
  );
END;
$$;

-- 8. RPC: review_kyc(p_target_user_id, p_decision, p_approved_level, p_reason)
CREATE OR REPLACE FUNCTION public.review_kyc(
  p_target_user_id uuid,
  p_decision text,
  p_approved_level int DEFAULT 1,
  p_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_reviewer_id uuid := auth.uid();
  v_new_status text;
  v_level smallint;
  v_profile public.kyc_profiles%ROWTYPE;
BEGIN
  IF p_decision NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'INVALID_DECISION' USING ERRCODE = '22023';
  END IF;

  IF p_decision = 'approve' THEN
    v_new_status := 'verified';
    v_level := LEAST(2, GREATEST(1, p_approved_level));

    UPDATE public.kyc_profiles
    SET status = v_new_status,
        level = v_level,
        reviewed_at = now(),
        reviewed_by = v_reviewer_id,
        rejection_reason = NULL,
        updated_at = now()
    WHERE user_id = p_target_user_id
    RETURNING * INTO v_profile;

    -- Update user_security security_level
    UPDATE public.user_security
    SET security_level = v_level
    WHERE user_id = p_target_user_id;

    -- Update transfer_limits table for both USD and KHR
    IF v_level = 2 THEN
      -- USD
      INSERT INTO public.transfer_limits (user_id, currency, daily_limit_minor, per_transaction_limit_minor)
      VALUES (p_target_user_id, 'USD', 1000000, 500000)
      ON CONFLICT (user_id, currency) DO UPDATE
      SET daily_limit_minor = 1000000, per_transaction_limit_minor = 500000;

      -- KHR
      INSERT INTO public.transfer_limits (user_id, currency, daily_limit_minor, per_transaction_limit_minor)
      VALUES (p_target_user_id, 'KHR', 40000000, 20000000)
      ON CONFLICT (user_id, currency) DO UPDATE
      SET daily_limit_minor = 40000000, per_transaction_limit_minor = 20000000;
    ELSIF v_level = 1 THEN
      -- USD
      INSERT INTO public.transfer_limits (user_id, currency, daily_limit_minor, per_transaction_limit_minor)
      VALUES (p_target_user_id, 'USD', 200000, 100000)
      ON CONFLICT (user_id, currency) DO UPDATE
      SET daily_limit_minor = 200000, per_transaction_limit_minor = 100000;

      -- KHR
      INSERT INTO public.transfer_limits (user_id, currency, daily_limit_minor, per_transaction_limit_minor)
      VALUES (p_target_user_id, 'KHR', 8000000, 4000000)
      ON CONFLICT (user_id, currency) DO UPDATE
      SET daily_limit_minor = 8000000, per_transaction_limit_minor = 4000000;
    END IF;

    -- Notify user of approval
    PERFORM public.create_notification(
      p_target_user_id,
      'security_alert',
      'អត្តសញ្ញាណត្រូវបានផ្ទៀងផ្ទាត់ជោគជ័យ / Identity Verified',
      'គណនីរបស់អ្នកត្រូវបានផ្ទៀងផ្ទាត់កម្រិត ' || v_level || ' ដោយជោគជ័យ។ កម្រិតដែនកំណត់ប្រតិបត្តិការត្រូវបានដំឡើង។ / Your account is now KYC Level ' || v_level || '. Limits upgraded.',
      jsonb_build_object('type', 'kyc_approved', 'level', v_level)
    );
  ELSE
    -- Rejection path
    v_new_status := 'rejected';

    UPDATE public.kyc_profiles
    SET status = v_new_status,
        reviewed_at = now(),
        reviewed_by = v_reviewer_id,
        rejection_reason = COALESCE(p_reason, 'ឯកសារមិនច្បាស់លាស់ ឬព័ត៌មានមិនត្រឹមត្រូវ / Unclear document or mismatched info'),
        updated_at = now()
    WHERE user_id = p_target_user_id
    RETURNING * INTO v_profile;

    -- Notify user of rejection
    PERFORM public.create_notification(
      p_target_user_id,
      'security_alert',
      'ការផ្ទៀងផ្ទាត់ KYC មិនបានសម្រេច / KYC Not Approved',
      'ការផ្ទៀងផ្ទាត់មិនត្រូវបានអនុម័ត៖ ' || COALESCE(p_reason, 'សូមពិនិត្យឯកសារឡើងវិញ') || ' / KYC rejected: ' || COALESCE(p_reason, 'Please re-verify'),
      jsonb_build_object('type', 'kyc_rejected', 'reason', p_reason)
    );
  END IF;

  -- Record KYC audit
  INSERT INTO public.kyc_audit (user_id, action, actor, actor_id, details)
  VALUES (
    p_target_user_id,
    CASE WHEN p_decision = 'approve' THEN 'kyc_approved' ELSE 'kyc_rejected' END,
    'admin',
    v_reviewer_id,
    jsonb_build_object(
      'decision', p_decision,
      'approved_level', p_approved_level,
      'reason', p_reason
    )
  );

  RETURN jsonb_build_object(
    'user_id', p_target_user_id,
    'status', v_new_status,
    'level', COALESCE(v_level, v_profile.level),
    'reviewed_at', now()
  );
END;
$$;

-- 9. Update transfer_internal to call check_kyc_transfer_limit
CREATE OR REPLACE FUNCTION public.transfer_internal(
  p_from_account_id uuid,
  p_to_account_no text,
  p_amount_minor bigint,
  p_note text,
  p_idempotency_key uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_existing_id uuid;
  v_from_acc public.accounts%ROWTYPE;
  v_to_acc public.accounts%ROWTYPE;
  v_clean_to_no text;
  v_amount numeric(18,2);
  v_transfer_id uuid;
  v_tx_out_id uuid;
  v_tx_in_id uuid;
  v_to_owner_name text;
BEGIN
  -- 1. Authentication check
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  -- 2. Idempotency Check: Same key = same result, never duplicate debit
  IF p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'IDEMPOTENCY_KEY_REQUIRED' USING ERRCODE = '22023';
  END IF;

  SELECT id INTO v_existing_id
  FROM public.transfers
  WHERE user_id = v_uid
    AND idempotency_key = p_idempotency_key;

  IF v_existing_id IS NOT NULL THEN
    RETURN v_existing_id;
  END IF;

  -- 3. Amount validation
  IF p_amount_minor IS NULL OR p_amount_minor <= 0 THEN
    RAISE EXCEPTION 'INVALID_AMOUNT' USING ERRCODE = '22023';
  END IF;
  v_amount := (p_amount_minor::numeric / 100.0);

  -- 4. Clean recipient account number
  v_clean_to_no := regexp_replace(COALESCE(p_to_account_no, ''), '\s+', '', 'g');
  IF v_clean_to_no = '' THEN
    RAISE EXCEPTION 'INVALID_ACCOUNT' USING ERRCODE = '22023';
  END IF;

  -- 5. Lock source account row FOR UPDATE
  SELECT * INTO v_from_acc
  FROM public.accounts
  WHERE id = p_from_account_id
    AND user_id = v_uid
  FOR UPDATE;

  IF v_from_acc.id IS NULL THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_from_acc.status <> 'active' THEN
    RAISE EXCEPTION 'ACCOUNT_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  IF v_from_acc.balance < v_amount THEN
    RAISE EXCEPTION 'INSUFFICIENT_FUNDS' USING ERRCODE = 'P0001';
  END IF;

  -- 6. Resolve recipient account and lock FOR UPDATE
  SELECT * INTO v_to_acc
  FROM public.accounts
  WHERE account_no = v_clean_to_no
  FOR UPDATE;

  IF v_to_acc.id IS NULL THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_to_acc.id = v_from_acc.id THEN
    RAISE EXCEPTION 'SAME_ACCOUNT' USING ERRCODE = 'P0001';
  END IF;

  IF v_to_acc.status <> 'active' THEN
    RAISE EXCEPTION 'RECIPIENT_FROZEN' USING ERRCODE = 'P0001';
  END IF;

  IF v_from_acc.currency <> v_to_acc.currency THEN
    RAISE EXCEPTION 'CURRENCY_MISMATCH' USING ERRCODE = 'P0001';
  END IF;

  -- 7. Mandatory KYC Tier Limits Check (Server-Side Enforced)
  PERFORM public.check_kyc_transfer_limit(v_uid, p_amount_minor, v_from_acc.currency);

  -- 8. Fetch Recipient Owner Name for notification
  SELECT full_name INTO v_to_owner_name
  FROM public.profiles
  WHERE id = v_to_acc.user_id;

  -- 9. Atomic Double-Entry Ledger Updates
  UPDATE public.accounts
  SET balance = balance - v_amount,
      updated_at = now()
  WHERE id = v_from_acc.id;

  UPDATE public.accounts
  SET balance = balance + v_amount,
      updated_at = now()
  WHERE id = v_to_acc.id;

  -- 10. Record Sender Debit Transaction
  INSERT INTO public.transactions (
    account_id,
    type,
    amount,
    currency,
    description,
    counterparty_name,
    counterparty_account,
    balance_after
  )
  VALUES (
    v_from_acc.id,
    'transfer_out',
    v_amount,
    v_from_acc.currency,
    COALESCE(p_note, 'Internal transfer'),
    COALESCE(v_to_owner_name, v_clean_to_no),
    v_clean_to_no,
    v_from_acc.balance - v_amount
  )
  RETURNING id INTO v_tx_out_id;

  -- 11. Record Recipient Credit Transaction
  INSERT INTO public.transactions (
    account_id,
    type,
    amount,
    currency,
    description,
    counterparty_name,
    counterparty_account,
    balance_after
  )
  VALUES (
    v_to_acc.id,
    'transfer_in',
    v_amount,
    v_to_acc.currency,
    COALESCE(p_note, 'Internal transfer received'),
    (SELECT full_name FROM public.profiles WHERE id = v_uid),
    v_from_acc.account_no,
    v_to_acc.balance + v_amount
  )
  RETURNING id INTO v_tx_in_id;

  -- 12. Record Transfer History Row
  INSERT INTO public.transfers (
    user_id,
    from_account_id,
    to_account_no,
    amount_minor,
    currency,
    fee_minor,
    transfer_type,
    status,
    note,
    idempotency_key,
    reference_number,
    recipient_name,
    recipient_bank_code
  )
  VALUES (
    v_uid,
    v_from_acc.id,
    v_clean_to_no,
    p_amount_minor,
    v_from_acc.currency,
    0,
    'internal',
    'success',
    p_note,
    p_idempotency_key,
    'TXN-' || to_char(now(), 'YYYYMMDD') || '-' || upper(substring(gen_random_uuid()::text from 1 for 8)),
    COALESCE(v_to_owner_name, v_clean_to_no),
    'DEMO'
  )
  RETURNING id INTO v_transfer_id;

  -- 13. Audit Log
  INSERT INTO public.audit_logs (user_id, action, details)
  VALUES (
    v_uid,
    'transfer_internal',
    jsonb_build_object(
      'transfer_id', v_transfer_id,
      'from_account', v_from_acc.account_no,
      'to_account', v_clean_to_no,
      'amount_minor', p_amount_minor,
      'currency', v_from_acc.currency
    )
  );

  RETURN v_transfer_id;
END;
$$;

