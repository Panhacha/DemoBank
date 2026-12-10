import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/widgets/apple_ui.dart';
import 'package:demo_bank_app/core/widgets/async_state_view.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:demo_bank_app/features/updates/data/app_update_repository.dart';
import 'package:demo_bank_app/features/updates/presentation/app_update_overlay.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final authAsync = ref.watch(authControllerProvider);
    final currentLocale = ref.watch(localeProvider);
    final currentThemeMode = ref.watch(themeModeProvider);
    final biometricSupported =
        ref.watch(biometricSupportedProvider).asData?.value ?? false;
    final biometricEnabled =
        ref.watch(biometricEnabledProvider).asData?.value ?? false;

    return Scaffold(
      backgroundColor: AppleColors.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        title: Text(
          l10n.settingsTitle,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: AsyncStateView<AuthStateSnapshot>(
          isLoading: authAsync.isLoading,
          error: authAsync.error,
          data: authAsync.asData?.value,
          isEmpty: (snapshot) => snapshot.profile == null,
          onRetry: () => ref
              .read(authControllerProvider.notifier)
              .refreshProfile(unlockIfHasPin: true),
          builder: (context, snapshot) {
            final profile = snapshot.profile!;
            final isDark = theme.brightness == Brightness.dark;
            final isKm = currentLocale.languageCode == 'km';
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 112),
              children: [
                AppleSectionHeader(
                  l10n.profileSectionTitle,
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                ),
                AppleGroupedCard(
                  blur: isDark,
                  borderRadius: 18,
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    leading: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: AppleColors.blue.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppleColors.blue.withValues(alpha: 0.30),
                        ),
                      ),
                      child: const Icon(
                        Icons.person_rounded,
                        color: AppleColors.blue,
                        size: 24,
                      ),
                    ),
                    title: Text(
                      profile.fullName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
                    subtitle: Text(
                      profile.email ?? profile.phone ?? '',
                      style: TextStyle(
                        color: AppleColors.secondaryText(context),
                        fontSize: 13,
                      ),
                    ),
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: AppleColors.secondaryText(context),
                    ),
                    onTap: () => context.push(AppRoutes.profile),
                  ),
                ),
                const SizedBox(height: 22),
                AppleSectionHeader(
                  l10n.preferencesSectionTitle,
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                ),
                AppleGroupedCard(
                  blur: isDark,
                  borderRadius: 18,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const AppleIconBadge(
                            icon: Icons.language_rounded,
                            color: AppleColors.indigo,
                            size: 28,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            l10n.languageLabel,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      AppleSegmentedControl<String>(
                        options: [
                          (value: 'en', label: l10n.languageEnglish),
                          (value: 'km', label: l10n.languageKhmer),
                        ],
                        selected: currentLocale.languageCode,
                        onSelected: (lang) {
                          ref
                              .read(localeProvider.notifier)
                              .setLocale(Locale(lang));
                        },
                      ),
                      const SizedBox(height: 16),
                      const AppleHairlineDivider(),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const AppleIconBadge(
                            icon: Icons.contrast_rounded,
                            color: AppleColors.purple,
                            size: 28,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            l10n.themeLabel,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      AppleSegmentedControl<ThemeMode>(
                        options: [
                          (value: ThemeMode.system, label: l10n.themeSystem),
                          (value: ThemeMode.light, label: l10n.themeLight),
                          (value: ThemeMode.dark, label: l10n.themeDark),
                        ],
                        selected: currentThemeMode,
                        onSelected: (mode) {
                          ref
                              .read(themeModeProvider.notifier)
                              .setThemeMode(mode);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                AppleSectionHeader(
                  l10n.securitySectionTitle,
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                ),
                AppleGroupedCard(
                  blur: isDark,
                  borderRadius: 18,
                  child: Column(
                    children: [
                      ListTile(
                        leading: const AppleIconBadge(
                          icon: Icons.shield_rounded,
                          color: AppleColors.blue,
                        ),
                        title: Text(
                          isKm
                              ? 'មជ្ឈមណ្ឌលសុវត្ថិភាព និងអត្តសញ្ញាណ'
                              : 'Security & Identity Center',
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                        subtitle: Text(
                          isKm
                              ? 'PIN, ពាក្យសម្ងាត់, ជីវមាត្រ និងការការពារគណនី'
                              : 'PIN, Password, Biometrics & Step-Up Protection',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppleColors.secondaryText(context),
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: AppleColors.secondaryText(context),
                        ),
                        onTap: () => context.push(AppRoutes.security),
                      ),
                      const AppleHairlineDivider(indent: 58),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            const AppleIconBadge(
                              icon: Icons.fingerprint_rounded,
                              color: AppleColors.green,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.biometricUnlockLabel,
                                    style: const TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    biometricSupported
                                        ? l10n.biometricUnlockSubtitle
                                        : l10n.biometricNotSupportedSubtitle,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: AppleColors.secondaryText(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch.adaptive(
                              value: biometricSupported && biometricEnabled,
                              activeTrackColor: AppleColors.green,
                              onChanged: biometricSupported
                                  ? (value) => ref
                                      .read(biometricEnabledProvider.notifier)
                                      .setEnabled(value)
                                  : null,
                            ),
                          ],
                        ),
                      ),
                      const AppleHairlineDivider(indent: 58),
                      ListTile(
                        leading: const AppleIconBadge(
                          icon: Icons.pin_rounded,
                          color: AppleColors.orange,
                        ),
                        title: Text(
                          l10n.changePinLabel,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: AppleColors.secondaryText(context),
                        ),
                        onTap: () => context.push(AppRoutes.changePin),
                      ),
                      const AppleHairlineDivider(indent: 58),
                      ListTile(
                        leading: const AppleIconBadge(
                          icon: Icons.qr_code_scanner_rounded,
                          color: AppleColors.purple,
                        ),
                        title: Text(
                          l10n.webPortalLoginLabel,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                        subtitle: Text(
                          l10n.webPortalLoginSubtitle,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppleColors.secondaryText(context),
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: AppleColors.secondaryText(context),
                        ),
                        onTap: () => context.push(AppRoutes.scanQr),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                AppleGroupedCard(
                  blur: isDark,
                  borderRadius: 18,
                  child: ListTile(
                    leading: const AppleIconBadge(
                      icon: Icons.system_update_rounded,
                      color: AppleColors.indigo,
                    ),
                    title: Text(
                      isKm
                          ? 'កំណែកម្មវិធី និងការអាប់ដេត'
                          : 'App Version & Updates',
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                    subtitle: Builder(
                      builder: (context) {
                        final upd = ref.watch(appUpdateControllerProvider);
                        final installedLabel = upd != null
                            ? 'v${upd.installed.versionName} (+${upd.installed.buildNumber})'
                            : 'v1.0.0 (+1)';
                        final patchNum = upd?.ota.currentPatchNumber;
                        final patchSuffix =
                            patchNum != null ? ' • Patch #$patchNum' : '';
                        if (upd?.hasNewerApk == true) {
                          return Text(
                            '$installedLabel$patchSuffix → v${upd!.latest!.versionName} available',
                            style: const TextStyle(
                              color: AppleColors.blue,
                              fontWeight: FontWeight.w600,
                            ),
                          );
                        }
                        if (upd?.isOtaRestartRequired == true) {
                          return Text(
                            isKm
                                ? '$installedLabel • មាន Patch ថ្មីរួចរាល់ (ចុចដើម្បីបើកឡើងវិញ)'
                                : '$installedLabel • OTA Patch Ready (Tap to restart)',
                            style: const TextStyle(
                              color: AppleColors.green,
                              fontWeight: FontWeight.w600,
                            ),
                          );
                        }
                        return Text(
                          '$installedLabel$patchSuffix',
                          style: TextStyle(
                            color: AppleColors.secondaryText(context),
                            fontFeatures: AppleColors.tabularNums,
                          ),
                        );
                      },
                    ),
                    trailing: const Icon(
                      Icons.refresh_rounded,
                      color: AppleColors.blue,
                    ),
                    onTap: () => _checkManualUpdate(context, ref, isKm),
                  ),
                ),
                const SizedBox(height: 18),
                AppleGroupedCard(
                  blur: isDark,
                  borderRadius: 16,
                  child: InkWell(
                    onTap: () => _confirmLogout(context, ref),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.logout_rounded,
                            color: AppleColors.red,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            l10n.logoutButton,
                            style: const TextStyle(
                              color: AppleColors.red,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.logoutConfirmTitle),
        content: Text(l10n.logoutConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancelButton),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.logoutButton),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref.read(authControllerProvider.notifier).signOut();
    }
  }

  Future<void> _checkManualUpdate(
    BuildContext context,
    WidgetRef ref,
    bool isKm,
  ) async {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(
            isKm ? 'កំពុងពិនិត្យការអាប់ដេត OTA & APK...' : 'Checking for OTA & APK updates...',
          ),
        ),
      );

    final res = await ref
        .read(appUpdateControllerProvider.notifier)
        .checkNow(force: true, downloadOtaIfAvailable: true);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    if (res != null && res.isOtaRestartRequired && !res.hasNewerApk) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            isKm ? 'បានទាញយកការអាប់ដេតថ្មីរួចរាល់!' : 'OTA Update Ready!',
          ),
          content: Text(
            isKm
                ? 'កូដ/UI ថ្មីត្រូវបានទាញយកដោយស្វ័យប្រវត្តិ (${res.ota.nextPatchNumber != null ? 'Patch #${res.ota.nextPatchNumber}' : 'Patch ថ្មី'})។ ចុច «បើកកម្មវិធីឡើងវិញ» ដើម្បីប្រើប្រាស់ភ្លាមៗ។'
                : 'A new update (${res.ota.nextPatchNumber != null ? 'Patch #${res.ota.nextPatchNumber}' : 'OTA patch'}) has been downloaded. Restart the app to apply it.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(isKm ? 'ពេលក្រោយ' : 'Later'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                ref.read(appUpdateRepositoryProvider).restartApp();
              },
              child: Text(isKm ? 'បើកកម្មវិធីឡើងវិញ' : 'Restart App'),
            ),
          ],
        ),
      );
      return;
    }

    if (res == null || !res.hasNewerApk || res.latest == null) {
      final patchLabel = res?.ota.currentPatchNumber != null
          ? ' • Patch #${res!.ota.currentPatchNumber}'
          : '';
      final verLabel = res != null
          ? 'v${res.installed.versionName} (+${res.installed.buildNumber})$patchLabel'
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isKm
                ? 'កម្មវិធីរបស់អ្នកគឺជាកំណែចុងក្រោយបំផុតហើយ ($verLabel)'
                : 'Your app is already up to date ($verLabel).',
          ),
        ),
      );
      return;
    }

    final latest = res.latest!;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ManualUpdateDialog(
        latest: latest,
        isKm: isKm,
      ),
    );
  }
}

