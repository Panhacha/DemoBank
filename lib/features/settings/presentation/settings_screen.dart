import 'package:demo_bank_app/core/router/app_router.dart';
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
    final colorScheme = theme.colorScheme;
    final authAsync = ref.watch(authControllerProvider);
    final currentLocale = ref.watch(localeProvider);
    final currentThemeMode = ref.watch(themeModeProvider);
    final biometricSupported =
        ref.watch(biometricSupportedProvider).asData?.value ?? false;
    final biometricEnabled =
        ref.watch(biometricEnabledProvider).asData?.value ?? false;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settingsTitle),
      ),
      body: SafeArea(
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
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  l10n.profileSectionTitle,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: colorScheme.primaryContainer,
                      child: Icon(
                        Icons.person_outline,
                        color: colorScheme.onPrimaryContainer,
                      ),
                    ),
                    title: Text(profile.fullName),
                    subtitle: Text(profile.email ?? profile.phone ?? ''),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push(AppRoutes.profile),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  l10n.preferencesSectionTitle,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.languageLabel,
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 10),
                        SegmentedButton<String>(
                          segments: [
                            ButtonSegment(
                              value: 'en',
                              label: Text(l10n.languageEnglish),
                            ),
                            ButtonSegment(
                              value: 'km',
                              label: Text(l10n.languageKhmer),
                            ),
                          ],
                          selected: {currentLocale.languageCode},
                          onSelectionChanged: (selection) {
                            ref
                                .read(localeProvider.notifier)
                                .setLocale(Locale(selection.first));
                          },
                        ),
                        const SizedBox(height: 20),
                        Text(
                          l10n.themeLabel,
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 10),
                        SegmentedButton<ThemeMode>(
                          segments: [
                            ButtonSegment(
                              value: ThemeMode.system,
                              label: Text(l10n.themeSystem),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              label: Text(l10n.themeLight),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              label: Text(l10n.themeDark),
                            ),
                          ],
                          selected: {currentThemeMode},
                          onSelectionChanged: (selection) {
                            ref
                                .read(themeModeProvider.notifier)
                                .setThemeMode(selection.first);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  l10n.securitySectionTitle,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.shield_outlined),
                        title: Text(
                          currentLocale.languageCode == 'km'
                              ? 'មជ្ឈមណ្ឌលសុវត្ថិភាព និងអត្តសញ្ញាណ'
                              : 'Security & Identity Center',
                        ),
                        subtitle: Text(
                          currentLocale.languageCode == 'km'
                              ? 'PIN, ពាក្យសម្ងាត់, ជីវមាត្រ និងការការពារគណនី'
                              : 'PIN, Password, Biometrics & Step-Up Protection',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push(AppRoutes.security),
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        secondary: const Icon(Icons.fingerprint),
                        title: Text(l10n.biometricUnlockLabel),
                        subtitle: Text(
                          biometricSupported
                              ? l10n.biometricUnlockSubtitle
                              : l10n.biometricNotSupportedSubtitle,
                        ),
                        value: biometricSupported && biometricEnabled,
                        onChanged: biometricSupported
                            ? (value) => ref
                                .read(biometricEnabledProvider.notifier)
                                .setEnabled(value)
                            : null,
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.pin_outlined),
                        title: Text(l10n.changePinLabel),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push(AppRoutes.changePin),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.qr_code_scanner_rounded),
                        title: Text(l10n.webPortalLoginLabel),
                        subtitle: Text(l10n.webPortalLoginSubtitle),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push(AppRoutes.scanQr),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: colorScheme.primaryContainer,
                      child: Icon(
                        Icons.system_update_rounded,
                        color: colorScheme.onPrimaryContainer,
                      ),
                    ),
                    title: Text(
                      currentLocale.languageCode == 'km'
                          ? 'កំណែកម្មវិធី និងការអាប់ដេត'
                          : 'App Version & Updates',
                    ),
                    subtitle: Builder(
                      builder: (context) {
                        final upd = ref.watch(appUpdateControllerProvider);
                        final installedLabel = upd != null
                            ? 'v${upd.installed.versionName} (+${upd.installed.buildNumber})'
                            : 'v1.0.0 (+1)';
                        final patchNum = upd?.ota.currentPatchNumber;
                        final patchSuffix = patchNum != null ? ' • Patch #$patchNum' : '';
                        if (upd?.hasNewerApk == true) {
                          return Text(
                            '$installedLabel$patchSuffix → v${upd!.latest!.versionName} available',
                          );
                        }
                        if (upd?.isOtaRestartRequired == true) {
                          return Text(
                            currentLocale.languageCode == 'km'
                                ? '$installedLabel • មាន Patch ថ្មីរួចរាល់ (ចុចដើម្បីបើកឡើងវិញ)'
                                : '$installedLabel • OTA Patch Ready (Tap to restart)',
                            style: const TextStyle(
                              color: Color(0xFF10B981),
                              fontWeight: FontWeight.w600,
                            ),
                          );
                        }
                        return Text('$installedLabel$patchSuffix');
                      },
                    ),
                    trailing: const Icon(Icons.refresh_rounded),
                    onTap: () => _checkManualUpdate(context, ref, currentLocale.languageCode == 'km'),
                  ),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () => _confirmLogout(context, ref),
                  icon: Icon(Icons.logout, color: colorScheme.error),
                  label: Text(
                    l10n.logoutButton,
                    style: TextStyle(color: colorScheme.error),
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    side: BorderSide(color: colorScheme.error),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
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
      builder: (ctx) => AlertDialog(
        title: Text(
          isKm
              ? 'មានកំណែថ្មី v${latest.versionName} (+${latest.buildNumber})'
              : 'Update Available v${latest.versionName} (+${latest.buildNumber})',
        ),
        content: Text(
          (isKm ? latest.releaseNotesKm : latest.releaseNotesEn) ??
              (isKm
                  ? 'មានកំណែ Android APK ថ្មីសម្រាប់ដំឡើង។'
                  : 'A newer Android APK build is ready to download.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(isKm ? 'ពេលក្រោយ' : 'Later'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await ref
                  .read(appUpdateRepositoryProvider)
                  .openDownloadUrl(latest.apkUrl);
            },
            child: Text(isKm ? 'តាម Browser' : 'Browser'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              final result = await ref
                  .read(appUpdateRepositoryProvider)
                  .downloadAndInstallApk(latest.apkUrl);
              if (!context.mounted) return;
              if (result.outcome == ApkInstallOutcome.needsPermission) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      isKm
                          ? 'សូមបើកសិទ្ធិ "Allow from this source" រួចចុចដំឡើងម្តងទៀត!'
                          : 'Enable "Allow from this source" then tap Install again.',
                    ),
                  ),
                );
              } else if (result.outcome == ApkInstallOutcome.failed) {
                final ok = await ref
                    .read(appUpdateRepositoryProvider)
                    .openDownloadUrl(latest.apkUrl);
                if (!ok && context.mounted) {
                  await Clipboard.setData(ClipboardData(text: latest.apkUrl));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        isKm
                            ? 'បានចម្លងតំណទាញយក APK — សូមបើកក្នុង Chrome!'
                            : 'Copied APK link — open it in Chrome to install.',
                      ),
                    ),
                  );
                }
              }
            },
            child: Text(isKm ? 'ទាញយក & ដំឡើង' : 'Download & Install'),
          ),
        ],
      ),
    );
  }
}

