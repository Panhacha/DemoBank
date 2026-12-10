-- ============================================================================
-- Migration 00049: Profile Avatar Column, RPC Sync & Storage Bucket Fix
-- Fixes PostgrestException PGRST204: "Could not find the 'avatar_path' column
-- of 'profiles' in the schema cache" and creates the missing 'profiles'
-- storage bucket + owner-scoped RLS policies.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.generate_customer_id()
RETURNS text
LANGUAGE plpgsql
AS $$
DECLARE
  v_id text;
  v_exists boolean;x
BEGIN
  LOOP
    v_id := 'CUST-' || lpad(floor(random() * 100000000)::text, 8, '0');
    SELECT EXISTS (SELECT 1 FROM public.profiles WHERE customer_id = v_id) INTO v_exists;
    IF NOT v_exists THEN
      RETURN v_id;
    END IF;
  END LOOP;
END;
$$;

-- 1. Ensure Module 11 columns exist on public.profiles
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS customer_id text UNIQUE,
  ADD COLUMN IF NOT EXISTS full_name_km text,
  ADD COLUMN IF NOT EXISTS full_name_en text,
  ADD COLUMN IF NOT EXISTS display_name text,
  ADD COLUMN IF NOT EXISTS email text,
  ADD COLUMN IF NOT EXISTS email_verified_at timestamptz,
  ADD COLUMN IF NOT EXISTS phone_e164 text,
  ADD COLUMN IF NOT EXISTS phone_verified_at timestamptz,
  ADD COLUMN IF NOT EXISTS date_of_birth date,
  ADD COLUMN IF NOT EXISTS gender text CHECK (gender IS NULL OR gender IN ('male', 'female', 'other', 'prefer_not_to_say')),
  ADD COLUMN IF NOT EXISTS nationality text NOT NULL DEFAULT 'KHM',
  ADD COLUMN IF NOT EXISTS address_line text,
  ADD COLUMN IF NOT EXISTS sangkat_commune text,
  ADD COLUMN IF NOT EXISTS khan_district text,
  ADD COLUMN IF NOT EXISTS province text,
  ADD COLUMN IF NOT EXISTS country text NOT NULL DEFAULT 'Cambodia',
  ADD COLUMN IF NOT EXISTS postal_code text,
  ADD COLUMN IF NOT EXISTS avatar_path text,
  ADD COLUMN IF NOT EXISTS identity_locked boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

UPDATE public.profiles
SET customer_id = public.generate_customer_id()
WHERE customer_id IS NULL;

UPDATE public.profiles
SET display_name = split_part(full_name, ' ', 1)
WHERE (display_name IS NULL OR trim(display_name) = '')
  AND full_name IS NOT NULL;

UPDATE public.profiles p
SET email = u.email,
    email_verified_at = COALESCE(p.email_verified_at, u.email_confirmed_at, now())
FROM auth.users u
WHERE p.id = u.id AND (p.email IS NULL OR trim(p.email) = '');

-- Ensure owner UPDATE policy exists on profiles for fallback updates
DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'profiles'
      AND policyname = 'profiles_update_own'
  ) THEN
    CREATE POLICY profiles_update_own ON public.profiles
      FOR UPDATE TO authenticated
      USING (id = auth.uid())
      WITH CHECK (id = auth.uid());
  END IF;
END $$;

-- 2. Ensure contact_verifications table exists
CREATE TABLE IF NOT EXISTS public.contact_verifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  channel text NOT NULL CHECK (channel IN ('email', 'phone')),
  target_value text NOT NULL,
  target_hash text NOT NULL,
  otp_code text NOT NULL,
  otp_hash text NOT NULL,
  expires_at timestamptz NOT NULL DEFAULT (now() + interval '5 minutes'),
  attempts integer NOT NULL DEFAULT 0,
  resend_count integer NOT NULL DEFAULT 0,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'verified', 'expired', 'failed')),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_contact_verifications_user
  ON public.contact_verifications(user_id, status);

