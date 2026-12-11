import 'dart:async';

import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/features/auth/domain/auth_failure.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/security/domain/security_validators.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  static const _demoOtp = '246810';

  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _otpController = TextEditingController();

  bool _obscurePassword = true;
  bool _isSubmitting = false;
  bool _otpSent = false;
  bool _otpVerified = false;
  bool _termsAccepted = false;
  int _otpAttempts = 0;
  int _secondsRemaining = 60;
  Timer? _otpTimer;
  String? _errorMessage;
  String? _infoMessage;

  @override
  void dispose() {
    _fullNameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _otpController.dispose();
    _otpTimer?.cancel();
    super.dispose();
  }

  String _copy(String km, String en) =>
      Localizations.localeOf(context).languageCode == 'km' ? km : en;

  void _startOtpTimer() {
    _otpTimer?.cancel();
    setState(() => _secondsRemaining = 60);
    _otpTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining <= 1) {
        timer.cancel();
        setState(() => _secondsRemaining = 0);
      } else {
        setState(() => _secondsRemaining--);
      }
    });
  }

  void _sendDemoOtp() {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _errorMessage = null;
      _infoMessage = null;
      _otpSent = true;
      _otpVerified = false;
      _otpAttempts = 0;
      _otpController.clear();
    });
    _startOtpTimer();
  }

  void _resendDemoOtp() {
    setState(() {
      _otpController.clear();
      _otpAttempts = 0;
      _otpSent = true;
      _otpVerified = false;
      _errorMessage = null;
    });
    _startOtpTimer();
  }

  void _verifyDemoOtp() {
    if (_secondsRemaining == 0) {
      setState(() {
        _errorMessage = _copy(
          'លេខកូដបានផុតកំណត់។ សូមផ្ញើម្ដងទៀត។',
          'Code expired. Request a new code.',
        );
      });
      return;
    }
    if (_otpController.text.trim() != _demoOtp) {
      _otpAttempts++;
      setState(() {
        _errorMessage = _otpAttempts >= 3
            ? _copy(
                'សាកល្បងអស់ចំនួនកំណត់។ សូមផ្ញើលេខកូដថ្មី។',
                'Attempt limit reached. Request a new code.',
              )
            : _copy('លេខកូដមិនត្រឹមត្រូវទេ។', 'Incorrect demo code.');
        if (_otpAttempts >= 3) {
          _otpTimer?.cancel();
          _otpSent = false;
          _secondsRemaining = 0;
          _otpController.clear();
        }
      });
      return;
    }
    _otpTimer?.cancel();
    setState(() {
      _otpVerified = true;
      _errorMessage = null;
    });
  }

  Future<void> _submit() async {
    if (!_otpVerified) {
      setState(() {
        _errorMessage = _copy(
          'សូមផ្ទៀងផ្ទាត់លេខកូដ SMS Demo ជាមុនសិន។',
          'Verify the demo SMS code before creating the account.',
        );
      });
      return;
    }
    if (!_termsAccepted) {
      setState(() {
        _errorMessage = _copy(
          'សូមយល់ព្រមលើលក្ខខណ្ឌ Demo ជាមុនសិន។',
          'Accept the demo terms before creating the account.',
        );
      });
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    final l10n = AppLocalizations.of(context);
    try {
      final result = await ref
          .read(authControllerProvider.notifier)
          .signUp(
            email: _emailController.text,
            password: _passwordController.text,
            fullName: _fullNameController.text,
            phone: _phoneController.text,
          );
      if (mounted && result.requiresEmailConfirmation) {
        setState(() => _infoMessage = l10n.registerCheckEmailNotice);
      }
    } on AuthFailure catch (failure) {
      if (mounted) {
        setState(() => _errorMessage = failure.localizedMessage(l10n));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _errorMessage = l10n.authErrorUnknown);
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.registerTitle)),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l10n.registerSubtitle,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(color: colorScheme.onErrorContainer),
                        ),
                      ),
                    ],
                    if (_infoMessage != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _infoMessage!,
                          style: TextStyle(
                            color: colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _fullNameController,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: l10n.fullNameLabel,
                        prefixIcon: const Icon(Icons.person_outline),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return l10n.validationRequired;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) {
                        if (_otpSent || _otpVerified) {
                          _otpTimer?.cancel();
                          setState(() {
                            _otpSent = false;
                            _otpVerified = false;
                            _otpAttempts = 0;
                            _secondsRemaining = 60;
                            _otpController.clear();
                          });
                        }
                      },
                      decoration: InputDecoration(
                        labelText: _copy('លេខទូរស័ព្ទ', 'Phone Number'),
                        prefixIcon: const Icon(Icons.phone_outlined),
                      ),
                      validator: (value) {
                        final phone = value?.trim() ?? '';
                        if (phone.isEmpty) return l10n.validationRequired;
                        if (!RegExp(r'^\+?\d[\d\s-]{7,14}$').hasMatch(phone)) {
                          return _copy(
                            'លេខទូរស័ព្ទមិនត្រឹមត្រូវទេ។',
                            'Enter a valid phone number.',
                          );
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: l10n.emailLabel,
                        prefixIcon: const Icon(Icons.email_outlined),
                      ),
                      validator: (value) {
                        final text = value?.trim() ?? '';
                        if (text.isEmpty) return l10n.validationRequired;
                        if (!text.contains('@') || !text.contains('.')) {
                          return l10n.validationInvalidEmail;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: l10n.passwordLabel,
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          onPressed: () {
                            setState(
                              () => _obscurePassword = !_obscurePassword,
                            );
                          },
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return l10n.validationRequired;
                        }
                        final eval = PasswordStrengthEvaluator.evaluate(value);
                        if (!eval.isValid) {
                          final isKm =
                              Localizations.localeOf(context).languageCode ==
                              'km';
                          return eval.localizedFeedback(isKm: isKm);
                        }
                        return null;
                      },
                    ),
                    if (_passwordController.text.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Builder(
                        builder: (context) {
                          final eval = PasswordStrengthEvaluator.evaluate(
                            _passwordController.text,
                          );
                          final isKm =
                              Localizations.localeOf(context).languageCode ==
                              'km';
                          final barColor = switch (eval.level) {
                            PasswordStrengthLevel.weak => const Color(
                              0xFFEF4444,
                            ),
                            PasswordStrengthLevel.fair => const Color(
                              0xFFF59E0B,
                            ),
                            PasswordStrengthLevel.good => const Color(
                              0xFF3B82F6,
                            ),
                            PasswordStrengthLevel.strong => const Color(
                              0xFF10B981,
                            ),
                          };
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  for (var i = 1; i <= 4; i++) ...[
                                    if (i > 1) const SizedBox(width: 4),
                                    Expanded(
                                      child: Container(
                                        height: 4,
                                        decoration: BoxDecoration(
                                          color: i <= eval.score
                                              ? barColor
                                              : colorScheme.outlineVariant,
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                eval.localizedFeedback(isKm: isKm),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: eval.isValid
                                      ? barColor
                                      : const Color(0xFFEF4444),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _confirmPasswordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: l10n.confirmPasswordLabel,
                        prefixIcon: const Icon(Icons.lock_outline),
                      ),
                      validator: (value) {
                        if (value != _passwordController.text) {
                          return l10n.validationPasswordMismatch;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _copy(
                          'SMS នេះជាការសាកល្បងប៉ុណ្ណោះ។ មិនមានសារពិតត្រូវបានផ្ញើ ឬលេខទូរស័ព្ទត្រូវបានផ្ទៀងផ្ទាត់ទៅ server ទេ។',
                          'Demo SMS only. No real message is sent and the phone number is not verified by a server.',
                        ),
                        style: TextStyle(
                          color: colorScheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (!_otpSent || (_secondsRemaining == 0 && !_otpVerified))
                      OutlinedButton.icon(
                        onPressed: _isSubmitting
                            ? null
                            : _otpSent
                            ? _resendDemoOtp
                            : _sendDemoOtp,
                        icon: const Icon(Icons.sms_outlined),
                        label: Text(
                          _otpSent
                              ? _copy('ផ្ញើកូដម្ដងទៀត', 'Resend demo code')
                              : _copy(
                                  'ផ្ញើ SMS OTP Demo',
                                  'Send demo SMS code',
                                ),
                        ),
                      ),
                    if (_otpSent) ...[
                      const SizedBox(height: 8),
                      Text(
                        _copy('កូដសាកល្បង៖ $_demoOtp', 'Demo code: $_demoOtp'),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      TextFormField(
                        key: const ValueKey('registration-demo-otp'),
                        controller: _otpController,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        readOnly: _otpVerified,
                        decoration: InputDecoration(
                          labelText: _copy(
                            'បញ្ចូលលេខកូដ ៦ ខ្ទង់',
                            'Enter 6-digit code',
                          ),
                          prefixIcon: const Icon(Icons.verified_user_outlined),
                          counterText: '',
                        ),
                        validator: (value) {
                          if (!_otpVerified &&
                              (value == null ||
                                  !RegExp(r'^\d{6}$').hasMatch(value.trim()))) {
                            return _copy(
                              'លេខកូដត្រូវមាន ៦ ខ្ទង់។',
                              'Enter the 6-digit code.',
                            );
                          }
                          return null;
                        },
                      ),
                      if (_otpVerified)
                        Text(
                          _copy(
                            'បានផ្ទៀងផ្ទាត់ក្នុង Demo ប៉ុណ្ណោះ',
                            'Verified in demo mode only',
                          ),
                          style: TextStyle(color: colorScheme.primary),
                        )
                      else ...[
                        Text(
                          _secondsRemaining > 0
                              ? _copy(
                                  'កូដផុតកំណត់ក្នុង $_secondsRemaining វិនាទី',
                                  'Code expires in $_secondsRemaining seconds',
                                )
                              : _copy('កូដបានផុតកំណត់', 'Code expired'),
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: _isSubmitting ? null : _verifyDemoOtp,
                          child: Text(_copy('ផ្ទៀងផ្ទាត់កូដ', 'Verify code')),
                        ),
                      ],
                    ],
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _termsAccepted,
                      onChanged: _isSubmitting
                          ? null
                          : (value) =>
                                setState(() => _termsAccepted = value ?? false),
                      title: Text(
                        _copy(
                          'ខ្ញុំយល់ព្រមលើលក្ខខណ្ឌ Demo Bank',
                          'I agree to the Demo Bank terms',
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed:
                          _isSubmitting || !_otpVerified || !_termsAccepted
                          ? null
                          : _submit,
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(l10n.createAccountButton),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(l10n.haveAccountPrompt),
                        TextButton(
                          onPressed: _isSubmitting
                              ? null
                              : () => context.go(AppRoutes.login),
                          child: Text(l10n.goToLogin),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
