import 'package:demo_bank_app/features/qr_login/domain/qr_login_failure.dart';

abstract class QrLoginRepository {
  Future<void> approveQrSession(String token);
}

class EmptyQrLoginRepository implements QrLoginRepository {
  const EmptyQrLoginRepository();

  @override
  Future<void> approveQrSession(String token) async {
    throw const QrLoginFailure(QrLoginFailureCode.notConfigured);
  }
}

