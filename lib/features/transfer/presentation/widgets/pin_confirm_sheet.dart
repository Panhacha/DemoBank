import 'dart:ui';

import 'package:demo_bank_app/core/widgets/apple_ui.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/auth/presentation/widgets/pin_keypad.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_failure.dart';
import 'package:demo_bank_app/features/transfer/presentation/transfer_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Result returned when the user completes or aborts transfer authorization.
sealed class PinConfirmResult {
  const PinConfirmResult();
}

class PinConfirmAuthorized extends PinConfirmResult {
  const PinConfirmAuthorized({
    required this.transactionId,
    required this.verifiedPin,
  });

  final String transactionId;
  final String verifiedPin;
}

class PinConfirmFailed extends PinConfirmResult {
  const PinConfirmFailed(this.failure);

  final TransferFailure failure;
}

/// Modal bottom sheet prompting for the 6-digit transaction PIN (or optional
/// biometric quick-authorize) and executing [onAuthorizePin].
class PinConfirmSheet extends ConsumerStatefulWidget {
  const PinConfirmSheet({
    super.key,
    required this.formattedAmount,
    required this.onAuthorizePin,
  });

  final String formattedAmount;
  final Future<String> Function(String pin) onAuthorizePin;

  static Future<PinConfirmResult?> show(
    BuildContext context, {
    required String formattedAmount,
    required Future<String> Function(String pin) onAuthorizePin,
  }) {
    return showModalBottomSheet<PinConfirmResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.62),
      builder: (_) => PinConfirmSheet(
        formattedAmount: formattedAmount,
        onAuthorizePin: onAuthorizePin,
      ),
    );
  }

  @override
  ConsumerState<PinConfirmSheet> createState() => _PinConfirmSheetState();
}

class _PinConfirmSheetState extends ConsumerState<PinConfirmSheet> {
  String _pin = '';
  bool _isBusy = false;
  String? _errorText;

  Future<void> _submitPin(String pin) async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _errorText = null;
    });

    try {
      final txId = await widget.onAuthorizePin(pin);
      if (!mounted) return;
      Navigator.of(context).pop(
        PinConfirmAuthorized(transactionId: txId, verifiedPin: pin),
      );
    } on TransferFailure catch (failure) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      if (failure.code == TransferFailureCode.invalidPin) {
        setState(() {
          _isBusy = false;
          _pin = '';
          _errorText = failure.localizedMessage(l10n);
        });
        return;
      }
      Navigator.of(context).pop(PinConfirmFailed(failure));
    } catch (error) {
      if (!mounted) return;
      Navigator.of(context).pop(
        PinConfirmFailed(
          TransferFailure(
            TransferFailureCode.unknown,
            details: error.toString(),
          ),
        ),
      );
    }
  }

  void _onDigitPressed(String digit) {
    if (_isBusy || _pin.length >= 6) return;
    final next = '$_pin$digit';
    setState(() {
      _pin = next;
      _errorText = null;
    });
    if (next.length == 6) {
      _submitPin(next);
    }
  }

  void _onBackspacePressed() {
    if (_isBusy || _pin.isEmpty) return;
    setState(() {
      _pin = _pin.substring(0, _pin.length - 1);
      _errorText = null;
    });
  }

  Future<void> _onBiometricPressed() async {
    if (_isBusy) return;
    final l10n = AppLocalizations.of(context);
    final cachedPin = await ref
        .read(authControllerProvider.notifier)
        .authorizeTransferWithBiometrics(l10n.biometricPromptReason);
    if (!mounted || cachedPin == null) return;
    await _submitPin(cachedPin);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    final biometricReady =
        ref.watch(biometricTransferReadyProvider).asData?.value ?? false;

    final sheetBg = isDark
        ? const Color(0xFF1C1C1E).withValues(alpha: 0.90)
        : const Color(0xFFF9F9FB).withValues(alpha: 0.95);
    final topBorder = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.black.withValues(alpha: 0.08);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
            border: Border(top: BorderSide(color: topBorder, width: 0.8)),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            10,
            20,
            22 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Apple-style sheet grabber
                Container(
                  width: 38,
                  height: 5,
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.28)
                        : Colors.black.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: 16),
                const AppleIconBadge(
                  icon: Icons.verified_user_rounded,
                  color: AppleColors.blue,
                  size: 46,
                  iconSize: 24,
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.authorizeTransferTitle,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.authorizeTransferSubtitle(widget.formattedAmount),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppleColors.secondaryText(context),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                PinKeypad(
                  pinLength: _pin.length,
                  onDigitPressed: _onDigitPressed,
                  onBackspacePressed: _onBackspacePressed,
                  isBusy: _isBusy,
                  errorText: _errorText,
                  showBiometricButton: biometricReady,
                  onBiometricPressed: biometricReady ? _onBiometricPressed : null,
                  biometricTooltip: l10n.useBiometricsButton,
                  appleStyle: true,
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : Colors.black.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.lock_rounded,
                        size: 13,
                        color: AppleColors.secondaryText(context),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          isKm
                              ? 'ការពារដោយលេខកូដ PIN ៦ ខ្ទង់'
                              : 'Secured by your 6-digit PIN',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: AppleColors.secondaryText(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _isBusy ? null : () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(
                    foregroundColor: AppleColors.blue,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 10,
                    ),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    l10n.cancelButton,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
