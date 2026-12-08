import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/international_transfer_models.dart';
import 'multicurrency_providers.dart';

/// Provider for list of international beneficiaries
final internationalBeneficiariesProvider =
    AsyncNotifierProvider<InternationalBeneficiariesNotifier, List<InternationalBeneficiary>>(
  InternationalBeneficiariesNotifier.new,
);

class InternationalBeneficiariesNotifier extends AsyncNotifier<List<InternationalBeneficiary>> {
  @override
  Future<List<InternationalBeneficiary>> build() async {
    final repo = ref.read(multiCurrencyRepositoryProvider);
    return repo.getInternationalBeneficiaries();
  }

  Future<InternationalBeneficiary> saveBeneficiary({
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
    final repo = ref.read(multiCurrencyRepositoryProvider);
    final result = await repo.saveInternationalBeneficiary(
      id: id,
      fullName: fullName,
      country: country,
      address: address,
      bankName: bankName,
      swiftBic: swiftBic,
      ibanOrAccount: ibanOrAccount,
      currency: currency,
      relationship: relationship,
      nickname: nickname,
    );
    ref.invalidateSelf();
    return result;
  }

  Future<void> deleteBeneficiary(String id) async {
    final repo = ref.read(multiCurrencyRepositoryProvider);
    await repo.deleteInternationalBeneficiary(id);
    ref.invalidateSelf();
  }
}

/// Provider for list of all international transfers
final internationalTransfersProvider =
    AsyncNotifierProvider<InternationalTransfersNotifier, List<InternationalTransfer>>(
  InternationalTransfersNotifier.new,
);

class InternationalTransfersNotifier extends AsyncNotifier<List<InternationalTransfer>> {
  @override
  Future<List<InternationalTransfer>> build() async {
    final repo = ref.read(multiCurrencyRepositoryProvider);
    return repo.getInternationalTransfers();
  }

  Future<InternationalTransfer> advanceTransfer(String id) async {
    final repo = ref.read(multiCurrencyRepositoryProvider);
    final updated = await repo.advanceInternationalTransfer(id);
    ref.invalidateSelf();
    return updated;
  }

  Future<InternationalTransfer> cancelTransfer(String id, {String reason = 'User cancelled'}) async {
    final repo = ref.read(multiCurrencyRepositoryProvider);
    final cancelled = await repo.cancelInternationalTransfer(id, reason: reason);
    ref.invalidateSelf();
    return cancelled;
  }
}

/// State for the locked international quote
class InternationalQuoteState {
  final InternationalQuote? quote;
  final int remainingSeconds;
  final bool isLoading;
  final String? error;

  const InternationalQuoteState({
    this.quote,
    this.remainingSeconds = 60,
    this.isLoading = false,
    this.error,
  });

  InternationalQuoteState copyWith({
    InternationalQuote? quote,
    int? remainingSeconds,
    bool? isLoading,
    String? error,
  }) {
    return InternationalQuoteState(
      quote: quote ?? this.quote,
      remainingSeconds: remainingSeconds ?? this.remainingSeconds,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }

  bool get isExpired => remainingSeconds <= 0;
}

/// Notifier managing the locked 60-second quote for international wires
final internationalQuoteProvider =
    NotifierProvider<InternationalQuoteNotifier, InternationalQuoteState>(
  InternationalQuoteNotifier.new,
);

class InternationalQuoteNotifier extends Notifier<InternationalQuoteState> {
  Timer? _timer;

  @override
  InternationalQuoteState build() {
    ref.onDispose(() => _timer?.cancel());
    return const InternationalQuoteState();
  }

  Future<void> fetchQuote({
    required String fromAccountId,
    required String beneficiaryId,
    int? sendAmountMinor,
    int? receiveAmountMinor,
    String chargeType = 'OUR',
  }) async {
    _timer?.cancel();
    state = state.copyWith(isLoading: true, error: null);

    try {
      final repo = ref.read(multiCurrencyRepositoryProvider);
      final quote = await repo.getInternationalQuote(
        fromAccountId: fromAccountId,
        beneficiaryId: beneficiaryId,
        sendAmountMinor: sendAmountMinor,
        receiveAmountMinor: receiveAmountMinor,
        chargeType: chargeType,
      );

      final diff = quote.expiresAt.difference(DateTime.now()).inSeconds;
      final secondsLeft = diff > 0 ? diff : 60;

      state = InternationalQuoteState(
        quote: quote,
        remainingSeconds: secondsLeft,
        isLoading: false,
      );

      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (state.remainingSeconds <= 1) {
          timer.cancel();
          state = state.copyWith(remainingSeconds: 0);
        } else {
          state = state.copyWith(remainingSeconds: state.remainingSeconds - 1);
        }
      });
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  void reset() {
    _timer?.cancel();
    state = const InternationalQuoteState();
  }
}

