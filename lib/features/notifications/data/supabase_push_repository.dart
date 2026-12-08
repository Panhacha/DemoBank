import 'package:demo_bank_app/features/notifications/domain/push_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase RPC implementation of [PushRepository].
///
/// Calls `register_device_token` and `unregister_device_token` (Migration 00019).
/// Never logs FCM tokens.
class SupabasePushRepository implements PushRepository {
  SupabasePushRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<String?> registerDeviceToken({
    required String deviceId,
    required String fcmToken,
    required String platform,
    String appVersion = '1.0.0',
  }) async {
    final res = await _client.rpc<dynamic>(
      'register_device_token',
      params: {
        'p_device_id': deviceId,
        'p_fcm_token': fcmToken,
        'p_platform': platform,
        'p_app_version': appVersion,
      },
    );
    return res?.toString();
  }

  @override
  Future<int> unregisterDeviceToken({
    String? deviceId,
    String? fcmToken,
  }) async {
    final res = await _client.rpc<dynamic>(
      'unregister_device_token',
      params: {
        'p_device_id': deviceId,
        'p_fcm_token': fcmToken,
      },
    );
    if (res is int) return res;
    if (res is num) return res.toInt();
    return int.tryParse(res?.toString() ?? '') ?? 0;
  }
}

class EmptyPushRepository implements PushRepository {
  const EmptyPushRepository();

  @override
  Future<String?> registerDeviceToken({
    required String deviceId,
    required String fcmToken,
    required String platform,
    String appVersion = '1.0.0',
  }) async =>
      null;

  @override
  Future<int> unregisterDeviceToken({
    String? deviceId,
    String? fcmToken,
  }) async =>
      0;
}

