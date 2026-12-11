import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/features/security/domain/security_validators.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

String _copy(BuildContext context, String km, String en) =>
    Localizations.localeOf(context).languageCode == 'km' ? km : en;

class DemoBankWelcomeScreen extends ConsumerWidget {
  const DemoBankWelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF000000), Color(0xFF101014), Color(0xFF000000)],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Image.asset(
                        'assets/images/bank_logo.png',
                        width: 38,
                        height: 38,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.account_balance_rounded,
                          color: Color(0xFF9FE0D6),
                          size: 34,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'DEMO BANK',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.4,
                        ),
                      ),
                      const Spacer(),
                      PopupMenuButton<String>(
                        tooltip: _copy(context, 'ប្តូរភាសា', 'Change language'),
                        icon: const Icon(Icons.language, color: Colors.white),
                        onSelected: (value) => ref
                            .read(localeProvider.notifier)
                            .setLocale(Locale(value)),
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: 'en',
                            child: Text(
                              locale.languageCode == 'en'
                                  ? '✓ English'
                                  : 'English',
                            ),
                          ),
                          PopupMenuItem(
                            value: 'km',
                            child: Text(
                              locale.languageCode == 'km' ? '✓ ខ្មែរ' : 'ខ្មែរ',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),
                  const _WelcomeCards(),
                  const SizedBox(height: 24),
                  Text(
                    _copy(
                      context,
                      'គ្រប់គ្រងហិរញ្ញវត្ថុរបស់អ្នក',
                      'Empower Your Finances',
                    ),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _copy(
                      context,
                      'បើកគណនី សាកល្បងផ្ទេរប្រាក់ បង់វិក្កយបត្រ និងតាមដានចំណាយរបស់អ្នក។',
                      'Open an account, explore transfers and bill payments, and monitor your finances.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFB7C9CA),
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFE7F4F1),
                        foregroundColor: const Color(0xFF123B43),
                      ),
                      onPressed: () => context.go(AppRoutes.register),
                      child: Text(
                        _copy(context, 'បង្កើតគណនី', 'Create Account'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        _copy(
                          context,
                          'មានគណនីរួចហើយមែនទេ?',
                          'Already have an account?',
                        ),
                        style: const TextStyle(color: Color(0xFFB7C9CA)),
                      ),
                      TextButton(
                        onPressed: () => context.go(AppRoutes.login),
                        child: Text(_copy(context, 'ចូលគណនី', 'Sign In')),
                      ),
                    ],
                  ),
                  Text(
                    AppLocalizations.of(context).demoDisclaimerBody,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFF91A9AA),
                      fontSize: 11,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WelcomeCards extends StatelessWidget {
  const _WelcomeCards();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 225,
      width: 300,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.rotate(
            angle: -0.25,
            child: const _DemoCard(color: Color(0xFFD8E1DF), muted: true),
          ),
          Transform.rotate(
            angle: -0.11,
            child: const _DemoCard(color: Color(0xFFA9C2BF), muted: true),
          ),
          Transform.rotate(
            angle: 0.04,
            child: const _DemoCard(color: Color(0xFF0F4B53), muted: false),
          ),
        ],
      ),
    );
  }
}

class _DemoCard extends StatelessWidget {
  const _DemoCard({required this.color, required this.muted});

  final Color color;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final foreground = muted ? const Color(0xFF24464A) : Colors.white;
    return Container(
      width: 230,
      height: 145,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.26)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.26),
            blurRadius: 28,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.account_balance_rounded, color: foreground, size: 19),
              const SizedBox(width: 7),
              Text(
                'DEMO BANK',
                style: TextStyle(
                  color: foreground,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.1,
                ),
              ),
              const Spacer(),
              Icon(
                Icons.wifi,
                color: foreground.withValues(alpha: 0.8),
                size: 18,
              ),
            ],
          ),
          const Spacer(),
          Text(
            '••••  ••••  ••••  2048',
            style: TextStyle(
              color: foreground,
              fontSize: 15,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                'DEMO USER',
                style: TextStyle(color: foreground, fontSize: 9),
              ),
              const Spacer(),
              Text('USD', style: TextStyle(color: foreground, fontSize: 10)),
            ],
          ),
        ],
      ),
    );
  }
}

class DemoPasswordResetScreen extends StatefulWidget {
  const DemoPasswordResetScreen({super.key});

  @override
  State<DemoPasswordResetScreen> createState() =>
      _DemoPasswordResetScreenState();
}

