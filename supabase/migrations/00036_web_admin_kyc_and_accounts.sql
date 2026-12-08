-- 00036_web_admin_kyc_and_accounts.sql
-- Web Admin Portal - Phase 5: KYC Verification Queue, Identity Change Requests, Accounts & Limits Control
-- Scope: Supabase backend only (zero changes to Flutter mobile app code)

-- ============================================================================
-- 1. Ensure Referenced Tables Exist Safely (Idempotent with 00011/00025/00030)
-- ============================================================================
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

CREATE TABLE IF NOT EXISTS public.kyc_documents (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  type text NOT NULL,
  storage_path text NOT NULL,
  file_hash text,
  file_size_bytes bigint,
  status text NOT NULL DEFAULT 'uploaded',
  ocr_data_encrypted text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.kyc_audit (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  action text NOT NULL,
  actor text NOT NULL CHECK (actor IN ('user', 'system', 'admin')),
  actor_id uuid REFERENCES public.profiles(id),
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.profile_change_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  field_group text NOT NULL CHECK (field_group IN ('identity', 'contact', 'address')),
  old_value_masked text,
  new_value_encrypted text NOT NULL,
  reason text,
  supporting_doc_path text,
  status text NOT NULL DEFAULT 'pending_review' CHECK (status IN ('pending_verification', 'pending_review', 'approved', 'rejected', 'cancelled')),
  verification_method text NOT NULL DEFAULT 'admin' CHECK (verification_method IN ('otp', 'admin')),
  reviewed_by uuid REFERENCES public.profiles(id),
  rejection_reason text,
  created_at timestamptz NOT NULL DEFAULT now(),
  resolved_at timestamptz
);

CREATE TABLE IF NOT EXISTS public.profile_history (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  field text NOT NULL,
  old_value_masked text,
  new_value_masked text,
  changed_by text NOT NULL DEFAULT 'user' CHECK (changed_by IN ('user', 'admin', 'system')),
  device_id text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.transfer_limits (
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  currency text NOT NULL CHECK (currency IN ('USD', 'KHR')),
  daily_limit_minor bigint NOT NULL,
  per_transaction_limit_minor bigint NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, currency)
);

-- Allow Admin to read private kyc-documents & profiles storage objects (for signed URLs)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'storage' AND tablename = 'objects' AND policyname = 'kyc_docs_admin_select'
  ) THEN
    CREATE POLICY kyc_docs_admin_select ON storage.objects
      FOR SELECT TO authenticated
      USING (bucket_id IN ('kyc-documents', 'profiles') AND public.is_admin());
  END IF;
END $$;

