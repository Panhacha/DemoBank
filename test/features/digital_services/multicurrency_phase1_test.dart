import 'package:demo_bank_app/core/theme/app_theme.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/digital_services/data/supabase_multicurrency_repository.dart';
import 'package:demo_bank_app/features/digital_services/domain/currency_models.dart';
import 'package:demo_bank_app/features/digital_services/presentation/multicurrency_overview_screen.dart';
import 'package:demo_bank_app/features/digital_services/presentation/multicurrency_providers.dart';
import 'package:demo_bank_app/features/digital_services/presentation/widgets/open_currency_account_sheet.dart';
import 'package:demo_bank_app/features/digital_services/presentation/widgets/rate_history_bottom_sheet.dart';
import 'package:demo_bank_app/features/security/domain/kyc_models.dart';
import 'package:demo_bank_app/features/security/presentation/kyc_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Module 9 Phase 1: Multi-Currency Money & Utility Tests', () {
    test('Formats USD and KHR correctly with integer minor units', () {
      final usd = Money.fromMinor(BigInt.from(125050), CurrencyCode.usd);
      expect(usd.formatBanking(), '1,250.50 USD');

      final khr = Money.fromMinor(BigInt.from(500000000), CurrencyCode.khr);
      expect(khr.formatBanking(), '៛ 5,000,000');
    });

    test('Formats THB, EUR, and JPY according to standard bank format', () {
      final thb = Money.fromMinor(BigInt.from(1500000), CurrencyCode.thb);
      expect(thb.formatBanking(), '15,000 THB');

      final jpy = Money.fromMinor(BigInt.from(1550000), CurrencyCode.jpy);
      expect(jpy.formatBanking(), '¥ 15,500');

      final eur = Money.fromMinor(BigInt.from(9250), CurrencyCode.eur);
      expect(eur.formatBanking(), '92.50 EUR');
    });

    test('CurrencyCode.fromCode / fromIso recognizes all 8 supported currencies', () {
      expect(CurrencyCode.fromIso('USD'), CurrencyCode.usd);
      expect(CurrencyCode.fromIso('KHR'), CurrencyCode.khr);
      expect(CurrencyCode.fromIso('THB'), CurrencyCode.thb);
      expect(CurrencyCode.fromIso('EUR'), CurrencyCode.eur);
      expect(CurrencyCode.fromIso('CNY'), CurrencyCode.cny);
      expect(CurrencyCode.fromIso('SGD'), CurrencyCode.sgd);
      expect(CurrencyCode.fromIso('GBP'), CurrencyCode.gbp);
      expect(CurrencyCode.fromIso('JPY'), CurrencyCode.jpy);
    });
  });

  group('Module 9 Phase 1: Domain Models & FxRate math', () {
    test('FxRate scaled integer math calculates mid, buy, and sell rates correctly', () {
      // 1 USD = 4,050.00 KHR with 40bp spread
      final rate = FxRate(
        baseCurrency: 'USD',
        quoteCurrency: 'KHR',
        nameKm: 'រៀលខ្មែរ',
        nameEn: 'Khmer Riel',
        symbol: '៛',
        flagEmoji: '🇰🇭',
        minorUnitExponent: 0,
        midRateScaled: BigInt.from(4050000000),
        buyRateScaled: BigInt.from(4033800000),
        sellRateScaled: BigInt.from(4066200000),
        buySpreadBp: 40,
        sellSpreadBp: 40,
        validFrom: DateTime.now(),
      );

      expect(rate.midRate, 4050.0);
      expect(rate.buyRate, 4033.8);
      expect(rate.sellRate, 4066.2);
      expect(rate.formatRate(rate.midRate), '4050');
    });

    test('MultiCurrencyOverview groups accounts by currency properly', () {
      final json = {
        'user_id': 'u1',
        'estimate_base_currency': 'USD',
        'approx_total_base_minor': '290759',
        'estimate_disclaimer_km': 'ការប៉ាន់ស្មានតែប៉ុណ្ណោះ មិនមែនជាការប្តូរប្រាក់ជាក់ស្តែងឡើយ',
        'estimate_disclaimer_en': 'Estimate only, not an actual conversion',
        'accounts': [
          {
            'id': 'a1',
            'account_no': '123456789',
            'currency': 'USD',
            'currency_name_km': 'ដុល្លារអាមេរិក',
            'currency_name_en': 'US Dollar',
            'currency_symbol': '\$',
            'currency_flag': '🇺🇸',
            'minor_unit_exponent': 2,
            'balance': 1000.0,
            'balance_minor': '100000',
            'type': 'primary',
            'status': 'active',
          },
          {
            'id': 'a2',
            'account_no': '987654321',
            'currency': 'THB',
            'currency_name_km': 'បាតថៃ',
            'currency_name_en': 'Thai Baht',
            'currency_symbol': '฿',
            'currency_flag': '🇹🇭',
            'minor_unit_exponent': 2,
            'balance': 5000.0,
            'balance_minor': '500000',
            'type': 'savings',
            'status': 'active',
          },
        ],
      };

      final overview = MultiCurrencyOverview.fromJson(json);
      expect(overview.groups.length, 2);
      expect(overview.groups.any((g) => g.currency == 'USD'), isTrue);
      expect(overview.groups.any((g) => g.currency == 'THB'), isTrue);
      expect(overview.formattedApproxTotal, '2,907.59 USD');
    });
  });

  group('Module 9 Phase 1: UI & Screen Flows', () {
    testWidgets('MultiCurrencyOverviewScreen renders portfolio card, disclaimer, and groups',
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
            home: const MultiCurrencyOverviewScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Header
      expect(find.text('ពហុរូបិយប័ណ្ណ'), findsOneWidget);
      expect(find.text('Multi-Currency Portfolio'), findsOneWidget);

      // Verify Portfolio Estimated Card & Disclaimer
      expect(find.text('សមតុល្យប៉ាន់ស្មានសរុប'), findsOneWidget);
      expect(
        find.text('ការប៉ាន់ស្មានតែប៉ុណ្ណោះ មិនមែនជាការប្តូរប្រាក់ជាក់ស្តែងឡើយ'),
        findsOneWidget,
      );

      // Verify Action buttons
      expect(find.byKey(const Key('btn_open_currency_account')), findsOneWidget);
      expect(find.byKey(const Key('btn_fx_exchange_shortcut')), findsOneWidget);

      // Verify Currency groups are rendered (USD and KHR visible at top of list)
      expect(find.text('ដុល្លារអាមេរិក (USD)'), findsOneWidget);
      expect(find.text('រៀលខ្មែរ (KHR)'), findsOneWidget);

      // Scroll to reveal THB and Rates
      await tester.scrollUntilVisible(
        find.text('បាតថៃ (THB)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('បាតថៃ (THB)'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('អត្រាប្តូរប្រាក់ទីផ្សារ (FX Rates)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('អត្រាប្តូរប្រាក់ទីផ្សារ (FX Rates)'), findsOneWidget);
      expect(find.text('USD/KHR'), findsOneWidget);
      expect(find.text('USD/THB'), findsOneWidget);
    });

    testWidgets('RateHistoryBottomSheet displays 30-day trend chart and rates',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));

      final rate = FxRate(
        baseCurrency: 'USD',
        quoteCurrency: 'THB',
        nameKm: 'បាតថៃ',
        nameEn: 'Thai Baht',
        symbol: '฿',
        flagEmoji: '🇹🇭',
        minorUnitExponent: 2,
        midRateScaled: BigInt.from(35500000),
        buyRateScaled: BigInt.from(35322500),
        sellRateScaled: BigInt.from(35677500),
        buySpreadBp: 50,
        sellSpreadBp: 50,
        validFrom: DateTime.now(),
      );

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
              body: RateHistoryBottomSheet(rate: rate),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('USD/THB'), findsOneWidget);
      expect(find.text('បាតថៃ (Thai Baht)'), findsOneWidget);
      expect(find.text('ទិញចូល (Buy)'), findsOneWidget);
      expect(find.text('លក់ចេញ (Sell)'), findsOneWidget);
      expect(find.text('និន្នាការ ៣០ ថ្ងៃកន្លងមក (30-Day Rate Trend)'), findsOneWidget);
    });

    testWidgets('OpenCurrencyAccountSheet displays KYC warning when KYC level is 0',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            multiCurrencyRepositoryProvider.overrideWithValue(
              SupabaseMultiCurrencyRepository(),
            ),
            kycLimitsProvider.overrideWith((ref) async => const KycLimits(
                  level: KycLevel.none,
                  status: KycStatus.notStarted,
                  dailyLimitUsdMinor: 10000,
                  perTxLimitUsdMinor: 5000,
                  dailyLimitKhrMinor: 400000,
                  perTxLimitKhrMinor: 200000,
                  spentTodayUsdMinor: 0,
                  spentTodayKhrMinor: 0,
                  remainingTodayUsdMinor: 10000,
                  remainingTodayKhrMinor: 400000,
                  allowVirtualCard: false,
                  allowPhysicalCard: false,
                  allowInternational: false,
                )),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const Scaffold(
              body: OpenCurrencyAccountSheet(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('បើកគណនីរូបិយប័ណ្ណថ្មី'), findsOneWidget);
      expect(
        find.textContaining('ការបើកគណនីរូបិយប័ណ្ណបរទេសទាមទារការផ្ទៀងផ្ទាត់អត្តសញ្ញាណប័ណ្ណ'),
        findsOneWidget,
      );
      expect(find.text('ជ្រើសរើសរូបិយប័ណ្ណ (Select Currency)'), findsOneWidget);
      expect(find.text('សន្សំ (Savings)'), findsOneWidget);
      expect(find.text('ចរន្ត (Current)'), findsOneWidget);
    });
  });
}
