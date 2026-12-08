import 'package:demo_bank_app/l10n/app_localizations.dart';

/// Typed failure codes mapped from Firebase Auth & Cloud Functions errors.
enum AuthFailureCode {
  invalidCredentials,
  emailNotConfirmed,
  userAlreadyExists,
  network,
  pinLocked,
  pinNotSet,
  invalidPinFormat,
  wrongPin,
  notConfigured,
  unknown,
}

class AuthFailure implements Exception {
  const AuthFailure(this.code, [this.debugMessage]);

  final AuthFailureCode code;
  final String? debugMessage;

  String localizedMessage(AppLocalizations l10n) {
    return switch (code) {
      AuthFailureCode.invalidCredentials => l10n.authErrorInvalidCredentials,
      AuthFailureCode.emailNotConfirmed => l10n.authErrorEmailNotConfirmed,
      AuthFailureCode.userAlreadyExists => l10n.authErrorUserAlreadyExists,
      AuthFailureCode.network => l10n.authErrorNetwork,
      AuthFailureCode.pinLocked => l10n.authErrorPinLocked,
      AuthFailureCode.pinNotSet => l10n.authErrorPinNotSet,
      AuthFailureCode.invalidPinFormat => l10n.authErrorInvalidPinFormat,
      AuthFailureCode.wrongPin => l10n.authErrorWrongPin,
      AuthFailureCode.notConfigured => l10n.authErrorNotConfigured,
      AuthFailureCode.unknown => (debugMessage != null && debugMessage!.trim().isNotEmpty)
          ? '${l10n.authErrorUnknown} ($debugMessage)'
          : l10n.authErrorUnknown,
    };
  }

  @override
  String toString() => 'AuthFailure($code, $debugMessage)';
}
