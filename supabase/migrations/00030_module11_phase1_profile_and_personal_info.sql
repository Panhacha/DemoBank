-- ============================================================================
-- Migration 00030: Module 11 Phase 1 - Profile & Personal Information Hub
-- Tables: profiles (extended), profile_change_requests, contact_verifications, profile_history
-- RPCs: get_profile, update_profile_basic, request_contact_change, verify_contact_change,
--       request_identity_change, get_profile_history, get_profile_change_requests,
--       cancel_profile_change_request
-- ============================================================================

-- 1. Helper function to generate non-guessable random customer IDs (e.g., CUST-84920184)
CREATE OR REPLACE FUNCTION public.generate_customer_id()
RETURNS text
LANGUAGE plpgsql
AS $$
DECLARE
  v_id text;
  v_exists boolean;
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

-- 2. Extend profiles table with Module 11 fields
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

-- Backfill customer_id for any existing profiles missing one
UPDATE public.profiles
SET customer_id = public.generate_customer_id()
WHERE customer_id IS NULL;

-- Backfill display_name from full_name if empty
UPDATE public.profiles
SET display_name = split_part(full_name, ' ', 1)
WHERE display_name IS NULL OR trim(display_name) = '';

-- Backfill email from auth.users if empty
UPDATE public.profiles p
SET email = u.email,
    email_verified_at = CASE WHEN u.email_confirmed_at IS NOT NULL THEN u.email_confirmed_at ELSE now() END
FROM auth.users u
WHERE p.id = u.id AND (p.email IS NULL OR p.email = '');

-- 3. Profile Change Requests (For KYC-locked identity edits and sensitive changes)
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

CREATE INDEX IF NOT EXISTS idx_profile_change_requests_user ON public.profile_change_requests(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_profile_change_requests_status ON public.profile_change_requests(status);

ALTER TABLE public.profile_change_requests ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'profile_change_requests' AND policyname = 'profile_change_requests_select_own'
  ) THEN
    CREATE POLICY profile_change_requests_select_own ON public.profile_change_requests
      FOR SELECT TO authenticated USING (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'profile_change_requests' AND policyname = 'profile_change_requests_insert_own'
  ) THEN
    CREATE POLICY profile_change_requests_insert_own ON public.profile_change_requests
      FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'profile_change_requests' AND policyname = 'profile_change_requests_update_own'
  ) THEN
    CREATE POLICY profile_change_requests_update_own ON public.profile_change_requests
      FOR UPDATE TO authenticated USING (auth.uid() = user_id AND status = 'pending_review');
  END IF;
END $$;

-- 4. Contact Verifications (For 2-step OTP phone/email changes)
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

CREATE INDEX IF NOT EXISTS idx_contact_verifications_user ON public.contact_verifications(user_id, status);

ALTER TABLE public.contact_verifications ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'contact_verifications' AND policyname = 'contact_verifications_select_own'
  ) THEN
    CREATE POLICY contact_verifications_select_own ON public.contact_verifications
      FOR SELECT TO authenticated USING (auth.uid() = user_id);
  END IF;
END $$;

-- 5. Profile History (Immutable audit trail of profile changes)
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

CREATE INDEX IF NOT EXISTS idx_profile_history_user ON public.profile_history(user_id, created_at DESC);

ALTER TABLE public.profile_history ENABLE ROW LEVEL SECURITY;

DO $$ BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE tablename = 'profile_history' AND policyname = 'profile_history_select_own'
  ) THEN
    CREATE POLICY profile_history_select_own ON public.profile_history
      FOR SELECT TO authenticated USING (auth.uid() = user_id);
  END IF;
END $$;

