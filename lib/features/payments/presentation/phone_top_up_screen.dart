import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/presentation/notifications_providers.dart';
import 'package:demo_bank_app/features/payments/domain/payment_models.dart';
import 'package:demo_bank_app/features/payments/presentation/payment_providers.dart';
import 'package:demo_bank_app/features/payments/presentation/payment_receipt_screen.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:demo_bank_app/features/transfer/presentation/widgets/pin_confirm_sheet.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PhoneTopUpScreen extends ConsumerStatefulWidget {
  const PhoneTopUpScreen({super.key});

  @override
  ConsumerState<PhoneTopUpScreen> createState() => _PhoneTopUpScreenState();
}

class _PhoneTopUpScreenState extends ConsumerState<PhoneTopUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _customAmountController = TextEditingController();

  Biller _selectedOperator = Biller.mobileOperators.first;
  String? _selectedPresetAmount;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _phoneController.dispose();
    _customAmountController.dispose();
    super.dispose();
  }

  List<String> _getPresets(CurrencyCode currency) {
    if (currency == CurrencyCode.usd) {
      return ['1.00', '2.00', '5.00', '10.00', '20.00', '50.00'];
    } else {
      return ['4000.00', '8000.00', '20000.00', '40000.00', '80000.00', '200000.00'];
    }
  }

  Money? _getSelectedMoney(CurrencyCode currency) {
    if (_selectedPresetAmount != null) {
      return Money.parse(_selectedPresetAmount!, currency);
    }
    final raw = _customAmountController.text.trim();
    if (raw.isNotEmpty) {
      try {
        return Money.parse(raw, currency);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  Future<void> _handleTopUp(BankAccount account) async {
    if (!_formKey.currentState!.validate()) return;
    final l10n = AppLocalizations.of(context);
    final locale = ref.read(localeProvider).languageCode;
    final money = _getSelectedMoney(account.currency);

    if (money == null || money.isZero || money.isNegative) {
      setState(() => _errorMessage = l10n.validationInvalidAmount);
      return;
    }

    if (account.balance.minorUnits < money.minorUnits) {
      setState(() => _errorMessage = l10n.transferErrorInsufficientFunds);
      return;
    }

    setState(() {
      _errorMessage = null;
    });

    final phone = _phoneController.text.trim();
    final formattedAmount = money.format(locale: locale);

    late PaymentReceipt receipt;

    final result = await PinConfirmSheet.show(
      context,
      formattedAmount: formattedAmount,
      onAuthorizePin: (pin) async {
        receipt = await ref.read(paymentRepositoryProvider).executePayment(
              fromAccountId: account.id,
              amount: money,
              type: 'top_up',
              biller: _selectedOperator.name,
              reference: phone,
              pin: pin,
            );
        return receipt.transactionId;
      },
    );

    if (!mounted || result == null) return;

    switch (result) {
      case PinConfirmFailed(:final failure):
        setState(() => _errorMessage = failure.localizedMessage(l10n));
      case PinConfirmAuthorized():
        setState(() => _isSubmitting = true);
        final isKm = locale == 'km';
        final notif = NotificationItem(
          id: 'notif-${receipt.transactionId}',
          title: isKm ? 'បញ្ចូលទឹកប្រាក់ទូរស័ព្ទជោគជ័យ' : 'Mobile Top-Up Success',
          body: isKm
              ? 'អ្នកបានបញ្ចូលលុយ ${money.formatBanking(locale: locale)} ទៅកាន់ ${_selectedOperator.name} ($phone) ជោគជ័យ។'
              : 'You successfully topped up ${money.formatBanking(locale: locale)} to ${_selectedOperator.name} ($phone).',
          timestamp: receipt.timestamp,
          isRead: false,
        );
        ref.read(notificationsProvider.notifier).addNotification(notif);

        await Future.wait([
          ref.read(accountsProvider.notifier).refresh(),
          ref.read(recentTransactionsProvider.notifier).refresh(),
        ]);
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => PaymentReceiptScreen(receipt: receipt),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accounts = ref.watch(accountsProvider).asData?.value ?? [];
    final selectedAccount = ref.watch(selectedAccountProvider) ??
        (accounts.isNotEmpty ? accounts.first : null);

    final currency = selectedAccount?.currency ?? CurrencyCode.usd;
    final presets = _getPresets(currency);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.phoneTopUpTitle),
      ),
      body: SafeArea(
        child: selectedAccount == null
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_errorMessage != null) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: colorScheme.errorContainer,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                _errorMessage!,
                                style: TextStyle(color: colorScheme.onErrorContainer),
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],

                          // Operator Selector
                          Text(
                            l10n.selectOperatorLabel,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              for (final op in Biller.mobileOperators) ...[
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 4),
                                    child: _OperatorCard(
                                      biller: op,
                                      isSelected: _selectedOperator.id == op.id,
                                      onTap: () =>
                                          setState(() => _selectedOperator = op),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 20),

                          // Phone Number Input
                          TextFormField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            textInputAction: TextInputAction.done,
                            decoration: InputDecoration(
                              labelText: l10n.phoneNumberLabel,
                              prefixIcon: const Icon(Icons.phone_iphone_rounded),
                              hintText: '012 345 678',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            validator: (val) {
                              if (val == null || val.trim().length < 8) {
                                return l10n.validationPhone;
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 20),

                          // Amount Preset Grid
                          Text(
                            l10n.selectAmountLabel,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          GridView.count(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            crossAxisCount: 3,
                            childAspectRatio: 2.1,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                            children: [
                              for (final p in presets) ...[
                                _PresetAmountButton(
                                  amountStr: p,
                                  currency: currency,
                                  isSelected: _selectedPresetAmount == p,
                                  onTap: () {
                                    setState(() {
                                      _selectedPresetAmount = p;
                                      _customAmountController.clear();
                                    });
                                  },
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 14),

                          // Custom Amount
                          TextFormField(
                            controller: _customAmountController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: '${l10n.amountLabel} (${currency.symbol})',
                              prefixIcon: const Icon(Icons.attach_money_rounded),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onChanged: (_) {
                              if (_selectedPresetAmount != null) {
                                setState(() => _selectedPresetAmount = null);
                              }
                            },
                          ),
                          const SizedBox(height: 20),

                          // Source Wallet Preview
                          Container(
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF0E1628)
                                  : colorScheme.surfaceContainerHighest
                                      .withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFF38BDF8)
                                        .withValues(alpha: 0.22)
                                    : colorScheme.outlineVariant
                                        .withValues(alpha: 0.4),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF0EA5E9)
                                          .withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      Icons.account_balance_wallet_outlined,
                                      size: 18,
                                      color: isDark
                                          ? const Color(0xFF38BDF8)
                                          : colorScheme.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          l10n.receiptFromAccountLabel,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            color: isDark
                                                ? const Color(0xFF94A3B8)
                                                : colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${selectedAccount.currency.code} Wallet (${selectedAccount.formattedAccountNo})',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    selectedAccount.balance.format(),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                      color: isDark
                                          ? const Color(0xFF38BDF8)
                                          : colorScheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 28),

                          // Top-Up CTA
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: isDark
                                  ? const Color(0xFF0EA5E9)
                                  : theme.colorScheme.primary,
                              foregroundColor: Colors.white,
                              shape: const StadiumBorder(),
                              padding: const EdgeInsets.symmetric(vertical: 16),
                            ),
                            onPressed: _isSubmitting
                                ? null
                                : () => _handleTopUp(selectedAccount),
                            child: _isSubmitting
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : Text(
                                    l10n.topUpButton,
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class _OperatorCard extends StatelessWidget {
  const _OperatorCard({
    required this.biller,
    required this.isSelected,
    required this.onTap,
  });

  final Biller biller;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: isSelected
          ? (isDark
              ? biller.accentColor.withValues(alpha: 0.16)
              : biller.accentColor.withValues(alpha: 0.16))
          : (isDark
              ? const Color(0xFF0E1628)
              : colorScheme.surfaceContainerHighest.withValues(alpha: 0.5)),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? biller.accentColor
                  : (isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : colorScheme.outlineVariant.withValues(alpha: 0.4)),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Column(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: biller.accentColor.withValues(alpha: 0.18),
                child: Icon(
                  biller.icon,
                  size: 20,
                  color: biller.accentColor,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                biller.name.split(' ').first,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected
                      ? (isDark ? Colors.white : biller.accentColor)
                      : colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PresetAmountButton extends StatelessWidget {
  const _PresetAmountButton({
    required this.amountStr,
    required this.currency,
    required this.isSelected,
    required this.onTap,
  });

  final String amountStr;
  final CurrencyCode currency;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final money = Money.parse(amountStr, currency);

    return Material(
      color: isSelected
          ? (isDark ? const Color(0xFF0EA5E9) : colorScheme.primary)
          : (isDark
              ? const Color(0xFF0E1628)
              : colorScheme.surfaceContainerHighest.withValues(alpha: 0.5)),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? (isDark ? const Color(0xFF38BDF8) : colorScheme.primary)
                  : (isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : colorScheme.outlineVariant.withValues(alpha: 0.4)),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Center(
            child: Text(
              money.format(),
              style: TextStyle(
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected
                    ? Colors.white
                    : (isDark ? Colors.white : colorScheme.onSurface),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
