import 'package:demo_bank_app/l10n/app_localizations.dart';

enum QrLoginFailureCode {
  notFound,
  expired,
  alreadyApproved,
  unauthorized,
  network,
  notConfigured,
  unknown,
}

class QrLoginFailure implements Exception {
  const QrLoginFailure(this.code, {this.details});

  final QrLoginFailureCode code;
  final String? details;

  String localizedMessage(AppLocalizations l10n) {
    return switch (code) {
      QrLoginFailureCode.notFound => l10n.qrLoginErrorNotFound,
      QrLoginFailureCode.expired => l10n.qrLoginErrorExpired,
      QrLoginFailureCode.alreadyApproved => l10n.qrLoginErrorAlreadyApproved,
      QrLoginFailureCode.unauthorized => l10n.authErrorUnknown,
      QrLoginFailureCode.network => l10n.authErrorNetwork,
      QrLoginFailureCode.notConfigured => l10n.authErrorNotConfigured,
      QrLoginFailureCode.unknown => l10n.authErrorUnknown,
    };
  }

  @override
  String toString() => 'QrLoginFailure($code, details: $details)';
}

