import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:demo_bank_app/core/theme/app_colors.dart';
import 'package:demo_bank_app/features/digital_services/domain/currency_models.dart';
import 'package:demo_bank_app/features/digital_services/domain/fx_models.dart';
import '../fx_exchange_providers.dart';

class FxConfirmSheet extends ConsumerStatefulWidget {
  final FxQuote quote;
  final MultiCurrencyAccountItem fromAccount;
  final MultiCurrencyAccountItem toAccount;
  final VoidCallback onSuccess;

  const FxConfirmSheet({
    super.key,
    required this.quote,
    required this.fromAccount,
    required this.toAccount,
    required this.onSuccess,
  });

  static Future<void> show({
    required BuildContext context,
    required FxQuote quote,
    required MultiCurrencyAccountItem fromAccount,
    required MultiCurrencyAccountItem toAccount,
    required VoidCallback onSuccess,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => FxConfirmSheet(
        quote: quote,
        fromAccount: fromAccount,
        toAccount: toAccount,
        onSuccess: onSuccess,
      ),
    );
  }

  @override
  ConsumerState<FxConfirmSheet> createState() => _FxConfirmSheetState();
}

class _FxConfirmSheetState extends ConsumerState<FxConfirmSheet> {
  final _pinController = TextEditingController();

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final quoteState = ref.watch(fxQuoteProvider);
    final execState = ref.watch(fxExecutionProvider);
    final secondsLeft = quoteState.secondsRemaining;
    final isQuoteExpired = quoteState.isExpired;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.backgroundSecondary,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Title Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'ផ្ទៀងផ្ទាត់ការប្តូរប្រាក់',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const Text(
                'Confirm Currency Exchange',
                style: TextStyle(fontSize: 13, color: Colors.white54),
              ),
              const SizedBox(height: 16),

              // Expiry timer badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: isQuoteExpired
                      ? AppColors.error.withValues(alpha: 0.2)
                      : (secondsLeft <= 15
                          ? AppColors.warning.withValues(alpha: 0.2)
                          : AppColors.primary.withValues(alpha: 0.15)),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isQuoteExpired
                        ? AppColors.error
                        : (secondsLeft <= 15
                            ? AppColors.warning
                            : AppColors.primary.withValues(alpha: 0.4)),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isQuoteExpired ? Icons.timer_off_outlined : Icons.timer_outlined,
                      size: 16,
                      color: isQuoteExpired
                          ? AppColors.error
                          : (secondsLeft <= 15 ? AppColors.warning : AppColors.primary),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        isQuoteExpired
                            ? 'តម្លៃសម្រង់បានផុតកំណត់ហើយ សូម refresh យកថ្មី'
                            : 'អត្រាប្តូរប្រាក់ចាក់សោ: នៅសល់ $secondsLeft វិនាទី',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isQuoteExpired
                              ? AppColors.error
                              : (secondsLeft <= 15 ? AppColors.warning : AppColors.primary),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Conversion Summary Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white10),
                ),
                child: Column(
                  children: [
                    // From
                    _buildAccountSummaryRow(
                      label: 'ពីគណនី (From)',
                      account: widget.fromAccount,
                      amountStr: '- ${widget.quote.formattedFromAmount}',
                      amountColor: AppColors.warning,
                    ),
                    const Divider(color: Colors.white10, height: 24),

                    // Rate Badge
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '1 ${widget.quote.fromCurrency} = ${widget.quote.formattedRate} ${widget.quote.toCurrency}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Colors.white70,
                        ),
                      ),
                    ),
                    const Divider(color: Colors.white10, height: 24),

                    // To
                    _buildAccountSummaryRow(
                      label: 'ទៅកាន់គណនី (To)',
                      account: widget.toAccount,
                      amountStr: '+ ${widget.quote.formattedToAmount}',
                      amountColor: AppColors.success,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Fee info
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'ថ្លៃសេវា (Fee)',
                      style: TextStyle(color: Colors.white54, fontSize: 13),
                    ),
                  ),
                  Text('ឥតគិតថ្លៃ (Free)',
                      style: TextStyle(
                          color: AppColors.success,
                          fontWeight: FontWeight.bold,
                          fontSize: 13)),
                ],
              ),
              const SizedBox(height: 20),

              // Step-up PIN Input
              const Text(
                'បញ្ចូលលេខសម្ងាត់ PIN ដើម្បីបញ្ជាក់',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _pinController,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 6,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  letterSpacing: 16,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: '••••••',
                  hintStyle: const TextStyle(color: Colors.white30, letterSpacing: 8),
                  filled: true,
                  fillColor: AppColors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Error display
              if (execState.errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.error),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: AppColors.error, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          execState.errorMessage!,
                          style: const TextStyle(color: AppColors.error, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Confirm Button
              ElevatedButton(
                key: const Key('btn_confirm_exchange_sheet'),
                onPressed: (isQuoteExpired || execState.isExecuting)
                    ? null
                    : _handleConfirmExchange,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: execState.isExecuting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.black,
                        ),
                      )
                    : const Text(
                        'បញ្ជាក់ការប្តូរប្រាក់ (Confirm Exchange)',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAccountSummaryRow({
    required String label,
    required MultiCurrencyAccountItem account,
    required String amountStr,
    required Color amountColor,
  }) {
    return Row(
      children: [
        Text(account.currencyFlag ?? '💱', style: const TextStyle(fontSize: 22)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 12, color: Colors.white54),
              ),
              Text(
                '${account.currency} (${account.maskedAccountNo})',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
        Text(
          amountStr,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: amountColor,
          ),
        ),
      ],
    );
  }

  void _handleConfirmExchange() async {
    final pin = _pinController.text.trim();
    if (pin.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('សូមបញ្ចូលលេខកូដ PIN យ៉ាងតិច ៤ ខ្ទង់')),
      );
      return;
    }

    final success = await ref.read(fxExecutionProvider.notifier).executeConversion(
          quoteId: widget.quote.quoteId,
          fromAccountId: widget.fromAccount.id,
          toAccountId: widget.toAccount.id,
          pin: pin,
        );

    if (success && mounted) {
      Navigator.of(context).pop();
      widget.onSuccess();
    }
  }
}

