import 'dart:io';

import 'package:demo_bank_app/features/qr_login/domain/qr_login_failure.dart';
import 'package:demo_bank_app/features/qr_login/domain/qr_login_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseQrLoginRepository implements QrLoginRepository {
  SupabaseQrLoginRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<void> approveQrSession(String token) async {
    try {
      await _client.rpc(
        'approve_qr_session',
        params: {'p_token': token.trim()},
      );
    } on PostgrestException catch (error) {
      throw _mapError(error);
    } on SocketException catch (error) {
      throw QrLoginFailure(
        QrLoginFailureCode.network,
        details: error.message,
      );
    } catch (error) {
      if (error is QrLoginFailure) rethrow;
      throw QrLoginFailure(
        QrLoginFailureCode.unknown,
        details: error.toString(),
      );
    }
  }

  QrLoginFailure _mapError(PostgrestException error) {
    final msg = error.message.toUpperCase();
    if (msg.contains('QR_SESSION_NOT_FOUND')) {
      return QrLoginFailure(
        QrLoginFailureCode.notFound,
        details: error.message,
      );
    }
    if (msg.contains('QR_SESSION_EXPIRED')) {
      return QrLoginFailure(
        QrLoginFailureCode.expired,
        details: error.message,
      );
    }
    if (msg.contains('QR_SESSION_ALREADY_APPROVED')) {
      return QrLoginFailure(
        QrLoginFailureCode.alreadyApproved,
        details: error.message,
      );
    }
    if (msg.contains('UNAUTHORIZED')) {
      return QrLoginFailure(
        QrLoginFailureCode.unauthorized,
        details: error.message,
      );
    }
    if (error.message.toLowerCase().contains('failed host lookup') ||
        error.message.toLowerCase().contains('socketexception')) {
      return QrLoginFailure(
        QrLoginFailureCode.network,
        details: error.message,
      );
    }
    return QrLoginFailure(
      QrLoginFailureCode.unknown,
      details: error.message,
    );
  }
}

