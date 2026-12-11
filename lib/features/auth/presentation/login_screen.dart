import 'package:demo_bank_app/core/constants/app_config.dart';
import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/app_colors.dart';
import 'package:demo_bank_app/features/auth/domain/auth_failure.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_screen_shell.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/security/presentation/device_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final l10n = AppLocalizations.of(context);
    try {
      await ref
          .read(authControllerProvider.notifier)
          .signIn(
            email: _emailController.text,
            password: _passwordController.text,
          );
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
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    final supabaseState = ref.watch(supabaseInitStateProvider);

    return AuthScreenShell(
      title: l10n.loginTitle,
      subtitle: l10n.loginSubtitle,
      onBack: () => context.go(AppRoutes.welcome),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!AppConfig.allowAnyLogin &&
                supabaseState is! SupabaseInitReady) ...[
              _WarningBanner(
                message: switch (supabaseState) {
                  SupabaseInitNotConfigured() => l10n.supabaseNotConfigured,
                  SupabaseInitFailed(:final message) => l10n.supabaseInitError(
                    message,
                  ),
                  SupabaseInitReady() => '',
                },
              ),
              const SizedBox(height: 16),
            ],
            if (_errorMessage != null) ...[
              _ErrorBanner(message: _errorMessage!),
              const SizedBox(height: 16),
            ],
            Builder(
              builder: (context) {
                final kickedReason = ref.watch(kickedOutNoticeProvider);
                if (kickedReason == null) {
                  return const SizedBox.shrink();
                }
                final isKm =
                    Localizations.localeOf(context).languageCode == 'km';
                final msg = kickedReason == 'DEVICE_BLOCKED'
                    ? (isKm
                          ? 'ឧបករណ៍នេះត្រូវបានបិទដោយម្ចាស់គណនី។'
                          : 'This device has been blocked by the account owner.')
                    : (isKm
                          ? 'គណនីរបស់អ្នកត្រូវបានចូលប្រើនៅលើឧបករណ៍ផ្សេង។ ឧបករណ៍នេះត្រូវបានចាកចេញដោយស្វ័យប្រវត្តិ (1 គណនី = 1 ឧបករណ៍)។'
                          : 'Your account was signed in on another device. This device was signed out automatically (1 account = 1 device).');
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: _ErrorBanner(message: msg),
                );
              },
            ),
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.next,
              autofillHints: const [
                AutofillHints.username,
                AutofillHints.email,
              ],
              decoration: InputDecoration(
                labelText: l10n.phoneOrEmailLabel,
                prefixIcon: const Icon(Icons.person_outline_rounded),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 18,
                ),
              ),
              validator: AppConfig.allowAnyLogin
                  ? null
                  : (value) {
                      final text = value?.trim() ?? '';
                      if (text.isEmpty) {
                        return l10n.validationRequired;
                      }
                      return null;
                    },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: l10n.passwordLabel,
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword
                      ? (isKm ? 'បង្ហាញពាក្យសម្ងាត់' : 'Show password')
                      : (isKm ? 'លាក់ពាក្យសម្ងាត់' : 'Hide password'),
                  onPressed: () {
                    setState(() => _obscurePassword = !_obscurePassword);
                  },
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 18,
                ),
              ),
              validator: AppConfig.allowAnyLogin
                  ? null
                  : (value) {
                      if (value == null || value.isEmpty) {
                        return l10n.validationRequired;
                      }
                      if (value.length < 6) {
                        return l10n.validationPasswordLength;
                      }
                      return null;
                    },
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _isSubmitting
                    ? null
                    : () => context.go(AppRoutes.passwordResetDemo),
                child: Text(isKm ? 'ភ្លេចពាក្យសម្ងាត់?' : 'Forgot password?'),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _isSubmitting ? null : _submit,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
              child: _isSubmitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(l10n.signInButton),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _isSubmitting
                  ? null
                  : () => ref
                        .read(authControllerProvider.notifier)
                        .continueAsDemo(),
              icon: Icon(
                Icons.bolt_rounded,
                size: 17,
                color: AppColors.primary,
              ),
              label: Text(
                isKm ? 'ចូលប្រើប្រាស់ភ្លាមៗ (Demo)' : 'Try demo mode',
              ),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(l10n.noAccountPrompt),
                TextButton(
                  onPressed: _isSubmitting
                      ? null
                      : () => context.go(AppRoutes.register),
                  child: Text(l10n.goToRegister),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: colorScheme.onErrorContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: colorScheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}

class _WarningBanner extends StatelessWidget {
  const _WarningBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: colorScheme.onSecondaryContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: colorScheme.onSecondaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}
