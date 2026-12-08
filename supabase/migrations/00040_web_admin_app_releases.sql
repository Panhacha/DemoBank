-- ============================================================================
-- 00040_web_admin_app_releases.sql
-- Remote Android App Releases & Force Update Control (Web Admin + Mobile App)
-- Pairs with Shorebird silent OTA patches for Dart/UI updates.
-- ============================================================================

-- 1. Public storage bucket for Android APK releases (admin-only uploads)
INSERT INTO storage.buckets (id, name, public, file_size_limit)
VALUES ('app-releases', 'app-releases', true, 157286400)
ON CONFLICT (id) DO UPDATE
SET public = true,
    file_size_limit = COALESCE(storage.buckets.file_size_limit, 157286400);

DROP POLICY IF EXISTS app_releases_public_read ON storage.objects;
CREATE POLICY app_releases_public_read ON storage.objects
  FOR SELECT TO anon, authenticated
  USING (bucket_id = 'app-releases');

DROP POLICY IF EXISTS app_releases_admin_insert ON storage.objects;
CREATE POLICY app_releases_admin_insert ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'app-releases' AND public.is_admin());

DROP POLICY IF EXISTS app_releases_admin_update ON storage.objects;
CREATE POLICY app_releases_admin_update ON storage.objects
  FOR UPDATE TO authenticated
  USING (bucket_id = 'app-releases' AND public.is_admin())
  WITH CHECK (bucket_id = 'app-releases' AND public.is_admin());

DROP POLICY IF EXISTS app_releases_admin_delete ON storage.objects;
CREATE POLICY app_releases_admin_delete ON storage.objects
  FOR DELETE TO authenticated
  USING (bucket_id = 'app-releases' AND public.is_admin());

