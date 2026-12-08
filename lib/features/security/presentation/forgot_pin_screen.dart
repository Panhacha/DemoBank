import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/features/security/domain/security_models.dart';
import 'package:demo_bank_app/features/security/domain/security_validators.dart';
import 'package:demo_bank_app/features/security/presentation/security_providers.dart';
import 'package:demo_bank_app/features/security/presentation/widgets/secure_screen_guard.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Forgot / Reset PIN flow using MOCK SMS/Email OTP + KYC-lite name verification.
class ForgotPinScreen extends ConsumerStatefulWidget {
  const ForgotPinScreen({super.key});

  @override
  ConsumerState<ForgotPinScreen> createState() => _ForgotPinScreenState();
}

class _ForgotPinScreenState extends ConsumerState<ForgotPinScreen> {
  final _otpCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _newPinCtrl = TextEditingController();

  String _channel = 'sms';
  MockOtpChallenge? _challenge;
  bool _sending = false;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _otpCtrl.dispose();
    _nameCtrl.dispose();
    _newPinCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendOtp(bool isKm) async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final gateway = ref.read(smsOtpGatewayProvider);
      final challenge = await gateway.sendOtp(channel: _channel);
      if (mounted) {
        setState(() => _challenge = challenge);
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
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _resetPin(bool isKm) async {
    setState(() => _error = null);
    final pinErr =
        PinPolicyValidator.validateMessage(_newPinCtrl.text.trim(), isKm: isKm);
    if (pinErr != null) {
      setState(() => _error = pinErr);
      return;
    }
    if (_otpCtrl.text.trim().length != 6) {
      setState(() {
        _error = isKm ? 'សូមបញ្ចូលកូដ OTP 6 ខ្ទង់' : 'Enter the 6-digit OTP code';
      });
      return;
    }
    if (_nameCtrl.text.trim().isEmpty) {
      setState(() {
        _error = isKm
            ? 'សូមបញ្ចូលឈ្មោះពេញដែលបានចុះឈ្មោះ (KYC-lite)'
            : 'Enter your registered full name (KYC-lite check)';
      });
      return;
    }

    setState(() => _submitting = true);
    try {
      await ref.read(securityRepositoryProvider).resetPinWithMockOtp(
            otp: _otpCtrl.text.trim(),
            newPin: _newPinCtrl.text.trim(),
            kycNameConfirm: _nameCtrl.text.trim(),
          );
      await ref.read(userSecurityStatusProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              isKm
                  ? 'បានកំណត់លេខ PIN ថ្មីដោយជោគជ័យ!'
                  : 'PIN reset successfully!',
            ),
          ),
        );
      if (context.canPop()) context.pop();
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
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isKm = ref.watch(localeProvider).languageCode == 'km';
    final theme = Theme.of(context);

    return SecureScreenGuard(
      child: Scaffold(
        appBar: AppBar(
          title: Text(isKm ? 'កំណត់លេខ PIN ឡើងវិញ' : 'Reset PIN'),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
            children: [
              // Explicit MOCK OTP disclosure banner
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF3B82F6).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFF3B82F6).withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  isKm
                      ? 'DEMO / MOCK OTP៖ ប្រព័ន្ធផ្ញើ SMS/Email OTP ជាការក្លែងធ្វើសម្រាប់ការសិក្សាប៉ុណ្ណោះ (អស់សុពលភាព 5 នាទី, អតិបរមា 3 ដង)។'
                      : 'DEMO / MOCK OTP: SMS & Email OTP delivery is simulated for learning (5-min expiry, max 3 requests, hashed server-side).',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 14),

              GlassContainer(
                borderRadius: 20,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<String>(
                      segments: [
                        ButtonSegment(
                          value: 'sms',
                          label: Text(isKm ? 'SMS (Mock)' : 'SMS (Mock)'),
                        ),
                        ButtonSegment(
                          value: 'email',
                          label: Text(isKm ? 'Email (Mock)' : 'Email (Mock)'),
                        ),
                      ],
                      selected: {_channel},
                      onSelectionChanged: (sel) =>
                          setState(() => _channel = sel.first),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonal(
                      key: const ValueKey('forgot-pin-send-otp-btn'),
                      onPressed: _sending ? null : () => _sendOtp(isKm),
                      child: _sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              _challenge == null
                                  ? (isKm ? 'ផ្ញើកូដ OTP 6 ខ្ទង់' : 'Send 6-Digit OTP')
                                  : (isKm ? 'ផ្ញើកូដម្តងទៀត' : 'Resend OTP'),
                            ),
                    ),
                    if (_challenge != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          kDebugMode && _challenge!.demoMockCode != null
                              ? (isKm
                                  ? 'បានផ្ញើទៅ ${_challenge!.destinationMasked} • កូដសាកល្បង (DEBUG ONLY): ${_challenge!.demoMockCode}'
                                  : 'Sent to ${_challenge!.destinationMasked} • Demo Code (DEBUG ONLY): ${_challenge!.demoMockCode}')
                              : (isKm
                                  ? 'បានផ្ញើកូដ OTP ទៅ ${_challenge!.destinationMasked}'
                                  : 'OTP sent to ${_challenge!.destinationMasked}'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        key: const ValueKey('forgot-pin-otp-field'),
                        controller: _otpCtrl,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        decoration: InputDecoration(
                          labelText: isKm ? 'កូដ OTP 6 ខ្ទង់' : '6-Digit OTP Code',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        key: const ValueKey('forgot-pin-name-field'),
                        controller: _nameCtrl,
                        decoration: InputDecoration(
                          labelText: isKm
                              ? 'ឈ្មោះពេញគណនី (KYC-lite)'
                              : 'Registered Full Name (KYC-lite)',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        key: const ValueKey('forgot-pin-newpin-field'),
                        controller: _newPinCtrl,
                        keyboardType: TextInputType.number,
                        obscureText: true,
                        maxLength: 6,
                        decoration: InputDecoration(
                          labelText: isKm ? 'លេខ PIN ថ្មី (6 ខ្ទង់)' : 'New 6-Digit PIN',
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        key: const ValueKey('forgot-pin-submit-btn'),
                        onPressed: _submitting ? null : () => _resetPin(isKm),
                        child: _submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(
                                isKm ? 'កំណត់លេខ PIN ថ្មី' : 'Confirm PIN Reset',
                              ),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: const Color(0xFFEF4444),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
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

