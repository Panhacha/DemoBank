import 'dart:ui';

import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Marks subtrees rendered inside [PersistentBottomNavShell] so individual
/// screens (such as [DashboardScreen] when tested standalone) do not render
/// a duplicate bottom navigation bar.
class PersistentNavShellScope extends InheritedWidget {
  const PersistentNavShellScope({
    super.key,
    required super.child,
  });

  static bool hasShell(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<PersistentNavShellScope>() !=
        null;
  }

  @override
  bool updateShouldNotify(PersistentNavShellScope oldWidget) => false;
}

enum FloatingNavTab {
  home,
  analytics,
  khqr,
  transfer,
  settings,
  none,
}

/// Resolves which capsule destination should appear active for [location].
FloatingNavTab activeNavTabForLocation(String location) {
  final path = location.isEmpty ? AppRoutes.home : location;
  if (path == AppRoutes.home) {
    return FloatingNavTab.home;
  }
  if (path == AppRoutes.analytics ||
      path.startsWith('/spending') ||
      path == AppRoutes.manageCategories ||
      path.startsWith('/budgets')) {
    return FloatingNavTab.analytics;
  }
  if (path.startsWith('/khqr')) {
    return FloatingNavTab.khqr;
  }
  if (path.startsWith('/transfer') ||
      path.startsWith('/international-transfer')) {
    return FloatingNavTab.transfer;
  }
  if (path == AppRoutes.settings ||
      path == AppRoutes.profile ||
      path.startsWith('/security')) {
    return FloatingNavTab.settings;
  }
  return FloatingNavTab.none;
}

/// Persistent shell wrapping authenticated screens with the floating 5-button
/// navigation capsule so users can jump between core destinations from any page.
class PersistentBottomNavShell extends StatelessWidget {
  const PersistentBottomNavShell({
    super.key,
    required this.location,
    required this.child,
  });

  final String location;
  final Widget child;

  void _navigateTo(BuildContext context, String targetRoute) {
    if (location == targetRoute) return;
    if (targetRoute == AppRoutes.home) {
      context.go(AppRoutes.home);
      return;
    }
    if (location == AppRoutes.home) {
      context.push(targetRoute);
      return;
    }
    context.go(targetRoute);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 80;
    final hideOnFullScreenFlow = location == AppRoutes.transfer ||
        location.startsWith('/transfer/') ||
        location.startsWith('/khqr/pay') ||
        location.startsWith('/international-transfer') ||
        location == AppRoutes.phoneTopUp ||
        location.startsWith('/payments/topup');
    final showNav = !keyboardOpen && !hideOnFullScreenFlow;
    final activeTab = activeNavTabForLocation(location);

    return PersistentNavShellScope(
      child: ColoredBox(
        color: isDark ? Colors.transparent : theme.scaffoldBackgroundColor,
        child: Column(
          children: [
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeBottom: showNav,
                child: child,
              ),
            ),
            if (showNav)
              ColoredBox(
                color:
                    isDark ? Colors.transparent : theme.scaffoldBackgroundColor,
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: FloatingBottomNavCapsule(
                    key: const ValueKey('persistent_bottom_nav'),
                    activeTab: activeTab,
                    onHomeTap: () => _navigateTo(context, AppRoutes.home),
                    onAnalyticsTap: () =>
                        _navigateTo(context, AppRoutes.analytics),
                    onKhqrTap: () => _navigateTo(context, AppRoutes.scanQr),
                    onTransferTap: () =>
                        _navigateTo(context, AppRoutes.transfer),
                    onSettingsTap: () =>
                        _navigateTo(context, AppRoutes.settings),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Floating frosted-glass 5-button capsule navigation bar (`Home`, `Analytics`,
/// center `KHQR Scan`, `Transfer`, `Settings`).
class FloatingBottomNavCapsule extends StatelessWidget {
  const FloatingBottomNavCapsule({
    super.key,
    required this.activeTab,
    required this.onHomeTap,
    required this.onAnalyticsTap,
    required this.onKhqrTap,
    required this.onTransferTap,
    required this.onSettingsTap,
  });

  final FloatingNavTab activeTab;
  final VoidCallback onHomeTap;
  final VoidCallback onAnalyticsTap;
  final VoidCallback onKhqrTap;
  final VoidCallback onTransferTap;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final capsuleBg = isDark
        ? const Color(0xFF141518).withValues(alpha: 0.78)
        : theme.colorScheme.surface.withValues(alpha: 0.88);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(36),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Container(
              height: 68,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: capsuleBg,
                borderRadius: BorderRadius.circular(36),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : theme.colorScheme.outlineVariant,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.12),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _NavOrb(
                    key: const ValueKey('nav_home'),
                    icon: Icons.home_rounded,
                    isActive: activeTab == FloatingNavTab.home,
                    onTap: onHomeTap,
                  ),
                  _NavOrb(
                    key: const ValueKey('nav_analytics'),
                    icon: Icons.bar_chart_rounded,
                    isActive: activeTab == FloatingNavTab.analytics,
                    onTap: onAnalyticsTap,
                  ),
                  // Prominent Center KHQR Scan Button (Khmer Mobile Banking standard)
                  _CenterKhqrButton(
                    key: const ValueKey('nav_khqr'),
                    isActive: activeTab == FloatingNavTab.khqr,
                    onTap: onKhqrTap,
                  ),
                  _NavOrb(
                    key: const ValueKey('nav_transfer'),
                    icon: Icons.swap_horiz_rounded,
                    isActive: activeTab == FloatingNavTab.transfer,
                    onTap: onTransferTap,
                  ),
                  _NavOrb(
                    key: const ValueKey('nav_settings'),
                    icon: Icons.settings_outlined,
                    isActive: activeTab == FloatingNavTab.settings,
                    onTap: onSettingsTap,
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

class _NavOrb extends StatelessWidget {
  const _NavOrb({
    super.key,
    required this.icon,
    required this.isActive,
    required this.onTap,
  });

  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isActive
                ? (isDark ? Colors.white : theme.colorScheme.primary)
                : (isDark
                    ? const Color(0xFF1E2026)
                    : theme.colorScheme.surfaceContainerHighest),
            border: Border.all(
              color: isDark
                  ? (isActive
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.08))
                  : Colors.transparent,
            ),
          ),
          child: Icon(
            icon,
            size: 24,
            color: isActive
                ? (isDark ? Colors.black : Colors.white)
                : (isDark
                    ? const Color(0xFF8E8E93)
                    : theme.colorScheme.onSurfaceVariant),
          ),
        ),
      ),
    );
  }
}

class _CenterKhqrButton extends StatelessWidget {
  const _CenterKhqrButton({
    super.key,
    required this.isActive,
    required this.onTap,
  });

  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            colors: [Color(0xFFE11D48), Color(0xFFBE123C)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFE11D48).withAlpha(isActive ? 200 : 140),
              blurRadius: isActive ? 14 : 10,
              offset: const Offset(0, 3),
            ),
          ],
          border: Border.all(
            color: isActive
                ? Colors.white
                : Colors.white.withValues(alpha: 0.35),
            width: isActive ? 2.2 : 1.5,
          ),
        ),
        child: const Center(
          child: Icon(
            Icons.qr_code_scanner_rounded,
            color: Colors.white,
            size: 26,
          ),
        ),
      ),
    );
  }
}

