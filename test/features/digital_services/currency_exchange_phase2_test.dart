import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:demo_bank_app/core/theme/app_theme.dart';
import 'package:demo_bank_app/features/digital_services/data/supabase_multicurrency_repository.dart';
import 'package:demo_bank_app/features/digital_services/domain/currency_models.dart';
import 'package:demo_bank_app/features/digital_services/domain/fx_models.dart';
import 'package:demo_bank_app/features/digital_services/presentation/currency_exchange_receipt_screen.dart';
import 'package:demo_bank_app/features/digital_services/presentation/currency_exchange_screen.dart';
import 'package:demo_bank_app/features/digital_services/presentation/multicurrency_providers.dart';
import 'package:demo_bank_app/features/digital_services/presentation/widgets/fx_confirm_sheet.dart';

void main() {
  group('Module 9 Phase 2: FX Models & Quote Logic', () {
    test('FxQuote parses and formats amounts and rates properly', () {
      final json = {
        'quote_id': 'q-123',
        'from_currency': 'USD',
        'to_currency': 'KHR',
        'from_amount': 50.0,
        'to_amount': 201690.0,
        'from_amount_minor': '5000',
        'to_amount_minor': '20169000',
        'rate_scaled': '4033800000',
        'rate': 4033.8,
        'fee_minor': '0',
        'spread_bp': 40,
        'expires_at': DateTime.now().add(const Duration(seconds: 50)).toIso8601String(),
        'seconds_remaining': 50,
      };

      final quote = FxQuote.fromJson(json);
      expect(quote.quoteId, 'q-123');
      expect(quote.fromCurrency, 'USD');
      expect(quote.toCurrency, 'KHR');
      expect(quote.fromAmount, 50.0);
      expect(quote.formattedRate, '4034');
      expect(quote.formattedFromAmount, '50.00 USD');
      expect(quote.isExpired, isFalse);
    });

    test('FxConversionResult parses transaction IDs and idempotent replay', () {
      final json = {
        'conversion_id': 'conv-999',
        'from_currency': 'USD',
        'to_currency': 'THB',
        'from_amount': 100.0,
        'to_amount': 3532.0,
        'rate_scaled': '35320000',
        'rate': 35.32,
        'transaction_out_id': 'tx-1',
        'transaction_in_id': 'tx-2',
        'created_at': DateTime.now().toIso8601String(),
        'idempotent_replay': true,
      };

      final result = FxConversionResult.fromJson(json);
      expect(result.conversionId, 'conv-999');
      expect(result.idempotentReplay, isTrue);
      expect(result.rate, 35.32);
    });
  });

  group('Module 9 Phase 2: CurrencyExchangeScreen & Confirmation UI', () {
    testWidgets('CurrencyExchangeScreen renders from/to accounts, amount input, and handles quote',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            multiCurrencyRepositoryProvider.overrideWithValue(
              SupabaseMultiCurrencyRepository(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const CurrencyExchangeScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Header
      expect(find.text('ប្តូរប្រាក់ (FX Exchange)'), findsOneWidget);
      expect(find.text('In-App Currency Conversion'), findsOneWidget);

      // Verify From and To account cards
      expect(find.text('ពីគណនី (From Account)'), findsOneWidget);
      expect(find.text('ទៅកាន់គណនី (To Account)'), findsOneWidget);
      expect(find.byKey(const Key('btn_swap_currencies')), findsOneWidget);

      // Verify Amount Input field
      expect(find.byKey(const Key('input_fx_amount')), findsOneWidget);

      // Enter amount: 50.0
      await tester.enterText(find.byKey(const Key('input_fx_amount')), '50');
      await tester.pumpAndSettle();

      // Quote should be requested and displayed
      expect(find.text('សម្រង់តម្លៃ (Locked Quote)'), findsOneWidget);
      expect(find.textContaining('អត្រាប្តូរប្រាក់'), findsOneWidget);
      expect(find.textContaining('ចំនួនទទួលបាន'), findsOneWidget);

      // Verify Review button is enabled
      expect(find.byKey(const Key('btn_review_exchange')), findsOneWidget);
    });

    testWidgets('FxConfirmSheet displays locked quote details, requires PIN, and verifies',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));

      final quote = FxQuote(
        quoteId: 'q-test-1',
        fromCurrency: 'USD',
        toCurrency: 'KHR',
        fromAmount: 50.0,
        toAmount: 201690.0,
        fromAmountMinor: BigInt.from(5000),
        toAmountMinor: BigInt.from(20169000),
        rateScaled: BigInt.from(4033800000),
        rate: 4033.8,
        feeMinor: BigInt.zero,
        spreadBp: 40,
        expiresAt: DateTime.now().add(const Duration(seconds: 45)),
        secondsRemaining: 45,
      );

      final fromAccount = MultiCurrencyAccountItem(
        id: 'acc-usd',
        accountNo: '123456789',
        currency: 'USD',
        currencyNameKm: 'ដុល្លារអាមេរិក',
        currencyNameEn: 'US Dollar',
        currencySymbol: '\$',
        currencyFlag: '🇺🇸',
        minorUnitExponent: 2,
        balance: 1000.0,
        balanceMinor: BigInt.from(100000),
        type: 'primary',
        status: 'active',
        createdAt: DateTime.now(),
      );

      final toAccount = MultiCurrencyAccountItem(
        id: 'acc-khr',
        accountNo: '987654321',
        currency: 'KHR',
        currencyNameKm: 'រៀលខ្មែរ',
        currencyNameEn: 'Khmer Riel',
        currencySymbol: '៛',
        currencyFlag: '🇰🇭',
        minorUnitExponent: 0,
        balance: 4000000.0,
        balanceMinor: BigInt.from(400000000),
        type: 'savings',
        status: 'active',
        createdAt: DateTime.now(),
      );

      bool successCalled = false;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            multiCurrencyRepositoryProvider.overrideWithValue(
              SupabaseMultiCurrencyRepository(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              body: FxConfirmSheet(
                quote: quote,
                fromAccount: fromAccount,
                toAccount: toAccount,
                onSuccess: () {
                  successCalled = true;
                },
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('ផ្ទៀងផ្ទាត់ការប្តូរប្រាក់'), findsOneWidget);
      expect(find.textContaining('អត្រាប្តូរប្រាក់ចាក់សោ'), findsOneWidget);
      expect(find.text('ឥតគិតថ្លៃ (Free)'), findsOneWidget);
      expect(find.text('បញ្ចូលលេខសម្ងាត់ PIN ដើម្បីបញ្ជាក់'), findsOneWidget);

      // Enter 6-digit PIN
      await tester.enterText(find.byType(TextField), '123456');
      await tester.pump();

      // Tap Confirm Exchange
      await tester.tap(find.byKey(const Key('btn_confirm_exchange_sheet')));
      await tester.pumpAndSettle();

      expect(successCalled, isTrue);
    });

    testWidgets('CurrencyExchangeReceiptScreen renders conversion receipt properly',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));

      final result = FxConversionResult(
        conversionId: 'CONV-2026-99999',
        fromCurrency: 'USD',
        toCurrency: 'KHR',
        fromAmount: 50.0,
        toAmount: 201690.0,
        rateScaled: BigInt.from(4033800000),
        rate: 4033.8,
        transactionOutId: 'tx-out-1',
        transactionInId: 'tx-in-2',
        createdAt: DateTime.now(),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: CurrencyExchangeReceiptScreen(result: result),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('បង្កាន់ដៃប្តូរប្រាក់ (Receipt)'), findsOneWidget);
      expect(find.text('ការប្តូរប្រាក់ជោគជ័យ!'), findsOneWidget);
      expect(find.text('+ 201690 KHR'), findsNWidgets(2));
      expect(find.text('- 50.00 USD'), findsOneWidget);
      expect(find.text('ឥតគិតថ្លៃ (Free)'), findsOneWidget);
      expect(find.text('រួចរាល់ (Done)'), findsOneWidget);
    });
  });
}

