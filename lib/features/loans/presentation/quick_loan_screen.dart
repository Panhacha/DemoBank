import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/accounts/presentation/widgets/account_action_pin_sheet.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/dashboard/domain/account_failure.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class QuickLoanScreen extends ConsumerStatefulWidget {
  const QuickLoanScreen({super.key});

  @override
  ConsumerState<QuickLoanScreen> createState() => _QuickLoanScreenState();
}

class _QuickLoanScreenState extends ConsumerState<QuickLoanScreen> {
  CurrencyCode _currency = CurrencyCode.usd;
  double _amount = 1000;
  int _tenureMonths = 6;
  bool _isLoading = false;
  BankAccount? _selectedAccount;

  static const double _monthlyInterestRate = 0.0099; // 0.99% monthly

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final formatter = NumberFormat('#,###');

    final accountsAsync = ref.watch(accountsProvider);
    final accounts = accountsAsync.asData?.value ?? [];
    final matchingAccounts = accounts.where((a) => a.currency == _currency).toList();
    if (_selectedAccount == null || _selectedAccount!.currency != _currency) {
      if (matchingAccounts.isNotEmpty) {
        _selectedAccount = matchingAccounts.first;
      }
    }

    final isUsd = _currency == CurrencyCode.usd;
    final minAmount = isUsd ? 100.0 : 400000.0;
    final maxAmount = isUsd ? 5000.0 : 20000000.0;
    final stepDivisions = isUsd ? 49 : 49;

