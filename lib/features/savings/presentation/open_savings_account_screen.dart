import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/presentation/notifications_providers.dart';
import 'package:demo_bank_app/features/savings/domain/savings_account_summary.dart';
import 'package:demo_bank_app/features/savings/domain/savings_failure.dart';
import 'package:demo_bank_app/features/savings/domain/savings_interest_calculator.dart';
import 'package:demo_bank_app/features/savings/domain/savings_product.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_providers.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_failure.dart';
import 'package:demo_bank_app/features/transfer/presentation/widgets/pin_confirm_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

enum _OpenSavingsStep { input, review, success }

class OpenSavingsAccountScreen extends ConsumerStatefulWidget {
  const OpenSavingsAccountScreen({super.key});

  @override
  ConsumerState<OpenSavingsAccountScreen> createState() =>
      _OpenSavingsAccountScreenState();
}

class _OpenSavingsAccountScreenState
    extends ConsumerState<OpenSavingsAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _nicknameController = TextEditingController();
  final _uuid = const Uuid();

  _OpenSavingsStep _step = _OpenSavingsStep.input;
  SavingsProduct? _selectedProduct;
  String? _selectedSourceAccountId;
  String? _idempotencyKey;
  String? _errorMessage;
  bool _isSubmitting = false;
  SavingsAccountSummary? _createdAccount;

  @override
  void dispose() {
    _amountController.dispose();
    _nicknameController.dispose();
    super.dispose();
  }

  List<BankAccount> _eligibleSourceAccounts(
    List<BankAccount> allAccounts,
    SavingsProduct? product,
  ) {
    if (product == null) return const [];
    return allAccounts
        .where(
          (a) =>
              a.status == AccountStatus.active &&
              a.currency == product.currency,
        )
        .toList();
  }

  BankAccount? _resolveSourceAccount(List<BankAccount> eligible) {
    if (eligible.isEmpty) return null;
    if (_selectedSourceAccountId != null) {
      for (final a in eligible) {
        if (a.id == _selectedSourceAccountId) return a;
      }
    }
    return eligible.first;
  }

  Money? _parsedAmount(SavingsProduct product) {
    final raw = _amountController.text.trim();
    if (raw.isEmpty) return null;
    try {
      return Money.parse(raw, product.currency);
    } on FormatException {
      return null;
    }
  }

  void _selectProduct(SavingsProduct product) {
    setState(() {
      _selectedProduct = product;
      _selectedSourceAccountId = null;
      _errorMessage = null;
      _amountController.text = product.minOpening.toDecimalString();
    });
  }

  void _goToReview(SavingsProduct product, BankAccount source) {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final amount = _parsedAmount(product);
    if (amount == null) return;

    final isKm = Localizations.localeOf(context).languageCode == 'km';
    if (amount.minorUnits < product.minOpening.minorUnits) {
      setState(() {
        _errorMessage = const SavingsFailure(
          SavingsFailureCode.belowMinOpeningDeposit,
        ).localizedMessage(isKm: isKm);
      });
      return;
    }
    if (amount.minorUnits > source.effectiveAvailableBalance.minorUnits) {
      setState(() {
        _errorMessage = const SavingsFailure(
          SavingsFailureCode.insufficientFunds,
        ).localizedMessage(isKm: isKm);
      });
      return;
    }

    setState(() {
      _errorMessage = null;
      // Generate client idempotency key ONCE when entering the review screen.
      _idempotencyKey = _uuid.v4();
      _step = _OpenSavingsStep.review;
    });
  }

  Future<void> _confirmAndOpen(SavingsProduct product, BankAccount source) async {
    if (_isSubmitting) return;
    final amount = _parsedAmount(product);
    if (amount == null) return;

    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';
    final idempotencyKey = _idempotencyKey ?? _uuid.v4();
    _idempotencyKey = idempotencyKey;

    setState(() => _errorMessage = null);

    SavingsAccountSummary? created;

    final pinResult = await PinConfirmSheet.show(
      context,
      formattedAmount: amount.formatBanking(locale: locale),
      onAuthorizePin: (pin) async {
        try {
          created = await ref
              .read(savingsRepositoryProvider)
              .openSavingsAccount(
                productId: product.id,
                initialDeposit: amount,
                fromAccountId: source.id,
                pin: pin,
                idempotencyKey: idempotencyKey,
                nickname: _nicknameController.text.trim(),
              );
          return created!.account.id;
        } on SavingsFailure catch (e) {
          throw _toTransferFailure(e);
        }
      },
    );

    if (!mounted || pinResult == null) return;

    switch (pinResult) {
      case PinConfirmFailed(:final failure):
        setState(() {
          _errorMessage = failure.details ??
              (isKm ? 'បើកគណនីសន្សំមិនជោគជ័យទេ។' : 'Could not open savings account.');
        });
      case PinConfirmAuthorized():
        setState(() => _isSubmitting = true);
        try {
          if (created != null) {
            ref.read(notificationsProvider.notifier).addNotification(
                  NotificationItem(
                    id: 'notif-sav-${created!.account.id}',
                    title: isKm
                        ? 'បើកគណនីសន្សំជោគជ័យ'
                        : 'Savings Account Opened',
                    body: isKm
                        ? '${product.localizedName(isKm: true)} (${created!.account.formattedAccountNo}) • ${product.aprDisplay} APR'
                        : '${product.localizedName(isKm: false)} (${created!.account.formattedAccountNo}) • ${product.aprDisplay} APR',
                    timestamp: DateTime.now(),
                    isRead: false,
                  ),
                );
          }

          await Future.wait([
            ref.read(accountsProvider.notifier).refresh(),
            ref.read(savingsAccountsProvider.notifier).refresh(),
            ref.read(recentTransactionsProvider.notifier).refresh(),
          ]);

          if (!mounted) return;
          setState(() {
            _createdAccount = created;
            _step = _OpenSavingsStep.success;
          });
        } finally {
          if (mounted) {
            setState(() => _isSubmitting = false);
          }
        }
    }
  }

  TransferFailure _toTransferFailure(SavingsFailure failure) {
    return switch (failure.code) {
      SavingsFailureCode.invalidPin =>
        const TransferFailure(TransferFailureCode.invalidPin),
      SavingsFailureCode.pinLocked =>
        const TransferFailure(TransferFailureCode.pinLocked),
      SavingsFailureCode.pinNotSet =>
        const TransferFailure(TransferFailureCode.pinNotSet),
      SavingsFailureCode.insufficientFunds =>
        const TransferFailure(TransferFailureCode.insufficientFunds),
      SavingsFailureCode.currencyMismatch =>
        const TransferFailure(TransferFailureCode.currencyMismatch),
      SavingsFailureCode.sourceAccountFrozen =>
        const TransferFailure(TransferFailureCode.accountFrozen),
      SavingsFailureCode.network =>
        const TransferFailure(TransferFailureCode.network),
      _ => TransferFailure(
          TransferFailureCode.unknown,
          details: failure.details ?? failure.code.name,
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';

    final productsAsync = ref.watch(savingsProductsProvider);
    final accountsAsync = ref.watch(accountsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          switch (_step) {
            _OpenSavingsStep.input =>
              isKm ? 'បើកគណនីសន្សំថ្មី' : 'Open Savings Account',
            _OpenSavingsStep.review =>
              isKm ? 'ផ្ទៀងផ្ទាត់ការបើកគណនី' : 'Confirm Savings Account',
            _OpenSavingsStep.success =>
              isKm ? 'បើកគណនីសន្សំជោគជ័យ' : 'Savings Opened',
          },
        ),
        leading: _step == _OpenSavingsStep.review
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => setState(() => _step = _OpenSavingsStep.input),
              )
            : null,
      ),
      body: SafeArea(
        child: _step == _OpenSavingsStep.success
            ? _buildSuccessView(context, isKm, locale, isDark)
            : productsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) {
                  final isOffline = err is SavingsFailure &&
                      err.code == SavingsFailureCode.network;
                  final msg = err is SavingsFailure
                      ? err.localizedMessage(isKm: isKm)
                      : (isKm
                          ? 'មិនអាចទាញយកផលិតផលសន្សំបានទេ។'
                          : 'Could not load savings products.');
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isOffline
                                ? Icons.wifi_off_rounded
                                : Icons.error_outline_rounded,
                            size: 48,
                            color: theme.colorScheme.error,
                          ),
                          const SizedBox(height: 12),
                          Text(msg, textAlign: TextAlign.center),
                          const SizedBox(height: 16),
                          FilledButton.tonal(
                            onPressed: () =>
                                ref.invalidate(savingsProductsProvider),
                            child: Text(isKm ? 'ព្យាយាមម្តងទៀត' : 'Retry'),
                          ),
                        ],
                      ),
                    ),
                  );
                },
                data: (products) {
                  if (products.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          isKm
                              ? 'មិនមានផលិតផលសន្សំសកម្មនៅឡើយទេ។'
                              : 'No active savings products available.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }

                  final product = _selectedProduct ?? products.first;
                  if (_selectedProduct == null) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && _selectedProduct == null) {
                        _selectProduct(products.first);
                      }
                    });
                  }

                  final allAccounts = accountsAsync.asData?.value ?? const [];
                  final eligible = _eligibleSourceAccounts(allAccounts, product);
                  final source = _resolveSourceAccount(eligible);

                  if (_step == _OpenSavingsStep.review && source != null) {
                    return _buildReviewView(
                      context: context,
                      product: product,
                      source: source,
                      locale: locale,
                      isKm: isKm,
                      isDark: isDark,
                    );
                  }

                  return _buildInputView(
                    context: context,
                    products: products,
                    selectedProduct: product,
                    eligibleSources: eligible,
                    selectedSource: source,
                    locale: locale,
                    isKm: isKm,
                    isDark: isDark,
                  );
                },
              ),
      ),
    );
  }

  Widget _buildInputView({
    required BuildContext context,
    required List<SavingsProduct> products,
    required SavingsProduct selectedProduct,
    required List<BankAccount> eligibleSources,
    required BankAccount? selectedSource,
    required String locale,
    required bool isKm,
    required bool isDark,
  }) {
    final theme = Theme.of(context);
    final parsed = _parsedAmount(selectedProduct);
    final estMonthly = parsed != null && parsed.minorUnits > BigInt.zero
        ? SavingsInterestCalculator.estimateMonthlyInterest(
            balance: parsed,
            annualRateBp: selectedProduct.annualRateBp,
            minBalance: selectedProduct.minBalance,
          )
        : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              isKm
                  ? '១. ជ្រើសរើសប្រភេទគណនីសន្សំ (អត្រា Demo)'
                  : '1. Choose Savings Product (Demo Rates)',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),

            ...products.map((p) {
              final isSelected = p.id == selectedProduct.id;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: InkWell(
                  onTap: () => _selectProduct(p),
                  borderRadius: BorderRadius.circular(18),
                  child: GlassContainer(
                    borderRadius: 18,
                    borderColor: isSelected
                        ? (isDark ? Colors.white : theme.colorScheme.primary)
                        : null,
                    borderWidth: isSelected ? 1.6 : 1.0,
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                p.localizedName(isKm: isKm),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${p.aprDisplay} APR',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF10B981),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            Text(
                              isKm
                                  ? 'ដាក់ដំបូង ≥ ${p.minOpening.formatBanking(locale: locale)}'
                                  : 'Min open: ${p.minOpening.formatBanking(locale: locale)}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                            Text(
                              isKm
                                  ? 'សមតុល្យអប្បបរមា៖ ${p.minBalance.formatBanking(locale: locale)}'
                                  : 'Min bal: ${p.minBalance.formatBanking(locale: locale)}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                            Text(
                              isKm
                                  ? 'ទូទាត់៖ ${p.interestPayout.localizedLabel(isKm: true)}'
                                  : 'Payout: ${p.interestPayout.localizedLabel(isKm: false)}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),

            const SizedBox(height: 14),
            Text(
              isKm ? '២. គណនីប្រភពសម្រាប់ដាក់ប្រាក់ដំបូង' : '2. Source Account',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),

            if (eligibleSources.isEmpty)
              GlassContainer(
                borderRadius: 14,
                padding: const EdgeInsets.all(14),
                child: Text(
                  isKm
                      ? 'មិនមានគណនី ${selectedProduct.currency.code} សកម្មសម្រាប់ផ្ទេរប្រាក់ដំបូងទេ។'
                      : 'No active ${selectedProduct.currency.code} account available for opening deposit.',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: eligibleSources.map((acc) {
                  final selected = acc.id == selectedSource?.id;
                  return ChoiceChip(
                    selected: selected,
                    onSelected: (_) =>
                        setState(() => _selectedSourceAccountId = acc.id),
                    label: Text(
                      '${acc.currency.code} • ${acc.effectiveAvailableBalance.formatBanking(locale: locale)} (${acc.formattedAccountNo})',
                    ),
                  );
                }).toList(),
              ),

            const SizedBox(height: 16),
            TextFormField(
              controller: _amountController,
              onChanged: (_) => setState(() => _errorMessage = null),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
              ],
              decoration: InputDecoration(
                labelText: isKm ? 'ទឹកប្រាក់ដាក់ដំបូង' : 'Initial Deposit',
                prefixText: '${selectedProduct.currency.symbol} ',
                helperText: isKm
                    ? 'អប្បបរមា៖ ${selectedProduct.minOpening.formatBanking(locale: locale)}'
                    : 'Minimum: ${selectedProduct.minOpening.formatBanking(locale: locale)}',
              ),
              validator: (val) {
                final parsedVal = _parsedAmount(selectedProduct);
                if (parsedVal == null ||
                    parsedVal.minorUnits < selectedProduct.minOpening.minorUnits) {
                  return isKm
                      ? 'ត្រូវធំជាង ឬស្មើ ${selectedProduct.minOpening.formatBanking(locale: locale)}'
                      : 'Must be at least ${selectedProduct.minOpening.formatBanking(locale: locale)}';
                }
                return null;
              },
            ),

            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: (selectedProduct.currency == CurrencyCode.usd
                      ? const ['50', '100', '200', '500', '1000']
                      : const ['200000', '500000', '1000000', '2000000'])
                  .map((val) {
                final label = selectedProduct.currency == CurrencyCode.usd
                    ? '\$$val'
                    : '${int.parse(val) ~/ 1000000 > 0 ? '${int.parse(val) ~/ 1000000}M' : '${int.parse(val) ~/ 1000}k'} ៛';
                final isSelected = _amountController.text.trim() == val;
                return ChoiceChip(
                  label: Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? (isDark ? Colors.black : Colors.white)
                          : null,
                    ),
                  ),
                  selected: isSelected,
                  onSelected: (_) {
                    setState(() {
                      _amountController.text = val;
                      _errorMessage = null;
                    });
                  },
                );
              }).toList(),
            ),

            if (estMonthly != null) ...[
              const SizedBox(height: 8),
              Text(
                isKm
                    ? 'ការប្រាក់ប៉ាន់ស្មាន ~30 ថ្ងៃ (Demo)៖ +${estMonthly.formatBanking(locale: locale)}'
                    : 'Est. 30-day demo interest: +${estMonthly.formatBanking(locale: locale)}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF10B981),
                ),
              ),
            ],

            const SizedBox(height: 14),
            TextFormField(
              controller: _nicknameController,
              maxLength: 40,
              decoration: InputDecoration(
                labelText: isKm
                    ? 'ឈ្មោះគណនីសន្សំ (ជាជម្រើស)'
                    : 'Account Nickname (Optional)',
                hintText: isKm ? 'ឧ. ប្រាក់សន្សំបម្រុង' : 'e.g. Emergency Fund',
              ),
            ),

            if (_errorMessage != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                style: TextStyle(color: theme.colorScheme.error, fontSize: 13),
              ),
            ],

            const SizedBox(height: 20),
            FilledButton(
              onPressed: selectedSource == null
                  ? null
                  : () => _goToReview(selectedProduct, selectedSource),
              style: FilledButton.styleFrom(
                backgroundColor: isDark ? Colors.white : theme.colorScheme.primary,
                foregroundColor: isDark ? Colors.black : Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: const StadiumBorder(),
              ),
              child: Text(
                isKm ? 'បន្តទៅផ្ទៀងផ្ទាត់' : 'Review & Continue',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReviewView({
    required BuildContext context,
    required SavingsProduct product,
    required BankAccount source,
    required String locale,
    required bool isKm,
    required bool isDark,
  }) {
    final theme = Theme.of(context);
    final amount = _parsedAmount(product)!;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassContainer(
            borderRadius: 22,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isKm ? 'ទឹកប្រាក់ដាក់ដំបូង' : 'Initial Deposit',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  amount.formatBanking(locale: locale),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Divider(height: 28),
                _ReviewRow(
                  label: isKm ? 'ផលិតផលសន្សំ' : 'Product',
                  value: product.localizedName(isKm: isKm),
                ),
                _ReviewRow(
                  label: isKm ? 'អត្រាការប្រាក់ (Demo)' : 'Interest Rate (Demo)',
                  value:
                      '${product.aprDisplay} APR (${product.interestPayout.localizedLabel(isKm: isKm)})',
                ),
                _ReviewRow(
                  label: isKm ? 'សមតុល្យអប្បបរមា' : 'Minimum Balance',
                  value: product.minBalance.formatBanking(locale: locale),
                ),
                _ReviewRow(
                  label: isKm ? 'ពីគណនី' : 'From Account',
                  value:
                      '${source.formattedAccountNo} (${source.currency.code})',
                ),
                if (_nicknameController.text.trim().isNotEmpty)
                  _ReviewRow(
                    label: isKm ? 'ឈ្មោះគណនី' : 'Nickname',
                    value: _nicknameController.text.trim(),
                  ),
              ],
            ),
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 14),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.error, fontSize: 13),
            ),
          ],
          const SizedBox(height: 22),
          FilledButton(
            onPressed: _isSubmitting
                ? null
                : () => _confirmAndOpen(product, source),
            style: FilledButton.styleFrom(
              backgroundColor: isDark ? Colors.white : theme.colorScheme.primary,
              foregroundColor: isDark ? Colors.black : Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: const StadiumBorder(),
            ),
            child: _isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    isKm
                        ? 'បញ្ជាក់ដោយ PIN & បើកគណនី'
                        : 'Confirm with PIN & Open',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessView(
    BuildContext context,
    bool isKm,
    String locale,
    bool isDark,
  ) {
    final theme = Theme.of(context);
    final created = _createdAccount;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 24),
          const CircleAvatar(
            radius: 34,
            backgroundColor: Color(0xFF10B981),
            child: Icon(Icons.check_rounded, size: 38, color: Colors.white),
          ),
          const SizedBox(height: 16),
          Text(
            isKm ? 'បើកគណនីសន្សំជោគជ័យ!' : 'Savings Account Opened!',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          if (created != null) ...[
            Text(
              created.account.balance.formatBanking(locale: locale),
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: const Color(0xFF10B981),
              ),
            ),
            const SizedBox(height: 20),
            GlassContainer(
              borderRadius: 20,
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _ReviewRow(
                    label: isKm ? 'លេខគណនីសន្សំ' : 'Account Number',
                    value: created.account.formattedAccountNo,
                  ),
                  _ReviewRow(
                    label: isKm ? 'ផលិតផល' : 'Product',
                    value: created.product.localizedName(isKm: isKm),
                  ),
                  _ReviewRow(
                    label: isKm ? 'អត្រាការប្រាក់' : 'APR (Demo)',
                    value: '${created.product.aprDisplay} APR',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () {
                context.pushReplacement(
                  AppRoutes.savingsDetailPath(created.account.id),
                );
              },
              style: FilledButton.styleFrom(
                backgroundColor: isDark ? Colors.white : theme.colorScheme.primary,
                foregroundColor: isDark ? Colors.black : Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: const StadiumBorder(),
              ),
              child: Text(
                isKm ? 'មើលព័ត៌មានគណនីសន្សំ' : 'View Savings Account',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () => context.pop(),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: const StadiumBorder(),
            ),
            child: Text(isKm ? 'រួចរាល់' : 'Done'),
          ),
        ],
      ),
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