ALTER TABLE public.contact_verifications ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'contact_verifications'
      AND policyname = 'contact_verifications_select_own'
  ) THEN
    CREATE POLICY contact_verifications_select_own ON public.contact_verifications
      FOR SELECT TO authenticated USING (auth.uid() = user_id);
  END IF;
END $$;

-- 3. RPC: get_profile()
CREATE OR REPLACE FUNCTION public.get_profile()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid;
  v_prof record;
  v_kyc record;
  v_sec record;
  v_email text;
  v_masked_email text;
  v_masked_phone text;
  v_masked_dob text;
  v_completeness int := 0;
  v_missing jsonb := '[]'::jsonb;
  v_cust_id text;
  v_is_locked boolean;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHENTICATED' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_prof FROM public.profiles WHERE id = v_uid;
  IF v_prof IS NULL THEN
    RAISE EXCEPTION 'PROFILE_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_prof.customer_id IS NULL THEN
    v_cust_id := public.generate_customer_id();
    UPDATE public.profiles SET customer_id = v_cust_id WHERE id = v_uid;
    v_prof.customer_id := v_cust_id;
  END IF;

  SELECT * INTO v_kyc FROM public.kyc_profiles WHERE user_id = v_uid;
  IF v_kyc IS NOT NULL AND v_kyc.status = 'verified' THEN
    v_is_locked := true;
    IF NOT COALESCE(v_prof.identity_locked, false) THEN
      UPDATE public.profiles SET identity_locked = true WHERE id = v_uid;
      v_prof.identity_locked := true;
    END IF;
  ELSE
    v_is_locked := COALESCE(v_prof.identity_locked, false);
  END IF;

  SELECT * INTO v_sec FROM public.user_security WHERE user_id = v_uid;

  v_email := COALESCE(v_prof.email, (SELECT email FROM auth.users WHERE id = v_uid));
  IF v_email IS NOT NULL AND position('@' in v_email) > 1 THEN
    v_masked_email := substring(v_email from 1 for 1) || '***@' || split_part(v_email, '@', 2);
  ELSE
    v_masked_email := v_email;
  END IF;

  IF v_prof.phone IS NOT NULL AND length(v_prof.phone) >= 7 THEN
    v_masked_phone := substring(v_prof.phone from 1 for 3) || ' *** ' || substring(v_prof.phone from length(v_prof.phone) - 2);
  ELSE
    v_masked_phone := v_prof.phone;
  END IF;

  IF v_prof.date_of_birth IS NOT NULL THEN
    v_masked_dob := '****-**-' || lpad(extract(day from v_prof.date_of_birth)::text, 2, '0');
  ELSE
    v_masked_dob := NULL;
  END IF;

  IF v_prof.display_name IS NOT NULL AND length(trim(v_prof.display_name)) > 0 THEN
    v_completeness := v_completeness + 15;
  ELSE
    v_missing := v_missing || jsonb_build_object('key', 'display_name', 'label_km', 'ឈ្មោះហៅក្រៅ', 'label_en', 'Display Name', 'weight', 15);
  END IF;

  IF v_prof.avatar_path IS NOT NULL AND length(trim(v_prof.avatar_path)) > 0 THEN
    v_completeness := v_completeness + 15;
  ELSE
    v_missing := v_missing || jsonb_build_object('key', 'avatar', 'label_km', 'រូបថតផ្ទាល់ខ្លួន', 'label_en', 'Profile Photo', 'weight', 15);
  END IF;

  IF v_prof.email_verified_at IS NOT NULL OR (v_email IS NOT NULL AND position('@' in v_email) > 0) THEN
    v_completeness := v_completeness + 20;
  ELSE
    v_missing := v_missing || jsonb_build_object('key', 'email', 'label_km', 'ផ្ទៀងផ្ទាត់អ៊ីមែល', 'label_en', 'Verify Email', 'weight', 20);
  END IF;

  IF v_prof.phone IS NOT NULL AND length(v_prof.phone) >= 8 THEN
    v_completeness := v_completeness + 15;
  ELSE
    v_missing := v_missing || jsonb_build_object('key', 'phone', 'label_km', 'ផ្ទៀងផ្ទាត់លេខទូរស័ព្ទ', 'label_en', 'Verify Phone', 'weight', 15);
  END IF;

  IF v_prof.province IS NOT NULL AND length(trim(v_prof.province)) > 0 THEN
    v_completeness := v_completeness + 15;
  ELSE
    v_missing := v_missing || jsonb_build_object('key', 'address', 'label_km', 'អាសយដ្ឋានបច្ចុប្បន្ន', 'label_en', 'Residential Address', 'weight', 15);
  END IF;

  IF v_kyc IS NOT NULL AND v_kyc.status = 'verified' THEN
    v_completeness := v_completeness + 20;
  ELSE
    v_missing := v_missing || jsonb_build_object('key', 'kyc', 'label_km', 'ផ្ទៀងផ្ទាត់អត្តសញ្ញាណ (KYC)', 'label_en', 'Identity Verification', 'weight', 20);
  END IF;

  RETURN jsonb_build_object(
    'id', v_prof.id,
    'customer_id', v_prof.customer_id,
    'full_name', v_prof.full_name,
    'full_name_km', COALESCE(v_prof.full_name_km, v_kyc.full_name_km),
    'full_name_en', COALESCE(v_prof.full_name_en, v_kyc.full_name_en),
    'display_name', v_prof.display_name,
    'email_raw', v_email,
    'email_masked', v_masked_email,
    'email_verified', (v_prof.email_verified_at IS NOT NULL),
    'phone_raw', v_prof.phone,
    'phone_masked', v_masked_phone,
    'phone_verified', (v_prof.phone_verified_at IS NOT NULL OR v_prof.phone IS NOT NULL),
    'date_of_birth', COALESCE(v_prof.date_of_birth, v_kyc.date_of_birth),
    'date_of_birth_masked', v_masked_dob,
    'gender', COALESCE(v_prof.gender, 'prefer_not_to_say'),
    'nationality', COALESCE(v_prof.nationality, v_kyc.nationality, 'KHM'),
    'address_line', v_prof.address_line,
    'sangkat_commune', v_prof.sangkat_commune,
    'khan_district', v_prof.khan_district,
    'province', v_prof.province,
    'country', COALESCE(v_prof.country, 'Cambodia'),
    'postal_code', v_prof.postal_code,
    'avatar_path', v_prof.avatar_path,
    'identity_locked', v_is_locked,
    'completeness_percent', v_completeness,
    'missing_items', v_missing,
    'kyc_status', COALESCE(v_kyc.status, 'not_started'),
    'kyc_level', COALESCE(v_kyc.level, 0),
    'mfa_enabled', COALESCE(v_sec.mfa_enabled, false),
    'has_pin', (v_prof.pin_hash IS NOT NULL)
  );
