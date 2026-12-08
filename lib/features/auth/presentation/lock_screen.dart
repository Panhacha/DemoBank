import 'package:demo_bank_app/features/auth/domain/auth_failure.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/auth/presentation/widgets/pin_keypad.dart';
import 'package:demo_bank_app/features/security/presentation/widgets/secure_screen_guard.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// App lock screen requiring 6-digit PIN or biometric authentication,
/// falling back cleanly to PIN whenever biometrics are unavailable or cancelled.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  static const int _pinLength = 6;

  String _pin = '';
  bool _isVerifying = false;
  bool _attemptedAutoBiometric = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybePromptBiometricsOnOpen();
    });
  }

  Future<void> _maybePromptBiometricsOnOpen() async {
    if (_attemptedAutoBiometric || !mounted) return;
    _attemptedAutoBiometric = true;

    final enabled = await ref.read(biometricEnabledProvider.future);
    if (!enabled || !mounted) return;
    await _triggerBiometrics(showUnavailableMessage: false);
  }

  Future<void> _triggerBiometrics({bool showUnavailableMessage = true}) async {
    if (_isVerifying || !mounted) return;
    final l10n = AppLocalizations.of(context);
    final supported = await ref.read(biometricSupportedProvider.future);
    if (!supported) {
      if (showUnavailableMessage && mounted) {
        setState(() => _errorMessage = l10n.biometricUnavailableNotice);
      }
      return;
    }

    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });

    try {
      final unlocked = await ref
          .read(authControllerProvider.notifier)
          .unlockWithBiometrics(l10n.biometricPromptReason);
      if (!unlocked && showUnavailableMessage && mounted) {
        setState(() => _errorMessage = l10n.biometricUnavailableNotice);
      }
    } finally {
      if (mounted) {
        setState(() => _isVerifying = false);
      }
    }
  }

  void _onDigitPressed(String digit) {
    if (_isVerifying || _pin.length >= _pinLength) return;
    setState(() {
      _errorMessage = null;
      _pin += digit;
    });

    if (_pin.length == _pinLength) {
      _verifyPin();
    }
  }

  void _onBackspace() {
    if (_isVerifying || _pin.isEmpty) return;
    setState(() {
      _errorMessage = null;
      _pin = _pin.substring(0, _pin.length - 1);
    });
  }

  Future<void> _verifyPin() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _isVerifying = true);
    try {
      await ref.read(authControllerProvider.notifier).unlockWithPin(_pin);
    } on AuthFailure catch (failure) {
      if (mounted) {
        setState(() {
          _pin = '';
          _errorMessage = failure.localizedMessage(l10n);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _pin = '';
          _errorMessage = l10n.authErrorUnknown;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isVerifying = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final authState = ref.watch(authControllerProvider).asData?.value;
    final name = authState?.profile?.fullName ?? '';
    final biometricSupported =
        ref.watch(biometricSupportedProvider).asData?.value ?? false;
    final biometricEnabled =
        ref.watch(biometricEnabledProvider).asData?.value ?? false;
    final showBiometric = biometricSupported && biometricEnabled;

    return SecureScreenGuard(
      child: Scaffold(
      appBar: AppBar(
        title: Text(l10n.lockScreenTitle),
        actions: [
          TextButton(
            onPressed: _isVerifying
                ? null
                : () => ref.read(authControllerProvider.notifier).signOut(),
            child: Text(l10n.logoutButton),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: colorScheme.primaryContainer,
                  child: Icon(
                    Icons.lock_outline,
                    size: 26,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 12),
                if (name.isNotEmpty) ...[
                  Text(
                    l10n.lockScreenGreeting(name),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Text(
                  l10n.lockScreenEnterPin,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                PinKeypad(
                  pinLength: _pin.length,
                  onDigitPressed: _onDigitPressed,
                  onBackspacePressed: _onBackspace,
                  isBusy: _isVerifying,
                  errorText: _errorMessage,
                  showBiometricButton: showBiometric,
                  biometricTooltip: l10n.useBiometricsButton,
                  onBiometricPressed: () =>
                      _triggerBiometrics(showUnavailableMessage: true),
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

