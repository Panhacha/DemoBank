import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/history/presentation/history_providers.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/presentation/notifications_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MockTransactionActionSheet extends ConsumerStatefulWidget {
  const MockTransactionActionSheet({
    super.key,
    this.initialMode = MockActionMode.deposit,
  });

  final MockActionMode initialMode;

  static Future<void> show(
    BuildContext context, {
    MockActionMode mode = MockActionMode.deposit,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MockTransactionActionSheet(initialMode: mode),
    );
  }

  @override
  ConsumerState<MockTransactionActionSheet> createState() =>
      _MockTransactionActionSheetState();
}

enum MockActionMode { deposit, transfer }

class _MockTransactionActionSheetState
    extends ConsumerState<MockTransactionActionSheet> {
  late MockActionMode _mode;
  BankAccount? _selectedAccount;
  final _amountController = TextEditingController();
  final _counterpartyNameController = TextEditingController();
  final _counterpartyAccountController = TextEditingController();
  final _noteController = TextEditingController();
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    final accounts = ref.read(accountsProvider).asData?.value ?? [];
    if (accounts.isNotEmpty) {
      _selectedAccount = accounts.firstWhere(
        (a) => a.isPrimary && a.status == AccountStatus.active,
        orElse: () => accounts.first,
      );
    }
    if (_mode == MockActionMode.deposit) {
      _amountController.text = '500.00';
      _noteController.text = 'Demo Funds Deposit';
    } else {
      _amountController.text = '50.00';
      _counterpartyNameController.text = 'Dara Chan';
      _counterpartyAccountController.text = '333222111';
      _noteController.text = 'Lunch reimbursement';
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _counterpartyNameController.dispose();
    _counterpartyAccountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    final targetAccount = _selectedAccount;
    if (targetAccount == null) {
      setState(() => _errorMessage = 'No account selected');
      return;
    }

    final amountDouble = double.tryParse(_amountController.text.trim());
    if (amountDouble == null || amountDouble <= 0) {
      setState(() => _errorMessage = 'Please enter a valid amount > 0');
      return;
    }

    final money = Money.fromMinorUnits(
      BigInt.from((amountDouble * 100).round()),
      targetAccount.currency,
    );

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      if (_mode == MockActionMode.deposit) {
        final tx = await ref.read(historyControllerProvider.notifier).mockDeposit(
              accountId: targetAccount.id,
              amount: money,
              note: _noteController.text.trim(),
            );
        if (!mounted) return;
        final locale = Localizations.localeOf(context).languageCode;
        final isKm = locale == 'km';
        ref.read(notificationsProvider.notifier).addNotification(
              NotificationItem(
                id: 'notif-${tx.id}',
                title: isKm ? 'ដាក់ប្រាក់ជោគជ័យ' : 'Deposit Success',
                body: isKm
                    ? 'អ្នកបានដាក់ប្រាក់ចំនួន ${money.formatBanking(locale: locale)} ចូលគណនី ${targetAccount.formattedAccountNo} ជោគជ័យ។'
                    : 'Deposited ${money.formatBanking(locale: locale)} into account ${targetAccount.formattedAccountNo}.',
                timestamp: tx.createdAt,
                isRead: false,
              ),
            );
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.mockDepositSuccess),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      } else {
        final toAcc = _counterpartyAccountController.text.trim().isNotEmpty
            ? _counterpartyAccountController.text.trim()
            : '333222111';
        final toName = _counterpartyNameController.text.trim().isNotEmpty
            ? _counterpartyNameController.text.trim()
            : 'Dara Chan';
        final tx = await ref.read(historyControllerProvider.notifier).mockTransfer(
              fromAccountId: targetAccount.id,
              toAccount: toAcc,
              amount: money,
              counterpartyName: toName,
              note: _noteController.text.trim(),
            );
        if (!mounted) return;
        final locale = Localizations.localeOf(context).languageCode;
        final isKm = locale == 'km';
        ref.read(notificationsProvider.notifier).addNotification(
              NotificationItem(
                id: 'notif-${tx.id}',
                title: isKm ? 'ផ្ទេរប្រាក់ជោគជ័យ' : 'Transfer Sent',
                body: isKm
                    ? 'អ្នកបានផ្ទេរប្រាក់ ${money.formatBanking(locale: locale)} ទៅកាន់ $toName ($toAcc) ជោគជ័យ។'
                    : 'Transferred ${money.formatBanking(locale: locale)} to $toName ($toAcc).',
                timestamp: tx.createdAt,
                isRead: false,
              ),
            );
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.mockTransferSuccess),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final accounts =
        ref.watch(accountsProvider).asData?.value ?? <BankAccount>[];
    final media = MediaQuery.of(context);
    final availableHeight = (media.size.height - media.viewInsets.bottom - 64)
        .clamp(240.0, media.size.height * 0.85);

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: GlassContainer(
        borderRadius: 28,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: availableHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Mode Selector Pill Tabs
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _TabButton(
                        label: l10n.mockDepositButton,
                        isSelected: _mode == MockActionMode.deposit,
                        icon: Icons.south_west_rounded,
                        onTap: () {
                          setState(() {
                            _mode = MockActionMode.deposit;
                            _errorMessage = null;
                          });
                        },
                      ),
                    ),
                    Expanded(
                      child: _TabButton(
                        label: l10n.mockTransferButton,
                        isSelected: _mode == MockActionMode.transfer,
                        icon: Icons.north_east_rounded,
                        onTap: () {
                          setState(() {
                            _mode = MockActionMode.transfer;
                            _errorMessage = null;
                          });
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Body Fields
              Flexible(
                child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFFEF4444).withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              color: Color(0xFFEF4444),
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: const TextStyle(
                                  color: Color(0xFFFCA5A5),
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Account selector
                    Text(
                      _mode == MockActionMode.deposit
                          ? 'Target Account'
                          : 'Source Account',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.6),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<BankAccount>(
                          value: accounts.any((a) => a.id == _selectedAccount?.id)
                              ? accounts.firstWhere((a) => a.id == _selectedAccount?.id)
                              : (accounts.isNotEmpty ? accounts.first : null),
                          dropdownColor: const Color(0xFF18181B),
                          isExpanded: true,
                          icon: const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: Colors.white70,
                          ),
                          items: accounts.map((acc) {
                            return DropdownMenuItem<BankAccount>(
                              value: acc,
                              child: Row(
                                children: [
                                  Text(
                                    acc.nickname ?? acc.maskedAccountNo,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    acc.balance.formatBanking(),
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.6),
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) setState(() => _selectedAccount = val);
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Amount input
                    Text(
                      _mode == MockActionMode.deposit
                          ? l10n.enterDepositAmount
                          : l10n.enterTransferAmount,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.6),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _amountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: InputDecoration(
                        prefixIcon: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            _selectedAccount?.currency.code ?? 'USD',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        prefixIconConstraints: const BoxConstraints(
                          minWidth: 0,
                          minHeight: 0,
                        ),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.06),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: const BorderSide(color: Colors.white, width: 1.5),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // If Transfer, show Counterparty fields
                    if (_mode == MockActionMode.transfer) ...[
                      Text(
                        l10n.recipientName,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _counterpartyNameController,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'e.g. Dara Chan',
                          hintStyle: TextStyle(
                            color: Colors.white.withValues(alpha: 0.35),
                          ),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.06),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: Colors.white.withValues(alpha: 0.12),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: Colors.white.withValues(alpha: 0.12),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(color: Colors.white, width: 1.5),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      Text(
                        l10n.recipientAccount,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _counterpartyAccountController,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'e.g. 333222111',
                          hintStyle: TextStyle(
                            color: Colors.white.withValues(alpha: 0.35),
                          ),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.06),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: Colors.white.withValues(alpha: 0.12),
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: Colors.white.withValues(alpha: 0.12),
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(color: Colors.white, width: 1.5),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Note field
                    Text(
                      l10n.transactionNoteLabel,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.6),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _noteController,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Optional note',
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.35),
                        ),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.06),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: const BorderSide(color: Colors.white, width: 1.5),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),

            // Submit Button
            FilledButton(
              onPressed: _isSubmitting ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(vertical: 16),
                elevation: 0,
              ),
              child: _isSubmitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : Text(
                      _mode == MockActionMode.deposit
                          ? l10n.mockDepositButton
                          : l10n.mockTransferButton,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        color: Colors.black,
                      ),
                    ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.isSelected,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? Colors.black : Colors.white70,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? Colors.black : Colors.white70,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
