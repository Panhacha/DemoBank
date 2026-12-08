import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/security/domain/security_models.dart';
import 'package:demo_bank_app/features/security/domain/security_validators.dart';
import 'package:demo_bank_app/features/security/presentation/security_providers.dart';
import 'package:demo_bank_app/features/security/presentation/widgets/rooted_device_warning_banner.dart';
import 'package:demo_bank_app/features/security/presentation/widgets/step_up_auth_sheet.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Central Security & Identity Hub (Module 8 Phase 1).
class SecurityCenterScreen extends ConsumerStatefulWidget {
  const SecurityCenterScreen({super.key});

  @override
  ConsumerState<SecurityCenterScreen> createState() =>
      _SecurityCenterScreenState();
}

class _SecurityCenterScreenState extends ConsumerState<SecurityCenterScreen> {
  bool _togglingBiometric = false;

  Future<void> _onToggleBiometric(bool enable, bool isKm) async {
    if (_togglingBiometric) return;
    setState(() => _togglingBiometric = true);
    try {
      final deviceSec = ref.read(deviceSecurityServiceProvider);
      final bioNotifier = ref.read(biometricEnabledProvider.notifier);
      final secRepo = ref.read(securityRepositoryProvider);

      if (enable) {
        // 1. Check biometric hardware & enrollment locally
        final bioService = ref.read(biometricServiceProvider);
        final available = await bioService.isBiometricAvailable();
        if (!available) {
          _showSnack(
            isKm
                ? 'ឧបករណ៍នេះមិនគាំទ្រ ឬមិនទាន់ដំឡើងស្កេនជីវមាត្រទេ។ សូមប្រើលេខ PIN ជំនួស។'
                : 'Biometrics not available or not enrolled on this device. Use PIN instead.',
            isError: true,
          );
          return;
        }

        // 2. Require fresh PIN step-up BEFORE enabling biometric unlock
        if (!mounted) return;
        final stepUp = await StepUpAuthSheet.requireStepUp(
          context,
          ref,
          actionScope: 'enable_biometric',
          subtitleKm: 'បញ្ចូលលេខ PIN 6 ខ្ទង់ ដើម្បីបើកការដោះសោរដោយជីវមាត្រ។',
          subtitleEn: 'Enter your 6-digit PIN to enable local biometric unlock.',
          forceFresh: true,
        );
        if (stepUp == null) return;

        // 3. Prompt local OS biometric confirmation (biometric data NEVER leaves device)
        final verifiedBio = await bioService.authenticate(
          localizedReason: isKm
              ? 'ស្កេនជីវមាត្រដើម្បីភ្ជាប់ការដោះសោរលើឧបករណ៍នេះ'
              : 'Authenticate to bind local biometric unlock on this device',
        );
        if (!verifiedBio) {
          _showSnack(
            isKm
                ? 'ការផ្ទៀងផ្ទាត់ជីវមាត្រមិនជោគជ័យ ឬត្រូវបានបោះបង់។'
                : 'Biometric verification was cancelled or failed.',
            isError: true,
          );
          return;
        }

        // 4. Provision local keystore unlock secret + update informational server flag
        await deviceSec.provisionBiometricUnlockSecret();
        await bioNotifier.setEnabled(true);
        await secRepo.setBiometricPreference(
          enabled: true,
          stepUpToken: stepUp.token,
        );
        await ref.read(userSecurityStatusProvider.notifier).refresh();

        _showSnack(
          isKm
              ? 'បានបើកការដោះសោរដោយជីវមាត្រ (រក្សាទុកសុវត្ថិភាពលើឧបករណ៍តែប៉ុណ្ណោះ)'
              : 'Biometric unlock enabled (stored locally in secure keystore only)',
        );
      } else {
        await deviceSec.clearBiometricUnlockSecret();
        await bioNotifier.setEnabled(false);
        await secRepo.setBiometricPreference(enabled: false);
        await ref.read(userSecurityStatusProvider.notifier).refresh();
        _showSnack(
          isKm ? 'បានបិទការដោះសោរដោយជីវមាត្រ' : 'Biometric unlock disabled',
        );
      }
    } on SecurityFailure catch (f) {
      _showSnack(f.localizedMessage(isKm: isKm), isError: true);
    } catch (_) {
      _showSnack(
        const SecurityFailure(SecurityFailureCode.unknown)
            .localizedMessage(isKm: isKm),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _togglingBiometric = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? const Color(0xFFB91C1C) : null,
          content: Text(msg),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isKm = ref.watch(localeProvider).languageCode == 'km';
    final statusAsync = ref.watch(userSecurityStatusProvider);
    final biometricSupported =
        ref.watch(biometricSupportedProvider).asData?.value ?? false;
    final biometricEnabledLocal =
        ref.watch(biometricEnabledProvider).asData?.value ?? false;

    return Scaffold(
      appBar: AppBar(
        title: Text(isKm ? 'សុវត្ថិភាព និងអត្តសញ្ញាណ' : 'Security & Identity'),
      ),
      body: statusAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) {
          final failure = err is SecurityFailure
              ? err
              : const SecurityFailure(SecurityFailureCode.unknown);
          final isOffline = failure.code == SecurityFailureCode.network;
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
                    size: 52,
                    color: isOffline
                        ? const Color(0xFF64748B)
                        : const Color(0xFFEF4444),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isOffline
                        ? (isKm ? 'គ្មានការភ្ជាប់អ៊ីនធឺណិត' : 'You are offline')
                        : (isKm ? 'មិនអាចផ្ទុកស្ថានភាពសុវត្ថិភាពបានទេ' : 'Could not load security status'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    failure.localizedMessage(isKm: isKm),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () =>
                        ref.read(userSecurityStatusProvider.notifier).refresh(),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(isKm ? 'ព្យាយាមម្តងទៀត' : 'Try again'),
                  ),
                ],
              ),
            ),
          );
        },
        data: (sec) {
          final bioOn = biometricSupported && biometricEnabledLocal;
          return RefreshIndicator(
            onRefresh: () =>
                ref.read(userSecurityStatusProvider.notifier).refresh(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                const RootedDeviceWarningBanner(),

                // Security posture card
                GlassContainer(
                  borderRadius: 22,
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: (sec.isPinLocked
                                      ? const Color(0xFFEF4444)
                                      : const Color(0xFF10B981))
                                  .withValues(alpha: 0.16),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              sec.isPinLocked
                                  ? Icons.lock_clock_rounded
                                  : Icons.verified_user_outlined,
                              color: sec.isPinLocked
                                  ? const Color(0xFFEF4444)
                                  : const Color(0xFF10B981),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  sec.isPinLocked
                                      ? (isKm
                                          ? 'លេខ PIN ត្រូវបានចាក់សោរជាបណ្ដោះអាសន្ន'
                                          : 'PIN Temporarily Locked')
                                      : (isKm
                                          ? 'គណនីត្រូវបានការពារ'
                                          : 'Account Protection Active'),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  sec.isPinLocked
                                      ? (isKm
                                          ? 'នៅសល់ ${LockoutFormatter.formatRemaining(sec.lockoutRemainingSeconds, isKm: true)}'
                                          : 'Locked for ${LockoutFormatter.formatRemaining(sec.lockoutRemainingSeconds, isKm: false)}')
                                      : (isKm
                                          ? 'ចាក់សោរស្វ័យប្រវត្តិក្រោយ 2 នាទី • រារាំង Screenshot លើអេក្រង់សំខាន់'
                                          : 'Auto-lock after 2 min • App-switcher blur & screenshot shield active'),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color:
                                        isDark ? Colors.white60 : Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                Text(
                  isKm ? 'ការចូលប្រព័ន្ធ និងលេខ PIN' : 'PIN, Password & Biometrics',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 8),

                GlassContainer(
                  borderRadius: 20,
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      SwitchListTile(
                        key: const ValueKey('security-biometric-switch'),
                        secondary: const Icon(Icons.fingerprint_rounded),
                        title: Text(
                          isKm ? 'ដោះសោរដោយជីវមាត្រ' : 'Biometric Unlock',
                        ),
                        subtitle: Text(
                          biometricSupported
                              ? (isKm
                                  ? 'ដោះសោរលើឧបករណ៍តែប៉ុណ្ណោះ (ទិន្នន័យជីវមាត្រមិនផ្ញើទៅ Server ឡើយ)'
                                  : 'Local device unlock only — biometric data never leaves your phone')
                              : (isKm
                                  ? 'ឧបករណ៍មិនគាំទ្រ ឬមិនទាន់ដំឡើងជីវមាត្រទេ'
                                  : 'Not available or not enrolled on this device'),
                        ),
                        value: bioOn,
                        onChanged: _togglingBiometric || !biometricSupported
                            ? null
                            : (v) => _onToggleBiometric(v, isKm),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.badge_outlined, color: Color(0xFF10B981)),
                        title: Text(
                          isKm
                              ? 'ផ្ទៀងផ្ទាត់អត្តសញ្ញាណ (KYC) និងដែនកំណត់'
                              : 'Identity Verification (KYC) & Limits',
                        ),
                        subtitle: Text(
                          isKm
                              ? 'ពិនិត្យកម្រិតគណនី (Level 0, 1, 2) ដែនកំណត់ផ្ទេរប្រាក់ និងដំឡើងកម្រិត'
                              : 'Check account tiers, daily transfer limits & upgrade identity',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push(AppRoutes.securityKyc),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.verified_user_outlined),
                        title: Text(
                          isKm
                              ? 'ការផ្ទៀងផ្ទាត់ 2 ជំហាន (2FA)'
                              : 'Two-Factor Authentication (2FA)',
                        ),
                        subtitle: Text(
                          sec.mfaEnabled
                              ? (isKm
                                  ? 'កំពុងបើក (${sec.mfaMethod == 'totp' ? 'Authenticator' : 'SMS Mock'})'
                                  : 'Enabled (${sec.mfaMethod == 'totp' ? 'Authenticator' : 'SMS Mock'})')
                              : (isKm
                                  ? 'បន្ថែមកម្មវិធី Authenticator (TOTP) ឬ SMS (Mock)'
                                  : 'Add Authenticator app (TOTP) or SMS (Mock)'),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push(AppRoutes.securityMfa),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.devices_other_rounded),
                        title: Text(
                          isKm
                              ? 'គ្រប់គ្រងឧបករណ៍ (1 គណនី = 1 ឧបករណ៍)'
                              : 'Trusted Devices (Single-Device Policy)',
                        ),
                        subtitle: Text(
                          isKm
                              ? 'មើលឧបករណ៍កំពុងប្រើ បិទឧបករណ៍ និងចាកចេញពីឧបករណ៍ផ្សេង'
                              : 'Manage active device, 24h cooling-off & remote sign-out',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push(AppRoutes.securityDevices),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.history_toggle_off_rounded),
                        title: Text(
                          isKm ? 'ប្រវត្តិការចូលគណនី' : 'Login Activity',
                        ),
                        subtitle: Text(
                          isKm
                              ? 'ពិនិត្យពេលវេលាចូលគណនី ទីតាំង និងសកម្មភាពគួរឲ្យសង្ស័យ'
                              : 'Timeline of sign-ins, locations & "Not me?" quick action',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () =>
                            context.push(AppRoutes.securityLoginActivity),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.pin_outlined),
                        title: Text(isKm ? 'ប្តូរលេខ PIN (6 ខ្ទង់)' : 'Change 6-Digit PIN'),
                        subtitle: Text(
                          isKm
                              ? 'តម្រូវឲ្យបញ្ចូល PIN ចាស់ និងការពារប្រឆាំង PIN ងាយទាយ'
                              : 'Requires current PIN and blocks weak/sequential patterns',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push(AppRoutes.securityChangePin),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.password_rounded),
                        title: Text(isKm ? 'ប្តូរពាក្យសម្ងាត់' : 'Change Password'),
                        subtitle: Text(
                          isKm
                              ? 'តម្រូវឲ្យបញ្ចូលពាក្យសម្ងាត់ចាស់ + Step-Up PIN'
                              : 'Requires current password + fresh PIN step-up',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () =>
                            context.push(AppRoutes.securityChangePassword),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.lock_reset_rounded),
                        title: Text(
                          isKm ? 'ភ្លេចលេខ PIN? កំណត់ឡើងវិញ' : 'Forgot / Reset PIN',
                        ),
                        subtitle: Text(
                          isKm
                              ? 'ផ្ទៀងផ្ទាត់តាម OTP (Mock) + ឈ្មោះគណនី'
                              : 'Re-verify via Mock OTP + KYC-lite name confirmation',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push(AppRoutes.securityForgotPin),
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

