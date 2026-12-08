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

class FixedDepositScreen extends ConsumerStatefulWidget {
  const FixedDepositScreen({super.key});

  @override
  ConsumerState<FixedDepositScreen> createState() => _FixedDepositScreenState();
}

class _FixedDepositScreenState extends ConsumerState<FixedDepositScreen> {
  CurrencyCode _currency = CurrencyCode.usd;
  double _principal = 1000;
  int _termMonths = 12;
  bool _isLoading = false;
  BankAccount? _sourceAccount;

  double get _rate {
    switch (_termMonths) {
      case 3:
        return 0.055;
      case 6:
        return 0.065;
      case 12:
        return 0.075;
      case 24:
        return 0.080;
      default:
        return 0.075;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final formatter = NumberFormat('#,###');

    final accounts = ref.watch(accountsProvider).asData?.value ?? [];
    final matchingAccounts = accounts.where((a) => a.currency == _currency).toList();
    if (_sourceAccount == null || _sourceAccount!.currency != _currency) {
      if (matchingAccounts.isNotEmpty) {
        _sourceAccount = matchingAccounts.first;
      }
    }

    final isUsd = _currency == CurrencyCode.usd;
    final projectedInterest = _principal * (_rate * (_termMonths / 12));
    final totalAtMaturity = _principal + projectedInterest;
    final maturityDate = DateTime.now().add(Duration(days: _termMonths * 30));
    final dateStr = DateFormat('dd MMM yyyy').format(maturityDate);

    final minAmt = isUsd ? 500.0 : 2000000.0;
    final maxAmt = isUsd ? 50000.0 : 200000000.0;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.fixedDepositTitle),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          children: [
            // Hero card
            GlassContainer(
              borderRadius: 24,
              hasSheen: true,
              padding: const EdgeInsets.all(22),
              color: isDark
                  ? const Color(0xFF141721).withValues(alpha: 0.95)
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
                      Icons.trending_up_rounded,
                      color: isDark ? Colors.white : Colors.black87,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.fixedDepositTitle,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.fixedDepositSubtitle,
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
                          _principal = 1000;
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
                          _principal = 4000000;
                        });
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Deposit Amount
            Text('Deposit Principal', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            GlassContainer(
              borderRadius: 20,
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Text(
                    isUsd
                        ? '\$ ${formatter.format(_principal.toInt())}.00'
                        : '៛ ${formatter.format(_principal.toInt())}',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Slider(
                    value: _principal.clamp(minAmt, maxAmt),
                    min: minAmt,
                    max: maxAmt,
                    divisions: 50,
                    activeColor: isDark ? Colors.white : theme.colorScheme.primary,
                    inactiveColor: isDark ? Colors.white24 : Colors.black12,
                    onChanged: (val) => setState(() => _principal = val),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Terms
            Text('Select Term', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Row(
              children: [
                {'m': 3, 'r': '5.5%'},
                {'m': 6, 'r': '6.5%'},
                {'m': 12, 'r': '7.5%'},
                {'m': 24, 'r': '8.0%'},
              ].map((item) {
                final m = item['m'] as int;
                final r = item['r'] as String;
                final selected = _termMonths == m;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('$m M', style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(r, style: TextStyle(fontSize: 10, color: selected ? (isDark ? Colors.black : Colors.white) : (isDark ? Colors.white70 : Colors.black54))),
                        ],
                      ),
                      selected: selected,
                      onSelected: (val) {
                        if (val) setState(() => _termMonths = m);
                      },
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),

            // Projection Card
            GlassContainer(
              borderRadius: 20,
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(l10n.projectedInterestLabel, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                      Text(
                        isUsd ? '+\$ ${formatter.format(projectedInterest.toInt())}.00' : '+៛ ${formatter.format(projectedInterest.toInt())}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Total at Maturity'),
                      Text(
                        isUsd ? '\$ ${formatter.format(totalAtMaturity.toInt())}' : '៛ ${formatter.format(totalAtMaturity.toInt())}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(l10n.maturityDateLabel),
                      Text(dateStr, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Funding Source Account
            if (matchingAccounts.isNotEmpty) ...[
              const Text('Funding Account', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              GlassContainer(
                borderRadius: 18,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<BankAccount>(
                    isExpanded: true,
                    value: _sourceAccount ?? matchingAccounts.first,
                    items: matchingAccounts.map((acc) {
                      return DropdownMenuItem<BankAccount>(
                        value: acc,
                        child: Text(
                          '${acc.nickname ?? acc.accountNo} (${acc.balance.formatBanking()})',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      );
                    }).toList(),
                    onChanged: (acc) => setState(() => _sourceAccount = acc),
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
              onPressed: _isLoading ? null : _openDeposit,
              child: _isLoading
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(l10n.openDepositButton, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openDeposit() async {
    final l10n = AppLocalizations.of(context);
    final source = _sourceAccount;
    if (source == null) return;

    final isUsd = _currency == CurrencyCode.usd;
    final amountMinor = isUsd
        ? BigInt.from((_principal * 100).round())
        : BigInt.from(_principal.round());
    final principalMoney = Money.fromMinorUnits(amountMinor, _currency);

    final currentAvailable = source.availableBalance ?? source.balance;
    if (currentAvailable.minorUnits < principalMoney.minorUnits) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.transferErrorInsufficientFunds),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }

    final success = await AccountActionPinSheet.show(
      context,
      title: l10n.openDepositButton,
      message: 'Enter your 6-digit PIN to confirm opening this Fixed Deposit',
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
      final newAccount = await ref.read(accountRepositoryProvider).openAccount(
            type: AccountType.fixed,
            currency: _currency,
            nickname: 'Fixed Deposit $_termMonths M (${(_rate * 100).toStringAsFixed(1)}%)',
          );

      await ref.read(transactionRepositoryProvider).mockTransfer(
            fromAccountId: source.id,
            toAccount: newAccount.accountNo,
            amount: principalMoney,
            counterpartyName: 'Fixed Deposit Account',
            reference: 'FD-${DateTime.now().millisecondsSinceEpoch % 100000}',
            note: '$_termMonths-Month Term Deposit Placement',
          );

      await Future.wait([
        ref.read(accountsProvider.notifier).refresh(),
        ref.read(recentTransactionsProvider.notifier).refresh(),
      ]);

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
                Text('Account Opened!'),
              ],
            ),
            content: Text(
              'Your $_termMonths-Month Fixed Deposit at ${(_rate * 100).toStringAsFixed(1)}% p.a. has been opened successfully.',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  Navigator.of(context).pop();
                },
                child: const Text('View Accounts', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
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
