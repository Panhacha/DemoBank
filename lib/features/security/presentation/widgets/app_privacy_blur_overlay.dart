import 'dart:ui';

import 'package:flutter/material.dart';

/// Blurs the app viewport automatically when the app moves into the OS app
/// switcher (`inactive`, `paused`, `hidden`) so balances and PINs are never
/// visible in OS task-switcher snapshots.
class AppPrivacyBlurOverlay extends StatefulWidget {
  const AppPrivacyBlurOverlay({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  State<AppPrivacyBlurOverlay> createState() => _AppPrivacyBlurOverlayState();
}

class _AppPrivacyBlurOverlayState extends State<AppPrivacyBlurOverlay>
    with WidgetsBindingObserver {
  bool _obscured = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final shouldObscure = state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden;
    if (shouldObscure != _obscured && mounted) {
      setState(() => _obscured = shouldObscure);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (_obscured)
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                color: Colors.black.withValues(alpha: 0.72),
                alignment: Alignment.center,
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.shield_outlined,
                      size: 48,
                      color: Colors.white,
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Demo Bank',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

