import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/international_transfer_models.dart';
import '../international_transfer_providers.dart';
import '../multicurrency_providers.dart';

class InternationalQuoteConfirmSheet extends ConsumerStatefulWidget {
  final InternationalQuote quote;
  final String purposeCode;
  final String? purposeText;
  final String sourceOfFunds;

  const InternationalQuoteConfirmSheet({
    super.key,
    required this.quote,
    required this.purposeCode,
    this.purposeText,
    required this.sourceOfFunds,
  });

  static Future<InternationalTransfer?> show(
    BuildContext context, {
    required InternationalQuote quote,
    required String purposeCode,
    String? purposeText,
    required String sourceOfFunds,
  }) {
    return showModalBottomSheet<InternationalTransfer>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => InternationalQuoteConfirmSheet(
        quote: quote,
        purposeCode: purposeCode,
        purposeText: purposeText,
        sourceOfFunds: sourceOfFunds,
      ),
    );
  }

  @override
  ConsumerState<InternationalQuoteConfirmSheet> createState() =>
      _InternationalQuoteConfirmSheetState();
}

class _InternationalQuoteConfirmSheetState
    extends ConsumerState<InternationalQuoteConfirmSheet> {
  final _pinController = TextEditingController();
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _handleConfirm() async {
    final quoteState = ref.read(internationalQuoteProvider);
    if (quoteState.isExpired) {
      setState(() => _errorMessage = 'Quote expired. Please refresh rate.');
      return;
    }

    final pin = _pinController.text.trim();
    if (pin.length < 4) {
      setState(() => _errorMessage = 'Please enter your 4-6 digit security PIN');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final repo = ref.read(multiCurrencyRepositoryProvider);
      final idempotencyKey = 'intl-${DateTime.now().millisecondsSinceEpoch}';

      final tx = await repo.executeInternationalTransfer(
        quoteId: widget.quote.quoteId,
        fromAccountId: widget.quote.fromAccountId,
        beneficiaryId: widget.quote.beneficiaryId,
        chargeType: widget.quote.chargeType.code,
        purposeCode: widget.purposeCode,
        purposeText: widget.purposeText,
        sourceOfFunds: widget.sourceOfFunds,
        pin: pin,
        idempotencyKey: idempotencyKey,
      );

      // Invalidate list so tracker updates
      ref.invalidate(internationalTransfersProvider);

      if (mounted) {
        Navigator.of(context).pop(tx);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quoteState = ref.watch(internationalQuoteProvider);
    final q = widget.quote;
    final secondsLeft = quoteState.remainingSeconds;
    final isExpired = secondsLeft <= 0;

    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        left: 20,
        right: 20,
        top: 20,
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'បញ្ជាក់ការផ្ទេរប្រាក់ទៅក្រៅប្រទេស',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'Confirm International Wire Transfer',
                        style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 60-Second Countdown Timer Card
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: isExpired
                    ? Colors.red.withAlpha(25)
                    : theme.colorScheme.primary.withAlpha(20),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isExpired ? Colors.red : theme.colorScheme.primary.withAlpha(100),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isExpired ? Icons.timer_off : Icons.timer,
                    color: isExpired ? Colors.red : theme.colorScheme.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isExpired
                          ? 'តម្លៃប្តូរប្រាក់ផុតកំណត់ (Quote Expired)'
                          : 'អត្រាប្តូរប្រាក់ជាប់សោរក្នុងរយ:ពេល: $secondsLeft វិនាទី',
                      style: TextStyle(
                        color: isExpired ? Colors.red : theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Summary Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.cardColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.withAlpha(40)),
              ),
              child: Column(
                children: [
                  _buildRow('អ្នកទទួល (Beneficiary)', q.beneficiaryName, isBold: true),
                  _buildRow('ធនាគារ (Bank)', '${q.beneficiaryBank} (${q.beneficiaryCountry})'),
                  const Divider(height: 16),
                  _buildRow('ចំនួនផ្ញើ (Send Amount)', '${q.sendAmountMinor / 100} ${q.fromCurrency}'),
                  _buildRow('អត្រាប្តូរប្រាក់ (Rate)', '1 ${q.fromCurrency} = ${q.rateDisplay.toStringAsFixed(4)} ${q.toCurrency}'),
                  _buildRow('ចំនួនទទួលបាន (Recipient Gets)', '${q.receiveAmountMinor / 100} ${q.toCurrency}', isHighlighted: true),
                  const Divider(height: 16),
                  _buildRow('ថ្លៃសេវាផ្ទេរ (Transfer Fee)', '${q.feeMinor / 100} ${q.fromCurrency}'),
                  if (q.chargeType == SwiftChargeType.our)
                    _buildRow('ថ្លៃធនាគារអន្តរការី (Intermediary Fee)', '${q.intermediaryFeeMinor / 100} ${q.fromCurrency}'),
                  _buildRow('ប្រភេទបង់សេវា (Charge Type)', q.chargeType.labelKm),
                  _buildRow('រយៈពេលទៅដល់ (Estimated Arrival)', '១ ទៅ ២ ថ្ងៃធ្វើការ (~${q.estimatedArrival.day}/${q.estimatedArrival.month})'),
                  const Divider(height: 16),
                  _buildRow(
                    'សរុបកាត់ពីកុង (Total Debit)',
                    '${q.totalDebitMinor / 100} ${q.fromCurrency}',
                    isBold: true,
                    isLarge: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Step-up Security PIN Entry
            Text(
              'លេខកូដសម្ងាត់ផ្ទៀងផ្ទាត់ (Step-up Security PIN)',
              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: _pinController,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(
                hintText: 'បញ្ចូលលេខកូដ PIN ៤-៦ ខ្ទង់របស់អ្នក',
                prefixIcon: Icon(Icons.lock_outline),
                border: OutlineInputBorder(),
              ),
            ),

            if (_errorMessage != null) ...[
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                style: const TextStyle(color: Colors.red, fontSize: 13),
              ),
            ],
            const SizedBox(height: 16),

            // Actions
            ElevatedButton(
              onPressed: (isExpired || _isSubmitting) ? null : _handleConfirm,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _isSubmitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('ផ្ទេរប្រាក់ឥឡូវនេះ (Confirm & Wire Funds)'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(
    String label,
    String value, {
    bool isBold = false,
    bool isHighlighted = false,
    bool isLarge = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: isLarge ? 15 : 13,
                color: Colors.grey[600],
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: isLarge ? 17 : 14,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color: isHighlighted ? Colors.green : null,
            ),
          ),
        ],
      ),
    );
  }
}

