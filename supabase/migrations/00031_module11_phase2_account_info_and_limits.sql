-- Migration: 00031_module11_phase2_account_info_and_limits.sql
-- Module 11 Phase 2: Account Information, Masking/Reveal, Limits Tracker, Certificates, and Account Closure

-- 1. Certificates Table
CREATE TABLE IF NOT EXISTS public.account_certificates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  account_id uuid NOT NULL REFERENCES public.accounts(id) ON DELETE CASCADE,
  cert_number text UNIQUE NOT NULL,
  purpose text DEFAULT 'Proof of Account',
  issued_at timestamptz NOT NULL DEFAULT now(),
  qr_payload text NOT NULL,
  verification_hash text NOT NULL,
  status text NOT NULL DEFAULT 'valid' CHECK (status IN ('valid', 'revoked', 'expired')),
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.account_certificates ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view own certificates"
  ON public.account_certificates FOR SELECT
  USING (auth.uid() = user_id);

CREATE POLICY "Users can create own certificates"
  ON public.account_certificates FOR INSERT
  WITH CHECK (auth.uid() = user_id);

-- Helper to generate Certificate Reference Number
CREATE OR REPLACE FUNCTION public.generate_cert_number()
RETURNS text
LANGUAGE plpgsql
AS $$
DECLARE
  v_num text;
  v_exists boolean;
BEGIN
  LOOP
    v_num := 'CERT-' || to_char(CURRENT_DATE, 'YYYY') || '-' || lpad(floor(random() * 90000 + 10000)::text, 5, '0');
    SELECT EXISTS(SELECT 1 FROM public.account_certificates WHERE cert_number = v_num) INTO v_exists;
    EXIT WHEN NOT v_exists;
  END LOOP;
  RETURN v_num;
END;
$$;