END;
$$;

-- 4. RPC: update_profile_avatar(p_avatar_path, p_device_id)
CREATE OR REPLACE FUNCTION public.update_profile_avatar(
  p_avatar_path text,
  p_device_id text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHENTICATED' USING ERRCODE = '42501';
  END IF;

  UPDATE public.profiles
  SET avatar_path = p_avatar_path,
      updated_at = now()
  WHERE id = v_uid;

  INSERT INTO public.profile_history (user_id, field, old_value_masked, new_value_masked, changed_by, device_id)
  VALUES (v_uid, 'avatar_path', 'previous_avatar', COALESCE(p_avatar_path, 'removed'), 'user', p_device_id);

  INSERT INTO public.audit_logs (user_id, action, details)
  VALUES (v_uid, 'update_profile_avatar', jsonb_build_object('avatar_path', p_avatar_path));

  RETURN jsonb_build_object('success', true, 'avatar_path', p_avatar_path);
END;
$$;

-- 5. RPCs: get_profile_history, get_profile_change_requests, cancel_profile_change_request
CREATE OR REPLACE FUNCTION public.get_profile_history()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid;
  v_history jsonb;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHENTICATED' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(
    jsonb_build_object(
      'id', id,
      'field', field,
      'old_value_masked', old_value_masked,
      'new_value_masked', new_value_masked,
      'changed_by', changed_by,
      'device_id', device_id,
      'created_at', created_at
    ) ORDER BY created_at DESC
  ), '[]'::jsonb)
  INTO v_history
  FROM public.profile_history
  WHERE user_id = v_uid;

  RETURN v_history;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_profile_change_requests()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid;
  v_requests jsonb;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHENTICATED' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(
    jsonb_build_object(
      'id', id,
      'field_group', field_group,
      'old_value_masked', old_value_masked,
      'new_value', new_value_encrypted,
      'reason', reason,
      'supporting_doc_path', supporting_doc_path,
      'status', status,
      'rejection_reason', rejection_reason,
      'created_at', created_at,
      'resolved_at', resolved_at
    ) ORDER BY created_at DESC
  ), '[]'::jsonb)
  INTO v_requests
  FROM public.profile_change_requests
  WHERE user_id = v_uid;

  RETURN v_requests;
