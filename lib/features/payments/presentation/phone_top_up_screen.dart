import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/core/widgets/apple_ui.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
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

class _ComboPlan {
  const _ComboPlan({
    required this.title,
    required this.dataLabel,
    required this.usdAmount,
    required this.validityDays,
    required this.smsMins,
    required this.accentColor,
  });

  final String title;
  final String dataLabel;
  final String usdAmount;
  final int validityDays;
  final String smsMins;
  final Color accentColor;
}

class _DataPackPlan {
  const _DataPackPlan({
    required this.title,
    required this.dataLabel,
    required this.usdAmount,
    required this.validityDays,
    required this.accentColor,
  });

  final String title;
  final String dataLabel;
  final String usdAmount;
  final int validityDays;
  final Color accentColor;
}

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
  bool _operatorLockedManually = false;
  bool _isPinCardMode = false;
  bool _showComboPlans = false;
  bool _showDataPacks = true;
  bool _saveFavorite = false;
  bool _scheduleRecurring = false;
  String? _selectedPresetAmount;
  String? _selectedPlanTitle;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _phoneController.dispose();
    _customAmountController.dispose();
    super.dispose();
  }

  List<({String amount, int days})> _getPresets(CurrencyCode currency) {
    if (currency == CurrencyCode.usd) {
      return const [
        (amount: '1.00', days: 7),
        (amount: '2.00', days: 15),
        (amount: '3.25', days: 15),
        (amount: '5.00', days: 30),
        (amount: '10.00', days: 30),
        (amount: '20.00', days: 60),
      ];
    }
    return const [
      (amount: '4000.00', days: 7),
      (amount: '8000.00', days: 15),
      (amount: '20000.00', days: 30),
      (amount: '40000.00', days: 30),
      (amount: '80000.00', days: 60),
      (amount: '200000.00', days: 90),
    ];
  }

  List<_ComboPlan> _getComboPlans(Biller op) {
    final opPrefix = op.name.split(' ').first;
    return [
      _ComboPlan(
        title: '$opPrefix 5G Data 1.5',
        dataLabel: '20GB',
        usdAmount: '1.50',
        validityDays: 7,
        smsMins: '100+',
        accentColor: AppleColors.orange,
      ),
      _ComboPlan(
        title: '$opPrefix 5G Data 2',
        dataLabel: '30GB',
        usdAmount: '2.00',
        validityDays: 7,
        smsMins: '100+',
        accentColor: AppleColors.green,
      ),
      _ComboPlan(
        title: '$opPrefix 5G Data 6',
        dataLabel: '90GB',
        usdAmount: '6.00',
        validityDays: 30,
        smsMins: '300+',
        accentColor: AppleColors.red,
      ),
      _ComboPlan(
        title: '$opPrefix 5G Data 10',
        dataLabel: '150GB',
        usdAmount: '10.00',
        validityDays: 30,
        smsMins: '500+',
        accentColor: AppleColors.purple,
      ),
      _ComboPlan(
        title: '$opPrefix 5G Data 15',
        dataLabel: '250GB',
        usdAmount: '15.00',
        validityDays: 30,
        smsMins: '750+',
        accentColor: AppleColors.blue,
      ),
    ];
  }

  List<_DataPackPlan> _getDataPacks() {
    return const [
      _DataPackPlan(
        title: 'Data Pack 1',
        dataLabel: '7GB',
        usdAmount: '1.00',
        validityDays: 7,
        accentColor: AppleColors.green,
      ),
      _DataPackPlan(
        title: 'Data Pack 1.5',
        dataLabel: '12GB',
        usdAmount: '1.50',
        validityDays: 7,
        accentColor: AppleColors.orange,
      ),
      _DataPackPlan(
        title: 'Data Pack 6',
        dataLabel: '50GB',
        usdAmount: '6.00',
        validityDays: 30,
        accentColor: AppleColors.blue,
      ),
    ];
  }

  String _formatPlanMoney(String usdStr, CurrencyCode currency) {
    if (currency == CurrencyCode.usd) {
      return '\$${usdStr.endsWith('.00') ? usdStr.substring(0, usdStr.length - 3) : usdStr}';
    }
    final khrVal = (double.tryParse(usdStr) ?? 1) * 4000;
    return '${khrVal.toStringAsFixed(0)} ៛';
  }

  String _planAmountForCurrency(String usdStr, CurrencyCode currency) {
    if (currency == CurrencyCode.usd) return usdStr;
    final khrVal = (double.tryParse(usdStr) ?? 1) * 4000;
    return '${khrVal.toStringAsFixed(0)}.00';
  }

  void _maybeAutoDetectOperator(String phone) {
    if (_operatorLockedManually) return;
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 3) return;
    final prefix3 = digits.substring(0, 3);
    const smartPrefixes = {
      '010',
      '015',
      '016',
      '069',
      '070',
      '081',
      '086',
      '087',
      '093',
      '096',
      '098',
    };
    const cellcardPrefixes = {
      '011',
      '012',
      '014',
      '017',
      '061',
      '076',
      '077',
      '078',
      '079',
      '085',
      '089',
      '092',
      '095',
      '099',
    };
    const metfonePrefixes = {
      '031',
      '060',
      '066',
      '067',
      '068',
      '071',
      '088',
      '090',
      '097',
    };

    String? matchedId;
    if (smartPrefixes.contains(prefix3)) {
      matchedId = 'smart';
    } else if (cellcardPrefixes.contains(prefix3)) {
      matchedId = 'cellcard';
    } else if (metfonePrefixes.contains(prefix3)) {
      matchedId = 'metfone';
    }
    if (matchedId != null && matchedId != _selectedOperator.id) {
      final found = Biller.mobileOperators
          .where((op) => op.id == matchedId)
          .firstOrNull;
      if (found != null) {
        setState(() => _selectedOperator = found);
      }
    }
  }

  Money? _getSelectedMoney(CurrencyCode currency) {
    if (_selectedPresetAmount != null) {
      try {
        return Money.parse(_selectedPresetAmount!, currency);
      } catch (_) {}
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

  Future<void> _showAccountPicker(
    BuildContext context,
    List<BankAccount> accounts,
    BankAccount selected,
    bool isKm,
  ) async {
    if (accounts.length <= 1) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: isDark ? AppleColors.groupedSurfaceDark : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.black26,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                isKm ? 'ជ្រើសរើសគណនីបង់ប្រាក់' : 'Select Source Account',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : Colors.black,
                ),
              ),
              const SizedBox(height: 10),
              for (final acc in accounts)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  selected: acc.id == selected.id,
                  selectedTileColor: AppleColors.blue.withValues(alpha: 0.14),
                  leading: AppleIconBadge(
                    icon: Icons.account_balance_wallet_rounded,
                    color: acc.id == selected.id
                        ? AppleColors.blue
                        : AppleColors.indigo,
                    size: 36,
                  ),
                  title: Text(
                    acc.formattedAccountNo,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    acc.displayName,
                    style: TextStyle(
                      color: AppleColors.secondaryText(ctx),
                      fontSize: 12,
                    ),
                  ),
                  trailing: Text(
                    acc.balance.format(),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontFeatures: AppleColors.tabularNums,
                    ),
                  ),
                  onTap: () {
                    ref.read(selectedAccountIdProvider.notifier).select(acc.id);
                    setState(() {
                      _selectedPresetAmount = null;
                      _selectedPlanTitle = null;
                      _customAmountController.clear();
                    });
                    Navigator.of(ctx).pop();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showInfoDialog(BuildContext context, bool isKm) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isKm ? 'ព័ត៌មានបញ្ចូលលុយទូរស័ព្ទ' : 'Mobile Top-Up Info'),
        content: Text(
          isKm
              ? 'អ្នកអាចបញ្ចូលទឹកប្រាក់គណនីគោល ឬជ្រើសរើសគម្រោងទិន្នន័យ (Smart / Cellcard / Metfone) ដោយឥតគិតថ្លៃសេវា។'
              : 'Top up your main balance directly or pick a data pack for Smart, Cellcard, or Metfone with zero fee.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(isKm ? 'យល់ព្រម' : 'Got it'),
          ),
        ],
      ),
    );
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
    final isDark = theme.brightness == Brightness.dark;
    final locale = ref.watch(localeProvider).languageCode;
    final isKm = locale == 'km';
    final accounts = ref.watch(accountsProvider).asData?.value ?? [];
    final selectedAccount = ref.watch(selectedAccountProvider) ??
        (accounts.isNotEmpty ? accounts.first : null);
    final currency = selectedAccount?.currency ?? CurrencyCode.usd;
    final presets = _getPresets(currency);
    final comboPlans = _getComboPlans(_selectedOperator);
    final dataPacks = _getDataPacks();

    final primaryTextColor = isDark ? Colors.white : Colors.black;
    final secondaryTextColor = AppleColors.secondaryText(context);

    return Scaffold(
      backgroundColor: AppleColors.scaffoldBg(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        titleSpacing: 4,
        title: Text(
          l10n.phoneTopUpTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
          ),
        ),
        actions: [
          IconButton(
            tooltip: isKm ? 'ព័ត៌មាន' : 'Info',
            icon: Icon(
              Icons.info_outline_rounded,
              size: 20,
              color: secondaryTextColor,
            ),
            onPressed: () => _showInfoDialog(context, isKm),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: selectedAccount == null
            ? const Center(child: CircularProgressIndicator.adaptive())
            : Column(
                children: [
                  Expanded(
                    child: Form(
                      key: _formKey,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Operator Hero Card (same frosted Apple aesthetic as rest of app)
                            AppleGroupedCard(
                              blur: isDark,
                              borderRadius: 22,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 16,
                              ),
                              child: Column(
                                children: [
                                  Container(
                                    width: 56,
                                    height: 56,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: _selectedOperator.accentColor
                                          .withValues(alpha: 0.18),
                                      border: Border.all(
                                        color: _selectedOperator.accentColor
                                            .withValues(alpha: 0.45),
                                        width: 1.2,
                                      ),
                                    ),
                                    child: Center(
                                      child: Icon(
                                        _selectedOperator.icon,
                                        color: _selectedOperator.accentColor,
                                        size: 26,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    _selectedOperator.nameEn.isNotEmpty
                                        ? _selectedOperator.nameEn
                                        : _selectedOperator.name,
                                    style: TextStyle(
                                      color: primaryTextColor,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      for (final op
                                          in Biller.mobileOperators) ...[
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                          ),
                                          child: _OperatorHeroPill(
                                            biller: op,
                                            isSelected:
                                                _selectedOperator.id == op.id,
                                            onTap: () {
                                              setState(() {
                                                _selectedOperator = op;
                                                _operatorLockedManually = true;
                                                _selectedPlanTitle = null;
                                              });
                                            },
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Mode Switcher (Apple Segmented Control matching Settings)
                            AppleSegmentedControl<bool>(
                              options: [
                                (
                                  value: false,
                                  label: isKm ? 'ស្វ័យប្រវត្តិ' : 'Pinless Auto',
                                ),
                                (
                                  value: true,
                                  label: isKm ? 'ទិញកាត' : 'Buy PIN Card',
                                ),
                              ],
                              selected: _isPinCardMode,
                              onSelected: (v) =>
                                  setState(() => _isPinCardMode = v),
                            ),
                            const SizedBox(height: 14),

                            if (_errorMessage != null) ...[
                              AppleGroupedCard(
                                blur: isDark,
                                borderRadius: 16,
                                color: AppleColors.red.withValues(alpha: 0.14),
                                borderColor:
                                    AppleColors.red.withValues(alpha: 0.35),
                                padding: const EdgeInsets.all(12),
                                child: Text(
                                  _errorMessage!,
                                  style: const TextStyle(
                                    color: AppleColors.red,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],

                            // Grouped Account + Phone Number Card
                            AppleGroupedCard(
                              blur: isDark,
                              borderRadius: 18,
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => _showAccountPicker(
                                      context,
                                      accounts,
                                      selectedAccount,
                                      isKm,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 4,
                                      ),
                                      child: Row(
                                        children: [
                                          const AppleIconBadge(
                                            icon: Icons
                                                .account_balance_wallet_rounded,
                                            color: AppleColors.blue,
                                            size: 32,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  l10n.receiptFromAccountLabel,
                                                  style: TextStyle(
                                                    color: secondaryTextColor,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                                const SizedBox(height: 1),
                                                Text(
                                                  selectedAccount.displayName,
                                                  style: TextStyle(
                                                    color: primaryTextColor,
                                                    fontSize: 14.5,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            children: [
                                              Text(
                                                selectedAccount
                                                    .formattedAccountNo,
                                                style: TextStyle(
                                                  color: secondaryTextColor,
                                                  fontSize: 11.5,
                                                  fontFeatures:
                                                      AppleColors.tabularNums,
                                                ),
                                              ),
                                              Text(
                                                selectedAccount.balance
                                                    .format(),
                                                style: TextStyle(
                                                  color: isDark
                                                      ? AppleColors.teal
                                                      : AppleColors.blue,
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                  fontFeatures:
                                                      AppleColors.tabularNums,
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (accounts.length > 1) ...[
                                            const SizedBox(width: 4),
                                            Icon(
                                              Icons.keyboard_arrow_down_rounded,
                                              color: secondaryTextColor,
                                              size: 20,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 10),
                                    child: AppleHairlineDivider(),
                                  ),

                                  // Phone Number Input (1st TextFormField!)
                                  TextFormField(
                                    controller: _phoneController,
                                    keyboardType: TextInputType.phone,
                                    textInputAction: TextInputAction.done,
                                    style: TextStyle(
                                      color: primaryTextColor,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w500,
                                      fontFeatures: AppleColors.tabularNums,
                                    ),
                                    onChanged: _maybeAutoDetectOperator,
                                    decoration: InputDecoration(
                                      labelText: l10n.phoneNumberLabel,
                                      hintText: '016 220 913',
                                      prefixIcon: Icon(
                                        Icons.phone_iphone_rounded,
                                        size: 20,
                                        color: secondaryTextColor,
                                      ),
                                      suffixIcon: IconButton(
                                        tooltip: isKm
                                            ? 'ទូរស័ព្ទរហ័ស'
                                            : 'My phone number',
                                        icon: const Icon(
                                          Icons.contact_phone_outlined,
                                          color: AppleColors.blue,
                                          size: 20,
                                        ),
                                        onPressed: () {
                                          final myPhone = ref
                                              .read(authControllerProvider)
                                              .asData
                                              ?.value
                                              .profile
                                              ?.phone;
                                          final clean = (myPhone != null &&
                                                  myPhone.trim().length >= 8)
                                              ? myPhone.trim()
                                              : '016 220 913';
                                          _phoneController.text = clean;
                                          _maybeAutoDetectOperator(clean);
                                        },
                                      ),
                                    ),
                                    validator: (val) {
                                      if (val == null ||
                                          val.trim().length < 8) {
                                        return l10n.validationPhone;
                                      }
                                      return null;
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Main Balance Amount Section
                            AppleSectionHeader(
                              isKm
                                  ? 'សម្រាប់ទឹកប្រាក់ក្នុងគណនីគោល'
                                  : l10n.selectAmountLabel,
                              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                            ),
                            AppleGroupedCard(
                              blur: isDark,
                              borderRadius: 18,
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Amount Input Box (2nd TextFormField)
                                  TextFormField(
                                    controller: _customAmountController,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                    style: TextStyle(
                                      color: primaryTextColor,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      fontFeatures: AppleColors.tabularNums,
                                    ),
                                    onChanged: (_) {
                                      if (_selectedPresetAmount != null ||
                                          _selectedPlanTitle != null) {
                                        setState(() {
                                          _selectedPresetAmount = null;
                                          _selectedPlanTitle = null;
                                        });
                                      }
                                    },
                                    decoration: InputDecoration(
                                      hintText: isKm
                                          ? (currency == CurrencyCode.usd
                                              ? r'បញ្ចូលចំនួនទឹកប្រាក់ ($1 - $50)'
                                              : 'បញ្ចូលចំនួនទឹកប្រាក់ (៛)')
                                          : '${l10n.amountLabel} (${currency.symbol})',
                                      suffixIcon: Padding(
                                        padding:
                                            const EdgeInsets.only(right: 12),
                                        child: Align(
                                          alignment: Alignment.centerRight,
                                          widthFactor: 1,
                                          child: Text(
                                            currency.symbol,
                                            style: TextStyle(
                                              color: secondaryTextColor,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),

                                  // Preset Amount Grid
                                  GridView.count(
                                    shrinkWrap: true,
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    crossAxisCount: 3,
                                    childAspectRatio: 2.0,
                                    mainAxisSpacing: 8,
                                    crossAxisSpacing: 8,
                                    children: [
                                      for (final p in presets)
                                        _ApplePresetAmountCard(
                                          amountStr: p.amount,
                                          days: p.days,
                                          currency: currency,
                                          isKm: isKm,
                                          isSelected:
                                              _selectedPresetAmount == p.amount &&
                                                  _selectedPlanTitle == null,
                                          onTap: () {
                                            setState(() {
                                              _selectedPresetAmount = p.amount;
                                              _selectedPlanTitle = null;
                                              _customAmountController.clear();
                                            });
                                          },
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Center(
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(999),
                                      onTap: () => setState(
                                        () =>
                                            _showComboPlans = !_showComboPlans,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? Colors.white
                                                  .withValues(alpha: 0.08)
                                              : Colors.black
                                                  .withValues(alpha: 0.05),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              isKm
                                                  ? 'គម្រោង 5G & អ៊ីនធឺណិត'
                                                  : '5G & Combo Plans',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w500,
                                                color: primaryTextColor,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            Icon(
                                              _showComboPlans
                                                  ? Icons
                                                      .keyboard_arrow_up_rounded
                                                  : Icons
                                                      .keyboard_arrow_down_rounded,
                                              size: 18,
                                              color: AppleColors.blue,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (_showComboPlans) ...[
                                    const SizedBox(height: 12),
                                    GridView.builder(
                                      shrinkWrap: true,
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      gridDelegate:
                                          const SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: 3,
                                        childAspectRatio: 0.82,
                                        mainAxisSpacing: 8,
                                        crossAxisSpacing: 8,
                                      ),
                                      itemCount: comboPlans.length,
                                      itemBuilder: (_, idx) {
                                        final plan = comboPlans[idx];
                                        return _ComboPlanCard(
                                          plan: plan,
                                          priceLabel: _formatPlanMoney(
                                            plan.usdAmount,
                                            currency,
                                          ),
                                          isSelected:
                                              _selectedPlanTitle == plan.title,
                                          onTap: () {
                                            setState(() {
                                              _selectedPlanTitle = plan.title;
                                              _selectedPresetAmount =
                                                  _planAmountForCurrency(
                                                plan.usdAmount,
                                                currency,
                                              );
                                              _customAmountController.text =
                                                  _selectedPresetAmount!;
                                            });
                                          },
                                        );
                                      },
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Internet Data Add-on Packs
                            InkWell(
                              onTap: () => setState(
                                () => _showDataPacks = !_showDataPacks,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 4,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        isKm
                                            ? 'សម្រាប់ភ្ជាប់អ៊ីនធឺណិតបន្ថែម'
                                            : 'Internet Data Add-on Packs',
                                        style: TextStyle(
                                          color: secondaryTextColor,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      isKm ? 'មិនបូកបញ្ចូលការខល' : 'Data only',
                                      style: TextStyle(
                                        color: secondaryTextColor,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      _showDataPacks
                                          ? Icons.keyboard_arrow_up_rounded
                                          : Icons.keyboard_arrow_down_rounded,
                                      size: 18,
                                      color: secondaryTextColor,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_showDataPacks) ...[
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  for (var i = 0; i < dataPacks.length; i++) ...[
                                    if (i > 0) const SizedBox(width: 8),
                                    Expanded(
                                      child: _DataPackCard(
                                        pack: dataPacks[i],
                                        priceLabel: _formatPlanMoney(
                                          dataPacks[i].usdAmount,
                                          currency,
                                        ),
                                        isSelected: _selectedPlanTitle ==
                                            dataPacks[i].title,
                                        onTap: () {
                                          final pack = dataPacks[i];
                                          setState(() {
                                            _selectedPlanTitle = pack.title;
                                            _selectedPresetAmount =
                                                _planAmountForCurrency(
                                              pack.usdAmount,
                                              currency,
                                            );
                                            _customAmountController.text =
                                                _selectedPresetAmount!;
                                          });
                                        },
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                            const SizedBox(height: 16),

                            // Options Group
                            AppleGroupedCard(
                              blur: isDark,
                              borderRadius: 18,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          isKm
                                              ? 'រក្សាទុកប្រតិបត្តិការក្នុងកំណត់ត្រា'
                                              : 'Save to favorites',
                                          style: TextStyle(
                                            color: primaryTextColor,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      Switch.adaptive(
                                        value: _saveFavorite,
                                        activeTrackColor: AppleColors.green,
                                        onChanged: (v) =>
                                            setState(() => _saveFavorite = v),
                                      ),
                                    ],
                                  ),
                                  const AppleHairlineDivider(),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          isKm
                                              ? 'កាលវិភាគបញ្ចូលលុយទូរស័ព្ទ'
                                              : 'Schedule auto top-up',
                                          style: TextStyle(
                                            color: primaryTextColor,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                      Switch.adaptive(
                                        value: _scheduleRecurring,
                                        activeTrackColor: AppleColors.green,
                                        onChanged: (v) => setState(
                                          () => _scheduleRecurring = v,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Pinned Apple Pill Confirm Bar matching all other screens
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      8,
                      16,
                      14 + MediaQuery.paddingOf(context).bottom,
                    ),
                    child: FilledButton(
                      onPressed: _isSubmitting
                          ? null
                          : () => _handleTopUp(selectedAccount),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        shape: const StadiumBorder(),
                        backgroundColor: isDark ? Colors.white : Colors.black,
                        foregroundColor: isDark ? Colors.black : Colors.white,
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator.adaptive(
                                strokeWidth: 2.2,
                              ),
                            )
                          : Text(
                              l10n.topUpButton,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _OperatorHeroPill extends StatelessWidget {
  const _OperatorHeroPill({
    required this.biller,
    required this.isSelected,
    required this.onTap,
  });

  final Biller biller;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final shortName = biller.name.split(' ').first;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected
              ? biller.accentColor
              : (isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.05)),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: isSelected
                ? biller.accentColor
                : AppleColors.hairline(context),
            width: 0.7,
          ),
        ),
        child: Text(
          shortName,
          style: TextStyle(
            color: isSelected
                ? Colors.white
                : AppleColors.secondaryText(context),
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _ApplePresetAmountCard extends StatelessWidget {
  const _ApplePresetAmountCard({
    required this.amountStr,
    required this.days,
    required this.currency,
    required this.isKm,
    required this.isSelected,
    required this.onTap,
  });

  final String amountStr;
  final int days;
  final CurrencyCode currency;
  final bool isKm;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final money = Money.parse(amountStr, currency);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? AppleColors.blue.withValues(alpha: 0.16)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : AppleColors.groupedBackgroundLight),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected
                ? AppleColors.blue
                : AppleColors.hairline(context),
            width: isSelected ? 1.2 : 0.7,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected
                    ? AppleColors.blue.withValues(alpha: 0.22)
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.06)),
              ),
              child: Center(
                child: Text(
                  currency.symbol,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: isSelected
                        ? AppleColors.blue
                        : AppleColors.secondaryText(context),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      money.format(),
                      maxLines: 1,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: AppleColors.tabularNums,
                      ),
                    ),
                  ),
                  Text(
                    isKm ? '$days ថ្ងៃ' : '$days days',
                    style: TextStyle(
                      color: AppleColors.secondaryText(context),
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ComboPlanCard extends StatelessWidget {
  const _ComboPlanCard({
    required this.plan,
    required this.priceLabel,
    required this.isSelected,
    required this.onTap,
  });

  final _ComboPlan plan;
  final String priceLabel;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          color: isSelected
              ? plan.accentColor.withValues(alpha: 0.14)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : AppleColors.groupedBackgroundLight),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? plan.accentColor : AppleColors.hairline(context),
            width: isSelected ? 1.3 : 0.7,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              color: plan.accentColor.withValues(alpha: 0.85),
              child: Text(
                plan.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      plan.dataLabel,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$priceLabel / ${plan.validityDays}d',
                      style: TextStyle(
                        color: AppleColors.secondaryText(context),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.sms_rounded,
                          size: 12,
                          color: plan.accentColor,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          plan.smsMins,
                          style: TextStyle(
                            fontSize: 9.5,
                            color: AppleColors.secondaryText(context),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DataPackCard extends StatelessWidget {
  const _DataPackCard({
    required this.pack,
    required this.priceLabel,
    required this.isSelected,
    required this.onTap,
  });

  final _DataPackPlan pack;
  final String priceLabel;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AppleGroupedCard(
        blur: isDark,
        borderRadius: 14,
        color: isSelected
            ? pack.accentColor.withValues(alpha: 0.14)
            : AppleColors.cardSurface(context),
        borderColor: isSelected ? pack.accentColor : null,
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
              color: pack.accentColor.withValues(alpha: 0.85),
              child: Text(
                pack.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              child: Column(
                children: [
                  Text(
                    pack.dataLabel,
                    style: TextStyle(
                      color: isDark ? Colors.white : Colors.black,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    priceLabel,
                    style: TextStyle(
                      color: isDark ? Colors.white : Colors.black,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      fontFeatures: AppleColors.tabularNums,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Validity: ${pack.validityDays.toString().padLeft(2, '0')} Days',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppleColors.secondaryText(context),
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