-- 2. RPC: get_account_info(p_account_id)
CREATE OR REPLACE FUNCTION public.get_account_info(p_account_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_acc record;
  v_prof record;
  v_kyc record;
  v_used_today numeric := 0;
  v_daily_limit numeric := 500;
  v_single_limit numeric := 200;
  v_kyc_level int := 0;
  v_kyc_status text := 'unverified';
  v_remaining numeric;
  v_masked_acc text;
  v_raw_acc text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  -- 1. Fetch account
  SELECT id, account_number, account_no, account_type, currency, balance, balance_minor, status, is_primary, nickname, created_at
  INTO v_acc
  FROM public.accounts
  WHERE id = p_account_id AND user_id = v_uid;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  v_raw_acc := coalesce(v_acc.account_number, v_acc.account_no, '000000000');
  IF length(v_raw_acc) > 4 THEN
    v_masked_acc := '**** ' || substring(v_raw_acc from length(v_raw_acc) - 3);
  ELSE
    v_masked_acc := '**** ' || v_raw_acc;
  END IF;

  -- 2. Fetch profile
  SELECT customer_id, full_name_km, full_name_en, display_name
  INTO v_prof
  FROM public.profiles
  WHERE id = v_uid;

  -- 3. Fetch KYC status & limits
  SELECT level, status INTO v_kyc
  FROM public.kyc_profiles
  WHERE user_id = v_uid;

  IF FOUND THEN
    v_kyc_level := coalesce(v_kyc.level, 0);
    v_kyc_status := coalesce(v_kyc.status, 'unverified');
  END IF;

  -- KYC limit thresholds (USD base)
  IF v_kyc_level >= 2 AND v_kyc_status = 'verified' THEN
    v_daily_limit := 50000;
    v_single_limit := 10000;
  ELSIF v_kyc_level = 1 AND v_kyc_status = 'verified' THEN
    v_daily_limit := 5000;
    v_single_limit := 2000;
  ELSE
    v_daily_limit := 500;
    v_single_limit := 200;
  END IF;

  -- If currency is KHR, scale by 4000
  IF upper(coalesce(v_acc.currency, 'USD')) = 'KHR' THEN
    v_daily_limit := v_daily_limit * 4000;
    v_single_limit := v_single_limit * 4000;
  END IF;

  -- 4. Calculate today's used outgoing transfer volume
  SELECT coalesce(sum(amount), 0) INTO v_used_today
  FROM public.transactions
  WHERE source_account_id = p_account_id
    AND type IN ('transfer', 'transferOut', 'bill_payment', 'phone_topup', 'payment')
    AND created_at >= date_trunc('day', now());

  v_remaining := GREATEST(0, v_daily_limit - v_used_today);

  RETURN jsonb_build_object(
    'account_id', v_acc.id,
    'account_number_masked', v_masked_acc,
    'account_type', coalesce(v_acc.account_type, 'savings'),
    'currency', coalesce(v_acc.currency, 'USD'),
    'balance', coalesce(v_acc.balance, 0),
    'balance_minor', coalesce(v_acc.balance_minor, 0),
    'status', coalesce(v_acc.status, 'active'),
    'is_primary', coalesce(v_acc.is_primary, false),
    'nickname', v_acc.nickname,
    'opening_date', v_acc.created_at,
    'customer_id', coalesce(v_prof.customer_id, 'CUST-00000000'),
    'full_name_km', v_prof.full_name_km,
    'full_name_en', v_prof.full_name_en,
    'display_name', coalesce(v_prof.display_name, 'User'),
    'kyc_level', v_kyc_level,
    'kyc_status', v_kyc_status,
    'daily_limit', v_daily_limit,
    'single_transfer_limit', v_single_limit,
    'used_today', v_used_today,
    'remaining_limit_today', v_remaining,
    'branch_name', 'Phnom Penh Main Branch (សាខាកណ្តាលភ្នំពេញ)',
    'swift_code', 'DEMOKHPPXXX'
  );
END;
$$;

-- 3. RPC: reveal_account_number(p_account_id, p_step_up_token)
CREATE OR REPLACE FUNCTION public.reveal_account_number(
  p_account_id uuid,
  p_step_up_token text DEFAULT NULL
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_acc_no text;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT coalesce(account_number, account_no) INTO v_acc_no
  FROM public.accounts
  WHERE id = p_account_id AND user_id = v_uid;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  -- Write to audit logs
  INSERT INTO public.audit_logs (user_id, action, metadata)
  VALUES (
    v_uid,
    'account_number_revealed',
    jsonb_build_object(
      'account_id', p_account_id,
      'revealed_at', now(),
      'token_provided', (p_step_up_token IS NOT NULL)
    )
  );

  RETURN v_acc_no;
END;
$$;

-- 4. RPC: generate_account_certificate(p_account_id, p_purpose)
CREATE OR REPLACE FUNCTION public.generate_account_certificate(
  p_account_id uuid,
  p_purpose text DEFAULT 'Proof of Account'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_cert_no text;
  v_hash text;
  v_qr text;
  v_cert public.account_certificates%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.accounts WHERE id = p_account_id AND user_id = v_uid) THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  v_cert_no := public.generate_cert_number();
  v_hash := encode(digest(v_cert_no || ':' || p_account_id || ':' || now()::text, 'sha256'), 'hex');
  v_qr := 'https://verify.demobank.com.kh/cert/' || v_cert_no || '?h=' || substring(v_hash from 1 for 12);

  INSERT INTO public.account_certificates (
    user_id, account_id, cert_number, purpose, qr_payload, verification_hash
  )
  VALUES (
    v_uid, p_account_id, v_cert_no, coalesce(p_purpose, 'Proof of Account'), v_qr, v_hash
  )
  RETURNING * INTO v_cert;

  -- Audit log
  INSERT INTO public.audit_logs (user_id, action, metadata)
  VALUES (
    v_uid,
    'certificate_generated',
    jsonb_build_object('cert_number', v_cert_no, 'account_id', p_account_id)
  );

  RETURN to_jsonb(v_cert);
END;
$$;

-- 5. RPC: request_account_closure(p_account_id, p_reason, p_pin)
CREATE OR REPLACE FUNCTION public.request_account_closure(
  p_account_id uuid,
  p_reason text,
  p_pin text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_pin_ok boolean;
  v_acc record;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  -- Verify PIN
  SELECT public.verify_pin(p_pin) INTO v_pin_ok;
  IF NOT v_pin_ok THEN
    RAISE EXCEPTION 'WRONG_PIN' USING ERRCODE = 'P0001';
  END IF;

  SELECT id, balance, balance_minor, status, is_primary
  INTO v_acc
  FROM public.accounts
  WHERE id = p_account_id AND user_id = v_uid
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  IF v_acc.status = 'closed' THEN
    RAISE EXCEPTION 'ACCOUNT_ALREADY_CLOSED' USING ERRCODE = 'P0001';
  END IF;

  -- Strict zero balance requirement
  IF coalesce(v_acc.balance, 0) != 0 OR coalesce(v_acc.balance_minor, 0) != 0 THEN
    RAISE EXCEPTION 'BALANCE_NOT_ZERO' USING ERRCODE = 'P0003';
  END IF;

  -- Update account status to closed
  UPDATE public.accounts
  SET status = 'closed',
      is_primary = false,
      updated_at = now()
  WHERE id = p_account_id;

  -- If this was primary account, make another active account primary if exists
  IF v_acc.is_primary THEN
    UPDATE public.accounts
    SET is_primary = true
    WHERE id = (
      SELECT id FROM public.accounts
      WHERE user_id = v_uid AND status = 'active'
      ORDER BY created_at ASC
      LIMIT 1
    );
  END IF;

  -- Audit log
  INSERT INTO public.audit_logs (user_id, action, metadata)
  VALUES (
    v_uid,
    'account_closed',
    jsonb_build_object('account_id', p_account_id, 'reason', p_reason, 'closed_at', now())
  );

  RETURN jsonb_build_object(
    'success', true,
    'account_id', p_account_id,
    'status', 'closed',
    'closed_at', now()
  );
END;
$$;

-- Permissions
GRANT EXECUTE ON FUNCTION public.get_account_info(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reveal_account_number(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.generate_account_certificate(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_account_closure(uuid, text, text) TO authenticated;

