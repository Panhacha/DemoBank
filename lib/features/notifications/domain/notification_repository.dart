import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';

/// Client-side notification repository contract.
///
/// SECURITY RULE: Clients can ONLY read their own notifications, mark them read,
/// or hide non-security ones. Clients NEVER create notifications directly.
abstract interface class NotificationRepository {
  Future<List<NotificationItem>> fetchPage({
    NotificationCategory? category,
    int limit = 20,
    DateTime? beforeCreatedAt,
    String? beforeId,
  });

  Future<int> getUnreadCount();

  Future<int> markRead(List<String> ids);

  Future<int> markAllRead({NotificationCategory? category});

  /// Hides a non-security notification. Throws [NotificationFailure] with
  /// [NotificationFailureCode.securityCannotBeDeleted] for security alerts.
  Future<bool> hideNotification(String id);

  /// Emits newly inserted/updated notifications via Supabase Realtime.
  Stream<NotificationRealtimeEvent> watchNotifications();
}

enum NotificationRealtimeEventType { inserted, updated }

class NotificationRealtimeEvent {
  const NotificationRealtimeEvent({
    required this.type,
    required this.item,
  });

  final NotificationRealtimeEventType type;
  final NotificationItem item;
}

