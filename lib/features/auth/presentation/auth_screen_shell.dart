import 'dart:ui' show ImageFilter;

import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

class AuthScreenShell extends StatelessWidget {
  const AuthScreenShell({
    required this.title,
    required this.subtitle,
    required this.onBack,
    required this.child,
    super.key,
  });

  final String title;
  final String subtitle;
  final VoidCallback onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: _AuthBackground(color: colorScheme.surface),
              ),
            ),
            SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    children: [
                      Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              colorScheme.surfaceContainerLow.withValues(
                                alpha: 0.32,
                              ),
                              colorScheme.surface.withValues(alpha: 0.18),
                              colorScheme.surfaceContainerLow.withValues(
                                alpha: 0.32,
                              ),
                            ],
                          ),
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(36),
                          ),
                          border: Border(
                            bottom: BorderSide(
                              color: colorScheme.outlineVariant,
                            ),
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(36),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 48),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    IconButton(
                                      tooltip: MaterialLocalizations.of(context)
                                          .backButtonTooltip,
                                      onPressed: onBack,
                                      icon: const Icon(
                                        Icons.arrow_back_ios_new_rounded,
                                        size: 18,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      l10n.appTitle,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(20),
                                  child: Image.asset(
                                    'assets/images/bank_logo.png',
                                    width: 68,
                                    height: 68,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(
                                      width: 68,
                                      height: 68,
                                      decoration: BoxDecoration(
                                        color: colorScheme.surfaceContainer,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Icon(
                                        Icons.account_balance_outlined,
                                        size: 34,
                                        color: colorScheme.onSurface,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  title,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.headlineMedium
                                      ?.copyWith(
                                        fontSize: 32,
                                        height: 1.1,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.8,
                                      ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  subtitle,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Transform.translate(
                        offset: const Offset(0, -28),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(28),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.24),
                                  blurRadius: 28,
                                  offset: const Offset(0, 12),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(28),
                              child: BackdropFilter(
                                filter: ImageFilter.blur(
                                  sigmaX: 22,
                                  sigmaY: 22,
                                ),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: colorScheme.surfaceContainer
                                        .withValues(alpha: 0.70),
                                    border: Border.all(
                                      color: colorScheme.outlineVariant,
                                    ),
                                    borderRadius: BorderRadius.circular(28),
                                  ),
                                  child: Material(
                                    color: Colors.transparent,
                                    child: Padding(
                                      padding: const EdgeInsets.all(24),
                                      child: child,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuthBackground extends StatelessWidget {
  const _AuthBackground({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: color,
      child: Stack(
        children: [
          Positioned(
            left: -190,
            top: 90,
            child: _Glow(
              size: 460,
              colors: [
                const Color(0xFFFF0066).withValues(alpha: 0.34),
                const Color(0xFFD500F9).withValues(alpha: 0.16),
                Colors.transparent,
              ],
            ),
          ),
          Positioned(
            right: -190,
            top: 300,
            child: _Glow(
              size: 480,
              colors: [
                const Color(0xFFFF1744).withValues(alpha: 0.28),
                const Color(0xFFFF6D00).withValues(alpha: 0.16),
                Colors.transparent,
              ],
            ),
          ),
          Positioned(
            right: -200,
            bottom: -180,
            child: _Glow(
              size: 500,
              colors: [
                const Color(0xFFFFD740).withValues(alpha: 0.22),
                const Color(0xFFFF6D00).withValues(alpha: 0.12),
                Colors.transparent,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.colors});

  final double size;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(colors: colors, stops: const [0, 0.48, 1]),
        ),
      ),
    );
  }
}
