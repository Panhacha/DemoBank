import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/features/security/domain/mfa_models.dart';
import 'package:demo_bank_app/features/security/domain/security_models.dart';
import 'package:demo_bank_app/features/security/presentation/mfa_providers.dart';
import 'package:demo_bank_app/features/security/presentation/security_providers.dart';
import 'package:demo_bank_app/features/security/presentation/widgets/secure_screen_guard.dart';
import 'package:demo_bank_app/features/security/presentation/widgets/step_up_auth_sheet.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

enum _SetupStep { chooseMethod, verifyCode, recoveryCodes }

/// 3-step 2FA Setup Wizard (Module 8 Phase 2).
///
/// Wrapped in [SecureScreenGuard] so screenshots of the TOTP secret QR and
/// single-use recovery codes are blocked on Android (`FLAG_SECURE`).
class MfaSetupWizardScreen extends ConsumerStatefulWidget {
  const MfaSetupWizardScreen({super.key});

  @override
  ConsumerState<MfaSetupWizardScreen> createState() =>
      _MfaSetupWizardScreenState();
}

class _MfaSetupWizardScreenState extends ConsumerState<MfaSetupWizardScreen> {
  final _codeCtrl = TextEditingController();

  _SetupStep _step = _SetupStep.chooseMethod;
  MfaMethod _selectedMethod = MfaMethod.totp;
  TotpEnrollmentPayload? _totpPayload;
  MockOtpChallenge? _smsChallenge;
  List<String> _recoveryCodes = const [];
  bool _savedCodesConfirmed = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _startEnrollment(bool isKm) async {
    setState(() => _error = null);

    // Require fresh Step-Up PIN verification before enrolling 2FA
    final stepUp = await StepUpAuthSheet.requireStepUp(
      context,
      ref,
      actionScope: 'enroll_mfa',
      subtitleKm: 'បញ្ចូលលេខ PIN 6 ខ្ទង់ ដើម្បីចាប់ផ្តើមដំឡើង 2FA។',
      subtitleEn: 'Verify your 6-digit PIN to start Two-Factor setup.',
    );
    if (stepUp == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final repo = ref.read(mfaRepositoryProvider);
      if (_selectedMethod == MfaMethod.totp) {
        final payload = await repo.enrollTotp(stepUpToken: stepUp.token);
        if (!mounted) return;
        setState(() {
          _totpPayload = payload;
          _step = _SetupStep.verifyCode;
        });
      } else {
        final ch = await repo.enrollMockSmsMfa(stepUpToken: stepUp.token);
        if (!mounted) return;
        setState(() {
          _smsChallenge = ch;
          _step = _SetupStep.verifyCode;
        });
      }
    } on SecurityFailure catch (f) {
      if (mounted) setState(() => _error = f.localizedMessage(isKm: isKm));
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = const SecurityFailure(SecurityFailureCode.unknown)
              .localizedMessage(isKm: isKm);
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyFirstCode(bool isKm) async {
    final code = _codeCtrl.text.trim();
    if (code.length != 6) {
      setState(() {
        _error = isKm ? 'សូមបញ្ចូលកូដ 6 ខ្ទង់' : 'Please enter the 6-digit code';
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(mfaRepositoryProvider);
      final List<String> codes;
      if (_selectedMethod == MfaMethod.totp) {
        codes = await repo.verifyTotpEnrollment(
          factorId: _totpPayload!.factorId,
          code: code,
        );
      } else {
        codes = await repo.verifyMockSmsMfaEnrollment(code: code);
      }

      await ref.read(mfaStatusProvider.notifier).refresh();
      await ref.read(userSecurityStatusProvider.notifier).refresh();

      if (!mounted) return;
      setState(() {
        _recoveryCodes = codes;
        _savedCodesConfirmed = false;
        _step = _SetupStep.recoveryCodes;
      });
    } on SecurityFailure catch (f) {
      if (mounted) setState(() => _error = f.localizedMessage(isKm: isKm));
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = const SecurityFailure(SecurityFailureCode.unknown)
              .localizedMessage(isKm: isKm);
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isKm = ref.watch(localeProvider).languageCode == 'km';
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return SecureScreenGuard(
      child: Scaffold(
        appBar: AppBar(
          title: Text(isKm ? 'ដំឡើងការផ្ទៀងផ្ទាត់ 2FA' : 'Set Up 2FA'),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
            children: [
              // Step progress indicator
              Row(
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(
                          color: i <= _step.index
                              ? const Color(0xFF10B981)
                              : (isDark ? Colors.white12 : Colors.black12),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 16),

              if (_step == _SetupStep.chooseMethod)
                _buildChooseMethod(theme, isDark, isKm),
              if (_step == _SetupStep.verifyCode)
                _buildVerifyStep(theme, isDark, isKm),
              if (_step == _SetupStep.recoveryCodes)
                _buildRecoveryCodesStep(theme, isDark, isKm),

              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: const Color(0xFFEF4444),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChooseMethod(ThemeData theme, bool isDark, bool isKm) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          isKm
              ? 'ជំហាន 1/3 • ជ្រើសរើសវិធីសាស្ត្រ 2FA'
              : 'Step 1 of 3 • Choose 2FA Method',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        _MethodTile(
          key: const ValueKey('mfa-method-totp'),
          selected: _selectedMethod == MfaMethod.totp,
          icon: Icons.qr_code_2_rounded,
          title: isKm
              ? 'កម្មវិធី Authenticator (TOTP)'
              : 'Authenticator App (TOTP)',
          badge: isKm ? 'ណែនាំ' : 'Recommended',
          subtitle: isKm
              ? 'Google Authenticator, Authy ឬ 1Password (ស្តង់ដារ RFC 6238, សុវត្ថិភាពខ្ពស់បំផុត)'
              : 'Google Authenticator, Authy, or 1Password (RFC 6238 standard, offline-capable)',
          onTap: () => setState(() => _selectedMethod = MfaMethod.totp),
        ),
        const SizedBox(height: 10),
        _MethodTile(
          key: const ValueKey('mfa-method-sms'),
          selected: _selectedMethod == MfaMethod.sms,
          icon: Icons.sms_outlined,
          title: isKm ? 'កូដ SMS OTP (Mock)' : 'SMS OTP (Mock)',
          badge: 'MOCK',
          subtitle: isKm
              ? 'ការក្លែងធ្វើ SMS OTP សម្រាប់ការសិក្សា (មិនផ្ញើសារពិតប្រាកដទេ)'
              : 'Simulated SMS OTP for learning — logs to mock table only',
          onTap: () => setState(() => _selectedMethod = MfaMethod.sms),
        ),
        const SizedBox(height: 20),
        FilledButton(
          key: const ValueKey('mfa-start-btn'),
          onPressed: _busy ? null : () => _startEnrollment(isKm),
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(isKm ? 'បន្តទៅជំហានបន្ទាប់' : 'Continue'),
        ),
      ],
    );
  }

  Widget _buildVerifyStep(ThemeData theme, bool isDark, bool isKm) {
    return GlassContainer(
      borderRadius: 20,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isKm
                ? 'ជំហាន 2/3 • ភ្ជាប់ និងផ្ទៀងផ្ទាត់កូដដំបូង'
                : 'Step 2 of 3 • Link & Verify First Code',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          if (_selectedMethod == MfaMethod.totp && _totpPayload != null) ...[
            Center(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: QrImageView(
                  data: _totpPayload!.otpauthUri,
                  size: 180,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              isKm
                  ? 'ឬបញ្ចូល Manual Key ដោយដៃក្នុង Authenticator:'
                  : 'Or enter this manual key in your Authenticator app:',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      _totpPayload!.manualKey,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: isKm ? 'ចម្លង' : 'Copy',
                    onPressed: () {
                      Clipboard.setData(
                        ClipboardData(text: _totpPayload!.manualKey),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          behavior: SnackBarBehavior.floating,
                          content: Text(
                            isKm ? 'បានចម្លង Manual Key' : 'Manual key copied',
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                  ),
                ],
              ),
            ),
          ] else if (_smsChallenge != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF3B82F6).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                kDebugMode && _smsChallenge!.demoMockCode != null
                    ? (isKm
                        ? '[MOCK SMS] ផ្ញើទៅ ${_smsChallenge!.destinationMasked} • កូដសាកល្បង (DEBUG): ${_smsChallenge!.demoMockCode}'
                        : '[MOCK SMS] Sent to ${_smsChallenge!.destinationMasked} • Demo Code (DEBUG): ${_smsChallenge!.demoMockCode}')
                    : (isKm
                        ? '[MOCK SMS] បានផ្ញើកូដទៅ ${_smsChallenge!.destinationMasked}'
                        : '[MOCK SMS] Code sent to ${_smsChallenge!.destinationMasked}'),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('mfa-setup-code-field'),
            controller: _codeCtrl,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            decoration: InputDecoration(
              labelText: isKm ? 'បញ្ចូលកូដ 6 ខ្ទង់' : 'Enter 6-Digit Code',
            ),
          ),
          const SizedBox(height: 10),
          FilledButton(
            key: const ValueKey('mfa-verify-first-btn'),
            onPressed: _busy ? null : () => _verifyFirstCode(isKm),
            child: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(isKm ? 'ផ្ទៀងផ្ទាត់ និងបើក 2FA' : 'Verify & Enable 2FA'),
          ),
        ],
      ),
    );
  }

  Widget _buildRecoveryCodesStep(ThemeData theme, bool isDark, bool isKm) {
    return GlassContainer(
      borderRadius: 20,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.key_rounded, color: Color(0xFF38BDF8)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isKm
                      ? 'ជំហាន 3/3 • រក្សាទុកកូដសង្គ្រោះ 10 នេះ!'
                      : 'Step 3 of 3 • Save These 10 Recovery Codes!',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isKm
                ? 'កូដទាំងនេះបង្ហាញតែម្តងគត់ និងប្រើបានតែម្តងក្នុងមួយកូដ។ សូមរក្សាទុកនៅកន្លែងសុវត្ថិភាព។'
                : 'These codes are shown ONCE and each code works only once. Store them safely offline.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: const Color(0xFF38BDF8),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final code in _recoveryCodes)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    code,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () {
              Clipboard.setData(
                ClipboardData(text: _recoveryCodes.join('\n')),
              );
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  content: Text(
                    isKm
                        ? 'បានចម្លងកូដសង្គ្រោះទាំង 10'
                        : 'Copied all 10 recovery codes',
                  ),
                ),
              );
            },
            icon: const Icon(Icons.copy_all_rounded, size: 18),
            label: Text(isKm ? 'ចម្លងកូដទាំងអស់' : 'Copy all codes'),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            key: const ValueKey('mfa-saved-codes-checkbox'),
            contentPadding: EdgeInsets.zero,
            value: _savedCodesConfirmed,
            onChanged: (v) =>
                setState(() => _savedCodesConfirmed = v ?? false),
            title: Text(
              isKm
                  ? 'ខ្ញុំបានរក្សាទុកកូដសង្គ្រោះទាំង 10 នៅកន្លែងសុវត្ថិភាពហើយ'
                  : 'I have saved these 10 recovery codes safely',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton(
            key: const ValueKey('mfa-finish-btn'),
            onPressed: _savedCodesConfirmed
                ? () {
                    if (context.canPop()) context.pop(true);
                  }
                : null,
            child: Text(isKm ? 'បញ្ចប់ការដំឡើង 2FA' : 'Finish 2FA Setup'),
          ),
        ],
      ),
    );
  }
}

class _MethodTile extends StatelessWidget {
  const _MethodTile({
    super.key,
    required this.selected,
    required this.icon,
    required this.title,
    required this.badge,
    required this.subtitle,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String badge;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return GlassContainer(
      borderRadius: 18,
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected
                  ? const Color(0xFF10B981)
                  : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                color: selected
                    ? const Color(0xFF10B981)
                    : (isDark ? Colors.white70 : Colors.black54),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981)
                                .withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            badge,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF10B981),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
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
      ),
    );
  }
}

