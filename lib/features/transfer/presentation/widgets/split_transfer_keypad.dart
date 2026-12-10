import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:flutter/material.dart';

/// Appends or deletes a digit/decimal on [controller] cleanly while enforcing
/// currency decimal precision rules (no decimals for KHR).
void applySplitKeypadInput({
  required TextEditingController controller,
  required String key,
  required CurrencyCode currency,
}) {
  final isKhr = currency == CurrencyCode.khr;
  final current = controller.text;
  var next = current;

  if (key == 'BACKSPACE') {
    if (current.isNotEmpty) {
      next = current.substring(0, current.length - 1);
    }
  } else if (key == '.') {
    if (isKhr || current.contains('.')) return;
    next = current.isEmpty ? '0.' : '$current.';
  } else {
    if (current == '0') {
      next = key;
    } else if (current.contains('.')) {
      final decimals = current.split('.').last;
      if (decimals.length >= 2) return;
      next = '$current$key';
    } else {
      if (current.length >= 10) return;
      next = '$current$key';
    }
  }

  controller.value = TextEditingValue(
    text: next,
    selection: TextSelection.collapsed(offset: next.length),
  );
}

/// Computes uppercase 1-2 character initials for a recipient or merchant name.
String formatRecipientInitials(String? ownerName) {
  final name = ownerName?.trim() ?? '';
  if (name.isEmpty) return '';
  final parts =
      name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.length >= 2) {
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }
  return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
}

/// Shared 4x3 numeric keypad rendered on the split white transfer/payment sheet.
class SplitNumericKeypad extends StatelessWidget {
  const SplitNumericKeypad({
    super.key,
    required this.currency,
    required this.onKeyPressed,
  });

  final CurrencyCode currency;
  final ValueChanged<String> onKeyPressed;

  Widget _buildTile({
    required String label,
    IconData? icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 62,
          child: Center(
            child: icon != null
                ? Icon(icon, size: 22, color: const Color(0xFF1E293B))
                : Text(
                    label,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF1E293B),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildRow(List<Widget> children, {bool showBottomBorder = true}) {
    const borderSide = BorderSide(color: Color(0xFFE5E7EB), width: 0.7);
    return Container(
      decoration: BoxDecoration(
        border: showBottomBorder ? const Border(bottom: borderSide) : null,
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(child: children[0]),
            Container(width: 0.7, color: const Color(0xFFE5E7EB)),
            Expanded(child: children[1]),
            Container(width: 0.7, color: const Color(0xFFE5E7EB)),
            Expanded(child: children[2]),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isKhr = currency == CurrencyCode.khr;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildRow([
          _buildTile(label: '1', onTap: () => onKeyPressed('1')),
          _buildTile(label: '2', onTap: () => onKeyPressed('2')),
          _buildTile(label: '3', onTap: () => onKeyPressed('3')),
        ]),
        _buildRow([
          _buildTile(label: '4', onTap: () => onKeyPressed('4')),
          _buildTile(label: '5', onTap: () => onKeyPressed('5')),
          _buildTile(label: '6', onTap: () => onKeyPressed('6')),
        ]),
        _buildRow([
          _buildTile(label: '7', onTap: () => onKeyPressed('7')),
          _buildTile(label: '8', onTap: () => onKeyPressed('8')),
          _buildTile(label: '9', onTap: () => onKeyPressed('9')),
        ]),
        _buildRow([
          Opacity(
            opacity: isKhr ? 0.35 : 1.0,
            child: _buildTile(label: '.', onTap: () => onKeyPressed('.')),
          ),
          _buildTile(label: '0', onTap: () => onKeyPressed('0')),
          _buildTile(
            label: '⌫',
            icon: Icons.backspace_outlined,
            onTap: () => onKeyPressed('BACKSPACE'),
          ),
        ], showBottomBorder: false),
      ],
    );
  }
}

/// Shared modal bottom sheet allowing users to switch the source wallet account.
Future<void> showSplitSourceAccountPicker({
  required BuildContext context,
  required List<BankAccount> accounts,
  required BankAccount selectedAccount,
  required String locale,
  required bool isKm,
  required ValueChanged<BankAccount> onSelected,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D5DB),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isKm ? 'ជ្រើសរើសគណនីទូទាត់' : 'Select Source Account',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF111827),
                ),
              ),
              const SizedBox(height: 12),
              for (final account in accounts)
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    onSelected(account);
                    Navigator.of(sheetCtx).pop();
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: account.id == selectedAccount.id
                          ? const Color(0xFF281D11).withValues(alpha: 0.08)
                          : const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: account.id == selectedAccount.id
                            ? const Color(0xFF281D11)
                            : const Color(0xFFE5E7EB),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: account.currency == CurrencyCode.usd
                                ? const Color(0xFF0284C7)
                                    .withValues(alpha: 0.14)
                                : const Color(0xFF059669)
                                    .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            account.currency.code,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: account.currency == CurrencyCode.usd
                                  ? const Color(0xFF0284C7)
                                  : const Color(0xFF059669),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                account.balance.format(locale: locale),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF111827),
                                ),
                              ),
                              Text(
                                account.formattedAccountNo,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF6B7280),
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          account.id == selectedAccount.id
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked,
                          color: account.id == selectedAccount.id
                              ? const Color(0xFF281D11)
                              : const Color(0xFF9CA3AF),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

