import 'package:demo_bank_app/features/security/data/device_security_service.dart';
import 'package:demo_bank_app/features/security/presentation/security_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Blocks OS screenshots & recent-app snapshots (`FLAG_SECURE` on Android)
/// while the wrapped sensitive screen (PIN, Change Password, etc.) is mounted.
class SecureScreenGuard extends ConsumerStatefulWidget {
  const SecureScreenGuard({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  ConsumerState<SecureScreenGuard> createState() => _SecureScreenGuardState();
}

class _SecureScreenGuardState extends ConsumerState<SecureScreenGuard> {
  static int _activeGuardCount = 0;
  late final DeviceSecurityService _securityService;

  @override
  void initState() {
    super.initState();
    _securityService = ref.read(deviceSecurityServiceProvider);
    _activeGuardCount++;
    if (_activeGuardCount == 1) {
      _securityService.setSecureScreen(true);
    }
  }

  @override
  void dispose() {
    _activeGuardCount = (_activeGuardCount - 1).clamp(0, 1000);
    if (_activeGuardCount == 0) {
      _securityService.setSecureScreen(false);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
