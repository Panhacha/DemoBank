import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/features/security/domain/security_models.dart';
import 'package:demo_bank_app/features/security/domain/security_validators.dart';
import 'package:demo_bank_app/features/security/presentation/security_providers.dart';
import 'package:demo_bank_app/features/security/presentation/widgets/secure_screen_guard.dart';
import 'package:demo_bank_app/features/security/presentation/widgets/step_up_auth_sheet.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Change Password screen requiring current password, live password strength
/// validation (min 8 + breach blacklist), and fresh PIN step-up auth.
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _obscure = true;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit(bool isKm) async {
    setState(() => _error = null);
    final currentPwd = _currentCtrl.text;
    final newPwd = _newCtrl.text;
    final confirmPwd = _confirmCtrl.text;

    if (currentPwd.isEmpty) {
      setState(() {
        _error = isKm
            ? 'សូមបញ្ចូលពាក្យសម្ងាត់បច្ចុប្បន្ន'
            : 'Please enter your current password';
      });
      return;
    }

    final eval = PasswordStrengthEvaluator.evaluate(newPwd);
    if (!eval.isValid) {
      setState(() => _error = eval.localizedFeedback(isKm: isKm));
      return;
    }

    if (newPwd != confirmPwd) {
      setState(() {
        _error = isKm
            ? 'ពាក្យសម្ងាត់ថ្មីទាំងពីរមិនដូចគ្នាទេ'
            : 'New passwords do not match';
      });
      return;
    }

    // Require fresh step-up PIN verification before changing password
    final stepUp = await StepUpAuthSheet.requireStepUp(
      context,
      ref,
      actionScope: 'change_password',
      subtitleKm: 'ផ្ទៀងផ្ទាត់លេខ PIN 6 ខ្ទង់ ដើម្បីផ្លាស់ប្តូរពាក្យសម្ងាត់។',
      subtitleEn: 'Verify your 6-digit PIN to authorize password change.',
      forceFresh: true,
    );
    if (stepUp == null || !mounted) return;

    setState(() => _saving = true);
    try {
      await ref.read(securityRepositoryProvider).changePassword(
            currentPassword: currentPwd,
            newPassword: newPwd,
            stepUpToken: stepUp.token,
          );
      ref.read(stepUpTokenProvider.notifier).clear();
      await ref.read(userSecurityStatusProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              isKm
                  ? 'បានផ្លាស់ប្តូរពាក្យសម្ងាត់ដោយជោគជ័យ!'
                  : 'Password updated successfully!',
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
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isKm = ref.watch(localeProvider).languageCode == 'km';
    final theme = Theme.of(context);
    final eval = PasswordStrengthEvaluator.evaluate(_newCtrl.text);

    final barColor = switch (eval.level) {
      PasswordStrengthLevel.weak => const Color(0xFFEF4444),
      PasswordStrengthLevel.fair => const Color(0xFF38BDF8),
      PasswordStrengthLevel.good => const Color(0xFF3B82F6),
      PasswordStrengthLevel.strong => const Color(0xFF10B981),
    };

    return SecureScreenGuard(
      child: Scaffold(
        appBar: AppBar(
          title: Text(isKm ? 'ប្តូរពាក្យសម្ងាត់' : 'Change Password'),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
            children: [
              GlassContainer(
                borderRadius: 20,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const ValueKey('pwd-current-field'),
                      controller: _currentCtrl,
                      obscureText: _obscure,
                      decoration: InputDecoration(
                        labelText: isKm ? 'ពាក្យសម្ងាត់បច្ចុប្បន្ន' : 'Current Password',
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => _obscure = !_obscure),
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      key: const ValueKey('pwd-new-field'),
                      controller: _newCtrl,
                      obscureText: _obscure,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: isKm ? 'ពាក្យសម្ងាត់ថ្មី (≥ 8 តួអក្សរ)' : 'New Password (min 8 chars)',
                      ),
                    ),
                    if (_newCtrl.text.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          for (var i = 1; i <= 4; i++) ...[
                            if (i > 1) const SizedBox(width: 4),
                            Expanded(
                              child: Container(
                                height: 5,
                                decoration: BoxDecoration(
                                  color: i <= eval.score
                                      ? barColor
                                      : Colors.white12,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        eval.localizedFeedback(isKm: isKm),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: eval.isValid ? barColor : const Color(0xFFEF4444),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    TextField(
                      key: const ValueKey('pwd-confirm-field'),
                      controller: _confirmCtrl,
                      obscureText: _obscure,
                      decoration: InputDecoration(
                        labelText: isKm ? 'បញ្ជាក់ពាក្យសម្ងាត់ថ្មី' : 'Confirm New Password',
                      ),
                    ),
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
                    const SizedBox(height: 20),
                    FilledButton(
                      key: const ValueKey('pwd-submit-btn'),
                      onPressed: _saving ? null : () => _submit(isKm),
                      child: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              isKm
                                  ? 'ផ្ទៀងផ្ទាត់ PIN និងប្តូរពាក្យសម្ងាត់'
                                  : 'Verify PIN & Update Password',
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