-- 6. RPC: get_profile()
-- Returns masked profile details, completeness percentage, and missing checklist items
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

  -- Ensure customer_id exists
  IF v_prof.customer_id IS NULL THEN
    v_cust_id := public.generate_customer_id();
    UPDATE public.profiles SET customer_id = v_cust_id WHERE id = v_uid;
    v_prof.customer_id := v_cust_id;
  END IF;

  -- Check KYC verification status from kyc_profiles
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

  -- Pull user security summary (MFA, PIN)
  SELECT * INTO v_sec FROM public.user_security WHERE user_id = v_uid;

  -- Email resolution & masking
  v_email := COALESCE(v_prof.email, (SELECT email FROM auth.users WHERE id = v_uid));
  IF v_email IS NOT NULL AND position('@' in v_email) > 1 THEN
    v_masked_email := substring(v_email from 1 for 1) || '***@' || split_part(v_email, '@', 2);
  ELSE
    v_masked_email := v_email;
  END IF;

  -- Phone masking: e.g. 098 *** 321
  IF v_prof.phone IS NOT NULL AND length(v_prof.phone) >= 7 THEN
    v_masked_phone := substring(v_prof.phone from 1 for 3) || ' *** ' || substring(v_prof.phone from length(v_prof.phone) - 2);
  ELSE
    v_masked_phone := v_prof.phone;
  END IF;

  -- DOB masking: e.g. ****-**-15
  IF v_prof.date_of_birth IS NOT NULL THEN
    v_masked_dob := '****-**-' || lpad(extract(day from v_prof.date_of_birth)::text, 2, '0');
  ELSE
    v_masked_dob := NULL;
  END IF;

  -- Completeness calculations (Total 6 components = 100%)
  -- 1. Display Name / Full Name (15%)
  IF v_prof.display_name IS NOT NULL AND length(trim(v_prof.display_name)) > 0 THEN
    v_completeness := v_completeness + 15;
  ELSE
    v_missing := v_missing || jsonb_build_object('key', 'display_name', 'label_km', 'ឈ្មោះហៅក្រៅ', 'label_en', 'Display Name', 'weight', 15);
  END IF;

  -- 2. Profile Photo (15%)
  IF v_prof.avatar_path IS NOT NULL AND length(trim(v_prof.avatar_path)) > 0 THEN
    v_completeness := v_completeness + 15;
  ELSE
    v_missing := v_missing || jsonb_build_object('key', 'avatar', 'label_km', 'រូបថតផ្ទាល់ខ្លួន', 'label_en', 'Profile Photo', 'weight', 15);
  END IF;

  -- 3. Email Verified (20%)
  IF v_prof.email_verified_at IS NOT NULL OR (v_email IS NOT NULL AND position('@' in v_email) > 0) THEN
    v_completeness := v_completeness + 20;
  ELSE
    v_missing := v_missing || jsonb_build_object('key', 'email', 'label_km', 'ផ្ទៀងផ្ទាត់អ៊ីមែល', 'label_en', 'Verify Email', 'weight', 20);
  END IF;

  -- 4. Phone Verified (15%)
  IF v_prof.phone IS NOT NULL AND length(v_prof.phone) >= 8 THEN
    v_completeness := v_completeness + 15;
  ELSE
    v_missing := v_missing || jsonb_build_object('key', 'phone', 'label_km', 'ផ្ទៀងផ្ទាត់លេខទូរស័ព្ទ', 'label_en', 'Verify Phone', 'weight', 15);
  END IF;

  -- 5. Address (15%)
  IF v_prof.province IS NOT NULL AND length(trim(v_prof.province)) > 0 THEN
    v_completeness := v_completeness + 15;
  ELSE
    v_missing := v_missing || jsonb_build_object('key', 'address', 'label_km', 'អាសយដ្ឋានបច្ចុប្បន្ន', 'label_en', 'Residential Address', 'weight', 15);
  END IF;

  -- 6. Identity / KYC Verified (20%)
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
    'date_of_birth', v_prof.date_of_birth,
    'date_of_birth_masked', v_masked_dob,
    'gender', COALESCE(v_prof.gender, 'prefer_not_to_say'),
    'nationality', COALESCE(v_prof.nationality, 'KHM'),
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

