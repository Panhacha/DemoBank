import 'package:flutter/material.dart';

/// Clean 6-digit PIN dot indicator and numeric keypad used for PIN creation,
/// PIN change, and app unlock screens.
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(maxLength, (index) {
            final filled = index < pinLength;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              margin: const EdgeInsets.symmetric(horizontal: 8),
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: filled ? colorScheme.primary : Colors.transparent,
                border: Border.all(
                  color: errorText != null
                      ? colorScheme.error
                      : (filled
                          ? colorScheme.primary
                          : colorScheme.outlineVariant),
                  width: 2,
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
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                )
              : errorText != null
                  ? Text(
                      errorText!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.error,
                        fontWeight: FontWeight.w500,
                      ),
                    )
                  : const SizedBox.shrink(),
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: Column(
            children: [
              _buildRow(['1', '2', '3']),
              const SizedBox(height: 10),
              _buildRow(['4', '5', '6']),
              const SizedBox(height: 10),
              _buildRow(['7', '8', '9']),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _ActionKey(
                    icon: showBiometricButton ? Icons.fingerprint : null,
                    tooltip: biometricTooltip,
                    onPressed: showBiometricButton && !isBusy
                        ? onBiometricPressed
                        : null,
                  ),
                  _DigitKey(
                    digit: '0',
                    onPressed: isBusy ? null : () => onDigitPressed('0'),
                  ),
                  _ActionKey(
                    icon: Icons.backspace_outlined,
                    onPressed:
                        isBusy || pinLength == 0 ? null : onBackspacePressed,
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
  });

  final String digit;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SizedBox(
      width: 64,
      height: 64,
      child: Material(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        shape: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
        ).isUniform
            ? CircleBorder(
                side: BorderSide(
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              )
            : const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Center(
            child: Text(
              digit,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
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
  });

  final IconData? icon;
  final VoidCallback? onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    if (icon == null) {
      return const SizedBox(width: 64, height: 64);
    }

    return SizedBox(
      width: 64,
      height: 64,
      child: IconButton(
        onPressed: onPressed,
        tooltip: tooltip,
        icon: Icon(icon, size: 28),
      ),
    );
  }
}

