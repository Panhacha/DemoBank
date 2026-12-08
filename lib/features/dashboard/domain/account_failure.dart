import 'package:demo_bank_app/l10n/app_localizations.dart';

/// Typed failure codes for Core Banking account management.
enum AccountFailureCode {
  wrongPin,
  positiveBalance,
  alreadyClosed,
  notActive,
  notFrozen,
  notFound,
  network,
  unknown,
}

class AccountFailure implements Exception {
  const AccountFailure(this.code, [this.debugMessage]);

  final AccountFailureCode code;
  final String? debugMessage;

  String localizedMessage(AppLocalizations l10n) {
    return switch (code) {
      AccountFailureCode.wrongPin => l10n.authErrorWrongPin,
      AccountFailureCode.positiveBalance => l10n.accountErrorPositiveBalance,
      AccountFailureCode.alreadyClosed => l10n.accountErrorAlreadyClosed,
      AccountFailureCode.notActive => l10n.accountErrorNotActive,
      AccountFailureCode.notFrozen => l10n.accountErrorNotFrozen,
      AccountFailureCode.notFound => l10n.accountErrorNotFound,
      AccountFailureCode.network => l10n.authErrorNetwork,
      AccountFailureCode.unknown => l10n.accountErrorUnknown,
    };
  }

  @override
  String toString() => 'AccountFailure($code, $debugMessage)';
}

