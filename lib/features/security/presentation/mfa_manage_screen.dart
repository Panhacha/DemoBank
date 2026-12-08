import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/features/security/domain/mfa_models.dart';
import 'package:demo_bank_app/features/security/domain/security_models.dart';
import 'package:demo_bank_app/features/security/presentation/mfa_providers.dart';
import 'package:demo_bank_app/features/security/presentation/security_providers.dart';
import 'package:demo_bank_app/features/security/presentation/widgets/mfa_challenge_sheet.dart';
import 'package:demo_bank_app/features/security/presentation/widgets/step_up_auth_sheet.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Two-Factor Authentication (2FA) Management Screen (Module 8 Phase 2).
class MfaManageScreen extends ConsumerWidget {
  const MfaManageScreen({super.key});

  Future<void> _regenerateCodes(
    BuildContext context,
    WidgetRef ref,
    bool isKm,
  ) async {
    final stepUp = await StepUpAuthSheet.requireStepUp(
      context,
      ref,
      actionScope: 'regenerate_recovery_codes',
      subtitleKm: 'បញ្ចូលលេខ PIN 6 ខ្ទង់ ដើម្បីបង្កើតកូដសង្គ្រោះថ្មី 10 កូដ។',
      subtitleEn: 'Verify your 6-digit PIN to generate 10 new recovery codes.',
      forceFresh: true,
    );
    if (stepUp == null || !context.mounted) return;

    try {
      final codes = await ref
          .read(mfaRepositoryProvider)
          .generateRecoveryCodes(stepUpToken: stepUp.token);
      await ref.read(mfaStatusProvider.notifier).refresh();
      if (!context.mounted) return;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Text(
            isKm ? 'កូដសង្គ្រោះថ្មី (បង្ហាញតែម្តង)' : 'New Recovery Codes (Shown Once)',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isKm
                      ? 'កូដចាស់ទាំងអស់ត្រូវបានលុបចោលហើយ។ សូមចម្លង និងរក្សាទុកកូដថ្មីទាំង 10 នេះ!'
                      : 'All previous codes are invalidated. Copy and save these 10 new codes safely.',
                ),
                const SizedBox(height: 12),
                for (final c in codes)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      c,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: codes.join('\n')));
              },
              child: Text(isKm ? 'ចម្លងទាំងអស់' : 'Copy all'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(isKm ? 'ខ្ញុំបានរក្សាទុកហើយ' : 'I saved them'),
            ),
          ],
        ),
      );
    } on SecurityFailure catch (f) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFFB91C1C),
          content: Text(f.localizedMessage(isKm: isKm)),
        ),
      );
    }
  }

  Future<void> _disableMfa(
    BuildContext context,
    WidgetRef ref,
    bool isKm,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isKm ? 'បិទការផ្ទៀងផ្ទាត់ 2FA?' : 'Disable 2FA?'),
        content: Text(
          isKm
              ? 'ការបិទ 2FA នឹងកាត់បន្ថយសុវត្ថិភាពគណនីរបស់អ្នក។ ប្រព័ន្ធនឹងផ្ញើការជូនដំណឹងសុវត្ថិភាពភ្លាមៗ។'
              : 'Disabling 2FA lowers account protection. A critical security alert will be sent immediately.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isKm ? 'បោះបង់' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isKm ? 'បន្តបិទ 2FA' : 'Disable 2FA'),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;

    final stepUp = await StepUpAuthSheet.requireStepUp(
      context,
      ref,
      actionScope: 'disable_mfa',
      subtitleKm: 'បញ្ចូលលេខ PIN 6 ខ្ទង់ ដើម្បីបញ្ជាក់ការបិទ 2FA។',
      subtitleEn: 'Enter your 6-digit PIN to authorize disabling 2FA.',
      forceFresh: true,
    );
    if (stepUp == null || !context.mounted) return;

    try {
      await ref
          .read(mfaRepositoryProvider)
          .disableMfa(stepUpToken: stepUp.token);
      await ref.read(mfaStatusProvider.notifier).refresh();
      await ref.read(userSecurityStatusProvider.notifier).refresh();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(isKm ? 'បានបិទ 2FA រួចរាល់' : '2FA has been disabled'),
        ),
      );
    } on SecurityFailure catch (f) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFFB91C1C),
          content: Text(f.localizedMessage(isKm: isKm)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isKm = ref.watch(localeProvider).languageCode == 'km';
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final mfaAsync = ref.watch(mfaStatusProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isKm ? 'ការផ្ទៀងផ្ទាត់ 2 ជំហាន (2FA)' : 'Two-Factor Auth (2FA)',
        ),
      ),
      body: mfaAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) {
          final f = err is SecurityFailure
              ? err
              : const SecurityFailure(SecurityFailureCode.unknown);
          final isOffline = f.code == SecurityFailureCode.network;
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isOffline
                        ? Icons.wifi_off_rounded
                        : Icons.error_outline_rounded,
                    size: 50,
                    color: isOffline
                        ? const Color(0xFF64748B)
                        : const Color(0xFFEF4444),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isOffline
                        ? (isKm ? 'គ្មានការភ្ជាប់អ៊ីនធឺណិត' : 'You are offline')
                        : f.localizedMessage(isKm: isKm),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: () =>
                        ref.read(mfaStatusProvider.notifier).refresh(),
                    child: Text(isKm ? 'ព្យាយាមម្តងទៀត' : 'Try again'),
                  ),
                ],
              ),
            ),
          );
        },
        data: (status) {
          return RefreshIndicator(
            onRefresh: () => ref.read(mfaStatusProvider.notifier).refresh(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                GlassContainer(
                  borderRadius: 20,
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: (status.mfaEnabled
                                ? const Color(0xFF10B981)
                                : const Color(0xFF38BDF8))
                            .withValues(alpha: 0.16),
                        child: Icon(
                          status.mfaEnabled
                              ? Icons.verified_user_rounded
                              : Icons.security_outlined,
                          color: status.mfaEnabled
                              ? const Color(0xFF10B981)
                              : const Color(0xFF38BDF8),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              status.mfaEnabled
                                  ? (isKm
                                      ? '2FA កំពុងបើក (${status.method == MfaMethod.totp ? 'Authenticator' : 'SMS Mock'})'
                                      : '2FA Active (${status.method == MfaMethod.totp ? 'Authenticator' : 'SMS Mock'})')
                                  : (isKm ? '2FA មិនទាន់បានបើកទេ' : '2FA Not Enabled'),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              status.mfaEnabled
                                  ? (isKm
                                      ? 'កូដសង្គ្រោះនៅសល់៖ ${status.unusedRecoveryCodes}/10 • ${status.isDeviceRemembered ? 'ឧបករណ៍ត្រូវបានចងចាំ (30 ថ្ងៃ)' : 'ឧបករណ៍មិនទាន់ចងចាំ'}'
                                      : 'Recovery codes left: ${status.unusedRecoveryCodes}/10 • ${status.isDeviceRemembered ? 'Device remembered (30d)' : 'Device not remembered'}')
                                  : (isKm
                                      ? 'បន្ថែមស្រទាប់ការពារទី 2 សម្រាប់ឧបករណ៍ថ្មី និងការផ្ទេរប្រាក់ធំ។'
                                      : 'Add a second layer of defense for new devices and large transfers.'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                if (!status.mfaEnabled)
                  FilledButton.icon(
                    key: const ValueKey('mfa-enable-cta'),
                    onPressed: () => context.push(AppRoutes.securityMfaSetup),
                    icon: const Icon(Icons.add_moderator_outlined),
                    label: Text(isKm ? 'ដំឡើង 2FA ឥឡូវនេះ' : 'Set Up 2FA Now'),
                  )
                else
                  GlassContainer(
                    borderRadius: 20,
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.verified_outlined),
                          title: Text(
                            isKm
                                ? 'សាកល្បងផ្ទៀងផ្ទាត់ 2FA / ចងចាំឧបករណ៍ 30 ថ្ងៃ'
                                : 'Verify 2FA / Remember Device (30 Days)',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () async {
                            final res = await MfaChallengeSheet.show(
                              context,
                              method: status.method ?? MfaMethod.totp,
                              actionScope: 'mfa_test',
                            );
                            if (res?.verified == true && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  behavior: SnackBarBehavior.floating,
                                  content: Text(
                                    isKm
                                        ? 'ផ្ទៀងផ្ទាត់ 2FA ជោគជ័យ!'
                                        : '2FA verified successfully!',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.key_outlined),
                          title: Text(
                            isKm
                                ? 'បង្កើតកូដសង្គ្រោះថ្មី 10 កូដ'
                                : 'Regenerate 10 Recovery Codes',
                          ),
                          subtitle: Text(
                            isKm
                                ? 'នៅសល់ ${status.unusedRecoveryCodes} កូដមិនទាន់ប្រើ'
                                : '${status.unusedRecoveryCodes} unused code(s) remaining',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => _regenerateCodes(context, ref, isKm),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(
                            Icons.gpp_bad_outlined,
                            color: Color(0xFFEF4444),
                          ),
                          title: Text(
                            isKm ? 'បិទការផ្ទៀងផ្ទាត់ 2FA' : 'Disable 2FA',
                            style: const TextStyle(color: Color(0xFFEF4444)),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => _disableMfa(context, ref, isKm),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 16),
                GlassContainer(
                  borderRadius: 18,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isKm
                            ? 'សកម្មភាពដែលតម្រូវ 2FA Step-Up'
                            : 'Step-Up 2FA Policy',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        isKm
                            ? '• ចូលពីឧបករណ៍ថ្មី (New device login)\n'
                                '• ដោះបង្កកគណនី (Unfreeze account)\n'
                                '• ប្តូរលេខទូរស័ព្ទ ឬអ៊ីមែល ឬបិទ 2FA\n'
                                '• ផ្ទេរប្រាក់ធំ (≥ \$500 / 2,000,000 KHR) ឬផ្ទេរលើកដំបូងទៅអ្នកទទួលថ្មី'
                            : '• New device login\n'
                                '• Unfreezing an account\n'
                                '• Changing phone/email or disabling 2FA\n'
                                '• Transfers ≥ \$500 (2,000,000 KHR) or first large transfer to a new recipient',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isDark ? Colors.white70 : Colors.black54,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

