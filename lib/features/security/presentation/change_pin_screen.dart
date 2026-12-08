import 'package:demo_bank_app/features/auth/presentation/widgets/pin_keypad.dart';
import 'package:demo_bank_app/features/security/domain/security_models.dart';
import 'package:demo_bank_app/features/security/domain/security_validators.dart';
import 'package:demo_bank_app/features/security/presentation/security_providers.dart';
import 'package:demo_bank_app/features/security/presentation/widgets/secure_screen_guard.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

enum _ChangePinStep { currentPin, newPin, confirmPin }

/// 3-step Change PIN screen with weak-PIN policy & Android FLAG_SECURE protection.
class ChangePinScreen extends ConsumerStatefulWidget {
  const ChangePinScreen({super.key});

  @override
  ConsumerState<ChangePinScreen> createState() => _ChangePinScreenState();
}

class _ChangePinScreenState extends ConsumerState<ChangePinScreen> {
  static const int _pinLen = 6;

  _ChangePinStep _step = _ChangePinStep.currentPin;
  String _oldPin = '';
  String _newPin = '';
  String _confirmPin = '';
  bool _saving = false;
  String? _error;

  String get _activeBuffer => switch (_step) {
        _ChangePinStep.currentPin => _oldPin,
        _ChangePinStep.newPin => _newPin,
        _ChangePinStep.confirmPin => _confirmPin,
      };

  void _onDigit(String d) {
    if (_saving) return;
    final isKm = ref.read(localeProvider).languageCode == 'km';
    setState(() {
      _error = null;
      switch (_step) {
        case _ChangePinStep.currentPin:
          if (_oldPin.length < _pinLen) {
            _oldPin += d;
            if (_oldPin.length == _pinLen) {
              _step = _ChangePinStep.newPin;
            }
          }
        case _ChangePinStep.newPin:
          if (_newPin.length < _pinLen) {
            _newPin += d;
            if (_newPin.length == _pinLen) {
              final policyErr =
                  PinPolicyValidator.validateMessage(_newPin, isKm: isKm);
              if (policyErr != null) {
                _newPin = '';
                _error = policyErr;
              } else if (_newPin == _oldPin) {
                _newPin = '';
                _error = const SecurityFailure(SecurityFailureCode.pinSameAsOld)
                    .localizedMessage(isKm: isKm);
              } else {
                _step = _ChangePinStep.confirmPin;
              }
            }
          }
        case _ChangePinStep.confirmPin:
          if (_confirmPin.length < _pinLen) {
            _confirmPin += d;
          }
      }
    });

    if (_step == _ChangePinStep.confirmPin && _confirmPin.length == _pinLen) {
      _submit(isKm);
    }
  }

  void _onBackspace() {
    if (_saving) return;
    setState(() {
      _error = null;
      switch (_step) {
        case _ChangePinStep.currentPin:
          if (_oldPin.isNotEmpty) {
            _oldPin = _oldPin.substring(0, _oldPin.length - 1);
          }
        case _ChangePinStep.newPin:
          if (_newPin.isNotEmpty) {
            _newPin = _newPin.substring(0, _newPin.length - 1);
          }
        case _ChangePinStep.confirmPin:
          if (_confirmPin.isNotEmpty) {
            _confirmPin = _confirmPin.substring(0, _confirmPin.length - 1);
          }
      }
    });
  }

  Future<void> _submit(bool isKm) async {
    if (_newPin != _confirmPin) {
      setState(() {
        _newPin = '';
        _confirmPin = '';
        _step = _ChangePinStep.newPin;
        _error = isKm
            ? 'លេខ PIN ថ្មីទាំងពីរមិនដូចគ្នាទេ។ សូមបញ្ចូលម្តងទៀត។'
            : 'New PIN entries do not match. Please try again.';
      });
      return;
    }

    setState(() => _saving = true);
    try {
      await ref.read(securityRepositoryProvider).changePin(
            oldPin: _oldPin,
            newPin: _newPin,
          );
      ref.read(stepUpTokenProvider.notifier).clear();
      await ref.read(userSecurityStatusProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              isKm
                  ? 'បានផ្លាស់ប្តូរលេខ PIN ដោយជោគជ័យ!'
                  : 'Security PIN changed successfully!',
            ),
          ),
        );
      if (context.canPop()) context.pop();
    } on SecurityFailure catch (f) {
      if (!mounted) return;
      final extraLock = f.code == SecurityFailureCode.pinLocked &&
              f.remainingSeconds > 0
          ? ' (${LockoutFormatter.formatRemaining(f.remainingSeconds, isKm: isKm)})'
          : '';
      setState(() {
        _oldPin = '';
        _newPin = '';
        _confirmPin = '';
        _step = _ChangePinStep.currentPin;
        _error = '${f.localizedMessage(isKm: isKm)}$extraLock';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _oldPin = '';
        _newPin = '';
        _confirmPin = '';
        _step = _ChangePinStep.currentPin;
        _error = const SecurityFailure(SecurityFailureCode.unknown)
            .localizedMessage(isKm: isKm);
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isKm = ref.watch(localeProvider).languageCode == 'km';
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final heading = switch (_step) {
      _ChangePinStep.currentPin =>
        isKm ? 'បញ្ចូលលេខ PIN បច្ចុប្បន្ន' : 'Enter Current PIN',
      _ChangePinStep.newPin =>
        isKm ? 'បង្កើតលេខ PIN ថ្មី (6 ខ្ទង់)' : 'Create New 6-Digit PIN',
      _ChangePinStep.confirmPin =>
        isKm ? 'បញ្ជាក់លេខ PIN ថ្មីម្តងទៀត' : 'Confirm New PIN',
    };

    final subtitle = switch (_step) {
      _ChangePinStep.currentPin => isKm
          ? 'ជំហាន 1/3 • ផ្ទៀងផ្ទាត់លេខ PIN ចាស់របស់អ្នក'
          : 'Step 1 of 3 • Verify your current 6-digit PIN',
      _ChangePinStep.newPin => isKm
          ? 'ជំហាន 2/3 • ជៀសវាងលេខដដែលៗ លេខរៀង (123456) ឬឆ្នាំកំណើត'
          : 'Step 2 of 3 • Avoid repeated digits, sequences (123456), or birth years',
      _ChangePinStep.confirmPin => isKm
          ? 'ជំហាន 3/3 • បញ្ចូលលេខ PIN ថ្មីម្តងទៀតដើម្បីបញ្ជាក់'
          : 'Step 3 of 3 • Re-enter your new PIN to confirm',
    };

    return SecureScreenGuard(
      child: Scaffold(
        appBar: AppBar(
          title: Text(isKm ? 'ប្តូរលេខ PIN' : 'Change PIN'),
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              children: [
                Text(
                  heading,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
                const Spacer(),
                PinKeypad(
                  pinLength: _activeBuffer.length,
                  isBusy: _saving,
                  errorText: _error,
                  onDigitPressed: _onDigit,
                  onBackspacePressed: _onBackspace,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