class _DemoPasswordResetScreenState extends State<DemoPasswordResetScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  int _step = 0;
  int _otpAttempts = 0;
  bool _otpLocked = false;
  bool _done = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  void _next() {
    if (_step == 1 && _otpLocked) return;
    setState(() => _error = null);
    if (_step == 0 &&
        !RegExp(r'^\+?\d[\d\s-]{7,14}$').hasMatch(_phone.text.trim())) {
      setState(
        () => _error = _copy(
          context,
          'បញ្ចូលលេខទូរស័ព្ទឲ្យបានត្រឹមត្រូវ។',
          'Enter a valid phone number.',
        ),
      );
      return;
    }
    if (_step == 1 && _code.text.trim() != '246810') {
      _otpAttempts++;
      setState(() {
        _otpLocked = _otpAttempts >= 3;
        _error = _otpLocked
            ? _copy(context, 'សាកល្បងអស់ចំនួនកំណត់។', 'Attempt limit reached.')
            : _copy(
                context,
                'ប្រើលេខកូដ Demo 246810។',
                'Use the demo code 246810.',
              );
      });
      return;
    }
    if (_step == 2) {
      if (!PasswordStrengthEvaluator.evaluate(_password.text).isValid) {
        setState(
          () => _error = _copy(
            context,
            'ពាក្យសម្ងាត់មិនទាន់បំពេញលក្ខខណ្ឌ។',
            'Password does not meet the requirements.',
          ),
        );
        return;
      }
      if (_password.text != _confirmPassword.text) {
        setState(
          () => _error = _copy(
            context,
            'ពាក្យសម្ងាត់មិនដូចគ្នា។',
            'Passwords do not match.',
          ),
        );
        return;
      }
      setState(() {
        _done = true;
        _password.clear();
        _confirmPassword.clear();
        _phone.clear();
        _code.clear();
      });
      return;
    }
    setState(() => _step++);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _copy(context, 'កំណត់ពាក្យសម្ងាត់ឡើងវិញ', 'Reset password'),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: _done
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.info_outline, size: 56),
                        const SizedBox(height: 12),
                        Text(
                          _copy(
                            context,
                            'ការកំណត់ឡើងវិញ Demo បានបញ្ចប់',
                            'Demo reset flow complete',
                          ),
                          style: Theme.of(context).textTheme.titleLarge,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _copy(
                            context,
                            'ពាក្យសម្ងាត់គណនីពិតមិនត្រូវបានផ្លាស់ប្តូរទេ។',
                            'No real account password was changed.',
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: () => context.go(AppRoutes.login),
                          child: Text(
                            _copy(
                              context,
                              'ត្រឡប់ទៅចូលគណនី',
                              'Return to sign in',
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _copy(
                            context,
                            'ដំណើរការនេះជាការសាកល្បងប៉ុណ្ណោះ។ មិនមាន SMS ពិត ឬការផ្លាស់ប្តូរពាក្យសម្ងាត់នៅ server ទេ។',
                            'Demo only. No real SMS is sent and no server password is changed.',
                          ),
                        ),
                        const SizedBox(height: 20),
                        if (_step == 0)
                          TextField(
                            controller: _phone,
                            keyboardType: TextInputType.phone,
                            decoration: InputDecoration(
                              labelText: _copy(
                                context,
                                'លេខទូរស័ព្ទ',
                                'Phone number',
                              ),
                              border: const OutlineInputBorder(),
                            ),
                          )
                        else if (_step == 1)
                          TextField(
                            controller: _code,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: _copy(
                                context,
                                'លេខកូដ Demo: 246810',
                                'Demo code: 246810',
                              ),
                              border: const OutlineInputBorder(),
                            ),
                          )
                        else ...[
                          TextField(
                            controller: _password,
                            obscureText: true,
                            decoration: InputDecoration(
                              labelText: _copy(
                                context,
                                'ពាក្យសម្ងាត់ថ្មី (សាកល្បង)',
                                'New password (demo)',
                              ),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _confirmPassword,
                            obscureText: true,
                            decoration: InputDecoration(
                              labelText: _copy(
                                context,
                                'បញ្ជាក់ពាក្យសម្ងាត់',
                                'Confirm password',
                              ),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            _error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: _step == 1 && _otpLocked ? null : _next,
                          child: Text(_copy(context, 'បន្ត', 'Continue')),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
