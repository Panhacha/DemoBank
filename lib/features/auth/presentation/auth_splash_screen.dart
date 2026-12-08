import 'package:demo_bank_app/core/widgets/async_state_view.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Displays the branded Bank Logo splash screen while restoring session state.
class AuthSplashScreen extends ConsumerWidget {
  const AuthSplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final authAsync = ref.watch(authControllerProvider);
    final isKm = Localizations.localeOf(context).languageCode == 'km';

    return Scaffold(
      backgroundColor: const Color(0xFF070B14),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.18),
            radius: 0.9,
            colors: [
              Color(0xFF10254A),
              Color(0xFF070B14),
            ],
          ),
        ),
        child: SafeArea(
          child: authAsync.hasError
              ? AsyncStateView<AuthStateSnapshot>(
                  isLoading: false,
                  error: authAsync.error,
                  data: null,
                  onRetry: () => ref.invalidate(authControllerProvider),
                  builder: (context, _) => const SizedBox.shrink(),
                )
              : Center(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.88, end: 1.0),
                    duration: const Duration(milliseconds: 650),
                    curve: Curves.easeOutCubic,
                    builder: (context, scale, child) => Transform.scale(
                      scale: scale,
                      child: Opacity(
                        opacity: ((scale - 0.88) / 0.12).clamp(0.0, 1.0),
                        child: child,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 124,
                          height: 124,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(32),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF38BDF8)
                                    .withValues(alpha: 0.28),
                                blurRadius: 36,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(32),
                            child: Image.asset(
                              'assets/images/bank_logo.png',
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(
                                color: const Color(0xFF0E1628),
                                child: const Icon(
                                  Icons.account_balance_rounded,
                                  size: 64,
                                  color: Color(0xFF38BDF8),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          l10n.appTitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          isKm
                              ? 'សេវាធនាគារឌីជីថលរហ័ស និងសុវត្ថិភាព'
                              : 'Fast & Secure Digital Banking',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.7),
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 36),
                        const SizedBox(
                          width: 26,
                          height: 26,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.6,
                            color: Color(0xFF38BDF8),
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
