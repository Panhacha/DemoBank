import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/banking_suite/domain/banking_features_suite.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/khqr/domain/khqr_codec.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class KhqrScannerStateNotifier extends Notifier<KhqrScannerStateModel> {
  @override
  KhqrScannerStateModel build() {
    final activeAcc = ref.watch(selectedAccountProvider);
    final profile = ref.watch(authControllerProvider).asData?.value.profile;
    MyKhqrModel? myKhqr;
    if (activeAcc != null) {
      final holder = profile?.fullName ?? 'Demo Bank User';
      try {
        final qr = KhqrCodec.encode(
          accountNo: activeAcc.accountNo,
          currency: activeAcc.currency,
          merchantName: holder,
        );
        myKhqr = MyKhqrModel(
          accountNumber: activeAcc.accountNo,
          accountHolderName: holder,
          currency: SuiteCurrencyCode.fromMoneyCurrency(activeAcc.currency),
          qrString: qr,
        );
      } catch (_) {}
    }

    return KhqrScannerStateModel(
      mode: KhqrMode.scanQr,
      status: KhqrScanStatus.scanning,
      camera: const KhqrCameraState(
        permissionStatus: CameraPermissionState.undetermined,
        torchEnabled: false,
        isPaused: false,
      ),
      myKhqr: myKhqr,
    );
  }

  void setMode(KhqrMode mode) {
    state = state.copyWith(
      mode: mode,
      camera: state.camera.copyWith(isPaused: mode == KhqrMode.myQr),
      clearError: true,
    );
  }

  void updateMyKhqr({
    required BankAccount account,
    required String holderName,
    Money? amount,
  }) {
    try {
      final qr = KhqrCodec.encode(
        accountNo: account.accountNo,
        currency: account.currency,
        merchantName: holderName,
        amount: amount,
      );
      final majorAmount = amount == null
          ? null
          : double.tryParse(amount.toDecimalString());
      state = state.copyWith(
        myKhqr: MyKhqrModel(
          accountNumber: account.accountNo,
          accountHolderName: holderName,
          currency: SuiteCurrencyCode.fromMoneyCurrency(account.currency),
          qrString: qr,
          amount: majorAmount,
        ),
      );
    } catch (_) {}
  }

  void updateCamera({
    CameraPermissionState? permissionStatus,
    bool? torchEnabled,
    bool? isPaused,
  }) {
    state = state.copyWith(
      camera: state.camera.copyWith(
        permissionStatus: permissionStatus,
        torchEnabled: torchEnabled,
        isPaused: isPaused,
      ),
    );
  }

  void startDecoding() {
    state = state.copyWith(
      status: KhqrScanStatus.decoding,
      clearError: true,
    );
  }

  void setDecodedConfirmation({
    required KhqrPayload payload,
    required KhqrSourceType sourceType,
    required BankAccount fromAccount,
    String? merchantDisplayName,
  }) {
    final qrMajor = payload.amount == null
        ? null
        : double.tryParse(payload.amount!.toDecimalString());
    final suiteCurrency = SuiteCurrencyCode.fromMoneyCurrency(payload.currency);
    state = state.copyWith(
      status: KhqrScanStatus.confirmationRequired,
      clearError: true,
      decodedPayload: DecodedKhqrPayloadModel(
        rawPayload: payload.rawPayload,
        sourceType: sourceType,
        scheme: payload.scheme,
        merchantName: merchantDisplayName ?? payload.merchantName,
        merchantCity: payload.merchantCity,
        accountOrMerchantId: payload.accountNo,
        currency: suiteCurrency,
        qrAmount: qrMajor,
        isAmountEditable: payload.amount == null,
        expiresAt: payload.expiresAt,
      ),
      paymentDraft: KhqrPaymentDraftModel(
        sourceAccountId: fromAccount.id,
        amount: qrMajor ?? 1.0,
        currency: suiteCurrency,
        feeAmount: 0.0,
        authMethod: PaymentAuthMethod.pin,
      ),
    );
  }

  void setAuthorizing(KhqrPaymentDraftModel draft) {
    state = state.copyWith(
      status: KhqrScanStatus.authorizing,
      paymentDraft: draft,
      clearError: true,
    );
  }

  void setSuccess(KhqrReceiptModel receipt) {
    state = state.copyWith(
      status: KhqrScanStatus.success,
      receipt: receipt,
      clearError: true,
    );
  }

  void setError({
    required KhqrErrorCode code,
    required String messageKh,
    required String messageEn,
  }) {
    state = state.copyWith(
      status: KhqrScanStatus.error,
      error: KhqrScannerError(
        code: code,
        messageKh: messageKh,
        messageEn: messageEn,
      ),
    );
  }

  void resetToScanning() {
    state = state.copyWith(
      mode: KhqrMode.scanQr,
      status: KhqrScanStatus.scanning,
      clearError: true,
      clearDecoded: true,
      clearDraft: true,
      camera: state.camera.copyWith(isPaused: false),
    );
  }
}

final khqrScannerStateProvider =
    NotifierProvider<KhqrScannerStateNotifier, KhqrScannerStateModel>(
  KhqrScannerStateNotifier.new,
);

