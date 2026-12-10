import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:demo_bank_app/features/updates/data/app_update_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppUpdateNotifier extends Notifier<AppUpdateCheckResult?> {
  DateTime? _lastCheckedAt;
  bool _checking = false;

  @override
  AppUpdateCheckResult? build() {
    Future.microtask(() => checkNow());
    return null;
  }

  Future<AppUpdateCheckResult?> checkNow({
    bool force = false,
    bool downloadOtaIfAvailable = true,
  }) async {
    if (_checking) return state;
    if (!force &&
        _lastCheckedAt != null &&
        DateTime.now().difference(_lastCheckedAt!).inSeconds < 45) {
      return state;
    }

    _checking = true;
    try {
      final res = await ref
          .read(appUpdateRepositoryProvider)
          .checkForUpdate(downloadOtaIfAvailable: downloadOtaIfAvailable);
      _lastCheckedAt = DateTime.now();
      state = res;
      return res;
    } finally {
      _checking = false;
    }
  }
}

final appUpdateControllerProvider =
    NotifierProvider<AppUpdateNotifier, AppUpdateCheckResult?>(
  AppUpdateNotifier.new,
);

/// Enforces mandatory APK updates configured in Web Admin with an in-app
/// progress downloader & Android Package Installer, and surfaces a non-blocking
/// restart prompt whenever Shorebird downloads a new background OTA patch.
class AppUpdateOverlay extends ConsumerStatefulWidget {
  const AppUpdateOverlay({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  ConsumerState<AppUpdateOverlay> createState() => _AppUpdateOverlayState();
}

class _AppUpdateOverlayState extends ConsumerState<AppUpdateOverlay>
    with WidgetsBindingObserver {
  bool _downloadingApk = false;
  bool _openingBrowser = false;
  bool _otaBannerDismissed = false;
  bool _awaitingInstallPermission = false;
  String? _pendingInstallUrl;
  bool _pendingInstallIsKm = true;
  double? _progressRatio;
  String? _progressDetail;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_awaitingInstallPermission &&
          !_downloadingApk &&
          _pendingInstallUrl != null) {
        _resumeAfterPermissionCheck();
      } else if (!_downloadingApk) {
        ref.read(appUpdateControllerProvider.notifier).checkNow(force: true);
      }
    }
  }

  Future<void> _resumeAfterPermissionCheck() async {
    final allowed =
        await ref.read(appUpdateRepositoryProvider).canInstallPackages();
    if (!mounted || !allowed) return;
    final url = _pendingInstallUrl;
    final isKm = _pendingInstallIsKm;
    _awaitingInstallPermission = false;
    if (url != null) {
      await _handleInAppDownload(url, isKm);
    }
  }

  Future<void> _handleInAppDownload(String url, bool isKm) async {
    if (_downloadingApk) return;
    _pendingInstallUrl = url;
    _pendingInstallIsKm = isKm;
    setState(() {
      _downloadingApk = true;
      _progressRatio = 0;
      _progressDetail = isKm ? 'កំពុងភ្ជាប់ទាញយក...' : 'Connecting...';
      _statusMessage = null;
    });

    final repo = ref.read(appUpdateRepositoryProvider);
    final latest = ref.read(appUpdateControllerProvider)?.latest;
    repo.setExpectedBuildNumber(latest?.buildNumber);

    final result = await repo.downloadAndInstallApk(
      url,
      onProgress: (received, total) {
        if (!mounted) return;
        final mbRecv = (received / (1024 * 1024)).toStringAsFixed(1);
        if (total > 0) {
          final ratio = (received / total).clamp(0.0, 1.0);
          final mbTotal = (total / (1024 * 1024)).toStringAsFixed(1);
          final pct = (ratio * 100).round();
          setState(() {
            _progressRatio = ratio;
            _progressDetail = '$pct% • $mbRecv MB / $mbTotal MB';
          });
        } else {
          setState(() {
            _progressRatio = null;
            _progressDetail = '$mbRecv MB';
          });
        }
      },
    );

    if (!mounted) return;
    setState(() {
      _downloadingApk = false;
      _progressRatio = null;
      _progressDetail = null;
      switch (result.outcome) {
        case ApkInstallOutcome.started:
          _awaitingInstallPermission = false;
          _statusMessage = isKm
              ? 'បានទាញយក APK រួចរាល់! សូមចុច «Install / Update» លើផ្ទាំងប្រព័ន្ធ Android។'
              : 'APK downloaded! Tap "Install / Update" on the Android installer prompt.';
        case ApkInstallOutcome.installed:
          _awaitingInstallPermission = false;
          _statusMessage = isKm
              ? 'ដំឡើងកំណែថ្មីជោគជ័យ!'
              : 'Update installed successfully!';
        case ApkInstallOutcome.needsPermission:
          _awaitingInstallPermission = true;
          _statusMessage = isKm
              ? 'សូមបើកសិទ្ធិ «Allow from this source» ក្នុង Settings — ពេលត្រឡប់មកវិញ App នឹងដំឡើងបន្តដោយស្វ័យប្រវត្តិ!'
              : 'Enable "Allow from this source" in Settings — when you return, installation resumes automatically.';
        case ApkInstallOutcome.failed:
          _awaitingInstallPermission = false;
          _statusMessage = isKm
              ? 'ទាញយក/ដំឡើងក្នុង App មិនសម្រេច (${result.errorDetail ?? 'error'})។ សូមសាកល្បង «តាម Browser» ឬ «ចម្លងតំណ»។'
              : 'In-app update failed (${result.errorDetail ?? 'error'}). Try "Browser" or "Copy Link".';
      }
    });
    if (result.outcome == ApkInstallOutcome.installed) {
      ref.read(appUpdateControllerProvider.notifier).checkNow(force: true);
    }
  }

  Future<void> _handleBrowserDownload(String url, bool isKm) async {
    if (_openingBrowser) return;
    setState(() {
      _openingBrowser = true;
      _statusMessage = null;
    });

    final ok = await ref.read(appUpdateRepositoryProvider).openDownloadUrl(url);
    if (!mounted) return;

    setState(() {
      _openingBrowser = false;
      _statusMessage = ok
          ? (isKm
              ? 'កំពុងបើក Browser ដើម្បីទាញយក APK — បន្ទាប់ពីទាញចប់ សូមចុចដំឡើង (Install)។'
              : 'Opening browser to download APK — tap the file once downloaded to install.')
          : (isKm
              ? 'មិនអាចបើក Browser បានទេ។ សូមចុច «ចម្លងតំណ» រួចបើកក្នុង Chrome។'
              : 'Could not open browser. Tap "Copy Link" and paste in Chrome.');
    });
  }

  Future<void> _copyUrl(String url, bool isKm) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    setState(() {
      _statusMessage = isKm
          ? 'បានចម្លងតំណទាញយក APK ហើយ! សូមបើក Chrome រួច Paste ដើម្បីទាញយក។'
          : 'APK link copied! Open Chrome and paste to download.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final updateState = ref.watch(appUpdateControllerProvider);
    final isKm = ref.watch(localeProvider).languageCode == 'km';
    final latest = updateState?.latest;
    final showForceGate =
        updateState != null && updateState.isMandatoryUpdate && latest != null;
    final showOtaRestartBanner = !showForceGate &&
        !_otaBannerDismissed &&
        updateState != null &&
        updateState.isOtaRestartRequired;

    return Stack(
      children: [
        widget.child,
        if (showOtaRestartBanner)
          Positioned(
            top: 0,
            left: 12,
            right: 12,
            child: SafeArea(
              bottom: false,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E1628),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFF10B981).withValues(alpha: 0.55),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.4),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.system_update_alt_rounded,
                          color: Color(0xFF10B981),
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              isKm
                                  ? 'មានការអាប់ដេត UI ថ្មីរួចរាល់${updateState.ota.nextPatchNumber != null ? ' (Patch #${updateState.ota.nextPatchNumber})' : ''}'
                                  : 'Update ready${updateState.ota.nextPatchNumber != null ? ' (Patch #${updateState.ota.nextPatchNumber})' : ''}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              isKm
                                  ? 'ចុច «បើកឡើងវិញ» ដើម្បីប្រើកំណែថ្មីភ្លាមៗ'
                                  : 'Tap Restart to apply the latest update now',
                              style: const TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () {
                          ref.read(appUpdateRepositoryProvider).restartApp();
                        },
                        child: Text(
                          isKm ? 'បើកឡើងវិញ' : 'Restart',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        onPressed: () {
                          setState(() => _otaBannerDismissed = true);
                        },
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: Colors.white54,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (showForceGate)
          Positioned.fill(
            child: Material(
              color: const Color(0xFF070B14).withValues(alpha: 0.96),
              child: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 400),
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0E1628),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color:
                              const Color(0xFF38BDF8).withValues(alpha: 0.35),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Center(
                            child: CircleAvatar(
                              radius: 30,
                              backgroundColor: Color(0x260EA5E9),
                              child: Icon(
                                Icons.system_update_rounded,
                                color: Color(0xFF38BDF8),
                                size: 32,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            isKm
                                ? 'តម្រូវឱ្យអាប់ដេតកម្មវិធីថ្មី'
                                : 'App Update Required',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isKm
                                ? 'កំណែបច្ចុប្បន្ន v${updateState.installed.versionName} (+${updateState.installed.buildNumber}) ត្រូវការអាប់ដេតទៅ v${latest.versionName} (+${latest.buildNumber}) ដើម្បីបន្តប្រើប្រាស់ដោយសុវត្ថិភាព។'
                                : 'Your current build v${updateState.installed.versionName} (+${updateState.installed.buildNumber}) must update to v${latest.versionName} (+${latest.buildNumber}) to continue.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                              height: 1.5,
                            ),
                          ),
                          if ((isKm
                                  ? latest.releaseNotesKm
                                  : latest.releaseNotesEn)
                              ?.trim()
                              .isNotEmpty ==
                              true) ...[
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFF070B14),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                (isKm
                                    ? latest.releaseNotesKm
                                    : latest.releaseNotesEn)!,
                                style: const TextStyle(
                                  color: Color(0xFF38BDF8),
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                          if (_downloadingApk) ...[
                            const SizedBox(height: 14),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: _progressRatio,
                                minHeight: 8,
                                backgroundColor: const Color(0xFF1E293B),
                                color: const Color(0xFF38BDF8),
                              ),
                            ),
                            if (_progressDetail != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                _progressDetail!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Color(0xFF38BDF8),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                          if (_statusMessage != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0EA5E9)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFF38BDF8)
                                      .withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                _statusMessage!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          ElevatedButton.icon(
                            onPressed: _downloadingApk
                                ? null
                                : () => _handleInAppDownload(latest.apkUrl, isKm),
                            icon: _downloadingApk
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.download_rounded),
                            label: Text(
                              _downloadingApk
                                  ? (isKm ? 'កំពុងទាញយក APK...' : 'Downloading APK...')
                                  : (isKm
                                      ? 'ទាញយក និងដំឡើង APK ឥឡូវ'
                                      : 'Download & Install APK'),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0EA5E9),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _openingBrowser
                                      ? null
                                      : () => _handleBrowserDownload(
                                            latest.apkUrl,
                                            isKm,
                                          ),
                                  icon: const Icon(Icons.open_in_browser, size: 17),
                                  label: Text(
                                    isKm ? 'តាម Browser' : 'Browser',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFF38BDF8),
                                    side: BorderSide(
                                      color: const Color(0xFF38BDF8)
                                          .withValues(alpha: 0.35),
                                    ),
                                    padding: const EdgeInsets.symmetric(vertical: 11),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _copyUrl(latest.apkUrl, isKm),
                                  icon: const Icon(Icons.copy_rounded, size: 17),
                                  label: Text(
                                    isKm ? 'ចម្លងតំណ' : 'Copy Link',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFF94A3B8),
                                    side: BorderSide(
                                      color: Colors.white.withValues(alpha: 0.16),
                                    ),
                                    padding: const EdgeInsets.symmetric(vertical: 11),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () {
                              ref
                                  .read(appUpdateControllerProvider.notifier)
                                  .checkNow(force: true);
                            },
                            child: Text(
                              isKm ? 'ពិនិត្យម្តងទៀត' : 'Re-check Version',
                              style: const TextStyle(color: Colors.white60),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
