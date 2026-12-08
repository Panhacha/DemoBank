-- ============================================================================
-- 00044_app_releases_delete_and_fix.sql
-- Adds admin_delete_app_release RPC so Web Admin can delete stale/test releases
-- cleanly instead of leaving disabled entries behind.
-- ============================================================================

CREATE OR REPLACE FUNCTION public.admin_delete_app_release(
  p_release_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_row public.app_releases%ROWTYPE;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  DELETE FROM public.app_releases
  WHERE id = p_release_id
  RETURNING * INTO v_row;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'RELEASE_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_admin_id,
    'ADMIN_APP_RELEASE_DELETED',
    'app_releases',
    p_release_id::text,
    jsonb_build_object(
      'version_name', v_row.version_name,
      'build_number', v_row.build_number
    ),
    '{}'::jsonb
  );

  RETURN jsonb_build_object(
    'deleted', true,
    'id', v_row.id,
    'storage_path', v_row.storage_path
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_delete_app_release(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_delete_app_release(uuid) TO authenticated;

