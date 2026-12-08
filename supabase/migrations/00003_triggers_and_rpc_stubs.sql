-- 00003_triggers_and_rpc_stubs.sql
-- Signup trigger (profile + default demo accounts) and RPC function definitions/stubs.

-- Helper: generate a unique 9-digit account number
CREATE OR REPLACE FUNCTION public.generate_account_no()
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_candidate text;
BEGIN
  LOOP
    v_candidate := (100000000 + floor(random() * 900000000)::bigint)::text;
    EXIT WHEN NOT EXISTS (
      SELECT 1 FROM public.accounts WHERE account_no = v_candidate
    );
  END LOOP;
  RETURN v_candidate;
END;
$$;

-- Trigger: create profile and default USD (1000.00) + KHR (4000000.00) demo accounts on user signup
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_full_name text;
  v_phone text;
BEGIN
  v_full_name := COALESCE(
    NULLIF(trim(NEW.raw_user_meta_data ->> 'full_name'), ''),
    NULLIF(split_part(COALESCE(NEW.email, ''), '@', 1), ''),
    'Demo User'
  );

  v_phone := COALESCE(
    NULLIF(trim(NEW.phone), ''),
    NULLIF(trim(NEW.raw_user_meta_data ->> 'phone'), '')
  );

  INSERT INTO public.profiles (id, full_name, phone)
  VALUES (NEW.id, v_full_name, v_phone)
  ON CONFLICT (id) DO NOTHING;

  -- Default USD account with demo starting balance 1000.00
  INSERT INTO public.accounts (user_id, account_no, currency, balance)
  VALUES (NEW.id, public.generate_account_no(), 'USD', 1000.00);

  -- Secondary KHR account with demo starting balance 4,000,000.00 KHR
  INSERT INTO public.accounts (user_id, account_no, currency, balance)
  VALUES (NEW.id, public.generate_account_no(), 'KHR', 4000000.00);

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_new_user();

-- =========================================================
-- RPC: set_pin (Phase 1)
-- =========================================================
CREATE OR REPLACE FUNCTION public.set_pin(p_pin text)
RETURNS void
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

  IF p_pin IS NULL OR p_pin !~ '^[0-9]{6}$' THEN
    RAISE EXCEPTION 'INVALID_PIN_FORMAT' USING ERRCODE = '22023';
  END IF;

  UPDATE public.profiles
  SET
    pin_hash = extensions.crypt(p_pin, extensions.gen_salt('bf')),
    pin_failed_attempts = 0,
    pin_locked_until = NULL
  WHERE id = v_uid;
END;
$$;

-- =========================================================
-- RPC: verify_pin (Phase 1)
-- =========================================================
CREATE OR REPLACE FUNCTION public.verify_pin(p_pin text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_profile public.profiles%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_profile
  FROM public.profiles
  WHERE id = v_uid
  FOR UPDATE;

  IF NOT FOUND OR v_profile.pin_hash IS NULL THEN
    RAISE EXCEPTION 'PIN_NOT_SET' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.pin_locked_until IS NOT NULL AND v_profile.pin_locked_until > now() THEN
    RAISE EXCEPTION 'PIN_LOCKED' USING ERRCODE = 'P0001';
  END IF;

  IF extensions.crypt(COALESCE(p_pin, ''), v_profile.pin_hash) = v_profile.pin_hash THEN
    UPDATE public.profiles
    SET pin_failed_attempts = 0,
        pin_locked_until = NULL
    WHERE id = v_uid;
    RETURN true;
  ELSE
    UPDATE public.profiles
    SET
      pin_failed_attempts = v_profile.pin_failed_attempts + 1,
      pin_locked_until = CASE
        WHEN v_profile.pin_failed_attempts + 1 >= 5 THEN now() + interval '15 minutes'
        ELSE NULL
      END
    WHERE id = v_uid;
    RETURN false;
  END IF;
END;
$$;

-- =========================================================
-- RPC Stubs for Phase 3 and Phase 5
-- =========================================================
CREATE OR REPLACE FUNCTION public.lookup_account(p_account_no text)
RETURNS TABLE (account_no text, owner_name text, currency text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  RAISE EXCEPTION 'NOT_IMPLEMENTED: lookup_account will be implemented in Phase 3'
    USING ERRCODE = '0A000';
END;
$$;

CREATE OR REPLACE FUNCTION public.transfer_funds(
  p_from_account uuid,
  p_to_account_no text,
  p_amount numeric,
  p_note text,
  p_pin text,
  p_type text DEFAULT 'transfer'
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  RAISE EXCEPTION 'NOT_IMPLEMENTED: transfer_funds will be implemented in Phase 3'
    USING ERRCODE = '0A000';
END;
$$;

CREATE OR REPLACE FUNCTION public.approve_qr_session(p_token text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  RAISE EXCEPTION 'NOT_IMPLEMENTED: approve_qr_session will be implemented in Phase 5'
    USING ERRCODE = '0A000';
END;
$$;

REVOKE ALL ON FUNCTION public.generate_account_no() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.handle_new_user() FROM PUBLIC;

REVOKE ALL ON FUNCTION public.set_pin(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.set_pin(text) TO authenticated;

REVOKE ALL ON FUNCTION public.verify_pin(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.verify_pin(text) TO authenticated;

REVOKE ALL ON FUNCTION public.lookup_account(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.lookup_account(text) TO authenticated;

REVOKE ALL ON FUNCTION public.transfer_funds(uuid, text, numeric, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.transfer_funds(uuid, text, numeric, text, text, text) TO authenticated;

REVOKE ALL ON FUNCTION public.approve_qr_session(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.approve_qr_session(text) TO authenticated;