END;
$$;

CREATE OR REPLACE FUNCTION public.cancel_profile_change_request(p_request_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid;
  v_req record;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHENTICATED' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_req FROM public.profile_change_requests WHERE id = p_request_id AND user_id = v_uid;
  IF v_req IS NULL THEN
    RAISE EXCEPTION 'REQUEST_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_req.status <> 'pending_review' THEN
    RAISE EXCEPTION 'CANNOT_CANCEL: Only pending requests can be cancelled.' USING ERRCODE = '22023';
  END IF;

  UPDATE public.profile_change_requests
  SET status = 'cancelled', resolved_at = now()
  WHERE id = p_request_id;

  INSERT INTO public.audit_logs (user_id, action, details)
  VALUES (v_uid, 'cancel_profile_change_request', jsonb_build_object('request_id', p_request_id));

  RETURN jsonb_build_object('success', true, 'request_id', p_request_id, 'status', 'cancelled');
END;
$$;

-- 6. Storage Bucket for Profile Avatars: profiles/avatars/{user_id}/...
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'profiles',
  'profiles',
  true,
  5242880,
  ARRAY['image/jpeg', 'image/png', 'image/webp']
)
ON CONFLICT (id) DO UPDATE
SET public = true,
    file_size_limit = 5242880,
    allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp'];

DROP POLICY IF EXISTS profiles_avatar_select ON storage.objects;
CREATE POLICY profiles_avatar_select ON storage.objects
  FOR SELECT TO public
  USING (bucket_id = 'profiles');

DROP POLICY IF EXISTS profiles_avatar_insert ON storage.objects;
CREATE POLICY profiles_avatar_insert ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'profiles'
    AND (storage.foldername(name))[1] = 'avatars'
    AND (storage.foldername(name))[2] = auth.uid()::text
  );

DROP POLICY IF EXISTS profiles_avatar_update ON storage.objects;
CREATE POLICY profiles_avatar_update ON storage.objects
  FOR UPDATE TO authenticated
  USING (
    bucket_id = 'profiles'
    AND (storage.foldername(name))[1] = 'avatars'
    AND (storage.foldername(name))[2] = auth.uid()::text
  )
  WITH CHECK (
    bucket_id = 'profiles'
    AND (storage.foldername(name))[1] = 'avatars'
    AND (storage.foldername(name))[2] = auth.uid()::text
  );

DROP POLICY IF EXISTS profiles_avatar_delete ON storage.objects;
CREATE POLICY profiles_avatar_delete ON storage.objects
  FOR DELETE TO authenticated
  USING (
    bucket_id = 'profiles'
    AND (storage.foldername(name))[1] = 'avatars'
    AND (storage.foldername(name))[2] = auth.uid()::text
  );

NOTIFY pgrst, 'reload schema';

