import 'dart:async';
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
import 'package:qr_flutter/qr_flutter.dart';

class QuickCashScreen extends ConsumerStatefulWidget {
  const QuickCashScreen({super.key});

  @override
  ConsumerState<QuickCashScreen> createState() => _QuickCashScreenState();
}

class _QuickCashScreenState extends ConsumerState<QuickCashScreen> {
  CurrencyCode _currency = CurrencyCode.usd;
  double _amount = 50;
  BankAccount? _selectedAccount;
  String? _generatedCode;
  Timer? _countdownTimer;
  int _secondsRemaining = 900; // 15 mins
  bool _isCashedOut = false;

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _countdownTimer?.cancel();
    _secondsRemaining = 900;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsRemaining > 0) {
        setState(() => _secondsRemaining--);
      } else {
        timer.cancel();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final accounts = ref.watch(accountsProvider).asData?.value ?? [];
    final matchingAccounts = accounts.where((a) => a.currency == _currency).toList();
    if (_selectedAccount == null || _selectedAccount!.currency != _currency) {
      if (matchingAccounts.isNotEmpty) {
        _selectedAccount = matchingAccounts.first;
      }
    }

    final isUsd = _currency == CurrencyCode.usd;
    final presets = isUsd ? [10.0, 20.0, 50.0, 100.0, 200.0] : [40000.0, 80000.0, 200000.0, 400000.0, 800000.0];

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.cardlessCashTitle),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          children: [
            // Hero Banner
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
                      Icons.local_atm_rounded,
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
                          l10n.cardlessCashTitle,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.cardlessCashSubtitle,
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

            if (_generatedCode == null) ...[
              // Source Currency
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
                            _amount = 50;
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
                            _amount = 200000;
                          });
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Account Selector
              if (matchingAccounts.isNotEmpty) ...[
                Text(
                  'Select Withdrawal Account',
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
                const SizedBox(height: 20),
              ],

              // Amount Presets
              Text(
                'Select Amount',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: presets.map((p) {
                  final isSelected = _amount == p;
                  final label = isUsd ? '\$ ${p.toInt()}' : '៛ ${p.toInt()}';
                  return ChoiceChip(
                    label: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    ),
                    selected: isSelected,
                    onSelected: (val) {
                      if (val) setState(() => _amount = p);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 32),

              // Generate Code Button
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isDark ? Colors.white : theme.colorScheme.primary,
                  foregroundColor: isDark ? Colors.black : Colors.white,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                onPressed: _generateCashCode,
                child: const Text(
                  'Generate ATM Cash Code',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
            ] else ...[
              // Active Code Display Card
              GlassContainer(
                borderRadius: 24,
                hasSheen: true,
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Text(
                      l10n.cashCodeLabel,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _generatedCode!,
                      style: TextStyle(
                        fontFamily: 'Courier',
                        fontSize: 36,
                        letterSpacing: 4,
                        fontWeight: FontWeight.w900,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // QR Code
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: QrImageView(
                        data: 'demobank://cashout?code=$_generatedCode&amt=$_amount&curr=${_currency.code}',
                        version: QrVersions.auto,
                        size: 160.0,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Countdown timer
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.timer_outlined,
                          size: 16,
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${_secondsRemaining ~/ 60}:${(_secondsRemaining % 60).toString().padLeft(2, '0')}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          l10n.cashCodeExpiresNotice,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: isDark ? Colors.white38 : Colors.black38,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Instructions
              GlassContainer(
                borderRadius: 20,
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('How to withdraw at ATM:', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 10),
                    _stepItem('1', l10n.cashWithdrawalStep1),
                    _stepItem('2', l10n.cashWithdrawalStep2),
                    _stepItem('3', l10n.cashWithdrawalStep3),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Demo Cash Out Action
              if (!_isCashedOut) ...[
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isDark ? Colors.white : theme.colorScheme.primary,
                    foregroundColor: isDark ? Colors.black : Colors.white,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  onPressed: _simulateAtmCashOut,
                  icon: const Icon(Icons.check_circle_outline_rounded),
                  label: Text(
                    l10n.simulateAtmCashOut,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              TextButton(
                onPressed: () => setState(() => _generatedCode = null),
                child: const Text('Cancel / New Code'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _stepItem(String num, String text) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 10,
            backgroundColor: isDark
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.black.withValues(alpha: 0.08),
            child: Text(
              num,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }

  Future<void> _generateCashCode() async {
    final l10n = AppLocalizations.of(context);
    final targetAccount = _selectedAccount;
    if (targetAccount == null) return;

    final success = await AccountActionPinSheet.show(
      context,
      title: l10n.cardlessCashTitle,
      message: 'Enter your 6-digit PIN to generate ATM withdrawal code',
      onConfirmPin: (pin) async {
        final ok = await ref.read(authControllerProvider.notifier).verifyPin(pin);
        if (!ok) {
          throw const AccountFailure(AccountFailureCode.wrongPin);
        }
      },
    );

    if (success != true) return;

    // Generate random 6-digit code
    final code = '${(100 + (DateTime.now().millisecond % 899))} ${(100 + (DateTime.now().microsecond % 899))}';
    setState(() {
      _generatedCode = code;
      _isCashedOut = false;
    });
    _startTimer();
  }

  Future<void> _simulateAtmCashOut() async {
    final targetAccount = _selectedAccount;
    if (targetAccount == null) return;

    try {
      final isUsd = _currency == CurrencyCode.usd;
      final amountMinor = isUsd
          ? BigInt.from((_amount * 100).round())
          : BigInt.from(_amount.round());
      final withdrawMoney = Money.fromMinorUnits(amountMinor, _currency);

      await ref.read(transactionRepositoryProvider).mockTransfer(
            fromAccountId: targetAccount.id,
            toAccount: 'ATM-0824',
            amount: withdrawMoney,
            counterpartyName: 'Demo Bank ATM #88',
            reference: 'ATM-${_generatedCode!.replaceAll(' ', '')}',
            note: 'Cardless Cash Withdrawal at ATM',
          );

      await ref.read(accountsProvider.notifier).refresh();

      setState(() {
        _isCashedOut = true;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('ATM Cash dispensed! Account balance updated.'),
            backgroundColor: Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }
}
