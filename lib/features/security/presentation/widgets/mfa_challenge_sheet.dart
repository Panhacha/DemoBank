import 'package:demo_bank_app/features/notifications/presentation/push_providers.dart';
import 'package:demo_bank_app/features/security/domain/mfa_models.dart';
import 'package:demo_bank_app/features/security/domain/security_models.dart';
import 'package:demo_bank_app/features/security/presentation/mfa_providers.dart';
import 'package:demo_bank_app/features/security/presentation/security_providers.dart';
import 'package:demo_bank_app/features/security/presentation/widgets/secure_screen_guard.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reusable 2FA verification sheet supporting:
/// - Authenticator App (TOTP) or Mock SMS OTP
/// - "Remember this device for 30 days" (server-side flag for trusted devices)
/// - Single-use Recovery Code fallback
class MfaChallengeSheet extends ConsumerStatefulWidget {
  const MfaChallengeSheet({
    super.key,
    required this.method,
    required this.actionScope,
    this.allowRememberDevice = true,
  });

  final MfaMethod method;
  final String actionScope;
  final bool allowRememberDevice;

  static Future<MfaVerifyResult?> show(
    BuildContext context, {
    required MfaMethod method,
    String actionScope = 'any',
    bool allowRememberDevice = true,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return showModalBottomSheet<MfaVerifyResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF14171E) : null,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => MfaChallengeSheet(
        method: method,
        actionScope: actionScope,
        allowRememberDevice: allowRememberDevice,
      ),
    );
  }

  @override
  ConsumerState<MfaChallengeSheet> createState() => _MfaChallengeSheetState();
}

class _MfaChallengeSheetState extends ConsumerState<MfaChallengeSheet> {
  final _codeCtrl = TextEditingController();
  bool _useRecovery = false;
  bool _remember30Days = false;
  bool _busy = false;
  MockOtpChallenge? _smsChallenge;
  String? _error;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendMockSms(bool isKm) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ch = await ref.read(mfaRepositoryProvider).requestMfaSmsCode();
      if (mounted) setState(() => _smsChallenge = ch);
    } on SecurityFailure catch (f) {
      if (mounted) setState(() => _error = f.localizedMessage(isKm: isKm));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit(bool isKm) async {
    final raw = _codeCtrl.text.trim();
    if (raw.isEmpty) {
      setState(() {
        _error = isKm ? 'សូមបញ្ចូលកូដផ្ទៀងផ្ទាត់' : 'Please enter your code';
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(mfaRepositoryProvider);
      final MfaVerifyResult res;
      if (_useRecovery) {
        res = await repo.useRecoveryCode(
          code: raw,
          action: widget.actionScope,
        );
      } else {
        final deviceId = await ref
            .read(pushNotificationServiceProvider)
            .getOrCreateDeviceId();
        res = await repo.verifyMfa(
          code: raw,
          deviceId: deviceId,
          rememberDevice: widget.allowRememberDevice && _remember30Days,
          action: widget.actionScope,
        );
      }

      if (res.stepUpToken != null) {
        ref.read(stepUpTokenProvider.notifier).setToken(res.stepUpToken!);
      }
      await ref.read(mfaStatusProvider.notifier).refresh();
      if (!mounted) return;
      Navigator.of(context).pop(res);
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
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SecureScreenGuard(
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.black26,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _useRecovery
                    ? (isKm ? 'ប្រើកូដសង្គ្រោះ (Recovery Code)' : 'Use Recovery Code')
                    : (isKm ? 'ផ្ទៀងផ្ទាត់ 2FA (2-Step Verification)' : 'Two-Factor Verification'),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _useRecovery
                    ? (isKm
                        ? 'បញ្ចូលកូដសង្គ្រោះ 8 តួអក្សរ (ប្រើបានតែម្តងគត់)'
                        : 'Enter one of your single-use 8-character recovery codes')
                    : (widget.method == MfaMethod.totp
                        ? (isKm
                            ? 'បញ្ចូលកូដ 6 ខ្ទង់ពីកម្មវិធី Authenticator របស់អ្នក'
                            : 'Enter the 6-digit code from your Authenticator app')
                        : (isKm
                            ? 'បញ្ចូលកូដ 6 ខ្ទង់ពី SMS (MOCK)'
                            : 'Enter the 6-digit SMS verification code (MOCK)')),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
              if (!_useRecovery && widget.method == MfaMethod.sms) ...[
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: _busy ? null : () => _sendMockSms(isKm),
                  child: Text(
                    _smsChallenge == null
                        ? (isKm ? 'ផ្ញើកូដ SMS (Mock)' : 'Send SMS Code (Mock)')
                        : (isKm ? 'ផ្ញើកូដម្តងទៀត' : 'Resend Code'),
                  ),
                ),
                if (_smsChallenge != null &&
                    kDebugMode &&
                    _smsChallenge!.demoMockCode != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'MOCK DEBUG CODE: ${_smsChallenge!.demoMockCode}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: const Color(0xFF10B981),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 14),
              TextField(
                key: const ValueKey('mfa-challenge-code-field'),
                controller: _codeCtrl,
                textAlign: TextAlign.center,
                keyboardType:
                    _useRecovery ? TextInputType.text : TextInputType.number,
                decoration: InputDecoration(
                  labelText: _useRecovery
                      ? (isKm ? 'កូដសង្គ្រោះ (XXXX-XXXX)' : 'Recovery Code (XXXX-XXXX)')
                      : (isKm ? 'កូដ 6 ខ្ទង់' : '6-Digit Code'),
                ),
              ),
              if (!_useRecovery && widget.allowRememberDevice) ...[
                const SizedBox(height: 6),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _remember30Days,
                  onChanged: (v) =>
                      setState(() => _remember30Days = v ?? false),
                  title: Text(
                    isKm
                        ? 'ចងចាំឧបករណ៍នេះរយៈពេល 30 ថ្ងៃ'
                        : 'Remember this device for 30 days',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: const Color(0xFFEF4444),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              FilledButton(
                key: const ValueKey('mfa-challenge-verify-btn'),
                onPressed: _busy ? null : () => _submit(isKm),
                child: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(isKm ? 'ផ្ទៀងផ្ទាត់' : 'Verify'),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _useRecovery = !_useRecovery;
                          _codeCtrl.clear();
                          _error = null;
                        }),
                child: Text(
                  _useRecovery
                      ? (isKm ? 'ប្រើកូដ 6 ខ្ទង់វិញ' : 'Use 6-digit code instead')
                      : (isKm ? 'បាត់ទូរស័ព្ទ? ប្រើកូដសង្គ្រោះ' : 'Lost access? Use a recovery code'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