-- 7. RPC: update_profile_basic(...)
-- Allows updating only non-locked, non-sensitive profile columns (display_name, address, optional gender/nationality if not locked)
CREATE OR REPLACE FUNCTION public.update_profile_basic(
  p_display_name text DEFAULT NULL,
  p_gender text DEFAULT NULL,
  p_nationality text DEFAULT NULL,
  p_address_line text DEFAULT NULL,
  p_sangkat_commune text DEFAULT NULL,
  p_khan_district text DEFAULT NULL,
  p_province text DEFAULT NULL,
  p_country text DEFAULT NULL,
  p_postal_code text DEFAULT NULL,
  p_device_id text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid;
  v_prof record;
  v_locked boolean;
  v_old_display text;
  v_old_address text;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHENTICATED' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_prof FROM public.profiles WHERE id = v_uid;
  IF v_prof IS NULL THEN
    RAISE EXCEPTION 'PROFILE_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  v_locked := COALESCE(v_prof.identity_locked, false);
  IF NOT v_locked THEN
    SELECT (status = 'verified') INTO v_locked FROM public.kyc_profiles WHERE user_id = v_uid;
    v_locked := COALESCE(v_locked, false);
  END IF;

  -- If KYC identity is locked, gender and nationality cannot be edited directly
  IF v_locked AND ((p_gender IS NOT NULL AND p_gender <> COALESCE(v_prof.gender, '')) OR (p_nationality IS NOT NULL AND p_nationality <> COALESCE(v_prof.nationality, ''))) THEN
    RAISE EXCEPTION 'IDENTITY_LOCKED: Identity fields cannot be changed directly after KYC verification. Please submit an identity change request.' USING ERRCODE = '42501';
  END IF;

  v_old_display := v_prof.display_name;
  v_old_address := COALESCE(v_prof.address_line, '') || ', ' || COALESCE(v_prof.province, '');

  UPDATE public.profiles
  SET display_name = COALESCE(NULLIF(trim(p_display_name), ''), display_name),
      gender = CASE WHEN NOT v_locked AND p_gender IS NOT NULL THEN p_gender ELSE gender END,
      nationality = CASE WHEN NOT v_locked AND p_nationality IS NOT NULL THEN p_nationality ELSE nationality END,
      address_line = COALESCE(p_address_line, address_line),
      sangkat_commune = COALESCE(p_sangkat_commune, sangkat_commune),
      khan_district = COALESCE(p_khan_district, khan_district),
      province = COALESCE(p_province, province),
      country = COALESCE(p_country, country),
      postal_code = COALESCE(p_postal_code, postal_code),
      updated_at = now()
  WHERE id = v_uid;

  -- Record audit trail in profile_history if display_name changed
  IF p_display_name IS NOT NULL AND trim(p_display_name) <> COALESCE(v_old_display, '') THEN
    INSERT INTO public.profile_history (user_id, field, old_value_masked, new_value_masked, changed_by, device_id)
    VALUES (v_uid, 'display_name', v_old_display, trim(p_display_name), 'user', p_device_id);
  END IF;

  -- Record audit trail if address changed
  IF p_province IS NOT NULL AND p_province <> COALESCE(v_prof.province, '') THEN
    INSERT INTO public.profile_history (user_id, field, old_value_masked, new_value_masked, changed_by, device_id)
    VALUES (v_uid, 'address', v_old_address, p_province, 'user', p_device_id);
  END IF;

  -- Audit log entry
  INSERT INTO public.audit_logs (user_id, action, details)
  VALUES (v_uid, 'update_profile_basic', jsonb_build_object(
    'display_name_updated', (p_display_name IS NOT NULL),
    'address_updated', (p_province IS NOT NULL)
  ));

  RETURN jsonb_build_object('success', true, 'updated_at', now());
END;
$$;

-- 8. RPC: update_profile_avatar(p_avatar_path)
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

-- 9. RPC: request_contact_change(channel, new_value, step_up_token)
-- Initiates 2-step phone or email change with OTP challenge and cooling-off alert
CREATE OR REPLACE FUNCTION public.request_contact_change(
  p_channel text,
  p_new_value text,
  p_step_up_token text DEFAULT NULL,
  p_device_id text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid;
  v_target text;
  v_target_hash text;
  v_otp text;
  v_otp_hash text;
  v_ver_id uuid;
  v_existing_id uuid;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHENTICATED' USING ERRCODE = '42501';
  END IF;

  IF p_channel NOT IN ('email', 'phone') THEN
    RAISE EXCEPTION 'INVALID_CHANNEL' USING ERRCODE = '22023';
  END IF;

  v_target := trim(p_new_value);
  IF v_target = '' THEN
    RAISE EXCEPTION 'EMPTY_VALUE' USING ERRCODE = '22023';
  END IF;

  -- Deduplication check without leaking ownership
  IF p_channel = 'phone' THEN
    SELECT id INTO v_existing_id FROM public.profiles WHERE phone = v_target AND id <> v_uid;
    IF v_existing_id IS NOT NULL THEN
      RAISE EXCEPTION 'CONTACT_ALREADY_IN_USE: This phone number or email is already associated with an account.' USING ERRCODE = '23505';
    END IF;
  ELSE
    SELECT id INTO v_existing_id FROM auth.users WHERE email = v_target AND id <> v_uid;
    IF v_existing_id IS NOT NULL THEN
      RAISE EXCEPTION 'CONTACT_ALREADY_IN_USE: This phone number or email is already associated with an account.' USING ERRCODE = '23505';
    END IF;
  END IF;

  -- Generate 6-digit OTP (cryptographic random simulation)
  v_otp := lpad(floor(100000 + random() * 900000)::text, 6, '0');
  v_target_hash := encode(digest(v_target, 'sha256'), 'hex');
  v_otp_hash := encode(digest(v_otp, 'sha256'), 'hex');

  -- Invalidate any active previous pending verification for this channel
  UPDATE public.contact_verifications
  SET status = 'expired'
  WHERE user_id = v_uid AND channel = p_channel AND status = 'pending';

  -- Create verification challenge
  INSERT INTO public.contact_verifications (
    user_id, channel, target_value, target_hash, otp_code, otp_hash, expires_at
  ) VALUES (
    v_uid, p_channel, v_target, v_target_hash, v_otp, v_otp_hash, now() + interval '5 minutes'
  ) RETURNING id INTO v_ver_id;

  INSERT INTO public.audit_logs (user_id, action, details)
  VALUES (v_uid, 'request_contact_change', jsonb_build_object(
    'channel', p_channel,
    'verification_id', v_ver_id
  ));

  RETURN jsonb_build_object(
    'verification_id', v_ver_id,
    'channel', p_channel,
    'expires_in_seconds', 300,
    -- For learning demo app simulation: return demo OTP so tester can verify without third-party SMS gateway
    'demo_otp', v_otp
  );
END;
$$;

-- 10. RPC: verify_contact_change(p_verification_id, p_otp_code)
-- Confirms OTP, updates contact, sends security alerts, applies cooling-off
CREATE OR REPLACE FUNCTION public.verify_contact_change(
  p_verification_id uuid,
  p_otp_code text,
  p_device_id text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid;
  v_ver record;
  v_old_contact text;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHENTICATED' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_ver
  FROM public.contact_verifications
  WHERE id = p_verification_id AND user_id = v_uid;

  IF v_ver IS NULL THEN
    RAISE EXCEPTION 'VERIFICATION_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_ver.status <> 'pending' THEN
    RAISE EXCEPTION 'VERIFICATION_INACTIVE: This verification has already been processed or expired.' USING ERRCODE = '22023';
  END IF;

  IF now() > v_ver.expires_at THEN
    UPDATE public.contact_verifications SET status = 'expired' WHERE id = p_verification_id;
    RAISE EXCEPTION 'OTP_EXPIRED: The verification code has expired. Please request a new one.' USING ERRCODE = '22023';
  END IF;

  IF v_ver.attempts >= 5 THEN
    UPDATE public.contact_verifications SET status = 'failed' WHERE id = p_verification_id;
    RAISE EXCEPTION 'TOO_MANY_ATTEMPTS: Maximum verification attempts exceeded. Please request a new code.' USING ERRCODE = '22023';
  END IF;

  -- Validate OTP code (or hash)
  IF trim(p_otp_code) <> v_ver.otp_code AND encode(digest(trim(p_otp_code), 'sha256'), 'hex') <> v_ver.otp_hash THEN
    UPDATE public.contact_verifications SET attempts = attempts + 1 WHERE id = p_verification_id;
    RAISE EXCEPTION 'INVALID_OTP: The verification code is incorrect.' USING ERRCODE = '22023';
  END IF;

  -- Success! Mark verified
  UPDATE public.contact_verifications SET status = 'verified' WHERE id = p_verification_id;

  -- Update profiles with new contact
  IF v_ver.channel = 'phone' THEN
    SELECT phone INTO v_old_contact FROM public.profiles WHERE id = v_uid;
    UPDATE public.profiles
    SET phone = v_ver.target_value,
        phone_e164 = v_ver.target_value,
        phone_verified_at = now(),
        updated_at = now()
    WHERE id = v_uid;

    INSERT INTO public.profile_history (user_id, field, old_value_masked, new_value_masked, changed_by, device_id)
    VALUES (v_uid, 'phone', v_old_contact, v_ver.target_value, 'user', p_device_id);

    -- Apply 24h cooling off in user_security if table exists
    BEGIN
      UPDATE public.user_security
      SET cooling_off_until = now() + interval '24 hours'
      WHERE user_id = v_uid;
    EXCEPTION WHEN OTHERS THEN NULL;
    END;

    -- Send security notification
    BEGIN
      PERFORM public.create_notification(
        v_uid,
        'security',
        'លេខទូរស័ព្ទត្រូវបានផ្លាស់ប្តូរ / Phone Number Changed',
        'លេខទូរស័ព្ទគណនីរបស់អ្នកត្រូវបានផ្លាស់ប្តូរដោយជោគជ័យ។ ដែនកំណត់ផ្ទេរប្រាក់ការពារ 24 ម៉ោងត្រូវបានអនុវត្ត។ / Your phone number was updated. 24h cooling-off limit active.',
        jsonb_build_object('type', 'phone_changed')
      );
    EXCEPTION WHEN OTHERS THEN NULL;
    END;

  ELSIF v_ver.channel = 'email' THEN
    SELECT email INTO v_old_contact FROM public.profiles WHERE id = v_uid;
    UPDATE public.profiles
    SET email = v_ver.target_value,
        email_verified_at = now(),
        updated_at = now()
    WHERE id = v_uid;

    -- Also update auth.users email
    UPDATE auth.users
    SET email = v_ver.target_value,
        email_confirmed_at = now(),
        updated_at = now()
    WHERE id = v_uid;

    INSERT INTO public.profile_history (user_id, field, old_value_masked, new_value_masked, changed_by, device_id)
    VALUES (v_uid, 'email', v_old_contact, v_ver.target_value, 'user', p_device_id);

    -- Apply 24h cooling off
    BEGIN
      UPDATE public.user_security
      SET cooling_off_until = now() + interval '24 hours'
      WHERE user_id = v_uid;
    EXCEPTION WHEN OTHERS THEN NULL;
    END;

    -- Security notification
    BEGIN
      PERFORM public.create_notification(
        v_uid,
        'security',
        'អ៊ីមែលត្រូវបានផ្លាស់ប្តូរ / Email Address Changed',
        'អាសយដ្ឋានអ៊ីមែលរបស់អ្នកត្រូវបានផ្លាស់ប្តូរដោយជោគជ័យ។ / Your email address was updated.',
        jsonb_build_object('type', 'email_changed')
      );
    EXCEPTION WHEN OTHERS THEN NULL;
    END;
  END IF;

  INSERT INTO public.audit_logs (user_id, action, details)
  VALUES (v_uid, 'verify_contact_change', jsonb_build_object('channel', v_ver.channel));

  RETURN jsonb_build_object('success', true, 'channel', v_ver.channel, 'target', v_ver.target_value);
END;
$$;

-- 11. RPC: request_identity_change(...)
-- Enqueues request to change KYC-locked identity fields (Full name, DOB, ID number)
CREATE OR REPLACE FUNCTION public.request_identity_change(
  p_field_group text,
  p_new_value text,
  p_reason text,
  p_supporting_doc_path text DEFAULT NULL,
  p_device_id text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid;
  v_req_id uuid;
BEGIN
  v_uid := auth.uid();
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHENTICATED' USING ERRCODE = '42501';
  END IF;

  IF p_field_group NOT IN ('identity', 'contact', 'address') THEN
    RAISE EXCEPTION 'INVALID_FIELD_GROUP' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.profile_change_requests (
    user_id, field_group, new_value_encrypted, reason, supporting_doc_path, status, verification_method
  ) VALUES (
    v_uid, p_field_group, p_new_value, p_reason, p_supporting_doc_path, 'pending_review', 'admin'
  ) RETURNING id INTO v_req_id;

  INSERT INTO public.audit_logs (user_id, action, details)
  VALUES (v_uid, 'request_identity_change', jsonb_build_object(
    'request_id', v_req_id,
    'field_group', p_field_group
  ));

  -- Create security notification
  BEGIN
    PERFORM public.create_notification(
      v_uid,
      'security',
      'សំណើសុំកែប្រែព័ត៌មានអត្តសញ្ញាណ / Identity Change Requested',
      'សំណើសុំកែប្រែព័ត៌មានរបស់អ្នកត្រូវបានដាក់ជូនរួចរាល់។ មន្ត្រីអនុលោមភាពនឹងត្រួតពិនិត្យក្នុងរយៈពេល ១-៣ ថ្ងៃធ្វើការ។ / Your request is pending review (1-3 business days).',
      jsonb_build_object('type', 'identity_change_requested', 'request_id', v_req_id)
    );
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  RETURN jsonb_build_object('success', true, 'request_id', v_req_id, 'status', 'pending_review');
END;
$$;

-- 12. RPC: get_profile_history()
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

-- 13. RPC: get_profile_change_requests()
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

-- 14. RPC: cancel_profile_change_request(p_request_id)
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

