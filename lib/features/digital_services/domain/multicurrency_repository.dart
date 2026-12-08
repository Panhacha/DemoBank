import 'currency_models.dart';
import 'fx_models.dart';
import 'international_transfer_models.dart';

abstract class MultiCurrencyRepository {
  /// Fetches the list of all supported currencies.
  Future<List<CurrencyInfo>> getSupportedCurrencies();

  /// Fetches active FX rates against [base] currency (e.g. 'USD').
  Future<List<FxRate>> getFxRates({String base = 'USD'});

  /// Fetches historical exchange rates for the given currency pair.
  Future<List<RateHistoryPoint>> getRateHistory({
    String base = 'USD',
    String quote = 'KHR',
    int days = 30,
  });

  /// Fetches multi-currency accounts overview for the user.
  Future<MultiCurrencyOverview> getMultiCurrencyOverview({
    String? estimateBase,
  });

  /// Opens a new account in a foreign or local currency.
  /// Enforces KYC level checks server-side (Level 1+ for foreign currencies).
  Future<Map<String, dynamic>> openCurrencyAccount({
    required String currency,
    String type = 'savings',
    String? nickname,
    String? stepUpToken,
  });

  /// Saves the user's preferred base currency and default payment currency.
  Future<void> setUserCurrencyPreference({
    required String baseCurrency,
    required String defaultPaymentCurrency,
  });

  /// Generates a locked 60-second exchange rate quote.
  Future<FxQuote> getFxQuote({
    required String fromCurrency,
    required String toCurrency,
    double? fromAmount,
    double? toAmount,
  });

  /// Executes an FX currency conversion against a valid, unexpired quote.
  Future<FxConversionResult> executeFxConversion({
    required String quoteId,
    required String fromAccountId,
    required String toAccountId,
    required String idempotencyKey,
    String? pin,
    String? stepUpToken,
  });

  /// Fetches the user's recent currency conversion history.
  Future<List<FxConversionHistoryItem>> getConversionHistory({int limit = 20});

  // ==========================================
  // Phase 4: International Cross-Border Wires
  // ==========================================

  /// Fetches all saved international beneficiaries.
  Future<List<InternationalBeneficiary>> getInternationalBeneficiaries();

  /// Saves or updates an international recipient beneficiary.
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
  });

  /// Deletes an international beneficiary.
  Future<bool> deleteInternationalBeneficiary(String id);

  /// Obtains a locked 60-second international transfer quote with fee breakdown.
  Future<InternationalQuote> getInternationalQuote({
    required String fromAccountId,
    required String beneficiaryId,
    int? sendAmountMinor,
    int? receiveAmountMinor,
    String chargeType = 'OUR',
  });

  /// Executes an international cross-border transfer atomically.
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
  });

  /// Fetches all international transfer records and status timelines for the user.
  Future<List<InternationalTransfer>> getInternationalTransfers();

  /// Cancels an international transfer before it reaches the correspondent bank.
  Future<InternationalTransfer> cancelInternationalTransfer(
    String transferId, {
    String reason = 'User cancelled',
  });

  /// Advances mock progression for demo & testing.
  Future<InternationalTransfer> advanceInternationalTransfer(String transferId);
}

