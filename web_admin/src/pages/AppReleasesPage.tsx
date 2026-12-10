import React, { useCallback, useEffect, useRef, useState } from 'react';
import {
  AlertCircle,
  CheckCircle2,
  Copy,
  DownloadCloud,
  RefreshCw,
  Rocket,
  ShieldAlert,
  Terminal,
  Trash2,
  Upload,
} from 'lucide-react';
import { readApkMetadata } from '../lib/apkMetadata';
import { useBackgroundTask } from '../lib/backgroundTask';
import { formatDateTime, getErrorMessage } from '../lib/formatters';
import { useI18n } from '../lib/i18n';
import { supabase } from '../lib/supabase';
import { uploadFileResumable } from '../lib/tusUpload';

interface AppReleaseItem {
  id: string;
  platform: 'android' | 'ios';
  version_name: string;
  build_number: number;
  min_supported_build: number;
  apk_url: string;
  storage_path: string | null;
  ota_patch_tag: string | null;
  release_notes_km: string | null;
  release_notes_en: string | null;
  is_force_update: boolean;
  is_active: boolean;
  publisher_name: string | null;
  created_at: string;
}

export const AppReleasesPage: React.FC = () => {
  const { t } = useI18n();
  const { setApkUpload } = useBackgroundTask();

  const [releases, setReleases] = useState<AppReleaseItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

  // Publish form state
  const [versionName, setVersionName] = useState('1.0.5');
  const [buildNumber, setBuildNumber] = useState('9');
  const [minSupportedBuild, setMinSupportedBuild] = useState('4');
  const [otaPatchTag, setOtaPatchTag] = useState('');
  const [apkUrl, setApkUrl] = useState('');
  const [storagePath, setStoragePath] = useState<string | null>(null);
  const [uploadedFileMeta, setUploadedFileMeta] = useState<string | null>(null);
  const [notesKm, setNotesKm] = useState('កែលម្អល្បឿន និងស្ថិរភាពប្រព័ន្ធ Demo Bank');
  const [notesEn, setNotesEn] = useState('Performance improvements and stability fixes.');
  const [isForceUpdate, setIsForceUpdate] = useState(false);
  const [notifyAll, setNotifyAll] = useState(true);

  const [uploadingApk, setUploadingApk] = useState(false);
  const [uploadPercent, setUploadPercent] = useState<number>(0);
  const [uploadedApkBuild, setUploadedApkBuild] = useState<number | null>(null);
  const [submitting, setSubmitting] = useState(false);
  const [busyId, setBusyId] = useState<string | null>(null);
  const mountedRef = useRef(true);

  useEffect(() => {
    mountedRef.current = true;
    return () => {
      mountedRef.current = false;
    };
  }, []);

  const loadReleases = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const { data, error: rpcError } = await supabase.rpc('admin_list_app_releases');
      if (rpcError) throw rpcError;
      if (!mountedRef.current) return;
      const list = (data ?? []) as AppReleaseItem[];
      setReleases(list);
      if (list.length > 0) {
        const activeLatest = list.find((r) => r.is_active);
        if (activeLatest) {
          setVersionName((prev) => prev || activeLatest.version_name);
        }
      }
    } catch (err) {
      if (!mountedRef.current) return;
      setError(getErrorMessage(err, 'Failed to load app releases'));
    } finally {
      if (mountedRef.current) {
        setLoading(false);
      }
    }
  }, []);

  useEffect(() => {
    void loadReleases();
  }, [loadReleases]);

  const handleUploadApk = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    e.target.value = '';
    if (!file) return;

    const maxFreeTierBytes = 50 * 1024 * 1024;
    if (file.size > maxFreeTierBytes) {
      const mb = (file.size / (1024 * 1024)).toFixed(1);
      setError(
        t(
          `ឯកសារ APK មានទំហំ ${mb} MB ធំជាងកម្រិត 50 MB របស់ Supabase Storage Free Tier! សូម Build APK ដោយប្រើ --target-platform android-arm64 (~44 MB) រួចសាកល្បងម្តងទៀត។`,
          `APK is ${mb} MB, which exceeds Supabase Free Tier's 50 MB object limit. Build with --target-platform android-arm64 (~44 MB) and re-upload.`
        )
      );
      return;
    }

    const mb = (file.size / (1024 * 1024)).toFixed(1);
    setUploadingApk(true);
    setUploadPercent(0);
    setError(null);
    setNotice(null);
    setApkUpload({ status: 'uploading', fileName: file.name, sizeMb: mb });
    try {
      const apkMeta = await readApkMetadata(file);
      const detectedVer = apkMeta.versionName || versionName.trim() || '1.0.5';
      const detectedBuild = apkMeta.versionCode ? String(apkMeta.versionCode) : buildNumber || '9';
      const maxActiveBuild = releases.reduce(
        (max, r) => (r.is_active && r.build_number > max ? r.build_number : max),
        0
      );
      if (mountedRef.current) {
        if (apkMeta.versionName) setVersionName(apkMeta.versionName);
        if (apkMeta.versionCode) setBuildNumber(String(apkMeta.versionCode));
        setUploadedApkBuild(apkMeta.versionCode ?? null);
      }

      if (apkMeta.versionCode !== null && apkMeta.versionCode <= maxActiveBuild) {
        setError(
          t(
            `⚠️ ឯកសារ APK នេះមាន Build +${apkMeta.versionCode} (v${detectedVer}) ដែលតូចជាង ឬស្មើកំណែ Live បច្ចុប្បន្ន (+${maxActiveBuild})! សូមប្រាកដថាអ្នកបានរង់ចាំ Flutter Build ថ្មីចប់រួចរាល់សិន មុននឹង Upload ។`,
            `⚠️ This APK is build +${apkMeta.versionCode} (v${detectedVer}), which is not newer than the current active release (+${maxActiveBuild}). Make sure your latest Flutter APK build finished before uploading.`
          )
        );
      }

      const cleanName = file.name.replace(/[^a-zA-Z0-9._-]/g, '_');
      const path = `android/v${detectedVer}-b${detectedBuild}-${Date.now()}-${cleanName}`;

      const {
        data: { session },
      } = await supabase.auth.getSession();

      if (session?.access_token) {
        try {
          await uploadFileResumable({
            bucketName: 'app-releases',
            objectPath: path,
            file,
            accessToken: session.access_token,
            onProgress: (pct) => {
              if (mountedRef.current) setUploadPercent(pct);
            },
          });
        } catch (tusErr) {
          // Fallback once to standard upload if a local proxy strips TUS headers.
          const { error: uploadErr } = await supabase.storage
            .from('app-releases')
            .upload(path, file, {
              cacheControl: '3600',
              upsert: true,
              contentType: 'application/vnd.android.package-archive',
            });
          if (uploadErr) throw tusErr instanceof Error ? tusErr : uploadErr;
        }
      } else {
        const { error: uploadErr } = await supabase.storage
          .from('app-releases')
          .upload(path, file, {
            cacheControl: '3600',
            upsert: true,
            contentType: 'application/vnd.android.package-archive',
          });
        if (uploadErr) throw uploadErr;
      }
      if (!mountedRef.current) return;

      const { data: urlData } = supabase.storage.from('app-releases').getPublicUrl(path);
      const downloadUrl = urlData.publicUrl.includes('?')
        ? urlData.publicUrl
        : `${urlData.publicUrl}?download=demo-bank-v${detectedVer}-b${detectedBuild}.apk`;
      setStoragePath(path);
      setApkUrl(downloadUrl);
      setUploadedFileMeta(`${file.name} (${mb} MB • v${detectedVer} +${detectedBuild})`);
      setApkUpload({ status: 'done', fileName: file.name, sizeMb: mb });
      setNotice(
        t(
          `បាន Upload ${file.name} (${mb} MB • v${detectedVer} +${detectedBuild}) រួចរាល់ — សូមចុចប៊ូតុង "បោះពុម្ព Release ថ្មី" ខាងក្រោមដើម្បីដាក់ឲ្យដំណើរការ!`,
          `Uploaded ${file.name} (${mb} MB • v${detectedVer} +${detectedBuild}) — click "Publish Release" below to activate it!`
        )
      );
    } catch (err) {
      if (!mountedRef.current) return;
      const msg = getErrorMessage(err, 'Failed to upload APK file');
      setError(msg);
      setApkUpload({ status: 'error', fileName: file.name, message: msg });
    } finally {
      if (mountedRef.current) {
        setUploadingApk(false);
      }
    }
  };

  const handlePublish = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!versionName.trim() || !apkUrl.trim()) return;

    const bNum = Number(buildNumber);
    const minB = Number(minSupportedBuild);
    if (!Number.isInteger(bNum) || bNum < 1) {
      setError(t('Build Number ត្រូវតែជាចំនួនគត់ >= 1', 'Build Number must be an integer >= 1'));
      return;
    }
    if (uploadedApkBuild !== null && bNum !== uploadedApkBuild) {
      setError(
        t(
          `លេខ Build Number (${bNum}) មិនត្រូវគ្នានឹង Build Number ក្នុងឯកសារ APK (${uploadedApkBuild}) ទេ! បើបោះពុម្ពបែបនេះ App នឹងវិលជុំសួរ Update មិនចប់។ សូមដំឡើង version ក្នុង pubspec.yaml ទៅ +${bNum} រួច Build APK ថ្មី ឬកំណត់ Build Number = ${uploadedApkBuild}។`,
          `Build Number (${bNum}) does not match the uploaded APK's versionCode (${uploadedApkBuild}). Publishing a mismatch causes an infinite update loop — bump pubspec.yaml to +${bNum} and rebuild, or set Build Number to ${uploadedApkBuild}.`
        )
      );
      return;
    }

    const urlBuildMatch = apkUrl.match(/-b(\d+)(?=[-./?]|$)/);
    if (urlBuildMatch) {
      const urlBuild = Number(urlBuildMatch[1]);
      if (Number.isInteger(urlBuild) && urlBuild !== bNum) {
        setError(
          t(
            `តំណ Download APK URL បង្ហាញថាជាឯកសារ Build +${urlBuild} ប៉ុន្តែអ្នកបានបញ្ចូល Build Number = ${bNum}! ការបោះពុម្ពខុសគ្នានេះនឹងធ្វើឱ្យ App ជាប់ Loop Update រហូត។ សូម Upload ឯកសារ APK +${bNum} ថ្មីវិញ។`,
            `The APK URL is for build +${urlBuild}, but Build Number is set to ${bNum}. Publishing a mismatched URL causes an infinite update loop — please upload the real +${bNum} APK file.`
          )
        );
        return;
      }
    }

    setSubmitting(true);
    setError(null);
    setNotice(null);
    try {
      const { error: rpcError } = await supabase.rpc('admin_publish_app_release', {
        p_platform: 'android',
        p_version_name: versionName.trim(),
        p_build_number: bNum,
        p_min_supported_build: Number.isInteger(minB) && minB >= 1 ? minB : 1,
        p_apk_url: apkUrl.trim(),
        p_storage_path: storagePath,
        p_ota_patch_tag: otaPatchTag.trim() || null,
        p_release_notes_km: notesKm.trim() || null,
        p_release_notes_en: notesEn.trim() || null,
        p_is_force_update: isForceUpdate,
        p_notify_all: notifyAll,
      });
      if (rpcError) throw rpcError;

      setNotice(
        t(
          `បានបោះពុម្ព App v${versionName.trim()} (Build ${bNum}) ជោគជ័យ!`,
          `Published App v${versionName.trim()} (Build ${bNum})`
        )
      );
      setApkUrl('');
      setStoragePath(null);
      setUploadedFileMeta(null);
      setUploadedApkBuild(null);
      setApkUpload({ status: 'idle' });
      setOtaPatchTag('');
      await loadReleases();
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to publish app release'));
    } finally {
      setSubmitting(false);
    }
  };

  const handleToggle = async (
    item: AppReleaseItem,
    patch: { p_is_active?: boolean; p_is_force_update?: boolean }
  ) => {
    setBusyId(item.id);
    setError(null);
    try {
      const { error: rpcError } = await supabase.rpc('admin_toggle_app_release', {
        p_release_id: item.id,
        p_is_active: patch.p_is_active ?? null,
        p_is_force_update: patch.p_is_force_update ?? null,
      });
      if (rpcError) throw rpcError;
      await loadReleases();
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to update release flag'));
    } finally {
      setBusyId(null);
    }
  };

  const handleDelete = async (item: AppReleaseItem) => {
    if (
      !window.confirm(
        t(
          `តើអ្នកពិតជាចង់លុប Release v${item.version_name} (+${item.build_number}) មែនទេ?`,
          `Delete release v${item.version_name} (+${item.build_number})?`
        )
      )
    ) {
      return;
    }

    setBusyId(item.id);
    setError(null);
    setNotice(null);
    try {
      const { error: rpcError } = await supabase.rpc('admin_delete_app_release', {
        p_release_id: item.id,
      });
      if (rpcError) throw rpcError;

      if (item.storage_path) {
        await supabase.storage.from('app-releases').remove([item.storage_path]);
      }

      setNotice(
        t(
          `បានលុប Release v${item.version_name} (+${item.build_number}) រួចរាល់`,
          `Deleted release v${item.version_name} (+${item.build_number})`
        )
      );
      await loadReleases();
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to delete release'));
    } finally {
      setBusyId(null);
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h1 className="text-xl font-bold text-white">
            {t('ការអាប់ដេត App ពីចម្ងាយ (OTA & APK Releases)', 'Remote App Updates (OTA & APK)')}
          </h1>
          <p className="mt-1 text-sm text-slate-400">
            {t(
              'គ្រប់គ្រងកំណែ Android APK (Force Update) និងប្រើ Shorebird សម្រាប់ Silent Code Patch លើទូរស័ព្ទទាំង ២០ គ្រឿង',
              'Manage Android APK releases, Force Update policies, and Shorebird silent OTA patches'
            )}
          </p>
        </div>

        <button
          type="button"
          onClick={() => void loadReleases()}
          disabled={loading}
          className="inline-flex items-center gap-2 rounded-xl border border-slate-700/80 bg-[#0E1628] px-4 py-2 text-xs font-medium text-slate-200 hover:border-sky-500/40 disabled:opacity-50"
        >
          <RefreshCw className={`h-4 w-4 ${loading ? 'animate-spin' : ''}`} />
          {t('ផ្ទុកឡើងវិញ', 'Refresh')}
        </button>
      </div>

      {/* Shorebird Silent Patch Guide */}
      <div className="rounded-2xl border border-sky-500/30 bg-sky-500/10 p-5">
        <div className="flex items-start gap-3">
          <Terminal className="mt-0.5 h-5 w-5 shrink-0 text-sky-400" />
          <div className="min-w-0 flex-1 space-y-2">
            <h2 className="text-sm font-semibold text-white">
              {t(
                'ស្រទាប់ទី ១៖ Shorebird Silent Update (កែកូដ Dart/UI ស្វ័យប្រវត្តិមិនបាច់ Install APK ថ្មី)',
                'Layer 1: Shorebird Silent OTA (Auto-updates Dart/UI without APK reinstall)'
              )}
            </h2>
            <p className="text-xs text-sky-100/80">
              {t(
                'សម្រាប់ការកែ UI ឬ Logic ក្នុង lib/៖ Build ដំបូងដោយ shorebird release android --artifact apk ដាក់លើទូរស័ព្ទទាំង ២០ គ្រឿង។ បន្ទាប់មករាល់ពេលកែកូដ គ្រាន់តែ Run ពាក្យបញ្ជាខាងក្រោម ទូរស័ព្ទទាំង ២០ នឹង Download ស្ងាត់ៗដោយខ្លួនឯង៖',
                'Once the 20 Android devices run a Shorebird release APK, run shorebird patch android after Dart code changes to update all devices silently on launch:'
              )}
            </p>
            <pre className="overflow-x-auto rounded-xl border border-slate-800 bg-[#070B14] p-3 font-mono text-xs text-emerald-300">
{`shorebird patch --platforms=android --release-version=1.0.4+5 --track=stable`}
            </pre>
          </div>
        </div>
      </div>

      {error && (
        <div className="flex items-start gap-2.5 rounded-2xl border border-rose-500/30 bg-rose-500/10 p-4 text-sm text-rose-200">
          <AlertCircle className="mt-0.5 h-5 w-5 shrink-0 text-rose-400" />
          <p>{error}</p>
        </div>
      )}

      {notice && (
        <div className="flex items-start gap-2.5 rounded-2xl border border-emerald-500/30 bg-emerald-500/10 p-4 text-sm text-emerald-200">
          <CheckCircle2 className="mt-0.5 h-5 w-5 shrink-0 text-emerald-400" />
          <p>{notice}</p>
        </div>
      )}

      {/* Layer 2: Publish Native APK / Force Update */}
      <form
        onSubmit={(e) => void handlePublish(e)}
        className="rounded-2xl border border-slate-800/80 bg-[#0B1220] p-5 space-y-4"
      >
        <div className="flex items-center gap-2 text-sm font-semibold text-white">
          <Rocket className="h-4 w-4 text-sky-400" />
          <span>
            {t(
              'ស្រទាប់ទី ២៖ បោះពុម្ព Android APK Release ថ្មី & Force Update Control',
              'Layer 2: Publish Android APK Release & Force Update Control'
            )}
          </span>
        </div>

        <div className="grid gap-3 md:grid-cols-4">
          <div>
            <label className="mb-1 block text-xs text-slate-400">
              {t('ឈ្មោះ Version (pubspec)', 'Version Name')}
            </label>
            <input
              type="text"
              required
              value={versionName}
              onChange={(e) => setVersionName(e.target.value)}
              placeholder="1.0.1"
              className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2 text-sm text-white focus:border-sky-500 focus:outline-none"
            />
          </div>
          <div>
            <label className="mb-1 block text-xs text-slate-400">
              {t('Build Number (+X)', 'Build Number')}
            </label>
            <input
              type="number"
              min={1}
              required
              value={buildNumber}
              onChange={(e) => setBuildNumber(e.target.value)}
              className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2 text-sm text-white focus:border-sky-500 focus:outline-none"
            />
          </div>
          <div>
            <label className="mb-1 block text-xs text-slate-400">
              {t('Min Supported Build', 'Min Supported Build')}
            </label>
            <input
              type="number"
              min={1}
              required
              value={minSupportedBuild}
              onChange={(e) => setMinSupportedBuild(e.target.value)}
              className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2 text-sm text-white focus:border-sky-500 focus:outline-none"
            />
          </div>
          <div>
            <label className="mb-1 block text-xs text-slate-400">
              {t('Shorebird Patch Tag (ស្រេចចិត្ត)', 'OTA Patch Tag (Optional)')}
            </label>
            <input
              type="text"
              value={otaPatchTag}
              onChange={(e) => setOtaPatchTag(e.target.value)}
              placeholder="Patch #1"
              className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2 text-sm text-white focus:border-sky-500 focus:outline-none"
            />
          </div>
        </div>

        <div className="grid gap-3 md:grid-cols-[1fr_auto]">
          <div>
            <label className="mb-1 block text-xs text-slate-400">
              {t('តំណ Download APK (ឬ Upload ឯកសារ .apk ខាងស្តាំ)', 'APK Download URL (or Upload .apk file)')}
            </label>
            <input
              type="url"
              required
              value={apkUrl}
              onChange={(e) => {
                setApkUrl(e.target.value);
                setUploadedApkBuild(null);
              }}
              placeholder="https://.../app-release.apk"
              className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2 text-sm text-white focus:border-sky-500 focus:outline-none"
            />
          </div>

          <div className="flex items-end">
            <label className="inline-flex cursor-pointer items-center gap-2 rounded-xl border border-sky-500/40 bg-sky-500/10 px-4 py-2 text-xs font-semibold text-sky-300 hover:bg-sky-500/20">
              <Upload className="h-4 w-4" />
              {uploadingApk
                ? t(`កំពុង Upload APK (${uploadPercent}%)`, `Uploading APK (${uploadPercent}%)`)
                : t('Upload .apk ទៅ Supabase', 'Upload .apk File')}
              <input
                type="file"
                accept=".apk,application/vnd.android.package-archive"
                disabled={uploadingApk}
                onChange={(e) => void handleUploadApk(e)}
                className="hidden"
              />
            </label>
          </div>
        </div>
        {uploadedFileMeta && (
          <div className="rounded-xl border border-emerald-500/30 bg-emerald-500/10 px-3 py-2 text-xs text-emerald-300">
            {t(
              `ឯកសារត្រៀមរួចរាល់៖ ${uploadedFileMeta} — សូមចុច "បោះពុម្ព Release ថ្មី" ដើម្បីផ្សព្វផ្សាយ។`,
              `Ready to publish: ${uploadedFileMeta} — click Publish Release below.`
            )}
          </div>
        )}

        <div className="grid gap-3 md:grid-cols-2">
          <div>
            <label className="mb-1 block text-xs text-slate-400">
              {t('កំណត់ចំណាំ (ភាសាខ្មែរ)', 'Release Notes (Khmer)')}
            </label>
            <input
              type="text"
              value={notesKm}
              onChange={(e) => setNotesKm(e.target.value)}
              className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2 text-sm text-white focus:border-sky-500 focus:outline-none"
            />
          </div>
          <div>
            <label className="mb-1 block text-xs text-slate-400">
              {t('កំណត់ចំណាំ (English)', 'Release Notes (English)')}
            </label>
            <input
              type="text"
              value={notesEn}
              onChange={(e) => setNotesEn(e.target.value)}
              className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2 text-sm text-white focus:border-sky-500 focus:outline-none"
            />
          </div>
        </div>

        <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between pt-1">
          <div className="flex flex-wrap items-center gap-5">
            <label className="inline-flex items-center gap-2 text-xs text-slate-200 cursor-pointer">
              <input
                type="checkbox"
                checked={isForceUpdate}
                onChange={(e) => setIsForceUpdate(e.target.checked)}
                className="rounded border-slate-600 bg-[#070B14] text-rose-500"
              />
              <span className="flex items-center gap-1 font-medium text-rose-300">
                <ShieldAlert className="h-3.5 w-3.5" />
                {t('Force Update (បង្ខំឱ្យទូរស័ព្ទទាំង ២០ Update ភ្លាម)', 'Force Update Required')}
              </span>
            </label>

            <label className="inline-flex items-center gap-2 text-xs text-slate-300 cursor-pointer">
              <input
                type="checkbox"
                checked={notifyAll}
                onChange={(e) => setNotifyAll(e.target.checked)}
                className="rounded border-slate-600 bg-[#070B14] text-sky-500"
              />
              {t('ផ្ញើសារជូនដំណឹងទៅគ្រប់គណនី', 'Broadcast Notification')}
            </label>
          </div>

          <button
            type="submit"
            disabled={submitting || uploadingApk || !apkUrl.trim()}
            className="inline-flex items-center justify-center gap-2 rounded-xl bg-sky-500 px-5 py-2.5 text-xs font-semibold text-white hover:bg-sky-400 disabled:opacity-50"
          >
            <DownloadCloud className="h-4 w-4" />
            {submitting ? t('កំពុងបោះពុម្ព...', 'Publishing...') : t('បោះពុម្ព Release ថ្មី', 'Publish Release')}
          </button>
        </div>
      </form>

      {/* Published Releases List */}
      <div className="overflow-hidden rounded-2xl border border-slate-800/80 bg-[#0B1220]">
        <div className="border-b border-slate-800/80 px-5 py-3.5">
          <h2 className="text-sm font-semibold text-white">
            {t(`ប្រវត្តិ App Releases (${releases.length})`, `Published App Releases (${releases.length})`)}
          </h2>
        </div>

        {loading ? (
          <div className="p-8 text-center text-sm text-slate-400">
            {t('កំពុងទាញយកទិន្នន័យ...', 'Loading releases...')}
          </div>
        ) : releases.length === 0 ? (
          <div className="p-8 text-center text-sm text-slate-400">
            {t(
              'មិនទាន់មាន Android APK Release ទេ — សូម Upload ឬបញ្ចូល Link ខាងលើដើម្បីចាប់ផ្តើម',
              'No releases published yet — publish a version above.'
            )}
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left text-sm">
              <thead className="border-b border-slate-800/80 bg-[#0E1628] text-xs uppercase text-slate-400">
                <tr>
                  <th className="px-5 py-3">{t('Version & Build', 'Version & Build')}</th>
                  <th className="px-5 py-3">{t('Min Build / OTA', 'Min Build / OTA')}</th>
                  <th className="px-5 py-3">{t('Force / Active', 'Force / Status')}</th>
                  <th className="px-5 py-3">{t('ថ្ងៃបោះពុម្ព', 'Published')}</th>
                  <th className="px-5 py-3 text-right">{t('គ្រប់គ្រង', 'Actions')}</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-800/60">
                {releases.map((r) => (
                  <tr key={r.id} className="hover:bg-[#0E1628]/70">
                    <td className="px-5 py-3.5">
                      <div className="font-semibold text-white">
                        v{r.version_name} <span className="text-sky-400">(+{r.build_number})</span>
                      </div>
                      <div className="max-w-xs truncate text-xs text-slate-400">
                        {r.release_notes_km || r.release_notes_en || '-'}
                      </div>
                    </td>
                    <td className="px-5 py-3.5 text-xs text-slate-300">
                      <div>Min Build: {r.min_supported_build}</div>
                      {r.ota_patch_tag && <div className="text-sky-300">{r.ota_patch_tag}</div>}
                    </td>
                    <td className="px-5 py-3.5">
                      <div className="flex flex-wrap gap-1.5">
                        <span
                          className={`rounded-full px-2.5 py-0.5 text-[11px] font-semibold ${
                            r.is_active
                              ? 'border border-emerald-500/30 bg-emerald-500/15 text-emerald-300'
                              : 'border border-slate-700 bg-slate-800 text-slate-400'
                          }`}
                        >
                          {r.is_active ? 'Active' : 'Disabled'}
                        </span>
                        {r.is_force_update && (
                          <span className="rounded-full border border-rose-500/30 bg-rose-500/15 px-2.5 py-0.5 text-[11px] font-semibold text-rose-300">
                            FORCE
                          </span>
                        )}
                      </div>
                    </td>
                    <td className="px-5 py-3.5 text-xs text-slate-400">
                      <div>{formatDateTime(r.created_at)}</div>
                      <div>{r.publisher_name ?? '-'}</div>
                    </td>
                    <td className="px-5 py-3.5 text-right">
                      <div className="inline-flex items-center gap-2">
                        <button
                          type="button"
                          onClick={() => {
                            void navigator.clipboard.writeText(r.apk_url);
                            setNotice(t('បាន Copy តំណ Download APK', 'Copied APK URL'));
                          }}
                          className="rounded-lg border border-slate-700 px-2.5 py-1 text-xs text-slate-300 hover:text-white"
                          title="Copy APK URL"
                        >
                          <Copy className="h-3.5 w-3.5" />
                        </button>
                        <button
                          type="button"
                          disabled={busyId === r.id}
                          onClick={() =>
                            void handleToggle(r, { p_is_force_update: !r.is_force_update })
                          }
                          className="rounded-lg border border-rose-500/40 bg-rose-500/10 px-2.5 py-1 text-xs font-medium text-rose-300 hover:bg-rose-500/20 disabled:opacity-50"
                        >
                          {r.is_force_update ? t('ដក Force', 'Unforce') : t('Force', 'Force')}
                        </button>
                        <button
                          type="button"
                          disabled={busyId === r.id}
                          onClick={() => void handleToggle(r, { p_is_active: !r.is_active })}
                          className="rounded-lg border border-sky-500/40 bg-sky-500/10 px-2.5 py-1 text-xs font-medium text-sky-300 hover:bg-sky-500/20 disabled:opacity-50"
                        >
                          {r.is_active ? t('បិទ', 'Disable') : t('បើក', 'Enable')}
                        </button>
                        <button
                          type="button"
                          disabled={busyId === r.id}
                          onClick={() => void handleDelete(r)}
                          className="rounded-lg border border-slate-700 bg-slate-800/70 px-2 py-1 text-xs text-rose-300 hover:border-rose-500/40 hover:bg-rose-500/15 disabled:opacity-50"
                          title={t('លុប', 'Delete')}
                        >
                          <Trash2 className="h-3.5 w-3.5" />
                        </button>
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
};