-- ============================================================================
-- 2. RPC: admin_list_kyc_queue(p_status, p_limit)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_list_kyc_queue(
  p_status text DEFAULT 'pending_review',
  p_limit integer DEFAULT 50
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_status text := lower(COALESCE(NULLIF(trim(p_status), ''), 'pending_review'));
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 50), 1), 100);
  v_rows jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_rows
  FROM (
    SELECT jsonb_build_object(
      'user_id', k.user_id,
      'email', u.email,
      'profile_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
      'level', k.level,
      'status', k.status,
      'document_type', k.document_type,
      'full_name_km', k.full_name_km,
      'full_name_en', k.full_name_en,
      'date_of_birth', k.date_of_birth,
      'id_number', k.id_number,
      'id_expiry_date', k.id_expiry_date,
      'nationality', k.nationality,
      'address', k.address,
      'occupation', k.occupation,
      'source_of_funds', k.source_of_funds,
      'risk_rating', k.risk_rating,
      'liveness_score', k.liveness_score,
      'pep_screening_flag', k.pep_screening_flag,
      'submitted_at', k.submitted_at,
      'reviewed_at', k.reviewed_at,
      'rejection_reason', k.rejection_reason,
      'documents', COALESCE((
        SELECT jsonb_agg(jsonb_build_object(
          'id', d.id,
          'type', d.type,
          'storage_path', d.storage_path,
          'status', d.status,
          'created_at', d.created_at
        ) ORDER BY d.created_at ASC)
        FROM public.kyc_documents d
        WHERE d.user_id = k.user_id
      ), '[]'::jsonb)
    ) AS row_obj
    FROM public.kyc_profiles k
    LEFT JOIN public.profiles p ON p.id = k.user_id
    LEFT JOIN auth.users u ON u.id = k.user_id
    WHERE (v_status = 'all' OR k.status = v_status)
    ORDER BY
      CASE WHEN k.status = 'pending_review' THEN 0 ELSE 1 END,
      COALESCE(k.submitted_at, k.updated_at) DESC
    LIMIT v_limit
  ) sub;

  RETURN v_rows;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_kyc_queue(text, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_kyc_queue(text, integer) TO authenticated;

-- ============================================================================
-- 3. RPC: admin_review_kyc(...) (Strictly guarded by public.is_admin())
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_review_kyc(
  p_target_user_id uuid,
  p_decision text,
  p_approved_level integer DEFAULT 1,
  p_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_reviewer_id uuid := auth.uid();
  v_decision text := lower(trim(COALESCE(p_decision, '')));
  v_new_status text;
  v_level smallint;
  v_profile public.kyc_profiles%ROWTYPE;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF v_decision NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'INVALID_DECISION' USING ERRCODE = '22023';
  END IF;

  IF v_decision = 'approve' THEN
    v_new_status := 'verified';
    v_level := LEAST(2, GREATEST(1, COALESCE(p_approved_level, 1)));

    UPDATE public.kyc_profiles
    SET status = v_new_status,
        level = v_level,
        reviewed_at = now(),
        reviewed_by = v_reviewer_id,
        rejection_reason = NULL,
        updated_at = now()
    WHERE user_id = p_target_user_id
    RETURNING * INTO v_profile;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'KYC_PROFILE_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;

    UPDATE public.kyc_documents
    SET status = 'accepted'
    WHERE user_id = p_target_user_id AND status = 'uploaded';

    PERFORM public._ensure_user_security(p_target_user_id);
    UPDATE public.user_security
    SET security_level = v_level,
        updated_at = now()
    WHERE user_id = p_target_user_id;

    -- Lock legal identity fields on profiles if column exists (Module 11)
    IF EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema = 'public' AND table_name = 'profiles' AND column_name = 'identity_locked'
    ) THEN
      EXECUTE 'UPDATE public.profiles SET identity_locked = true WHERE id = $1' USING p_target_user_id;
    END IF;

    -- Update tiered transfer limits
    IF v_level = 2 THEN
      INSERT INTO public.transfer_limits (user_id, currency, daily_limit_minor, per_transaction_limit_minor)
      VALUES (p_target_user_id, 'USD', 1000000, 500000)
      ON CONFLICT (user_id, currency) DO UPDATE
      SET daily_limit_minor = 1000000, per_transaction_limit_minor = 500000, updated_at = now();

      INSERT INTO public.transfer_limits (user_id, currency, daily_limit_minor, per_transaction_limit_minor)
      VALUES (p_target_user_id, 'KHR', 40000000, 20000000)
      ON CONFLICT (user_id, currency) DO UPDATE
      SET daily_limit_minor = 40000000, per_transaction_limit_minor = 20000000, updated_at = now();
    ELSE
      INSERT INTO public.transfer_limits (user_id, currency, daily_limit_minor, per_transaction_limit_minor)
      VALUES (p_target_user_id, 'USD', 200000, 100000)
      ON CONFLICT (user_id, currency) DO UPDATE
      SET daily_limit_minor = 200000, per_transaction_limit_minor = 100000, updated_at = now();

      INSERT INTO public.transfer_limits (user_id, currency, daily_limit_minor, per_transaction_limit_minor)
      VALUES (p_target_user_id, 'KHR', 8000000, 4000000)
      ON CONFLICT (user_id, currency) DO UPDATE
      SET daily_limit_minor = 8000000, per_transaction_limit_minor = 4000000, updated_at = now();
    END IF;
  ELSE
    v_new_status := 'rejected';

    UPDATE public.kyc_profiles
    SET status = v_new_status,
        reviewed_at = now(),
        reviewed_by = v_reviewer_id,
        rejection_reason = COALESCE(NULLIF(trim(p_reason), ''), 'ឯកសារមិនច្បាស់លាស់ ឬព័ត៌មានមិនត្រឹមត្រូវ / Unclear or mismatched document'),
        updated_at = now()
    WHERE user_id = p_target_user_id
    RETURNING * INTO v_profile;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'KYC_PROFILE_NOT_FOUND' USING ERRCODE = 'P0002';
    END IF;

    UPDATE public.kyc_documents
    SET status = 'rejected'
    WHERE user_id = p_target_user_id AND status = 'uploaded';
  END IF;

  INSERT INTO public.kyc_audit (user_id, action, actor, actor_id, details)
  VALUES (
    p_target_user_id,
    CASE WHEN v_decision = 'approve' THEN 'kyc_approved' ELSE 'kyc_rejected' END,
    'admin',
    v_reviewer_id,
    jsonb_build_object('decision', v_decision, 'approved_level', p_approved_level, 'reason', p_reason)
  );

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    p_target_user_id,
    CASE WHEN v_decision = 'approve' THEN 'ADMIN_KYC_APPROVED' ELSE 'ADMIN_KYC_REJECTED' END,
    'kyc_profiles',
    p_target_user_id::text,
    jsonb_build_object('admin_id', v_reviewer_id, 'level', COALESCE(v_level, v_profile.level), 'reason', p_reason),
    '{}'::jsonb
  );

  IF EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'create_notification'
  ) THEN
    PERFORM public.create_notification(
      p_user_id := p_target_user_id,
      p_type := 'security_alert',
      p_title_key := CASE WHEN v_decision = 'approve' THEN 'notif.kyc_approved.title' ELSE 'notif.kyc_rejected.title' END,
      p_body_key := CASE WHEN v_decision = 'approve' THEN 'notif.kyc_approved.body' ELSE 'notif.kyc_rejected.body' END,
      p_params := jsonb_build_object('level', COALESCE(v_level, v_profile.level), 'reason', p_reason),
      p_priority := 'high',
      p_category := 'security',
      p_rendered_title := CASE
        WHEN v_decision = 'approve' THEN 'អត្តសញ្ញាណត្រូវបានផ្ទៀងផ្ទាត់ជោគជ័យ (KYC Approved)'
        ELSE 'ការផ្ទៀងផ្ទាត់ KYC មិនបានសម្រេច (KYC Rejected)'
      END,
      p_rendered_body := CASE
        WHEN v_decision = 'approve' THEN 'គណនីរបស់អ្នកត្រូវបានផ្ទៀងផ្ទាត់ KYC កម្រិត ' || v_level || '។'
        ELSE 'សូមពិនិត្យឯកសារឡើងវិញ៖ ' || COALESCE(NULLIF(trim(p_reason), ''), 'Unclear document')
      END
    );
  END IF;

  RETURN jsonb_build_object(
    'success', true,
    'user_id', p_target_user_id,
    'status', v_new_status,
    'level', COALESCE(v_level, v_profile.level)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_review_kyc(uuid, text, integer, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_review_kyc(uuid, text, integer, text) TO authenticated;

-- ============================================================================
-- 4. RPCs: Identity Change Requests Queue & Review (Module 11 Integration)
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_list_identity_requests(
  p_status text DEFAULT 'pending_review',
  p_limit integer DEFAULT 50
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_status text := lower(COALESCE(NULLIF(trim(p_status), ''), 'pending_review'));
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 50), 1), 100);
  v_rows jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_rows
  FROM (
    SELECT jsonb_build_object(
      'id', r.id,
      'user_id', r.user_id,
      'user_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
      'user_email', u.email,
      'field_group', r.field_group,
      'old_value_masked', r.old_value_masked,
      'new_value_encrypted', r.new_value_encrypted,
      'reason', r.reason,
      'supporting_doc_path', r.supporting_doc_path,
      'status', r.status,
      'rejection_reason', r.rejection_reason,
      'created_at', r.created_at,
      'resolved_at', r.resolved_at
    ) AS row_obj
    FROM public.profile_change_requests r
    LEFT JOIN public.profiles p ON p.id = r.user_id
    LEFT JOIN auth.users u ON u.id = r.user_id
    WHERE (v_status = 'all' OR r.status = v_status)
    ORDER BY
      CASE WHEN r.status = 'pending_review' THEN 0 ELSE 1 END,
      r.created_at DESC
    LIMIT v_limit
  ) sub;

  RETURN v_rows;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_identity_requests(text, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_identity_requests(text, integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_review_identity_change(
  p_request_id uuid,
  p_decision text,
  p_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_decision text := lower(trim(COALESCE(p_decision, '')));
  v_req public.profile_change_requests%ROWTYPE;
  v_new_json jsonb := '{}'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF v_decision NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'INVALID_DECISION' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_req FROM public.profile_change_requests WHERE id = p_request_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'REQUEST_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_req.status <> 'pending_review' THEN
    RAISE EXCEPTION 'REQUEST_ALREADY_RESOLVED' USING ERRCODE = 'P0001';
  END IF;

  IF v_decision = 'approve' THEN
    BEGIN
      v_new_json := v_req.new_value_encrypted::jsonb;
    EXCEPTION WHEN others THEN
      v_new_json := '{}'::jsonb;
    END;

    -- Apply approved fields if columns exist on profiles
    IF (v_new_json->>'full_name_en') IS NOT NULL THEN
      UPDATE public.profiles SET full_name = v_new_json->>'full_name_en' WHERE id = v_req.user_id;
    END IF;

    IF EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema = 'public' AND table_name = 'profiles' AND column_name = 'full_name_km'
    ) THEN
      IF (v_new_json->>'full_name_km') IS NOT NULL THEN
        EXECUTE 'UPDATE public.profiles SET full_name_km = $1 WHERE id = $2'
          USING v_new_json->>'full_name_km', v_req.user_id;
      END IF;
      IF (v_new_json->>'full_name_en') IS NOT NULL THEN
        EXECUTE 'UPDATE public.profiles SET full_name_en = $1 WHERE id = $2'
          USING v_new_json->>'full_name_en', v_req.user_id;
      END IF;
      IF (v_new_json->>'date_of_birth') IS NOT NULL THEN
        EXECUTE 'UPDATE public.profiles SET date_of_birth = ($1)::date WHERE id = $2'
          USING v_new_json->>'date_of_birth', v_req.user_id;
      END IF;
    END IF;

    UPDATE public.profile_change_requests
    SET status = 'approved',
        reviewed_by = v_admin_id,
        resolved_at = now()
    WHERE id = p_request_id;

    INSERT INTO public.profile_history (user_id, field, old_value_masked, new_value_masked, changed_by)
    VALUES (
      v_req.user_id,
      v_req.field_group,
      v_req.old_value_masked,
      COALESCE(v_new_json->>'full_name_en', v_new_json->>'full_name_km', 'Approved update'),
      'admin'
    );
  ELSE
    UPDATE public.profile_change_requests
    SET status = 'rejected',
        reviewed_by = v_admin_id,
        rejection_reason = COALESCE(NULLIF(trim(p_reason), ''), 'Rejected after document review'),
        resolved_at = now()
    WHERE id = p_request_id;
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_req.user_id,
    CASE WHEN v_decision = 'approve' THEN 'ADMIN_IDENTITY_APPROVED' ELSE 'ADMIN_IDENTITY_REJECTED' END,
    'profile_change_requests',
    p_request_id::text,
    jsonb_build_object('admin_id', v_admin_id, 'reason', p_reason),
    '{}'::jsonb
  );

  RETURN jsonb_build_object('success', true, 'id', p_request_id, 'decision', v_decision);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_review_identity_change(uuid, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_review_identity_change(uuid, text, text) TO authenticated;

-- ============================================================================
-- 5. RPCs: Accounts Directory, Account Freeze/Unfreeze & Transfer Limits Override
-- ============================================================================
CREATE OR REPLACE FUNCTION public.admin_list_accounts(
  p_search text DEFAULT NULL,
  p_currency text DEFAULT 'all',
  p_status text DEFAULT 'all',
  p_limit integer DEFAULT 60,
  p_offset integer DEFAULT 0
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_search text := NULLIF(trim(COALESCE(p_search, '')), '');
  v_curr text := upper(COALESCE(NULLIF(trim(p_currency), ''), 'ALL'));
  v_status text := lower(COALESCE(NULLIF(trim(p_status), ''), 'all'));
  v_limit integer := LEAST(GREATEST(COALESCE(p_limit, 60), 1), 100);
  v_offset integer := GREATEST(COALESCE(p_offset, 0), 0);
  v_total bigint := 0;
  v_accounts jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT COUNT(*) INTO v_total
  FROM public.accounts a
  LEFT JOIN public.profiles p ON p.id = a.user_id
  LEFT JOIN auth.users u ON u.id = a.user_id
  WHERE (
    v_search IS NULL
    OR COALESCE(to_jsonb(a)->>'account_number', a.account_no, '') ILIKE '%' || v_search || '%'
    OR COALESCE(p.full_name, '') ILIKE '%' || v_search || '%'
    OR COALESCE(u.email, '') ILIKE '%' || v_search || '%'
    OR COALESCE(to_jsonb(a)->>'nickname', '') ILIKE '%' || v_search || '%'
  )
  AND (v_curr = 'ALL' OR a.currency = v_curr)
  AND (v_status = 'all' OR COALESCE(a.status, 'active') = v_status);

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_accounts
  FROM (
    SELECT jsonb_build_object(
      'id', a.id,
      'user_id', a.user_id,
      'owner_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, 'Customer'),
      'owner_email', u.email,
      'account_no', COALESCE(to_jsonb(a)->>'account_number', a.account_no),
      'nickname', to_jsonb(a)->>'nickname',
      'type', COALESCE(to_jsonb(a)->>'type', 'savings'),
      'currency', a.currency,
      'balance', a.balance,
      'status', COALESCE(a.status, 'active'),
      'is_primary', COALESCE((to_jsonb(a)->>'is_primary')::boolean, false),
      'kyc_level', COALESCE(k.level, 0),
      'daily_limit_minor', COALESCE(tl.daily_limit_minor, CASE WHEN a.currency = 'KHR' THEN 2000000 ELSE 50000 END),
      'per_tx_limit_minor', COALESCE(tl.per_transaction_limit_minor, CASE WHEN a.currency = 'KHR' THEN 800000 ELSE 20000 END),
      'created_at', a.created_at
    ) AS row_obj
    FROM public.accounts a
    LEFT JOIN public.profiles p ON p.id = a.user_id
    LEFT JOIN auth.users u ON u.id = a.user_id
    LEFT JOIN public.kyc_profiles k ON k.user_id = a.user_id
    LEFT JOIN public.transfer_limits tl ON tl.user_id = a.user_id AND tl.currency = a.currency
    WHERE (
      v_search IS NULL
      OR COALESCE(to_jsonb(a)->>'account_number', a.account_no, '') ILIKE '%' || v_search || '%'
      OR COALESCE(p.full_name, '') ILIKE '%' || v_search || '%'
      OR COALESCE(u.email, '') ILIKE '%' || v_search || '%'
      OR COALESCE(to_jsonb(a)->>'nickname', '') ILIKE '%' || v_search || '%'
    )
    AND (v_curr = 'ALL' OR a.currency = v_curr)
    AND (v_status = 'all' OR COALESCE(a.status, 'active') = v_status)
    ORDER BY
      CASE WHEN COALESCE(a.status, 'active') = 'frozen' THEN 0 ELSE 1 END,
      a.created_at DESC
    LIMIT v_limit OFFSET v_offset
  ) sub;

  RETURN jsonb_build_object(
    'total', v_total,
    'accounts', v_accounts
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_accounts(text, text, text, integer, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_accounts(text, text, text, integer, integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_toggle_account_freeze(
  p_account_id uuid,
  p_freeze boolean,
  p_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_acc public.accounts%ROWTYPE;
  v_new_status text := CASE WHEN p_freeze THEN 'frozen' ELSE 'active' END;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_acc FROM public.accounts WHERE id = p_account_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_acc.status = 'closed' THEN
    RAISE EXCEPTION 'CANNOT_MODIFY_CLOSED_ACCOUNT' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.accounts
  SET status = v_new_status,
      updated_at = now()
  WHERE id = p_account_id;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_acc.user_id,
    CASE WHEN p_freeze THEN 'ADMIN_ACCOUNT_FROZEN' ELSE 'ADMIN_ACCOUNT_UNFROZEN' END,
    'accounts',
    p_account_id::text,
    jsonb_build_object(
      'admin_id', v_admin_id,
      'account_no', COALESCE(to_jsonb(v_acc)->>'account_number', v_acc.account_no),
      'reason', p_reason
    ),
    '{}'::jsonb
  );

  RETURN jsonb_build_object('success', true, 'account_id', p_account_id, 'status', v_new_status);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_toggle_account_freeze(uuid, boolean, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_toggle_account_freeze(uuid, boolean, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_update_user_limits(
  p_user_id uuid,
  p_currency text,
  p_daily_limit_minor bigint,
  p_per_tx_limit_minor bigint
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_curr text := upper(trim(COALESCE(p_currency, 'USD')));
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF v_curr NOT IN ('USD', 'KHR') THEN
    RAISE EXCEPTION 'INVALID_CURRENCY' USING ERRCODE = '22023';
  END IF;

  IF p_daily_limit_minor <= 0 OR p_per_tx_limit_minor <= 0 OR p_per_tx_limit_minor > p_daily_limit_minor THEN
    RAISE EXCEPTION 'INVALID_LIMIT_VALUES' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.transfer_limits (user_id, currency, daily_limit_minor, per_transaction_limit_minor, updated_at)
  VALUES (p_user_id, v_curr, p_daily_limit_minor, p_per_tx_limit_minor, now())
  ON CONFLICT (user_id, currency) DO UPDATE
  SET daily_limit_minor = p_daily_limit_minor,
      per_transaction_limit_minor = p_per_tx_limit_minor,
      updated_at = now();

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    p_user_id,
    'ADMIN_LIMITS_UPDATED',
    'transfer_limits',
    p_user_id::text,
    jsonb_build_object(
      'admin_id', v_admin_id,
      'currency', v_curr,
      'daily_limit_minor', p_daily_limit_minor,
      'per_tx_limit_minor', p_per_tx_limit_minor
    ),
    '{}'::jsonb
  );

  RETURN jsonb_build_object('success', true, 'user_id', p_user_id, 'currency', v_curr);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_update_user_limits(uuid, text, bigint, bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_update_user_limits(uuid, text, bigint, bigint) TO authenticated;

