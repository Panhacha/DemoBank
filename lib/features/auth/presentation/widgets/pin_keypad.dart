import 'package:demo_bank_app/core/widgets/apple_ui.dart';
import 'package:flutter/material.dart';

/// Clean 6-digit PIN dot indicator and numeric keypad used for PIN creation,
/// PIN change, app unlock, and transfer confirmation sheets.
class PinKeypad extends StatelessWidget {
  const PinKeypad({
    super.key,
    required this.pinLength,
    required this.onDigitPressed,
    required this.onBackspacePressed,
    this.maxLength = 6,
    this.isBusy = false,
    this.errorText,
    this.showBiometricButton = false,
    this.onBiometricPressed,
    this.biometricTooltip,
    this.appleStyle = true,
  });

  final int pinLength;
  final ValueChanged<String> onDigitPressed;
  final VoidCallback onBackspacePressed;
  final int maxLength;
  final bool isBusy;
  final String? errorText;
  final bool showBiometricButton;
  final VoidCallback? onBiometricPressed;
  final String? biometricTooltip;
  final bool appleStyle;

  static const Map<String, String> _subLetters = {
    '2': 'ABC',
    '3': 'DEF',
    '4': 'GHI',
    '5': 'JKL',
    '6': 'MNO',
    '7': 'PQRS',
    '8': 'TUV',
    '9': 'WXYZ',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(maxLength, (index) {
            final filled = index < pinLength;
            final dotFill = filled
                ? (isDark ? Colors.white : Colors.black)
                : Colors.transparent;
            final borderColor = errorText != null
                ? AppleColors.red
                : (filled
                    ? (isDark ? Colors.white : Colors.black)
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.28)
                        : Colors.black.withValues(alpha: 0.22)));

            return AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              margin: const EdgeInsets.symmetric(horizontal: 9),
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dotFill,
                border: Border.all(
                  color: borderColor,
                  width: 1.6,
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 24,
          child: isBusy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator.adaptive(strokeWidth: 2.2),
                )
              : errorText != null
                  ? Text(
                      errorText!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppleColors.red,
                        fontWeight: FontWeight.w500,
                      ),
                    )
                  : const SizedBox.shrink(),
        ),
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 276),
          child: Column(
            children: [
              _buildRow(['1', '2', '3']),
              const SizedBox(height: 12),
              _buildRow(['4', '5', '6']),
              const SizedBox(height: 12),
              _buildRow(['7', '8', '9']),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _ActionKey(
                    icon: showBiometricButton ? Icons.fingerprint_rounded : null,
                    tooltip: biometricTooltip,
                    onPressed: showBiometricButton && !isBusy
                        ? onBiometricPressed
                        : null,
                  ),
                  _DigitKey(
                    digit: '0',
                    subLabel: null,
                    appleStyle: appleStyle,
                    onPressed: isBusy ? null : () => onDigitPressed('0'),
                  ),
                  _ActionKey(
                    icon: Icons.backspace_outlined,
                    onPressed:
                        isBusy || pinLength == 0 ? null : onBackspacePressed,
                    color: pinLength == 0
                        ? colorScheme.onSurfaceVariant.withValues(alpha: 0.4)
                        : null,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRow(List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: digits
          .map(
            (digit) => _DigitKey(
              digit: digit,
              subLabel: appleStyle ? _subLetters[digit] : null,
              appleStyle: appleStyle,
              onPressed: isBusy ? null : () => onDigitPressed(digit),
            ),
          )
          .toList(),
    );
  }
}

class _DigitKey extends StatelessWidget {
  const _DigitKey({
    required this.digit,
    required this.onPressed,
    this.subLabel,
    this.appleStyle = true,
  });

  final String digit;
  final String? subLabel;
  final VoidCallback? onPressed;
  final bool appleStyle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final fillColor = isDark
        ? Colors.white.withValues(alpha: 0.11)
        : const Color(0xFFE5E5EA).withValues(alpha: 0.9);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.black.withValues(alpha: 0.06);

    return SizedBox(
      width: 68,
      height: 68,
      child: Material(
        color: fillColor,
        shape: CircleBorder(
          side: BorderSide(color: borderColor, width: 0.7),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          splashColor: (isDark ? Colors.white : Colors.black)
              .withValues(alpha: 0.14),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  digit,
                  style: TextStyle(
                    fontSize: 25,
                    height: 1.05,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white : Colors.black,
                    fontFeatures: AppleColors.tabularNums,
                  ),
                ),
                if (appleStyle && subLabel != null) ...[
                  const SizedBox(height: 1),
                  Text(
                    subLabel!,
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.55)
                          : Colors.black.withValues(alpha: 0.45),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionKey extends StatelessWidget {
  const _ActionKey({
    this.icon,
    this.onPressed,
    this.tooltip,
    this.color,
  });

  final IconData? icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (icon == null) {
      return const SizedBox(width: 68, height: 68);
    }

    return SizedBox(
      width: 68,
      height: 68,
      child: IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        icon: Icon(icon, size: 25, color: color),
      ),
    );
  }
}
