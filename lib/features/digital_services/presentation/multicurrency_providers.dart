import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/supabase_multicurrency_repository.dart';
import '../domain/currency_models.dart';
import '../domain/multicurrency_repository.dart';

/// Provider for the MultiCurrencyRepository
final multiCurrencyRepositoryProvider = Provider<MultiCurrencyRepository>((ref) {
  return SupabaseMultiCurrencyRepository();
});

/// List of all active supported currencies
final supportedCurrenciesProvider = FutureProvider<List<CurrencyInfo>>((ref) async {
  final repo = ref.watch(multiCurrencyRepositoryProvider);
  return repo.getSupportedCurrencies();
});

/// Notifier for current base display currency
class BaseDisplayCurrencyNotifier extends Notifier<String> {
  @override
  String build() => 'USD';

  void setCurrency(String currency) {
    state = currency;
  }
}

final baseDisplayCurrencyProvider =
    NotifierProvider<BaseDisplayCurrencyNotifier, String>(
  BaseDisplayCurrencyNotifier.new,
);

/// Notifier for currently selected currency filter tab (null for 'All', or 'USD', 'KHR', etc.)
class CurrencyFilterNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setFilter(String? filter) {
    state = filter;
  }
}

final currencyFilterProvider =
    NotifierProvider<CurrencyFilterNotifier, String?>(
  CurrencyFilterNotifier.new,
);

/// Multi-currency accounts overview for current user
final multiCurrencyOverviewProvider = FutureProvider<MultiCurrencyOverview>((ref) async {
  final repo = ref.watch(multiCurrencyRepositoryProvider);
  final baseCurr = ref.watch(baseDisplayCurrencyProvider);
  return repo.getMultiCurrencyOverview(estimateBase: baseCurr);
});

/// Active exchange rates for a given base currency
final fxRatesProvider = FutureProvider.family<List<FxRate>, String>((ref, base) async {
  final repo = ref.watch(multiCurrencyRepositoryProvider);
  return repo.getFxRates(base: base);
});

/// Record for rate history parameter
class RateHistoryParams {
  final String base;
  final String quote;
  final int days;

  const RateHistoryParams({
    this.base = 'USD',
    this.quote = 'KHR',
    this.days = 30,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RateHistoryParams &&
          runtimeType == other.runtimeType &&
          base == other.base &&
          quote == other.quote &&
          days == other.days;

  @override
  int get hashCode => Object.hash(base, quote, days);
}

/// Historical rate points for the given pair
final rateHistoryProvider =
    FutureProvider.family<List<RateHistoryPoint>, RateHistoryParams>((ref, params) async {
  final repo = ref.watch(multiCurrencyRepositoryProvider);
  return repo.getRateHistory(
    base: params.base,
    quote: params.quote,
    days: params.days,
  );
});

/// State for the Open Currency Account operation
class OpenCurrencyAccountState {
  final bool isLoading;
  final String? errorMessage;
  final Map<String, dynamic>? createdAccount;

  const OpenCurrencyAccountState({
    this.isLoading = false,
    this.errorMessage,
    this.createdAccount,
  });

  OpenCurrencyAccountState copyWith({
    bool? isLoading,
    String? errorMessage,
    Map<String, dynamic>? createdAccount,
  }) {
    return OpenCurrencyAccountState(
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      createdAccount: createdAccount ?? this.createdAccount,
    );
  }
}

class OpenCurrencyAccountNotifier extends Notifier<OpenCurrencyAccountState> {
  @override
  OpenCurrencyAccountState build() => const OpenCurrencyAccountState();

  Future<bool> openAccount({
    required String currency,
    String type = 'savings',
    String? nickname,
    String? stepUpToken,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final repo = ref.read(multiCurrencyRepositoryProvider);
      final result = await repo.openCurrencyAccount(
        currency: currency,
        type: type,
        nickname: nickname,
        stepUpToken: stepUpToken,
      );
      state = OpenCurrencyAccountState(
        isLoading: false,
        createdAccount: result,
      );
      // Refresh the overview
      ref.invalidate(multiCurrencyOverviewProvider);
      return true;
    } catch (e) {
      state = OpenCurrencyAccountState(
        isLoading: false,
        errorMessage: e.toString().replaceAll('Exception: ', ''),
      );
      return false;
    }
  }

  void reset() {
    state = const OpenCurrencyAccountState();
  }
}

final openCurrencyAccountProvider =
    NotifierProvider<OpenCurrencyAccountNotifier, OpenCurrencyAccountState>(
  OpenCurrencyAccountNotifier.new,
);
