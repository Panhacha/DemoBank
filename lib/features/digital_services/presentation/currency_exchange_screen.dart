import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/app_colors.dart';
import '../domain/currency_models.dart';
import '../domain/fx_models.dart';
import 'currency_exchange_receipt_screen.dart';
import 'fx_exchange_providers.dart';
import 'multicurrency_providers.dart';
import 'widgets/fx_confirm_sheet.dart';

class CurrencyExchangeScreen extends ConsumerStatefulWidget {
  const CurrencyExchangeScreen({super.key});

  @override
  ConsumerState<CurrencyExchangeScreen> createState() =>
      _CurrencyExchangeScreenState();
}

class _CurrencyExchangeScreenState extends ConsumerState<CurrencyExchangeScreen> {
  final _amountController = TextEditingController();
  MultiCurrencyAccountItem? _selectedFromAccount;
  MultiCurrencyAccountItem? _selectedToAccount;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final overviewAsync = ref.watch(multiCurrencyOverviewProvider);
    final quoteState = ref.watch(fxQuoteProvider);
    final historyAsync = ref.watch(fxConversionHistoryProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ប្តូរប្រាក់ (FX Exchange)',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              'In-App Currency Conversion',
              style: TextStyle(fontSize: 12, color: Colors.white60),
            ),
          ],
        ),
      ),
      body: overviewAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Text('Error: $e', style: const TextStyle(color: AppColors.error)),
        ),
        data: (overview) {
          final accounts = overview.accounts;
          if (accounts.length < 2) {
            return _buildNeedsMoreAccountsView();
          }

          // Initialize defaults if not set
          _selectedFromAccount ??= accounts.first;
          _selectedToAccount ??= accounts.firstWhere(
            (a) => a.currency != _selectedFromAccount!.currency,
            orElse: () => accounts.last,
          );

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              // 1. From Account Card
              _buildAccountSelectorCard(
                title: 'ពីគណនី (From Account)',
                selectedAccount: _selectedFromAccount!,
                allAccounts: accounts,
                onSelected: (acc) {
                  setState(() {
                    _selectedFromAccount = acc;
                    if (_selectedToAccount?.id == acc.id) {
                      _selectedToAccount = accounts.firstWhere(
                        (a) => a.id != acc.id,
                        orElse: () => acc,
                      );
                    }
                  });
                  _triggerQuoteRefresh();
                },
              ),
              const SizedBox(height: 8),

              // Swap Button
              Center(
                child: IconButton.filledTonal(
                  key: const Key('btn_swap_currencies'),
                  onPressed: () {
                    setState(() {
                      final temp = _selectedFromAccount;
                      _selectedFromAccount = _selectedToAccount;
                      _selectedToAccount = temp;
                    });
                    _triggerQuoteRefresh();
                  },
                  icon: const Icon(Icons.swap_vert_rounded, size: 24),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.surface,
                    foregroundColor: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: 8),

              // 2. To Account Card
              _buildAccountSelectorCard(
                title: 'ទៅកាន់គណនី (To Account)',
                selectedAccount: _selectedToAccount!,
                allAccounts: accounts.where((a) => a.id != _selectedFromAccount?.id).toList(),
                onSelected: (acc) {
                  setState(() => _selectedToAccount = acc);
                  _triggerQuoteRefresh();
                },
              ),
              const SizedBox(height: 20),

              // 3. Amount Input Field
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'ចំនួនទឹកប្រាក់ចង់ប្តូរ',
                            style: TextStyle(fontSize: 13, color: Colors.white70),
                          ),
                        ),
                        if (_selectedFromAccount != null)
                          GestureDetector(
                            onTap: () {
                              _amountController.text =
                                  _selectedFromAccount!.balance.toStringAsFixed(
                                _selectedFromAccount!.minorUnitExponent == 0 ? 0 : 2,
                              );
                              _triggerQuoteRefresh();
                            },
                            child: const Text(
                              'ប្តូរទាំងអស់ (All)',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.primary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('input_fx_amount'),
                            controller: _amountController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                            decoration: const InputDecoration(
                              hintText: '0.00',
                              hintStyle: TextStyle(color: Colors.white30),
                              border: InputBorder.none,
                            ),
                            onChanged: (_) => _triggerQuoteRefresh(),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _selectedFromAccount?.currency ?? 'USD',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 4. Quote Card (Locked Quote & 60-second Timer)
              _buildQuoteSection(quoteState),
              const SizedBox(height: 24),

              // 5. Review & Confirm Button
              ElevatedButton(
                key: const Key('btn_review_exchange'),
                onPressed: (quoteState.quote == null || quoteState.isExpired)
                    ? null
                    : () => _openConfirmSheet(quoteState.quote!),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'បន្តទៅការផ្ទៀងផ្ទាត់ (Review Exchange)',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 32),

              // 6. Recent Exchanges History
              _buildRecentHistorySection(historyAsync),
            ],
          );
        },
      ),
    );
  }

  Widget _buildAccountSelectorCard({
    required String title,
    required MultiCurrencyAccountItem selectedAccount,
    required List<MultiCurrencyAccountItem> allAccounts,
    required ValueChanged<MultiCurrencyAccountItem> onSelected,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 12, color: Colors.white54)),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(selectedAccount.currencyFlag ?? '💱',
                  style: const TextStyle(fontSize: 26)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${selectedAccount.currency} (${selectedAccount.currencyNameKm})',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'សមតុល្យ: ${selectedAccount.formattedBalance}',
                      style: const TextStyle(fontSize: 13, color: Colors.white70),
                    ),
                  ],
                ),
              ),
              // Account Picker Popup
              PopupMenuButton<MultiCurrencyAccountItem>(
                icon: const Icon(Icons.arrow_drop_down_circle_outlined,
                    color: AppColors.primary),
                onSelected: onSelected,
                itemBuilder: (context) {
                  return allAccounts.map((acc) {
                    return PopupMenuItem(
                      value: acc,
                      child: Row(
                        children: [
                          Text(acc.currencyFlag ?? '💱'),
                          const SizedBox(width: 8),
                          Text('${acc.currency} (${acc.maskedAccountNo})'),
                        ],
                      ),
                    );
                  }).toList();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuoteSection(FxQuoteState state) {
    if (state.isLoading) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    final quote = state.quote;
    if (quote == null) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Center(
          child: Text(
            'បញ្ចូលចំនួនទឹកប្រាក់ដើម្បីទទួលបានសម្រង់តម្លៃប្តូរប្រាក់ (Quote)',
            style: TextStyle(color: Colors.white54, fontSize: 13),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final isExpired = state.isExpired;
    final secondsLeft = state.secondsRemaining;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isExpired
              ? AppColors.error
              : AppColors.primary.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header with Timer
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'សម្រង់តម្លៃ (Locked Quote)',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isExpired
                      ? AppColors.error.withValues(alpha: 0.2)
                      : AppColors.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  isExpired ? 'ផុតកំណត់ (Expired)' : 'នៅសល់ ${secondsLeft}s',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isExpired ? AppColors.error : AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Rate & Receive details
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text('អត្រាប្តូរប្រាក់',
                    style: TextStyle(color: Colors.white54, fontSize: 13)),
              ),
              Text(
                '1 ${quote.fromCurrency} = ${quote.formattedRate} ${quote.toCurrency}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text('ចំនួនទទួលបាន',
                    style: TextStyle(color: Colors.white54, fontSize: 13)),
              ),
              Text(
                '+ ${quote.formattedToAmount}',
                style: const TextStyle(
                  color: AppColors.success,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ],
          ),

          if (isExpired) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _triggerQuoteRefresh,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('ស្នើសុំសម្រង់តម្លៃថ្មី (Refresh Quote)'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRecentHistorySection(
    AsyncValue<List<FxConversionHistoryItem>> historyAsync,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'ប្រវត្តិប្តូរប្រាក់ថ្មីៗ (Recent Conversions)',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 12),
        historyAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text('Error: $e', style: const TextStyle(color: AppColors.error)),
          data: (history) {
            if (history.isEmpty) {
              return const Text('មិនទាន់មានប្រវត្តិប្តូរប្រាក់នៅឡើយទេ',
                  style: TextStyle(color: Colors.white54));
            }
            return Column(
              children: history.map((item) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${item.fromCurrency} ➔ ${item.toCurrency}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '1 ${item.fromCurrency} = ${item.rate.toStringAsFixed(item.toCurrency == 'KHR' ? 0 : 2)} ${item.toCurrency}',
                              style: const TextStyle(fontSize: 11, color: Colors.white54),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '+ ${item.toAmount.toStringAsFixed(item.toCurrency == 'KHR' ? 0 : 2)} ${item.toCurrency}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.success,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  Widget _buildNeedsMoreAccountsView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.currency_exchange, size: 56, color: Colors.white38),
            const SizedBox(height: 16),
            const Text(
              'ទាមទារយ៉ាងតិច ២ គណនីខុសរូបិយប័ណ្ណ',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.white),
            ),
            const SizedBox(height: 8),
            const Text(
              'ដើម្បីប្តូរប្រាក់បាន លោកអ្នកត្រូវមានគណនីយ៉ាងតិច ២ ដែលមានរូបិយប័ណ្ណខុសគ្នា (ឧ. USD និង KHR ឬ THB)។',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.white70),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => context.go(AppRoutes.multiCurrency),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.black,
              ),
              child: const Text('ទៅកាន់ទំព័រពហុរូបិយប័ណ្ណ'),
            ),
          ],
        ),
      ),
    );
  }

  void _triggerQuoteRefresh() {
    final amountText = _amountController.text.trim();
    final amount = double.tryParse(amountText);

    if (_selectedFromAccount != null &&
        _selectedToAccount != null &&
        _selectedFromAccount!.currency != _selectedToAccount!.currency &&
        amount != null &&
        amount > 0) {
      ref.read(fxQuoteProvider.notifier).requestQuote(
            fromCurrency: _selectedFromAccount!.currency,
            toCurrency: _selectedToAccount!.currency,
            fromAmount: amount,
          );
    }
  }

  void _openConfirmSheet(FxQuote quote) {
    if (_selectedFromAccount == null || _selectedToAccount == null) return;

    FxConfirmSheet.show(
      context: context,
      quote: quote,
      fromAccount: _selectedFromAccount!,
      toAccount: _selectedToAccount!,
      onSuccess: () {
        final result = ref.read(fxExecutionProvider).result;
        if (result != null) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (ctx) => CurrencyExchangeReceiptScreen(result: result),
            ),
          );
        }
      },
    );
  }
}

