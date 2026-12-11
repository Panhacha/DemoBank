import 'package:demo_bank_app/core/constants/app_config.dart';
import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/features/auth/domain/auth_failure.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/security/presentation/device_providers.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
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
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final currentLocale = ref.watch(localeProvider);
    final supabaseState = ref.watch(supabaseInitStateProvider);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(13),
                          child: Image.asset(
                            'assets/images/bank_logo.png',
                            width: 42,
                            height: 42,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: Icon(
                                Icons.account_balance_outlined,
                                color: colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            l10n.appTitle,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ),
                        SegmentedButton<String>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: 'en', label: Text('EN')),
                            ButtonSegment(value: 'km', label: Text('ខ្មែរ')),
                          ],
                          selected: {currentLocale.languageCode},
                          onSelectionChanged: (selected) {
                            ref
                                .read(localeProvider.notifier)
                                .setLocale(Locale(selected.first));
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 56),
                    Text(
                      l10n.loginTitle,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontSize: 36,
                        height: 1.08,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -1.1,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      l10n.loginSubtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 16,
                        height: 1.45,
                      ),
                    ),
                    if (!AppConfig.allowAnyLogin &&
                        supabaseState is! SupabaseInitReady) ...[
                      const SizedBox(height: 16),
                      _WarningBanner(
                        message: switch (supabaseState) {
                          SupabaseInitNotConfigured() =>
                            l10n.supabaseNotConfigured,
                          SupabaseInitFailed(:final message) =>
                            l10n.supabaseInitError(message),
                          SupabaseInitReady() => '',
                        },
                      ),
                    ],
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 16),
                      _ErrorBanner(message: _errorMessage!),
                    ],
                    Builder(
                      builder: (context) {
                        final kickedReason = ref.watch(kickedOutNoticeProvider);
                        if (kickedReason == null) {
                          return const SizedBox.shrink();
                        }
                        final isKm =
                            Localizations.localeOf(context).languageCode ==
                            'km';
                        final msg = kickedReason == 'DEVICE_BLOCKED'
                            ? (isKm
                                  ? 'ឧបករណ៍នេះត្រូវបានបិទដោយម្ចាស់គណនី។'
                                  : 'This device has been blocked by the account owner.')
                            : (isKm
                                  ? 'គណនីរបស់អ្នកត្រូវបានចូលប្រើនៅលើឧបករណ៍ផ្សេង។ ឧបករណ៍នេះត្រូវបានចាកចេញដោយស្វ័យប្រវត្តិ (1 គណនី = 1 ឧបករណ៍)។'
                                  : 'Your account was signed in on another device. This device was signed out automatically (1 account = 1 device).');
                        return Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: _ErrorBanner(message: msg),
                        );
                      },
                    ),
                    const SizedBox(height: 36),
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
                          vertical: 19,
                        ),
                      ),
                      validator: AppConfig.allowAnyLogin
                          ? null
                          : (value) {
                              final text = value?.trim() ?? '';
                              if (text.isEmpty) return l10n.validationRequired;
                              return null;
                            },
                    ),
                    const SizedBox(height: 16),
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
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 19,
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
                        child: Text(
                          currentLocale.languageCode == 'km'
                              ? 'ភ្លេចពាក្យសម្ងាត់?'
                              : 'Forgot password?',
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _isSubmitting ? null : _submit,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(56),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(l10n.signInButton),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _isSubmitting
                          ? null
                          : () => ref
                              .read(authControllerProvider.notifier)
                              .continueAsDemo(),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                      ),
                      icon: const Icon(Icons.bolt_rounded, size: 18),
                      label: Text(
                        currentLocale.languageCode == 'km'
                            ? 'ចូលប្រើប្រាស់ភ្លាមៗ (មិនបាច់ប្រើលេខសម្ងាត់)'
                            : 'Enter App Instantly (Demo Mode)',
                      ),
                    ),
                    const SizedBox(height: 16),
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
                    const SizedBox(height: 16),
                    Text(
                      l10n.demoDisclaimerBody,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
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