class _ManualUpdateDialog extends ConsumerStatefulWidget {
  const _ManualUpdateDialog({
    required this.latest,
    required this.isKm,
  });

  final RemoteAppRelease latest;
  final bool isKm;

  @override
  ConsumerState<_ManualUpdateDialog> createState() =>
      _ManualUpdateDialogState();
}

class _ManualUpdateDialogState extends ConsumerState<_ManualUpdateDialog>
    with WidgetsBindingObserver {
  bool _downloading = false;
  bool _openingBrowser = false;
  bool _showCopyFallback = false;
  bool _awaitingInstallPermission = false;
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
      if (_awaitingInstallPermission && !_downloading) {
        _resumeAfterPermission();
      } else if (!_downloading) {
        ref.read(appUpdateControllerProvider.notifier).checkNow(force: true);
      }
    }
  }

  Future<void> _resumeAfterPermission() async {
    final allowed =
        await ref.read(appUpdateRepositoryProvider).canInstallPackages();
    if (!mounted || !allowed) return;
    _awaitingInstallPermission = false;
    await _startInAppInstall();
  }

  Future<void> _startInAppInstall() async {
    if (_downloading) return;
    final isKm = widget.isKm;
    setState(() {
      _downloading = true;
      _showCopyFallback = false;
      _progressRatio = 0;
      _progressDetail = isKm ? 'កំពុងភ្ជាប់ទាញយក...' : 'Connecting...';
      _statusMessage = null;
    });

    final repo = ref.read(appUpdateRepositoryProvider);
    repo.setExpectedBuildNumber(widget.latest.buildNumber);

    final result = await repo.downloadAndInstallApk(
      widget.latest.apkUrl,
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
      _downloading = false;
      _progressRatio = null;
      _progressDetail = null;
      switch (result.outcome) {
        case ApkInstallOutcome.started:
          _awaitingInstallPermission = false;
          _statusMessage = isKm
              ? 'បានទាញយក APK រួចរាល់! សូមចុច «Install / Update» លើផ្ទាំងប្រព័ន្ធ Android។'
              : 'APK downloaded! Tap "Install / Update" on the Android prompt.';
        case ApkInstallOutcome.installed:
          _awaitingInstallPermission = false;
          _statusMessage = isKm
              ? 'ដំឡើងកំណែថ្មីជោគជ័យ!'
              : 'Update installed successfully!';
        case ApkInstallOutcome.needsPermission:
          _awaitingInstallPermission = true;
          _statusMessage = isKm
              ? 'សូមបើកសិទ្ធិ «Allow from this source» ក្នុង Settings — ពេលត្រឡប់មកវិញ App នឹងដំឡើងបន្តដោយស្វ័យប្រវត្តិ!'
              : 'Enable "Allow from this source" in Settings, then return and tap Download & Install again.';
        case ApkInstallOutcome.failed:
          _awaitingInstallPermission = false;
          _showCopyFallback = true;
          _statusMessage = isKm
              ? 'ដំឡើងក្នុង App មិនសម្រេច (${result.errorDetail ?? 'error'})។ សូមសាកល្បង «តាម Browser» ឬ «ចម្លងតំណ»។'
              : 'In-app install failed (${result.errorDetail ?? 'error'}). Try "Browser" or "Copy Link".';
      }
    });
    if (result.outcome == ApkInstallOutcome.installed) {
      ref.read(appUpdateControllerProvider.notifier).checkNow(force: true);
    }
  }

  Future<void> _openInBrowser() async {
    if (_openingBrowser) return;
    final isKm = widget.isKm;
    setState(() {
      _openingBrowser = true;
      _statusMessage = null;
    });

    final ok = await ref
        .read(appUpdateRepositoryProvider)
        .openDownloadUrl(widget.latest.apkUrl);
    if (!mounted) return;

    setState(() {
      _openingBrowser = false;
      _showCopyFallback = !ok;
      _statusMessage = ok
          ? (isKm
              ? 'កំពុងបើក Browser ដើម្បីទាញយក APK — ពេលទាញចប់ សូមចុចលើ file ដើម្បីដំឡើង។'
              : 'Opening browser to download APK — tap the downloaded file to install.')
          : (isKm
              ? 'មិនអាចបើក Browser បានទេ។ សូមចុច «ចម្លងតំណ» រួចបើកក្នុង Chrome។'
              : 'Could not open browser. Tap "Copy Link" and open in Chrome.');
    });
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: widget.latest.apkUrl));
    if (!mounted) return;
    setState(() {
      _statusMessage = widget.isKm
          ? 'បានចម្លងតំណ APK ហើយ — សូមបើក Chrome រួច Paste!'
          : 'Copied APK link — open Chrome and paste to download.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final isKm = widget.isKm;
    final latest = widget.latest;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return PopScope(
      canPop: !_downloading,
      child: AlertDialog(
        scrollable: true,
        title: Text(
          isKm
              ? 'មានកំណែថ្មី v${latest.versionName} (+${latest.buildNumber})'
              : 'Update Available v${latest.versionName} (+${latest.buildNumber})',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              (isKm ? latest.releaseNotesKm : latest.releaseNotesEn) ??
                  (isKm
                      ? 'មានកំណែ Android APK ថ្មីសម្រាប់ដំឡើង។'
                      : 'A newer Android APK build is ready to download.'),
            ),
            if (_downloading) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(value: _progressRatio),
              const SizedBox(height: 8),
              Text(
                _progressDetail ?? (isKm ? 'កំពុងទាញយក...' : 'Downloading...'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (_statusMessage != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _statusMessage!,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _downloading ? null : () => Navigator.of(context).pop(),
            child: Text(isKm ? 'ពេលក្រោយ' : 'Later'),
          ),
          if (_showCopyFallback)
            TextButton(
              onPressed: _downloading ? null : _copyLink,
              child: Text(isKm ? 'ចម្លងតំណ' : 'Copy Link'),
            ),
          TextButton(
            onPressed: (_downloading || _openingBrowser) ? null : _openInBrowser,
            child: Text(isKm ? 'តាម Browser' : 'Browser'),
          ),
          FilledButton(
            onPressed: _downloading ? null : _startInAppInstall,
            child: Text(isKm ? 'ទាញយក & ដំឡើង' : 'Download & Install'),
          ),
        ],
      ),
    );
  }
}

