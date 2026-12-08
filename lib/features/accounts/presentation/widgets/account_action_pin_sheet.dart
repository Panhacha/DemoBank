import 'package:demo_bank_app/features/auth/presentation/widgets/pin_keypad.dart';
import 'package:demo_bank_app/features/dashboard/domain/account_failure.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// Modal bottom sheet prompting for the 6-digit transaction PIN to confirm
/// sensitive Core Banking account management actions (Freeze, Unfreeze, Close).
class AccountActionPinSheet extends StatefulWidget {
  const AccountActionPinSheet({
    super.key,
    required this.title,
    required this.message,
    required this.onConfirmPin,
  });

  final String title;
  final String message;
  final Future<void> Function(String pin) onConfirmPin;

  static Future<bool?> show(
    BuildContext context, {
    required String title,
    required String message,
    required Future<void> Function(String pin) onConfirmPin,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => AccountActionPinSheet(
        title: title,
        message: message,
        onConfirmPin: onConfirmPin,
      ),
    );
  }

  @override
  State<AccountActionPinSheet> createState() => _AccountActionPinSheetState();
}

class _AccountActionPinSheetState extends State<AccountActionPinSheet> {
  String _pin = '';
  bool _isBusy = false;
  String? _errorText;

  Future<void> _submitPin(String pin) async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _errorText = null;
    });

    final l10n = AppLocalizations.of(context);
    try {
      await widget.onConfirmPin(pin);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AccountFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _pin = '';
        _errorText = failure.localizedMessage(l10n);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _pin = '';
        _errorText = e.toString();
      });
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        8,
        24,
        24 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark ? const Color(0xFF1E2026) : colorScheme.primaryContainer,
            ),
            child: Icon(
              Icons.lock_outline_rounded,
              size: 28,
              color: isDark ? Colors.white : colorScheme.primary,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            widget.title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            widget.message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: isDark ? const Color(0xFF9E9EA7) : colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          PinKeypad(
            pinLength: _pin.length,
            onDigitPressed: _onDigitPressed,
            onBackspacePressed: _onBackspacePressed,
            isBusy: _isBusy,
            errorText: _errorText,
          ),
        ],
      ),
    );
  }
}