-- 2. Releases table
CREATE TABLE IF NOT EXISTS public.app_releases (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  platform text NOT NULL DEFAULT 'android' CHECK (platform IN ('android', 'ios')),
  version_name text NOT NULL,
  build_number integer NOT NULL CHECK (build_number > 0),
  min_supported_build integer NOT NULL DEFAULT 1 CHECK (min_supported_build > 0),
  apk_url text NOT NULL,
  storage_path text,
  ota_patch_tag text,
  release_notes_km text,
  release_notes_en text,
  is_force_update boolean NOT NULL DEFAULT false,
  is_active boolean NOT NULL DEFAULT true,
  published_by uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_app_releases_platform_build
  ON public.app_releases (platform, is_active, build_number DESC, created_at DESC);

ALTER TABLE public.app_releases ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS app_releases_select_active ON public.app_releases;
CREATE POLICY app_releases_select_active ON public.app_releases
  FOR SELECT TO anon, authenticated
  USING (is_active = true);

DROP POLICY IF EXISTS app_releases_admin_all ON public.app_releases;
CREATE POLICY app_releases_admin_all ON public.app_releases
  FOR ALL TO authenticated
  USING (public.is_admin())
  WITH CHECK (public.is_admin());

-- 3. Admin RPC: list all releases
CREATE OR REPLACE FUNCTION public.admin_list_app_releases()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, extensions
AS $$
DECLARE
  v_rows jsonb := '[]'::jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(jsonb_agg(row_obj), '[]'::jsonb) INTO v_rows
  FROM (
    SELECT jsonb_build_object(
      'id', r.id,
      'platform', r.platform,
      'version_name', r.version_name,
      'build_number', r.build_number,
      'min_supported_build', r.min_supported_build,
      'apk_url', r.apk_url,
      'storage_path', r.storage_path,
      'ota_patch_tag', r.ota_patch_tag,
      'release_notes_km', r.release_notes_km,
      'release_notes_en', r.release_notes_en,
      'is_force_update', r.is_force_update,
      'is_active', r.is_active,
      'publisher_name', COALESCE(NULLIF(to_jsonb(p)->>'display_name', ''), p.full_name, u.email, 'Admin'),
      'created_at', r.created_at
    ) AS row_obj
    FROM public.app_releases r
    LEFT JOIN public.profiles p ON p.id = r.published_by
    LEFT JOIN auth.users u ON u.id = r.published_by
    ORDER BY r.build_number DESC, r.created_at DESC
    LIMIT 60
  ) sub;

  RETURN v_rows;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_app_releases() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_app_releases() TO authenticated;

-- 4. Admin RPC: publish a new app release (optionally broadcast notification)
CREATE OR REPLACE FUNCTION public.admin_publish_app_release(
  p_platform text DEFAULT 'android',
  p_version_name text DEFAULT '1.0.1',
  p_build_number integer DEFAULT 2,
  p_min_supported_build integer DEFAULT 1,
  p_apk_url text DEFAULT '',
  p_storage_path text DEFAULT NULL,
  p_ota_patch_tag text DEFAULT NULL,
  p_release_notes_km text DEFAULT NULL,
  p_release_notes_en text DEFAULT NULL,
  p_is_force_update boolean DEFAULT false,
  p_notify_all boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_admin_id uuid := auth.uid();
  v_row public.app_releases%ROWTYPE;
  v_uid uuid;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN_ADMIN_ONLY' USING ERRCODE = '42501';
  END IF;

  IF trim(COALESCE(p_version_name, '')) = '' OR trim(COALESCE(p_apk_url, '')) = '' THEN
    RAISE EXCEPTION 'VERSION_AND_URL_REQUIRED' USING ERRCODE = '22023';
  END IF;

  IF p_build_number IS NULL OR p_build_number < 1 THEN
    RAISE EXCEPTION 'INVALID_BUILD_NUMBER' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.app_releases (
    platform,
    version_name,
    build_number,
    min_supported_build,
    apk_url,
    storage_path,
    ota_patch_tag,
    release_notes_km,
    release_notes_en,
    is_force_update,
    is_active,
    published_by
  )
  VALUES (
    CASE WHEN lower(COALESCE(p_platform, 'android')) = 'ios' THEN 'ios' ELSE 'android' END,
    trim(p_version_name),
    p_build_number,
    GREATEST(1, LEAST(COALESCE(p_min_supported_build, 1), p_build_number)),
    trim(p_apk_url),
    NULLIF(trim(COALESCE(p_storage_path, '')), ''),
    NULLIF(trim(COALESCE(p_ota_patch_tag, '')), ''),
    NULLIF(trim(COALESCE(p_release_notes_km, '')), ''),
    NULLIF(trim(COALESCE(p_release_notes_en, '')), ''),
    COALESCE(p_is_force_update, false),
    true,
    v_admin_id
  )
  RETURNING * INTO v_row;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_admin_id,
    'ADMIN_APP_RELEASE_PUBLISHED',
    'app_releases',
    v_row.id::text,
    jsonb_build_object(
      'version_name', v_row.version_name,
      'build_number', v_row.build_number,
      'min_supported_build', v_row.min_supported_build,
      'is_force_update', v_row.is_force_update
    ),
    '{}'::jsonb
  );

  IF COALESCE(p_notify_all, false) AND EXISTS (
    SELECT 1 FROM pg_proc pr
    JOIN pg_namespace n ON n.oid = pr.pronamespace
    WHERE n.nspname = 'public' AND pr.proname = 'create_notification'
  ) THEN
    FOR v_uid IN
      SELECT id FROM public.profiles WHERE COALESCE(role, 'customer') = 'customer'
    LOOP
      PERFORM public.create_notification(
        p_user_id := v_uid,
        p_type := 'system_announcement',
        p_title_key := 'notif.app_update.title',
        p_body_key := 'notif.app_update.body',
        p_params := jsonb_build_object('version', v_row.version_name, 'build', v_row.build_number),
        p_priority := CASE WHEN v_row.is_force_update THEN 'high' ELSE 'normal' END,
        p_category := 'system',
        p_rendered_title := 'កំណែអាប់ដេតថ្មី v' || v_row.version_name,
        p_rendered_body := COALESCE(v_row.release_notes_km, v_row.release_notes_en, 'មានកំណែកម្មវិធីថ្មីសម្រាប់ Demo Bank App។')
      );
    END LOOP;
  END IF;

  RETURN to_jsonb(v_row);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_publish_app_release(text, text, integer, integer, text, text, text, text, text, boolean, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_publish_app_release(text, text, integer, integer, text, text, text, text, text, boolean, boolean) TO authenticated;

-- 5. Admin RPC: toggle active or force update flag
CREATE OR REPLACE FUNCTION public.admin_toggle_app_release(
  p_release_id uuid,
  p_is_active boolean DEFAULT NULL,
  p_is_force_update boolean DEFAULT NULL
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

  UPDATE public.app_releases
  SET is_active = COALESCE(p_is_active, is_active),
      is_force_update = COALESCE(p_is_force_update, is_force_update)
  WHERE id = p_release_id
  RETURNING * INTO v_row;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'RELEASE_NOT_FOUND' USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.audit_logs (user_id, action, entity_type, entity_id, details, metadata)
  VALUES (
    v_admin_id,
    'ADMIN_APP_RELEASE_UPDATED',
    'app_releases',
    p_release_id::text,
    jsonb_build_object('is_active', v_row.is_active, 'is_force_update', v_row.is_force_update),
    '{}'::jsonb
  );

  RETURN to_jsonb(v_row);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_toggle_app_release(uuid, boolean, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_toggle_app_release(uuid, boolean, boolean) TO authenticated;

-- 6. Public/Mobile App RPC: fetch latest active release metadata
CREATE OR REPLACE FUNCTION public.get_latest_app_release(
  p_platform text DEFAULT 'android'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_plat text := CASE WHEN lower(COALESCE(p_platform, 'android')) = 'ios' THEN 'ios' ELSE 'android' END;
  v_row public.app_releases%ROWTYPE;
BEGIN
  SELECT * INTO v_row
  FROM public.app_releases
  WHERE platform = v_plat
    AND is_active = true
  ORDER BY build_number DESC, created_at DESC
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  RETURN to_jsonb(v_row);
END;
$$;

REVOKE ALL ON FUNCTION public.get_latest_app_release(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_latest_app_release(text) TO anon, authenticated;

