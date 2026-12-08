import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/app_colors.dart';
import '../domain/fx_models.dart';

class CurrencyExchangeReceiptScreen extends StatelessWidget {
  final FxConversionResult result;

  const CurrencyExchangeReceiptScreen({super.key, required this.result});

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd/MM/yyyy HH:mm:ss');
    final formattedDate = dateFormat.format(result.createdAt);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          context.go(AppRoutes.multiCurrency);
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: const Text('បង្កាន់ដៃប្តូរប្រាក់ (Receipt)'),
          actions: [
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => context.go(AppRoutes.multiCurrency),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            // Success Icon & Title
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.success, width: 2),
                ),
                child: const Icon(Icons.check, color: AppColors.success, size: 40),
              ),
            ),
            const SizedBox(height: 16),
            const Center(
              child: Text(
                'ការប្តូរប្រាក់ជោគជ័យ!',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 4),
            const Center(
              child: Text(
                'Exchange Completed Successfully',
                style: TextStyle(fontSize: 13, color: Colors.white54),
              ),
            ),
            const SizedBox(height: 24),

            // Received Amount Highlight
            Center(
              child: Text(
                '+ ${result.toAmount.toStringAsFixed(result.toCurrency == 'KHR' || result.toCurrency == 'JPY' ? 0 : 2)} ${result.toCurrency}',
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: AppColors.success,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Details Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white10),
              ),
              child: Column(
                children: [
                  _infoRow('លេខកូដប្រតិបត្តិការ', result.conversionId.substring(0, result.conversionId.length.clamp(0, 18))),
                  const Divider(color: Colors.white10, height: 24),
                  _infoRow('កាលបរិច្ឆេទ', formattedDate),
                  const Divider(color: Colors.white10, height: 24),
                  _infoRow(
                    'ចំនួនដកចេញ (From)',
                    '- ${result.fromAmount.toStringAsFixed(result.fromCurrency == 'KHR' || result.fromCurrency == 'JPY' ? 0 : 2)} ${result.fromCurrency}',
                    valueColor: AppColors.warning,
                  ),
                  const Divider(color: Colors.white10, height: 24),
                  _infoRow(
                    'ចំនួនទទួលបាន (To)',
                    '+ ${result.toAmount.toStringAsFixed(result.toCurrency == 'KHR' || result.toCurrency == 'JPY' ? 0 : 2)} ${result.toCurrency}',
                    valueColor: AppColors.success,
                  ),
                  const Divider(color: Colors.white10, height: 24),
                  _infoRow(
                    'អត្រាប្តូរប្រាក់',
                    '1 ${result.fromCurrency} = ${result.rate.toStringAsFixed(result.toCurrency == 'KHR' || result.toCurrency == 'JPY' ? 0 : 4)} ${result.toCurrency}',
                  ),
                  const Divider(color: Colors.white10, height: 24),
                  _infoRow('ថ្លៃសេវា', 'ឥតគិតថ្លៃ (Free)', valueColor: AppColors.success),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Done Button
            ElevatedButton(
              onPressed: () => context.go(AppRoutes.multiCurrency),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text(
                'រួចរាល់ (Done)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: Colors.white54, fontSize: 13),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: valueColor ?? Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
      ],
    );
  }
}

