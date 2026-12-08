import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/currency_models.dart';
import '../domain/fx_models.dart';
import '../domain/international_transfer_models.dart';
import '../domain/multicurrency_repository.dart';

class SupabaseMultiCurrencyRepository implements MultiCurrencyRepository {
  final SupabaseClient? client;

  SupabaseMultiCurrencyRepository({this.client});

  SupabaseClient? get _safeClient {
    try {
      return client ?? (Supabase.instance.isInitialized ? Supabase.instance.client : null);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<CurrencyInfo>> getSupportedCurrencies() async {
    final client = _safeClient;
    if (client != null) {
      try {
        final res = await client
            .from('currencies')
            .select()
            .eq('is_active', true)
            .order('sort_order', ascending: true);
        return (res as List<dynamic>)
            .map((e) => CurrencyInfo.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (e) {
        debugPrint('SupabaseMultiCurrencyRepository.getSupportedCurrencies fallback: $e');
      }
    }
    return _demoCurrencies;
  }

  @override
  Future<List<FxRate>> getFxRates({String base = 'USD'}) async {
    final client = _safeClient;
    if (client != null) {
      try {
        final res = await client.rpc('get_fx_rates', params: {'p_base': base});
        return (res as List<dynamic>)
            .map((e) => FxRate.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (e) {
        debugPrint('SupabaseMultiCurrencyRepository.getFxRates fallback: $e');
      }
    }
    return _demoFxRates;
  }

  @override
  Future<List<RateHistoryPoint>> getRateHistory({
    String base = 'USD',
    String quote = 'KHR',
    int days = 30,
  }) async {
    final client = _safeClient;
    if (client != null) {
      try {
        final res = await client.rpc('get_rate_history', params: {
          'p_base': base,
          'p_quote': quote,
          'p_days': days,
        });
        return (res as List<dynamic>)
            .map((e) => RateHistoryPoint.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (e) {
        debugPrint('SupabaseMultiCurrencyRepository.getRateHistory fallback: $e');
      }
    }
    return _generateDemoRateHistory(days);
  }

  @override
  Future<MultiCurrencyOverview> getMultiCurrencyOverview({
    String? estimateBase,
  }) async {
    final client = _safeClient;
    if (client != null && client.auth.currentUser != null) {
      try {
        final params = <String, dynamic>{
          'p_user_id': client.auth.currentUser!.id,
        };
        if (estimateBase != null) {
          params['p_estimate_base'] = estimateBase;
        }
        final res = await client.rpc('get_multicurrency_overview', params: params);
        return MultiCurrencyOverview.fromJson(res as Map<String, dynamic>);
      } catch (e) {
        debugPrint('SupabaseMultiCurrencyRepository.getMultiCurrencyOverview fallback: $e');
      }
    }
    return _demoOverview(estimateBase ?? 'USD');
  }

  @override
  Future<Map<String, dynamic>> openCurrencyAccount({
    required String currency,
    String type = 'savings',
    String? nickname,
    String? stepUpToken,
  }) async {
    final client = _safeClient;
    if (client != null && client.auth.currentUser != null) {
      final res = await client.rpc('open_currency_account', params: {
        'p_currency': currency,
        'p_account_type': type,
        'p_nickname': nickname,
        'p_step_up_token': stepUpToken,
      });
      return Map<String, dynamic>.from(res as Map);
    }

    // Mock open account in test / offline mode
    return {
      'account_id': 'demo-acc-${DateTime.now().millisecondsSinceEpoch}',
      'account_no': '987${(100000 + DateTime.now().millisecond).toString()}',
      'currency': currency,
      'status': 'active',
    };
  }

  @override
  Future<void> setUserCurrencyPreference({
    required String baseCurrency,
    required String defaultPaymentCurrency,
  }) async {
    final client = _safeClient;
    if (client != null && client.auth.currentUser != null) {
      await client.rpc('set_user_currency_preference', params: {
        'p_base_display_currency': baseCurrency,
        'p_default_payment_currency': defaultPaymentCurrency,
      });
    }
  }

  @override
  Future<FxQuote> getFxQuote({
    required String fromCurrency,
    required String toCurrency,
    double? fromAmount,
    double? toAmount,
  }) async {
    final client = _safeClient;
    if (client != null && client.auth.currentUser != null) {
      try {
        final params = <String, dynamic>{
          'p_from_currency': fromCurrency,
          'p_to_currency': toCurrency,
        };
        if (fromAmount != null) params['p_from_amount'] = fromAmount;
        if (toAmount != null) params['p_to_amount'] = toAmount;

        final res = await client.rpc('get_fx_quote', params: params);
        return FxQuote.fromJson(Map<String, dynamic>.from(res as Map));
      } catch (e) {
        debugPrint('SupabaseMultiCurrencyRepository.getFxQuote fallback: $e');
      }
    }

    // Demo fallback quote
    return _generateDemoQuote(
      fromCurrency: fromCurrency,
      toCurrency: toCurrency,
      fromAmount: fromAmount,
      toAmount: toAmount,
    );
  }

  @override
  Future<FxConversionResult> executeFxConversion({
    required String quoteId,
    required String fromAccountId,
    required String toAccountId,
    required String idempotencyKey,
    String? pin,
    String? stepUpToken,
  }) async {
    final client = _safeClient;
    if (client != null && client.auth.currentUser != null) {
      final res = await client.rpc('execute_fx_conversion', params: {
        'p_quote_id': quoteId,
        'p_from_account_id': fromAccountId,
        'p_to_account_id': toAccountId,
        'p_idempotency_key': idempotencyKey,
        'p_pin': pin,
        'p_step_up_token': stepUpToken,
      });
      return FxConversionResult.fromJson(Map<String, dynamic>.from(res as Map));
    }

    // Demo fallback conversion
    return FxConversionResult(
      conversionId: 'demo-conv-${DateTime.now().millisecondsSinceEpoch}',
      fromCurrency: 'USD',
      toCurrency: 'KHR',
      fromAmount: 100.0,
      toAmount: 403380.0,
      rateScaled: BigInt.from(4033800000),
      rate: 4033.8,
      transactionOutId: 'demo-tx-out',
      transactionInId: 'demo-tx-in',
      createdAt: DateTime.now(),
    );
  }

  @override
  Future<List<FxConversionHistoryItem>> getConversionHistory({int limit = 20}) async {
    final client = _safeClient;
    if (client != null && client.auth.currentUser != null) {
      try {
        final res = await client.rpc('get_fx_conversion_history', params: {
          'p_limit': limit,
        });
        return (res as List<dynamic>)
            .map((e) => FxConversionHistoryItem.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (e) {
        debugPrint('SupabaseMultiCurrencyRepository.getConversionHistory fallback: $e');
      }
    }
    return _demoConversionHistory;
  }

  static FxQuote _generateDemoQuote({
    required String fromCurrency,
    required String toCurrency,
    double? fromAmount,
    double? toAmount,
  }) {
    // 1 USD = 4050 KHR, 1 USD = 35.5 THB, 1 USD = 0.92 EUR
    double rate = 1.0;
    if (fromCurrency == 'USD' && toCurrency == 'KHR') {
      rate = 4033.8;
    } else if (fromCurrency == 'KHR' && toCurrency == 'USD') {
      rate = 1.0 / 4066.2;
    } else if (fromCurrency == 'USD' && toCurrency == 'THB') {
      rate = 35.32;
    } else if (fromCurrency == 'THB' && toCurrency == 'USD') {
      rate = 1.0 / 35.68;
    } else if (fromCurrency == 'USD' && toCurrency == 'EUR') {
      rate = 0.917;
    } else if (fromCurrency == 'EUR' && toCurrency == 'USD') {
      rate = 1.087;
    } else if (fromCurrency == 'USD' && toCurrency == 'JPY') {
      rate = 154.3;
    } else if (fromCurrency == 'JPY' && toCurrency == 'USD') {
      rate = 1.0 / 155.7;
    }

    final inAmt = fromAmount ?? (toAmount != null ? toAmount / rate : 100.0);
    final outAmt = toAmount ?? (inAmt * rate);

    final fromMinor = BigInt.from((inAmt * 100).toInt());
    final toMinor = BigInt.from((outAmt * 100).toInt());
    final rateScaled = BigInt.from((rate * 1000000).toInt());

    return FxQuote(
      quoteId: 'quote-demo-${DateTime.now().millisecondsSinceEpoch}',
      fromCurrency: fromCurrency,
      toCurrency: toCurrency,
      fromAmount: inAmt,
      toAmount: outAmt,
      fromAmountMinor: fromMinor,
      toAmountMinor: toMinor,
      rateScaled: rateScaled,
      rate: rate,
      feeMinor: BigInt.zero,
      spreadBp: 40,
      expiresAt: DateTime.now().add(const Duration(seconds: 60)),
      secondsRemaining: 60,
    );
  }

  static final List<FxConversionHistoryItem> _demoConversionHistory = [
    FxConversionHistoryItem(
      id: 'conv-1',
      fromCurrency: 'USD',
      toCurrency: 'KHR',
      fromAmount: 50.0,
      toAmount: 201690.0,
      rateScaled: BigInt.from(4033800000),
      createdAt: DateTime.now().subtract(const Duration(hours: 4)),
    ),
    FxConversionHistoryItem(
      id: 'conv-2',
      fromCurrency: 'USD',
      toCurrency: 'THB',
      fromAmount: 100.0,
      toAmount: 3532.0,
      rateScaled: BigInt.from(35320000),
      createdAt: DateTime.now().subtract(const Duration(days: 2)),
    ),
  ];

  // Demo Fallback Data for offline / test environments
  static final List<CurrencyInfo> _demoCurrencies = [
    const CurrencyInfo(code: 'USD', nameKm: 'ដុល្លារអាមេរិក', nameEn: 'US Dollar', symbol: '\$', minorUnitExponent: 2, flagEmoji: '🇺🇸', sortOrder: 1),
    const CurrencyInfo(code: 'KHR', nameKm: 'រៀលខ្មែរ', nameEn: 'Khmer Riel', symbol: '៛', minorUnitExponent: 0, flagEmoji: '🇰🇭', sortOrder: 2),
    const CurrencyInfo(code: 'THB', nameKm: 'បាតថៃ', nameEn: 'Thai Baht', symbol: '฿', minorUnitExponent: 2, flagEmoji: '🇹🇭', sortOrder: 3),
    const CurrencyInfo(code: 'EUR', nameKm: 'អឺរ៉ូ', nameEn: 'Euro', symbol: '€', minorUnitExponent: 2, flagEmoji: '🇪🇺', sortOrder: 4),
    const CurrencyInfo(code: 'CNY', nameKm: 'យ័នចិន', nameEn: 'Chinese Yuan', symbol: '¥', minorUnitExponent: 2, flagEmoji: '🇨🇳', sortOrder: 5),
    const CurrencyInfo(code: 'SGD', nameKm: 'ដុល្លារសិង្ហបុរី', nameEn: 'Singapore Dollar', symbol: 'S\$', minorUnitExponent: 2, flagEmoji: '🇸🇬', sortOrder: 6),
    const CurrencyInfo(code: 'GBP', nameKm: 'ផោនអង់គ្លេស', nameEn: 'British Pound', symbol: '£', minorUnitExponent: 2, flagEmoji: '🇬🇧', sortOrder: 7),
    const CurrencyInfo(code: 'JPY', nameKm: 'យ៉េនជប៉ុន', nameEn: 'Japanese Yen', symbol: '¥', minorUnitExponent: 0, flagEmoji: '🇯🇵', sortOrder: 8),
  ];

  static final List<FxRate> _demoFxRates = [
    FxRate(
      baseCurrency: 'USD',
      quoteCurrency: 'KHR',
      nameKm: 'រៀលខ្មែរ',
      nameEn: 'Khmer Riel',
      symbol: '៛',
      flagEmoji: '🇰🇭',
      minorUnitExponent: 0,
      midRateScaled: BigInt.from(4050000000), // 4050 KHR
      buyRateScaled: BigInt.from(4033800000), // 4033.8 KHR
      sellRateScaled: BigInt.from(4066200000), // 4066.2 KHR
      buySpreadBp: 40,
      sellSpreadBp: 40,
      validFrom: DateTime.now(),
    ),
    FxRate(
      baseCurrency: 'USD',
      quoteCurrency: 'THB',
      nameKm: 'បាតថៃ',
      nameEn: 'Thai Baht',
      symbol: '฿',
      flagEmoji: '🇹🇭',
      minorUnitExponent: 2,
      midRateScaled: BigInt.from(35500000), // 35.50 THB
      buyRateScaled: BigInt.from(35322500), // 35.32 THB
      sellRateScaled: BigInt.from(35677500), // 35.68 THB
      buySpreadBp: 50,
      sellSpreadBp: 50,
      validFrom: DateTime.now(),
    ),
    FxRate(
      baseCurrency: 'USD',
      quoteCurrency: 'EUR',
      nameKm: 'អឺរ៉ូ',
      nameEn: 'Euro',
      symbol: '€',
      flagEmoji: '🇪🇺',
      minorUnitExponent: 2,
      midRateScaled: BigInt.from(920000), // 0.9200 EUR
      buyRateScaled: BigInt.from(917240),
      sellRateScaled: BigInt.from(922760),
      buySpreadBp: 30,
      sellSpreadBp: 30,
      validFrom: DateTime.now(),
    ),
    FxRate(
      baseCurrency: 'USD',
      quoteCurrency: 'CNY',
      nameKm: 'យ័នចិន',
      nameEn: 'Chinese Yuan',
      symbol: '¥',
      flagEmoji: '🇨🇳',
      minorUnitExponent: 2,
      midRateScaled: BigInt.from(7230000), // 7.23 CNY
      buyRateScaled: BigInt.from(7201080),
      sellRateScaled: BigInt.from(7258920),
      buySpreadBp: 40,
      sellSpreadBp: 40,
      validFrom: DateTime.now(),
    ),
    FxRate(
      baseCurrency: 'USD',
      quoteCurrency: 'JPY',
      nameKm: 'យ៉េនជប៉ុន',
      nameEn: 'Japanese Yen',
      symbol: '¥',
      flagEmoji: '🇯🇵',
      minorUnitExponent: 0,
      midRateScaled: BigInt.from(155000000), // 155 JPY
      buyRateScaled: BigInt.from(154302500),
      sellRateScaled: BigInt.from(155697500),
      buySpreadBp: 45,
      sellSpreadBp: 45,
      validFrom: DateTime.now(),
    ),
  ];

  static List<RateHistoryPoint> _generateDemoRateHistory(int days) {
    final now = DateTime.now();
    return List.generate(days, (index) {
      final date = now.subtract(Duration(days: days - 1 - index));
      final drift = 1.0 + (index * 0.001);
      final mid = BigInt.from((4050000000 * drift).toInt());
      return RateHistoryPoint(
        dayDate: date,
        midRateScaled: mid,
        buyRateScaled: BigInt.from((mid.toDouble() * 0.996).toInt()),
        sellRateScaled: BigInt.from((mid.toDouble() * 1.004).toInt()),
      );
    });
  }

  static MultiCurrencyOverview _demoOverview(String baseCurrency) {
    final accounts = [
      MultiCurrencyAccountItem(
        id: 'acc-usd-1',
        accountNo: '123456789',
        currency: 'USD',
        currencyNameKm: 'ដុល្លារអាមេរិក',
        currencyNameEn: 'US Dollar',
        currencySymbol: '\$',
        currencyFlag: '🇺🇸',
        minorUnitExponent: 2,
        balance: 1250.50,
        balanceMinor: BigInt.from(125050),
        type: 'primary',
        status: 'active',
        createdAt: DateTime.now().subtract(const Duration(days: 90)),
      ),
      MultiCurrencyAccountItem(
        id: 'acc-khr-1',
        accountNo: '234567890',
        currency: 'KHR',
        currencyNameKm: 'រៀលខ្មែរ',
        currencyNameEn: 'Khmer Riel',
        currencySymbol: '៛',
        currencyFlag: '🇰🇭',
        minorUnitExponent: 0,
        balance: 5000000.0,
        balanceMinor: BigInt.from(500000000), // x100 in minor representation
        type: 'savings',
        status: 'active',
        createdAt: DateTime.now().subtract(const Duration(days: 60)),
      ),
      MultiCurrencyAccountItem(
        id: 'acc-thb-1',
        accountNo: '345678901',
        currency: 'THB',
        currencyNameKm: 'បាតថៃ',
        currencyNameEn: 'Thai Baht',
        currencySymbol: '฿',
        currencyFlag: '🇹🇭',
        minorUnitExponent: 2,
        balance: 15000.00,
        balanceMinor: BigInt.from(1500000),
        type: 'savings',
        status: 'active',
        createdAt: DateTime.now().subtract(const Duration(days: 30)),
      ),
    ];

    // Groups
    final groups = [
      CurrencyAccountGroup(
        currency: 'USD',
        nameKm: 'ដុល្លារអាមេរិក',
        nameEn: 'US Dollar',
        symbol: '\$',
        flagEmoji: '🇺🇸',
        minorUnitExponent: 2,
        totalBalanceMinor: BigInt.from(125050),
        accounts: [accounts[0]],
      ),
      CurrencyAccountGroup(
        currency: 'KHR',
        nameKm: 'រៀលខ្មែរ',
        nameEn: 'Khmer Riel',
        symbol: '៛',
        flagEmoji: '🇰🇭',
        minorUnitExponent: 0,
        totalBalanceMinor: BigInt.from(500000000),
        accounts: [accounts[1]],
      ),
      CurrencyAccountGroup(
        currency: 'THB',
        nameKm: 'បាតថៃ',
        nameEn: 'Thai Baht',
        symbol: '฿',
        flagEmoji: '🇹🇭',
        minorUnitExponent: 2,
        totalBalanceMinor: BigInt.from(1500000),
        accounts: [accounts[2]],
      ),
    ];

    // Approx total: USD 1250.50 + KHR 5,000,000 (~$1234.56) + THB 15,000 (~$422.53) = ~$2907.59
    final approxTotalMinor = baseCurrency == 'KHR'
        ? BigInt.from(1177570000) // ~11,775,700 KHR
        : BigInt.from(290759); // ~$2,907.59 USD

    return MultiCurrencyOverview(
      userId: 'demo-user-id',
      estimateBaseCurrency: baseCurrency,
      approxTotalBaseMinor: approxTotalMinor,
      estimateDisclaimerKm: 'ការប៉ាន់ស្មានតែប៉ុណ្ណោះ មិនមែនជាការប្តូរប្រាក់ជាក់ស្តែងឡើយ',
      estimateDisclaimerEn: 'Estimate only, not an actual conversion',
      accounts: accounts,
      groups: groups,
    );
  }

  // ==========================================
  // Phase 4: International Transfer Implementation
  // ==========================================

  static final List<InternationalBeneficiary> _demoBeneficiaries = [
    InternationalBeneficiary(
      id: 'bene-1',
      userId: 'demo-user-id',
      fullName: 'Johnathan Edwards',
      country: 'United States',
      address: '742 Evergreen Terrace, Springfield, OR',
      bankName: 'JPMorgan Chase Bank, N.A.',
      swiftBic: 'CHASUS33XXX',
      ibanOrAccount: 'US64CHAS12345678901234',
      currency: 'USD',
      relationship: 'family',
      nickname: 'Dad (USA)',
      status: 'active',
      createdAt: DateTime.now().subtract(const Duration(days: 45)),
    ),
    InternationalBeneficiary(
      id: 'bene-2',
      userId: 'demo-user-id',
      fullName: 'Somchai Prasert',
      country: 'Thailand',
      address: '123 Sukhumvit Road, Khlong Toei, Bangkok',
      bankName: 'Kasikornbank PCL',
      swiftBic: 'KASITHBKXXX',
      ibanOrAccount: '004123456789',
      currency: 'THB',
      relationship: 'business',
      nickname: 'Supplier Bangkok',
      status: 'active',
      createdAt: DateTime.now().subtract(const Duration(days: 20)),
    ),
    InternationalBeneficiary(
      id: 'bene-3',
      userId: 'demo-user-id',
      fullName: 'Marie Dupont',
      country: 'France',
      address: '15 Rue de la Paix, 75002 Paris',
      bankName: 'BNP Paribas',
      swiftBic: 'BNPAFR21XXX',
      ibanOrAccount: 'FR7630004000011234567890185',
      currency: 'EUR',
      relationship: 'education',
      nickname: 'Paris University Tuition',
      status: 'active',
      createdAt: DateTime.now().subtract(const Duration(days: 10)),
    ),
  ];

  static final List<InternationalTransfer> _demoTransfers = [
    InternationalTransfer(
      id: 'tx-intl-101',
      userId: 'demo-user-id',
      fromAccountId: 'demo-acc-1',
      beneficiaryId: 'bene-3',
      beneficiaryName: 'Marie Dupont',
      beneficiaryBank: 'BNP Paribas',
      beneficiaryCountry: 'France',
      swiftBic: 'BNPAFR21XXX',
      ibanOrAccount: 'FR7630004000011234567890185',
      sendAmountMinor: 100000, // $1,000.00
      sendCurrency: 'USD',
      receiveAmountMinor: 91700, // 917.00 EUR
      receiveCurrency: 'EUR',
      rateScaled: 917000,
      feeMinor: 1500, // $15.00
      intermediaryFeeMinor: 1000, // $10.00
      chargeType: SwiftChargeType.our,
      purposeCode: TransferPurposeCode.educationTuition,
      purposeText: 'Fall Semester 2026 Tuition',
      sourceOfFunds: SourceOfFundsCode.salary,
      reference: 'SWIFT-EUR-261118-A789',
      status: InternationalTransferStatus.completed,
      statusHistory: [
        TransferStatusHistoryEntry(
          status: 'submitted',
          timestamp: DateTime.now().subtract(const Duration(days: 3)),
          noteKm: 'បានទទួលសំណើផ្ទេរប្រាក់តាមប្រព័ន្ធ SWIFT',
          noteEn: 'International transfer request submitted',
        ),
        TransferStatusHistoryEntry(
          status: 'in_transit',
          timestamp: DateTime.now().subtract(const Duration(days: 2)),
          noteKm: 'បានបញ្ជូនទៅកាន់បណ្តាញ SWIFT និងធនាគារអន្តរការី',
          noteEn: 'Dispatched to SWIFT network and correspondent bank',
        ),
        TransferStatusHistoryEntry(
          status: 'completed',
          timestamp: DateTime.now().subtract(const Duration(days: 1)),
          noteKm: 'ការផ្ទេរប្រាក់ជោគជ័យ ធនាគារគោលដៅបានទទួលប្រាក់',
          noteEn: 'Completed. Funds successfully credited by destination bank',
        ),
      ],
      estimatedArrival: DateTime.now().subtract(const Duration(days: 1)),
      swiftReference: 'SWIFT-EUR-261118-A789',
      createdAt: DateTime.now().subtract(const Duration(days: 3)),
      completedAt: DateTime.now().subtract(const Duration(days: 1)),
    ),
    InternationalTransfer(
      id: 'tx-intl-102',
      userId: 'demo-user-id',
      fromAccountId: 'demo-acc-1',
      beneficiaryId: 'bene-1',
      beneficiaryName: 'Johnathan Edwards',
      beneficiaryBank: 'JPMorgan Chase Bank, N.A.',
      beneficiaryCountry: 'United States',
      swiftBic: 'CHASUS33XXX',
      ibanOrAccount: 'US64CHAS12345678901234',
      sendAmountMinor: 50000, // $500.00
      sendCurrency: 'USD',
      receiveAmountMinor: 50000, // $500.00
      receiveCurrency: 'USD',
      rateScaled: 1000000,
      feeMinor: 1500,
      intermediaryFeeMinor: 1000,
      chargeType: SwiftChargeType.our,
      purposeCode: TransferPurposeCode.familySupport,
      purposeText: 'Monthly allowance for family',
      sourceOfFunds: SourceOfFundsCode.salary,
      reference: 'SWIFT-USD-261120-B123',
      status: InternationalTransferStatus.inTransit,
      statusHistory: [
        TransferStatusHistoryEntry(
          status: 'submitted',
          timestamp: DateTime.now().subtract(const Duration(hours: 12)),
          noteKm: 'បានទទួលសំណើផ្ទេរប្រាក់តាមប្រព័ន្ធ SWIFT',
          noteEn: 'International transfer request submitted',
        ),
        TransferStatusHistoryEntry(
          status: 'in_transit',
          timestamp: DateTime.now().subtract(const Duration(hours: 4)),
          noteKm: 'កំពុងចរាចរណ៍តាមបណ្តាញ SWIFT ទៅកាន់ JPMorgan Chase',
          noteEn: 'In transit via SWIFT network to JPMorgan Chase',
        ),
      ],
      estimatedArrival: DateTime.now().add(const Duration(days: 1)),
      swiftReference: 'SWIFT-USD-261120-B123',
      createdAt: DateTime.now().subtract(const Duration(hours: 12)),
    ),
  ];

  @override
  Future<List<InternationalBeneficiary>> getInternationalBeneficiaries() async {
    final client = _safeClient;
    if (client != null && client.auth.currentUser != null) {
      try {
        final res = await client.rpc('get_international_beneficiaries');
        if (res is List) {
          return res.map((e) => InternationalBeneficiary.fromJson(e as Map<String, dynamic>)).toList();
        }
      } catch (e) {
        debugPrint('SupabaseMultiCurrencyRepository.getInternationalBeneficiaries fallback: $e');
      }
    }
    return List.from(_demoBeneficiaries);
  }

  @override
  Future<InternationalBeneficiary> saveInternationalBeneficiary({
    String? id,
    required String fullName,
    required String country,
    required String address,
    required String bankName,
    required String swiftBic,
    required String ibanOrAccount,
    required String currency,
    String relationship = 'other',
    String? nickname,
  }) async {
    final client = _safeClient;
    if (client != null && client.auth.currentUser != null) {
      try {
        final res = await client.rpc('save_international_beneficiary', params: {
          'p_id': id,
          'p_full_name': fullName,
          'p_country': country,
          'p_address': address,
          'p_bank_name': bankName,
          'p_swift_bic': swiftBic,
          'p_iban_or_account': ibanOrAccount,
          'p_currency': currency,
          'p_relationship': relationship,
          'p_nickname': nickname,
        });
        return InternationalBeneficiary.fromJson(res as Map<String, dynamic>);
      } catch (e) {
        debugPrint('SupabaseMultiCurrencyRepository.saveInternationalBeneficiary fallback: $e');
      }
    }

    final newBene = InternationalBeneficiary(
      id: id ?? 'bene-${DateTime.now().millisecondsSinceEpoch}',
      userId: 'demo-user-id',
      fullName: fullName,
      country: country,
      address: address,
      bankName: bankName,
      swiftBic: swiftBic.toUpperCase(),
      ibanOrAccount: ibanOrAccount,
      currency: currency.toUpperCase(),
      relationship: relationship,
      nickname: nickname,
      status: 'active',
      createdAt: DateTime.now(),
    );

    final idx = _demoBeneficiaries.indexWhere((b) => b.id == id);
    if (idx >= 0) {
      _demoBeneficiaries[idx] = newBene;
    } else {
      _demoBeneficiaries.insert(0, newBene);
    }
    return newBene;
  }

  @override
  Future<bool> deleteInternationalBeneficiary(String id) async {
    final client = _safeClient;
    if (client != null && client.auth.currentUser != null) {
      try {
        final res = await client.rpc('delete_international_beneficiary', params: {'p_id': id});
        return res == true;
      } catch (e) {
        debugPrint('SupabaseMultiCurrencyRepository.deleteInternationalBeneficiary fallback: $e');
      }
    }
    _demoBeneficiaries.removeWhere((b) => b.id == id);
    return true;
  }

  @override
  Future<InternationalQuote> getInternationalQuote({
    required String fromAccountId,
    required String beneficiaryId,
    int? sendAmountMinor,
    int? receiveAmountMinor,
    String chargeType = 'OUR',
  }) async {
    final client = _safeClient;
    if (client != null && client.auth.currentUser != null) {
      try {
        final res = await client.rpc('get_international_quote', params: {
          'p_from_account_id': fromAccountId,
          'p_beneficiary_id': beneficiaryId,
          'p_send_amount_minor': sendAmountMinor,
          'p_receive_amount_minor': receiveAmountMinor,
          'p_charge_type': chargeType,
        });
        return InternationalQuote.fromJson(res as Map<String, dynamic>);
      } catch (e) {
        debugPrint('SupabaseMultiCurrencyRepository.getInternationalQuote fallback: $e');
      }
    }

    // Offline / Demo Quote Generator
    final bene = _demoBeneficiaries.firstWhere(
      (b) => b.id == beneficiaryId,
      orElse: () => _demoBeneficiaries.first,
    );

    final sendAmt = sendAmountMinor ?? 10000;
    double rate = 1.0;
    if (bene.currency == 'EUR') rate = 0.917;
    if (bene.currency == 'THB') rate = 35.32;
    if (bene.currency == 'KHR') rate = 4033.8;

    final recvAmt = (sendAmt * rate).toInt();
    final rateScaled = (rate * 1000000).toInt();
    const feeMinor = 1500; // $15.00
    const intermediaryFeeMinor = 1000; // $10.00
    final totalDebit = chargeType == 'OUR'
        ? sendAmt + feeMinor + intermediaryFeeMinor
        : (chargeType == 'SHA' ? sendAmt + feeMinor : sendAmt);

    return InternationalQuote(
      quoteId: 'quote-intl-${DateTime.now().millisecondsSinceEpoch}',
      fromAccountId: fromAccountId,
      fromCurrency: 'USD',
      beneficiaryId: bene.id,
      beneficiaryName: bene.fullName,
      beneficiaryBank: bene.bankName,
      beneficiaryCountry: bene.country,
      toCurrency: bene.currency,
      sendAmountMinor: sendAmt,
      receiveAmountMinor: recvAmt,
      rateScaled: rateScaled,
      rateDisplay: rate,
      feeMinor: feeMinor,
      intermediaryFeeMinor: intermediaryFeeMinor,
      chargeType: SwiftChargeType.fromString(chargeType),
      totalDebitMinor: totalDebit,
      expiresAt: DateTime.now().add(const Duration(seconds: 60)),
      estimatedArrival: DateTime.now().add(const Duration(days: 2)),
    );
  }

  @override
  Future<InternationalTransfer> executeInternationalTransfer({
    required String quoteId,
    required String fromAccountId,
    required String beneficiaryId,
    required String chargeType,
    required String purposeCode,
    String? purposeText,
    required String sourceOfFunds,
    String? pin,
    required String idempotencyKey,
  }) async {
    final client = _safeClient;
    if (client != null && client.auth.currentUser != null) {
      try {
        final res = await client.rpc('execute_international_transfer', params: {
          'p_quote_id': quoteId,
          'p_from_account_id': fromAccountId,
          'p_beneficiary_id': beneficiaryId,
          'p_charge_type': chargeType,
          'p_purpose_code': purposeCode,
          'p_purpose_text': purposeText,
          'p_source_of_funds': sourceOfFunds,
          'p_pin': pin,
          'p_idempotency_key': idempotencyKey,
        });
        return InternationalTransfer.fromJson(res as Map<String, dynamic>);
      } catch (e) {
        debugPrint('SupabaseMultiCurrencyRepository.executeInternationalTransfer fallback: $e');
        rethrow;
      }
    }

    final bene = _demoBeneficiaries.firstWhere(
      (b) => b.id == beneficiaryId,
      orElse: () => _demoBeneficiaries.first,
    );

    final swiftRef = 'SWIFT-${bene.currency}-${DateTime.now().millisecondsSinceEpoch % 1000000}';
    final newTransfer = InternationalTransfer(
      id: 'tx-intl-${DateTime.now().millisecondsSinceEpoch}',
      userId: 'demo-user-id',
      fromAccountId: fromAccountId,
      beneficiaryId: beneficiaryId,
      beneficiaryName: bene.fullName,
      beneficiaryBank: bene.bankName,
      beneficiaryCountry: bene.country,
      swiftBic: bene.swiftBic,
      ibanOrAccount: bene.ibanOrAccount,
      sendAmountMinor: 100000,
      sendCurrency: 'USD',
      receiveAmountMinor: 91700,
      receiveCurrency: bene.currency,
      rateScaled: 917000,
      feeMinor: 1500,
      intermediaryFeeMinor: 1000,
      chargeType: SwiftChargeType.fromString(chargeType),
      purposeCode: TransferPurposeCode.fromString(purposeCode),
      purposeText: purposeText,
      sourceOfFunds: SourceOfFundsCode.fromString(sourceOfFunds),
      reference: swiftRef,
      status: InternationalTransferStatus.submitted,
      statusHistory: [
        TransferStatusHistoryEntry(
          status: 'submitted',
          timestamp: DateTime.now(),
          noteKm: 'បានទទួលសំណើផ្ទេរប្រាក់តាមប្រព័ន្ធ SWIFT',
          noteEn: 'International transfer request submitted',
        ),
      ],
      estimatedArrival: DateTime.now().add(const Duration(days: 2)),
      swiftReference: swiftRef,
      createdAt: DateTime.now(),
    );

    _demoTransfers.insert(0, newTransfer);
    return newTransfer;
  }

  @override
  Future<List<InternationalTransfer>> getInternationalTransfers() async {
    final client = _safeClient;
    if (client != null && client.auth.currentUser != null) {
      try {
        final res = await client.rpc('get_international_transfers');
        if (res is List) {
          return res.map((e) => InternationalTransfer.fromJson(e as Map<String, dynamic>)).toList();
        }
      } catch (e) {
        debugPrint('SupabaseMultiCurrencyRepository.getInternationalTransfers fallback: $e');
      }
    }
    return List.from(_demoTransfers);
  }

  @override
  Future<InternationalTransfer> cancelInternationalTransfer(
    String transferId, {
    String reason = 'User cancelled',
  }) async {
    final client = _safeClient;
    if (client != null && client.auth.currentUser != null) {
      try {
        final res = await client.rpc('cancel_international_transfer', params: {
          'p_transfer_id': transferId,
          'p_reason': reason,
        });
        return InternationalTransfer.fromJson(res as Map<String, dynamic>);
      } catch (e) {
        debugPrint('SupabaseMultiCurrencyRepository.cancelInternationalTransfer fallback: $e');
        rethrow;
      }
    }

    final idx = _demoTransfers.indexWhere((t) => t.id == transferId);
    if (idx >= 0) {
      final existing = _demoTransfers[idx];
      final updated = InternationalTransfer(
        id: existing.id,
        userId: existing.userId,
        fromAccountId: existing.fromAccountId,
        beneficiaryId: existing.beneficiaryId,
        beneficiaryName: existing.beneficiaryName,
        beneficiaryBank: existing.beneficiaryBank,
        beneficiaryCountry: existing.beneficiaryCountry,
        swiftBic: existing.swiftBic,
        ibanOrAccount: existing.ibanOrAccount,
        sendAmountMinor: existing.sendAmountMinor,
        sendCurrency: existing.sendCurrency,
        receiveAmountMinor: existing.receiveAmountMinor,
        receiveCurrency: existing.receiveCurrency,
        rateScaled: existing.rateScaled,
        feeMinor: existing.feeMinor,
        intermediaryFeeMinor: existing.intermediaryFeeMinor,
        chargeType: existing.chargeType,
        purposeCode: existing.purposeCode,
        purposeText: existing.purposeText,
        sourceOfFunds: existing.sourceOfFunds,
        reference: existing.reference,
        status: InternationalTransferStatus.cancelled,
        statusHistory: [
          ...existing.statusHistory,
          TransferStatusHistoryEntry(
            status: 'cancelled',
            timestamp: DateTime.now(),
            noteKm: 'បានលុបចោលការផ្ទេរប្រាក់ និងបង្វិលសាច់ប្រាក់ចូលគណនីវិញ',
            noteEn: 'Transfer cancelled and refunded',
          ),
        ],
        estimatedArrival: existing.estimatedArrival,
        swiftReference: existing.swiftReference,
        failureReason: reason,
        createdAt: existing.createdAt,
      );
      _demoTransfers[idx] = updated;
      return updated;
    }
    throw Exception('Transfer not found');
  }

  @override
  Future<InternationalTransfer> advanceInternationalTransfer(String transferId) async {
    final client = _safeClient;
    if (client != null && client.auth.currentUser != null) {
      try {
        final res = await client.rpc('advance_international_transfer', params: {
          'p_transfer_id': transferId,
        });
        return InternationalTransfer.fromJson(res as Map<String, dynamic>);
      } catch (e) {
        debugPrint('SupabaseMultiCurrencyRepository.advanceInternationalTransfer fallback: $e');
        rethrow;
      }
    }

    final idx = _demoTransfers.indexWhere((t) => t.id == transferId);
    if (idx >= 0) {
      final existing = _demoTransfers[idx];
      InternationalTransferStatus nextStatus = InternationalTransferStatus.inTransit;
      String noteKm = 'កំពុងចរាចរណ៍តាមបណ្តាញ SWIFT ទៅកាន់ធនាគារអន្តរការី';
      String noteEn = 'Dispatched to SWIFT network and correspondent bank';

      if (existing.status == InternationalTransferStatus.inTransit) {
        nextStatus = InternationalTransferStatus.completed;
        noteKm = 'ការផ្ទេរប្រាក់ជោគជ័យ ធនាគារគោលដៅបានទទួលប្រាក់';
        noteEn = 'Completed. Funds credited to destination bank';
      }

      final updated = InternationalTransfer(
        id: existing.id,
        userId: existing.userId,
        fromAccountId: existing.fromAccountId,
        beneficiaryId: existing.beneficiaryId,
        beneficiaryName: existing.beneficiaryName,
        beneficiaryBank: existing.beneficiaryBank,
        beneficiaryCountry: existing.beneficiaryCountry,
        swiftBic: existing.swiftBic,
        ibanOrAccount: existing.ibanOrAccount,
        sendAmountMinor: existing.sendAmountMinor,
        sendCurrency: existing.sendCurrency,
        receiveAmountMinor: existing.receiveAmountMinor,
        receiveCurrency: existing.receiveCurrency,
        rateScaled: existing.rateScaled,
        feeMinor: existing.feeMinor,
        intermediaryFeeMinor: existing.intermediaryFeeMinor,
        chargeType: existing.chargeType,
        purposeCode: existing.purposeCode,
        purposeText: existing.purposeText,
        sourceOfFunds: existing.sourceOfFunds,
        reference: existing.reference,
        status: nextStatus,
        statusHistory: [
          ...existing.statusHistory,
          TransferStatusHistoryEntry(
            status: nextStatus.code,
            timestamp: DateTime.now(),
            noteKm: noteKm,
            noteEn: noteEn,
          ),
        ],
        estimatedArrival: existing.estimatedArrival,
        swiftReference: existing.swiftReference,
        failureReason: existing.failureReason,
        createdAt: existing.createdAt,
        completedAt: nextStatus == InternationalTransferStatus.completed ? DateTime.now() : null,
      );
      _demoTransfers[idx] = updated;
      return updated;
    }
    throw Exception('Transfer not found');
  }
}
