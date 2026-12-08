import 'package:demo_bank_app/features/auth/domain/auth_failure.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/auth/presentation/widgets/pin_keypad.dart';
import 'package:demo_bank_app/features/security/domain/security_validators.dart';
import 'package:demo_bank_app/features/security/presentation/widgets/secure_screen_guard.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Two-step 6-digit PIN setup screen used both during onboarding (`isChangeFlow = false`)
/// and from Settings (`isChangeFlow = true`).
class PinSetupScreen extends ConsumerStatefulWidget {
  const PinSetupScreen({
    super.key,
    this.isChangeFlow = false,
  });

  final bool isChangeFlow;

  @override
  ConsumerState<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends ConsumerState<PinSetupScreen> {
  static const int _pinLength = 6;

  String _firstPin = '';
  String _confirmPin = '';
  bool _isConfirmStep = false;
  bool _isSaving = false;
  String? _errorMessage;

  void _onDigitPressed(String digit) {
    if (_isSaving) return;

    setState(() {
      _errorMessage = null;
      if (!_isConfirmStep) {
        if (_firstPin.length < _pinLength) {
          _firstPin += digit;
          if (_firstPin.length == _pinLength) {
            final isKm = Localizations.localeOf(context).languageCode == 'km';
            final policyErr =
                PinPolicyValidator.validateMessage(_firstPin, isKm: isKm);
            if (policyErr != null) {
              _firstPin = '';
              _errorMessage = policyErr;
            } else {
              _isConfirmStep = true;
            }
          }
        }
      } else {
        if (_confirmPin.length < _pinLength) {
          _confirmPin += digit;
        }
      }
    });

    if (_isConfirmStep && _confirmPin.length == _pinLength) {
      _submitPin();
    }
  }

  void _onBackspace() {
    if (_isSaving) return;
    setState(() {
      _errorMessage = null;
      if (_isConfirmStep) {
        if (_confirmPin.isNotEmpty) {
          _confirmPin = _confirmPin.substring(0, _confirmPin.length - 1);
        }
      } else if (_firstPin.isNotEmpty) {
        _firstPin = _firstPin.substring(0, _firstPin.length - 1);
      }
    });
  }

  Future<void> _submitPin() async {
    final l10n = AppLocalizations.of(context);
    if (_firstPin != _confirmPin) {
      setState(() {
        _firstPin = '';
        _confirmPin = '';
        _isConfirmStep = false;
        _errorMessage = l10n.pinMismatchError;
      });
      return;
    }

    setState(() => _isSaving = true);
    try {
      await ref.read(authControllerProvider.notifier).setPin(_firstPin);
      if (!mounted) return;
      if (widget.isChangeFlow) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.pinSavedSuccess)),
        );
        if (context.canPop()) {
          context.pop();
        }
      }
    } on AuthFailure catch (failure) {
      if (mounted) {
        setState(() {
          _firstPin = '';
          _confirmPin = '';
          _isConfirmStep = false;
          _errorMessage = failure.localizedMessage(l10n);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _firstPin = '';
          _confirmPin = '';
          _isConfirmStep = false;
          _errorMessage = l10n.authErrorUnknown;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final title = _isConfirmStep
        ? l10n.pinConfirmTitle
        : (widget.isChangeFlow ? l10n.pinChangeTitle : l10n.pinSetupTitle);
    final subtitle = _isConfirmStep
        ? l10n.pinConfirmSubtitle
        : (widget.isChangeFlow
            ? l10n.pinChangeSubtitle
            : l10n.pinSetupSubtitle);
    final activeLength =
        _isConfirmStep ? _confirmPin.length : _firstPin.length;

    return SecureScreenGuard(
      child: Scaffold(
      appBar: AppBar(
        title: Text(widget.isChangeFlow ? l10n.pinChangeTitle : l10n.appTitle),
        actions: widget.isChangeFlow
            ? null
            : [
                TextButton(
                  onPressed: _isSaving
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
                Icon(
                  Icons.pin_outlined,
                  size: 40,
                  color: colorScheme.primary,
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                PinKeypad(
                  pinLength: activeLength,
                  onDigitPressed: _onDigitPressed,
                  onBackspacePressed: _onBackspace,
                  isBusy: _isSaving,
                  errorText: _errorMessage,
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

