import 'dart:async';
import 'dart:io';

import 'package:demo_bank_app/features/notifications/domain/notification_failure.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Real Supabase-backed NotificationRepository.
///
/// Enforces server-only creation: this class exposes read, mark-read, hide
/// (non-security only), unread count, and Realtime subscription methods.
class SupabaseNotificationRepository implements NotificationRepository {
  SupabaseNotificationRepository(this._client);

  final SupabaseClient _client;

  NotificationFailure _mapError(Object error) {
    if (error is NotificationFailure) return error;
    if (error is SocketException) {
      return const NotificationFailure(NotificationFailureCode.network);
    }
    if (error is PostgrestException) {
      final msg = '${error.message} ${error.details ?? ''} ${error.code ?? ''}'.toUpperCase();
      if (msg.contains('UNAUTHENTICATED') ||
          msg.contains('JWT') ||
          msg.contains('PGRST301')) {
        return const NotificationFailure(
          NotificationFailureCode.unauthenticated,
        );
      }
      if (msg.contains('SECURITY_NOTIFICATION_CANNOT_BE_DELETED')) {
        return const NotificationFailure(
          NotificationFailureCode.securityCannotBeDeleted,
        );
      }
      return const NotificationFailure(NotificationFailureCode.unknown);
    }
    final raw = error.toString().toLowerCase();
    if (raw.contains('socket') ||
        raw.contains('network') ||
        raw.contains('failed host lookup') ||
        raw.contains('connection')) {
      return const NotificationFailure(NotificationFailureCode.network);
    }
    return const NotificationFailure(NotificationFailureCode.unknown);
  }

  @override
  Future<List<NotificationItem>> fetchPage({
    NotificationCategory? category,
    int limit = 20,
    DateTime? beforeCreatedAt,
    String? beforeId,
  }) async {
    if (_client.auth.currentUser == null) {
      return const [];
    }

    Future<List<NotificationItem>> runRpc() async {
      final params = <String, dynamic>{
        'p_category': category?.value,
        'p_limit': limit,
        'p_before_created_at': beforeCreatedAt?.toUtc().toIso8601String(),
        'p_before_id': beforeId,
      };
      final raw = await _client.rpc<dynamic>(
        'get_notifications_page',
        params: params,
      );
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((e) => NotificationItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false);
    }

    try {
      return await runRpc();
    } on PostgrestException catch (e) {
      final msg = '${e.message} ${e.code ?? ''}'.toUpperCase();
      if (msg.contains('JWT') || msg.contains('PGRST301')) {
        try {
          await _client.auth.refreshSession();
          return await runRpc();
        } catch (retryErr) {
          throw _mapError(retryErr);
        }
      }
      throw _mapError(e);
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<int> getUnreadCount() async {
    try {
      final raw = await _client.rpc<dynamic>('get_unread_count');
      if (raw is int) return raw;
      if (raw is num) return raw.toInt();
      return int.tryParse(raw?.toString() ?? '') ?? 0;
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<int> markRead(List<String> ids) async {
    if (ids.isEmpty) return 0;
    try {
      final raw = await _client.rpc<dynamic>(
        'mark_read',
        params: {'p_ids': ids},
      );
      if (raw is int) return raw;
      if (raw is num) return raw.toInt();
      return int.tryParse(raw?.toString() ?? '') ?? 0;
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<int> markAllRead({NotificationCategory? category}) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'mark_all_read',
        params: {'p_category': category?.value},
      );
      if (raw is int) return raw;
      if (raw is num) return raw.toInt();
      return int.tryParse(raw?.toString() ?? '') ?? 0;
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<bool> hideNotification(String id) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'hide_notification',
        params: {'p_id': id},
      );
      return raw == true;
    } catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Stream<NotificationRealtimeEvent> watchNotifications() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || userId.isEmpty) {
      return const Stream<NotificationRealtimeEvent>.empty();
    }

    final controller = StreamController<NotificationRealtimeEvent>.broadcast();
    final channelName = 'm7-notifications-$userId-${DateTime.now().microsecondsSinceEpoch}';
    final channel = _client.channel(channelName);

    channel
      ..onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'notifications',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_id',
          value: userId,
        ),
        callback: (payload) {
          final record = payload.newRecord;
          if (record.isEmpty || record['is_hidden'] == true) return;
          if (!controller.isClosed) {
            controller.add(
              NotificationRealtimeEvent(
                type: NotificationRealtimeEventType.inserted,
                item: NotificationItem.fromJson(
                  Map<String, dynamic>.from(record),
                ),
              ),
            );
          }
        },
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'notifications',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_id',
          value: userId,
        ),
        callback: (payload) {
          final record = payload.newRecord;
          if (record.isEmpty) return;
          if (!controller.isClosed) {
            controller.add(
              NotificationRealtimeEvent(
                type: NotificationRealtimeEventType.updated,
                item: NotificationItem.fromJson(
                  Map<String, dynamic>.from(record),
                ),
              ),
            );
          }
        },
      )
      ..subscribe();

    controller.onCancel = () async {
      await _client.removeChannel(channel);
      if (!controller.isClosed) {
        await controller.close();
      }
    };

    return controller.stream;
  }
}

/// Safe empty fallback used only when Supabase is not initialized (e.g. isolated tests).
class EmptyNotificationRepository implements NotificationRepository {
  const EmptyNotificationRepository();

  @override
  Future<List<NotificationItem>> fetchPage({
    NotificationCategory? category,
    int limit = 20,
    DateTime? beforeCreatedAt,
    String? beforeId,
  }) async =>
      const [];

  @override
  Future<int> getUnreadCount() async => 0;

  @override
  Future<int> markRead(List<String> ids) async => 0;

  @override
  Future<int> markAllRead({NotificationCategory? category}) async => 0;

  @override
  Future<bool> hideNotification(String id) async => false;

  @override
  Stream<NotificationRealtimeEvent> watchNotifications() =>
      const Stream<NotificationRealtimeEvent>.empty();
}

