import 'package:demo_bank_app/l10n/app_localizations.dart';

/// Machine-readable failure codes mapped from `transfer_internal`, `transfer_funds`,
/// and `lookup_account` Postgres exceptions and network/configuration issues.
enum TransferFailureCode {
  insufficientFunds,
  invalidAmount,
  accountNotFound,
  invalidPin,
  pinLocked,
  pinNotSet,
  currencyMismatch,
  sameAccount,
  unauthorized,
  network,
  notConfigured,
  dailyLimitExceeded,
  perTransactionLimitExceeded,
  kycLimitExceeded,
  accountFrozen,
  recipientFrozen,
  duplicateRequest,
  unknown,
}

class TransferFailure implements Exception {
  const TransferFailure(this.code, {this.details});

  final TransferFailureCode code;
  final String? details;

  String localizedMessage(AppLocalizations l10n) {
    return switch (code) {
      TransferFailureCode.insufficientFunds => l10n.transferErrorInsufficientFunds,
      TransferFailureCode.invalidAmount => l10n.transferErrorInvalidAmount,
      TransferFailureCode.accountNotFound => l10n.transferErrorAccountNotFound,
      TransferFailureCode.invalidPin => l10n.transferErrorInvalidPin,
      TransferFailureCode.pinLocked => l10n.authErrorPinLocked,
      TransferFailureCode.pinNotSet => l10n.authErrorPinNotSet,
      TransferFailureCode.currencyMismatch => l10n.transferErrorCurrencyMismatch,
      TransferFailureCode.sameAccount => l10n.transferErrorSameAccount,
      TransferFailureCode.unauthorized => l10n.authErrorUnknown,
      TransferFailureCode.network => l10n.authErrorNetwork,
      TransferFailureCode.notConfigured => l10n.authErrorNotConfigured,
      TransferFailureCode.dailyLimitExceeded =>
        'ចំនួនទឹកប្រាក់ផ្ទេរលើសពីដែនកំណត់ប្រចាំថ្ងៃ។ (Daily transfer limit exceeded.)',
      TransferFailureCode.perTransactionLimitExceeded =>
        'ចំនួនទឹកប្រាក់ផ្ទេរលើសពីដែនកំណត់ក្នុងមួយប្រតិបត្តិការ។ (Per-transaction limit exceeded.)',
      TransferFailureCode.kycLimitExceeded =>
        'ចំនួនទឹកប្រាក់ផ្ទេរលើសពីដែនកំណត់កម្រិត KYC របស់អ្នក។ សូមផ្ទៀងផ្ទាត់អត្តសញ្ញាណដើម្បីដំឡើងដែនកំណត់។ (KYC transfer limit exceeded. Please upgrade verification.)',
      TransferFailureCode.accountFrozen =>
        'គណនីរបស់អ្នកត្រូវបានផ្អាកដំណើរការ។ (Source account is frozen.)',
      TransferFailureCode.recipientFrozen =>
        'គណនីអ្នកទទួលត្រូវបានផ្អាកដំណើរការ។ (Recipient account is frozen.)',
      TransferFailureCode.duplicateRequest =>
        'ប្រតិបត្តិការនេះបានដំណើរការរួចរាល់ហើយ។ (Duplicate transaction.)',
      TransferFailureCode.unknown =>
        (details != null && details!.isNotEmpty)
            ? '${l10n.transferErrorUnknown} ($details)'
            : l10n.transferErrorUnknown,
    };
  }

  @override
  String toString() => 'TransferFailure($code, details: $details)';
}
