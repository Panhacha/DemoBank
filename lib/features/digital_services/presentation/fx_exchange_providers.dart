import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../dashboard/presentation/dashboard_providers.dart';
import '../domain/fx_models.dart';
import 'multicurrency_providers.dart';

/// State of an active quote with a 60-second countdown timer.
class FxQuoteState {
  final bool isLoading;
  final FxQuote? quote;
  final int secondsRemaining;
  final String? errorMessage;

  const FxQuoteState({
    this.isLoading = false,
    this.quote,
    this.secondsRemaining = 60,
    this.errorMessage,
  });

  bool get isExpired => secondsRemaining <= 0 || (quote?.isExpired ?? false);

  FxQuoteState copyWith({
    bool? isLoading,
    FxQuote? quote,
    int? secondsRemaining,
    String? errorMessage,
  }) {
    return FxQuoteState(
      isLoading: isLoading ?? this.isLoading,
      quote: quote ?? this.quote,
      secondsRemaining: secondsRemaining ?? this.secondsRemaining,
      errorMessage: errorMessage,
    );
  }
}

class FxQuoteNotifier extends Notifier<FxQuoteState> {
  Timer? _timer;

  @override
  FxQuoteState build() {
    ref.onDispose(() {
      _timer?.cancel();
    });
    return const FxQuoteState();
  }

  Future<void> requestQuote({
    required String fromCurrency,
    required String toCurrency,
    double? fromAmount,
    double? toAmount,
  }) async {
    _timer?.cancel();
    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      final repo = ref.read(multiCurrencyRepositoryProvider);
      final quote = await repo.getFxQuote(
        fromCurrency: fromCurrency,
        toCurrency: toCurrency,
        fromAmount: fromAmount,
        toAmount: toAmount,
      );

      state = FxQuoteState(
        isLoading: false,
        quote: quote,
        secondsRemaining: 60,
      );

      _startCountdown();
    } catch (e) {
      state = FxQuoteState(
        isLoading: false,
        errorMessage: e.toString().replaceAll('Exception: ', ''),
      );
    }
  }

  void _startCountdown() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (state.secondsRemaining <= 1) {
        timer.cancel();
        state = state.copyWith(secondsRemaining: 0);
      } else {
        state = state.copyWith(secondsRemaining: state.secondsRemaining - 1);
      }
    });
  }

  void clearQuote() {
    _timer?.cancel();
    state = const FxQuoteState();
  }
}

final fxQuoteProvider = NotifierProvider<FxQuoteNotifier, FxQuoteState>(
  FxQuoteNotifier.new,
);

/// State of the conversion execution
class FxExecutionState {
  final bool isExecuting;
  final String? errorMessage;
  final FxConversionResult? result;

  const FxExecutionState({
    this.isExecuting = false,
    this.errorMessage,
    this.result,
  });

  FxExecutionState copyWith({
    bool? isExecuting,
    String? errorMessage,
    FxConversionResult? result,
  }) {
    return FxExecutionState(
      isExecuting: isExecuting ?? this.isExecuting,
      errorMessage: errorMessage,
      result: result ?? this.result,
    );
  }
}

class FxExecutionNotifier extends Notifier<FxExecutionState> {
  @override
  FxExecutionState build() => const FxExecutionState();

  Future<bool> executeConversion({
    required String quoteId,
    required String fromAccountId,
    required String toAccountId,
    required String pin,
    String? stepUpToken,
  }) async {
    state = state.copyWith(isExecuting: true, errorMessage: null);

    try {
      final repo = ref.read(multiCurrencyRepositoryProvider);
      final idempotencyKey = const Uuid().v4();

      final result = await repo.executeFxConversion(
        quoteId: quoteId,
        fromAccountId: fromAccountId,
        toAccountId: toAccountId,
        idempotencyKey: idempotencyKey,
        pin: pin,
        stepUpToken: stepUpToken,
      );

      state = FxExecutionState(
        isExecuting: false,
        result: result,
      );

      // Invalidate relevant providers to refresh UI
      ref.invalidate(multiCurrencyOverviewProvider);
      ref.invalidate(accountsProvider);
      ref.invalidate(fxConversionHistoryProvider);
      ref.read(fxQuoteProvider.notifier).clearQuote();

      return true;
    } catch (e) {
      state = FxExecutionState(
        isExecuting: false,
        errorMessage: e.toString().replaceAll('Exception: ', ''),
      );
      return false;
    }
  }

  void reset() {
    state = const FxExecutionState();
  }
}

final fxExecutionProvider =
    NotifierProvider<FxExecutionNotifier, FxExecutionState>(
  FxExecutionNotifier.new,
);

/// Conversion history provider
final fxConversionHistoryProvider =
    FutureProvider<List<FxConversionHistoryItem>>((ref) async {
  final repo = ref.watch(multiCurrencyRepositoryProvider);
  return repo.getConversionHistory();
});

