-- Phase 5: Web portal QR login RPCs

CREATE OR REPLACE FUNCTION public.approve_qr_session(p_token text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_session public.qr_sessions%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'UNAUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF p_token IS NULL OR length(trim(p_token)) = 0 THEN
    RAISE EXCEPTION 'QR_SESSION_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  SELECT *
  INTO v_session
  FROM public.qr_sessions
  WHERE token = trim(p_token)
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'QR_SESSION_NOT_FOUND' USING ERRCODE = 'P0001';
  END IF;

  IF v_session.status = 'approved' THEN
    RAISE EXCEPTION 'QR_SESSION_ALREADY_APPROVED' USING ERRCODE = 'P0001';
  END IF;

  IF v_session.status = 'expired' OR v_session.expires_at <= now() THEN
    UPDATE public.qr_sessions
    SET status = 'expired'
    WHERE id = v_session.id;

    RAISE EXCEPTION 'QR_SESSION_EXPIRED' USING ERRCODE = 'P0001';
  END IF;

  UPDATE public.qr_sessions
  SET status = 'approved',
      approved_by = v_uid
  WHERE id = v_session.id;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_qr_session_result(p_token text)
RETURNS TABLE (
  token text,
  status text,
  approved_by_name text,
  expires_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
BEGIN
  IF p_token IS NULL OR length(trim(p_token)) = 0 THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT
    qs.token,
    CASE
      WHEN qs.status = 'pending' AND qs.expires_at <= now() THEN 'expired'::text
      ELSE qs.status
    END AS status,
    CASE
      WHEN qs.status = 'approved' THEN p.full_name
      ELSE NULL::text
    END AS approved_by_name,
    qs.expires_at
  FROM public.qr_sessions qs
  LEFT JOIN public.profiles p ON p.id = qs.approved_by
  WHERE qs.token = trim(p_token)
    AND qs.expires_at > now() - interval '5 minutes'
  LIMIT 1;
END;
$$;

REVOKE ALL ON FUNCTION public.approve_qr_session(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.approve_qr_session(text) TO authenticated;

REVOKE ALL ON FUNCTION public.get_qr_session_result(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_qr_session_result(text) TO anon, authenticated;

