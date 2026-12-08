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
      await ref.read(authControllerProvider.notifier).signIn(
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
      appBar: AppBar(
        title: Text(l10n.appTitle),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: SegmentedButton<String>(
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
          ),
        ],
      ),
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
                    Center(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Image.asset(
                          'assets/images/bank_logo.png',
                          width: 72,
                          height: 72,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Icon(
                            Icons.account_balance_outlined,
                            size: 48,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      l10n.loginTitle,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l10n.loginSubtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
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
                        if (kickedReason == null) return const SizedBox.shrink();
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
                          padding: const EdgeInsets.only(top: 16),
                          child: _ErrorBanner(message: msg),
                        );
                      },
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.username, AutofillHints.email],
                      decoration: InputDecoration(
                        labelText: l10n.phoneOrEmailLabel,
                        prefixIcon: const Icon(Icons.person_outline),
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
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _isSubmitting ? null : _submit,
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
                      icon: const Icon(Icons.flash_on_rounded, size: 18),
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