    // Calculations
    final totalInterest = _amount * (_monthlyInterestRate * _tenureMonths);
    final totalRepayment = _amount + totalInterest;
    final monthlyInstallment = totalRepayment / _tenureMonths;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.quickLoanTitle),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          children: [
            // Hero info
            GlassContainer(
              borderRadius: 22,
              hasSheen: true,
              padding: const EdgeInsets.all(20),
              color: isDark
                  ? const Color(0xFF161A22).withValues(alpha: 0.9)
                  : theme.colorScheme.surface,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.05),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.12)
                            : Colors.black.withValues(alpha: 0.06),
                      ),
                    ),
                    child: Icon(
                      Icons.payments_outlined,
                      color: isDark ? Colors.white : Colors.black87,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.quickLoanTitle,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.quickLoanSubtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isDark ? Colors.white60 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Currency toggle
            Row(
              children: [
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('USD (\$)', style: TextStyle(fontWeight: FontWeight.w700))),
                    selected: _currency == CurrencyCode.usd,
                    onSelected: (val) {
                      if (val) {
                        setState(() {
                          _currency = CurrencyCode.usd;
                          _amount = 1000;
                        });
                      }
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ChoiceChip(
                    label: const Center(child: Text('KHR (៛)', style: TextStyle(fontWeight: FontWeight.w700))),
                    selected: _currency == CurrencyCode.khr,
                    onSelected: (val) {
                      if (val) {
                        setState(() {
                          _currency = CurrencyCode.khr;
                          _amount = 4000000;
                        });
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Loan Amount Slider Card
            Text(
              l10n.loanAmountLabel,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            GlassContainer(
              borderRadius: 20,
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Text(
                    isUsd
                        ? '\$ ${formatter.format(_amount.toInt())}.00'
                        : '៛ ${formatter.format(_amount.toInt())}',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Slider(
                    value: _amount.clamp(minAmount, maxAmount),
                    min: minAmount,
                    max: maxAmount,
                    divisions: stepDivisions,
                    activeColor: isDark ? Colors.white : theme.colorScheme.primary,
                    inactiveColor: isDark ? Colors.white24 : Colors.black12,
                    onChanged: (val) => setState(() => _amount = val),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isUsd ? '\$ 100' : '៛ 400,000',
                        style: theme.textTheme.labelSmall?.copyWith(color: isDark ? Colors.white38 : Colors.black38),
                      ),
                      Text(
                        isUsd ? '\$ 5,000' : '៛ 20,000,000',
                        style: theme.textTheme.labelSmall?.copyWith(color: isDark ? Colors.white38 : Colors.black38),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Tenure Selector
            Text(
              l10n.loanTenureLabel,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Row(
              children: [3, 6, 12, 24].map((m) {
                final selected = _tenureMonths == m;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text('$m M', style: const TextStyle(fontWeight: FontWeight.w700)),
                      selected: selected,
                      onSelected: (val) {
                        if (val) setState(() => _tenureMonths = m);
                      },
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),

            // Repayment Summary Card
            GlassContainer(
              borderRadius: 20,
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        l10n.loanMonthlyPaymentLabel,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        isUsd
                            ? '\$ ${formatter.format(monthlyInstallment.toInt())}.00 /mo'
                            : '៛ ${formatter.format(monthlyInstallment.toInt())} /ខែ',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(l10n.loanInterestRateLabel, style: theme.textTheme.bodySmall),
                      const Text('0.99% / month (Fixed)', style: TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Total Interest'),
                      Text(
                        isUsd ? '\$ ${formatter.format(totalInterest.toInt())}' : '៛ ${formatter.format(totalInterest.toInt())}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Total Repayment'),
                      Text(
                        isUsd ? '\$ ${formatter.format(totalRepayment.toInt())}' : '៛ ${formatter.format(totalRepayment.toInt())}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Disburse Account Selection
            if (matchingAccounts.isNotEmpty) ...[
              Text(
                l10n.loanDisburseAccount,
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              GlassContainer(
                borderRadius: 18,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<BankAccount>(
                    isExpanded: true,
                    value: _selectedAccount ?? matchingAccounts.first,
                    items: matchingAccounts.map((acc) {
                      return DropdownMenuItem<BankAccount>(
                        value: acc,
                        child: Text(
                          '${acc.nickname ?? acc.accountNo} (${acc.balance.formatBanking()})',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      );
                    }).toList(),
                    onChanged: (acc) => setState(() => _selectedAccount = acc),
                  ),
                ),
              ),
              const SizedBox(height: 28),
            ],

            // Submit Button
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark ? Colors.white : theme.colorScheme.primary,
                foregroundColor: isDark ? Colors.black : Colors.white,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              onPressed: _isLoading ? null : _applyAndDisburse,
              child: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      l10n.applyLoanButton,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _applyAndDisburse() async {
    final l10n = AppLocalizations.of(context);
    final targetAccount = _selectedAccount;
    if (targetAccount == null) return;

    final success = await AccountActionPinSheet.show(
      context,
      title: l10n.applyLoanButton,
      message: 'Enter your 6-digit PIN to authorize immediate loan disbursement',
      onConfirmPin: (pin) async {
        final ok = await ref.read(authControllerProvider.notifier).verifyPin(pin);
        if (!ok) {
          throw const AccountFailure(AccountFailureCode.wrongPin);
        }
      },
    );

    if (success != true) return;

    setState(() => _isLoading = true);
    try {
      final isUsd = _currency == CurrencyCode.usd;
      final amountMinor = isUsd
          ? BigInt.from((_amount * 100).round())
          : BigInt.from(_amount.round());
      final disburseMoney = Money.fromMinorUnits(amountMinor, _currency);

      await ref.read(transactionRepositoryProvider).mockDeposit(
            accountId: targetAccount.id,
            amount: disburseMoney,
            note: 'Instant Salary/Cash Loan Disbursement (Ref: LN-${DateTime.now().millisecondsSinceEpoch % 100000})',
          );

      await ref.read(accountsProvider.notifier).refresh();

      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF141721),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(
              children: [
                Icon(Icons.check_circle_rounded, color: Colors.white),
                SizedBox(width: 10),
                Text('Loan Approved!'),
              ],
            ),
            content: Text(
              '${disburseMoney.formatBanking()} has been disbursed directly into ${targetAccount.nickname ?? targetAccount.accountNo}.',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  Navigator.of(context).pop();
                },
                child: const Text('Done', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }
}
