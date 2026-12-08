import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/notifications/data/supabase_notification_repository.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_failure.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_gateways.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Page size for Notification Center cursor-based infinite scroll.
const int kNotificationPageSize = 20;

final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return SupabaseNotificationRepository(Supabase.instance.client);
  }
  return const EmptyNotificationRepository();
});

/// Clearly marked MOCK gateways for SMS and Email (no real external delivery).
final smsGatewayProvider = Provider<SmsGateway>((ref) => MockSmsGateway());
final emailGatewayProvider = Provider<EmailGateway>((ref) => MockEmailGateway());

/// Floating in-app foreground notification banner state.
final inAppAlertProvider =
    NotifierProvider<InAppAlertNotifier, NotificationItem?>(
  InAppAlertNotifier.new,
);

class InAppAlertNotifier extends Notifier<NotificationItem?> {
  @override
  NotificationItem? build() => null;

  void trigger(NotificationItem item) {
    if (item.id.isNotEmpty && state?.id == item.id) return;
    state = item;
  }

  void dismiss() {
    state = null;
  }
}

/// Active category filter in Notification Center (`null` = All).
final notificationFilterProvider =
    NotifierProvider<NotificationFilterNotifier, NotificationCategory?>(
  NotificationFilterNotifier.new,
);

class NotificationFilterNotifier extends Notifier<NotificationCategory?> {
  @override
  NotificationCategory? build() => null;

  void setFilter(NotificationCategory? category) {
    state = category;
  }
}

/// State of the paginated Notification Center list.
class NotificationCenterState {
  const NotificationCenterState({
    required this.items,
    required this.hasMore,
    this.isLoadingMore = false,
    this.loadMoreError,
  });

  final List<NotificationItem> items;
  final bool hasMore;
  final bool isLoadingMore;
  final NotificationFailure? loadMoreError;

  NotificationCenterState copyWith({
    List<NotificationItem>? items,
    bool? hasMore,
    bool? isLoadingMore,
    NotificationFailure? loadMoreError,
    bool clearLoadMoreError = false,
  }) {
    return NotificationCenterState(
      items: items ?? this.items,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      loadMoreError:
          clearLoadMoreError ? null : (loadMoreError ?? this.loadMoreError),
    );
  }
}

/// Paginated, Realtime-synced Notification Center controller.
final notificationCenterProvider = AsyncNotifierProvider<
    NotificationCenterNotifier, NotificationCenterState>(
  NotificationCenterNotifier.new,
  retry: (retryCount, error) => null,
);

class NotificationCenterNotifier
    extends AsyncNotifier<NotificationCenterState> {
  @override
  Future<NotificationCenterState> build() async {
    final authStatus = ref.watch(
      authControllerProvider.select((a) => a.asData?.value.status),
    );
    final filter = ref.watch(notificationFilterProvider);
    final repo = ref.watch(notificationRepositoryProvider);

    if (authStatus != AuthFlowStatus.authenticated) {
      return const NotificationCenterState(items: [], hasMore: false);
    }

    final sub = repo.watchNotifications().listen(_handleRealtimeEvent);
    ref.onDispose(sub.cancel);

    final page = await repo.fetchPage(
      category: filter,
      limit: kNotificationPageSize,
    );
    return NotificationCenterState(
      items: page,
      hasMore: page.length >= kNotificationPageSize,
    );
  }

  void _handleRealtimeEvent(NotificationRealtimeEvent event) {
    final current = state.asData?.value;
    final activeFilter = ref.read(notificationFilterProvider);

    if (event.type == NotificationRealtimeEventType.inserted) {
      // Trigger foreground banner for newly arrived server notification
      ref.read(inAppAlertProvider.notifier).trigger(event.item);
      ref.invalidate(unreadNotificationsCountAsyncProvider);

      if (current == null) return;
      if (activeFilter != null && event.item.category != activeFilter) {
        return;
      }
      if (current.items.any((n) => n.id == event.item.id)) return;
      state = AsyncData(
        current.copyWith(items: [event.item, ...current.items]),
      );
    } else if (event.type == NotificationRealtimeEventType.updated) {
      ref.invalidate(unreadNotificationsCountAsyncProvider);
      if (current == null) return;
      final updated = current.items
          .map((n) => n.id == event.item.id ? event.item : n)
          .toList(growable: false);
      state = AsyncData(current.copyWith(items: updated));
    }
  }

  Future<void> refresh() async {
    final filter = ref.read(notificationFilterProvider);
    final repo = ref.read(notificationRepositoryProvider);
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final page = await repo.fetchPage(
        category: filter,
        limit: kNotificationPageSize,
      );
      ref.invalidate(unreadNotificationsCountAsyncProvider);
      return NotificationCenterState(
        items: page,
        hasMore: page.length >= kNotificationPageSize,
      );
    });
  }

  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null || !current.hasMore || current.isLoadingMore) return;
    if (current.items.isEmpty) return;

    state = AsyncData(
      current.copyWith(isLoadingMore: true, clearLoadMoreError: true),
    );
    try {
      final last = current.items.last;
      final filter = ref.read(notificationFilterProvider);
      final repo = ref.read(notificationRepositoryProvider);
      final nextPage = await repo.fetchPage(
        category: filter,
        limit: kNotificationPageSize,
        beforeCreatedAt: last.createdAt,
        beforeId: last.id,
      );

      final existingIds = current.items.map((e) => e.id).toSet();
      final merged = [
        ...current.items,
        ...nextPage.where((e) => !existingIds.contains(e.id)),
      ];

      state = AsyncData(
        NotificationCenterState(
          items: merged,
          hasMore: nextPage.length >= kNotificationPageSize,
          isLoadingMore: false,
        ),
      );
    } on NotificationFailure catch (failure) {
      state = AsyncData(
        current.copyWith(isLoadingMore: false, loadMoreError: failure),
      );
    } catch (_) {
      state = AsyncData(
        current.copyWith(
          isLoadingMore: false,
          loadMoreError: const NotificationFailure(
            NotificationFailureCode.unknown,
          ),
        ),
      );
    }
  }

  Future<void> markAsRead(String id) async {
    final current = state.asData?.value;
    final repo = ref.read(notificationRepositoryProvider);

    // Optimistic local state update
    if (current != null) {
      final now = DateTime.now();
      state = AsyncData(
        current.copyWith(
          items: current.items
              .map(
                (n) => n.id == id && !n.isRead
                    ? n.copyWith(isRead: true, readAt: now)
                    : n,
              )
              .toList(growable: false),
        ),
      );
    }

    try {
      await repo.markRead([id]);
      ref.invalidate(unreadNotificationsCountAsyncProvider);
    } catch (_) {
      // Reload canonical server state if RPC fails
      await refresh();
    }
  }

  Future<void> markAllAsRead() async {
    final current = state.asData?.value;
    final filter = ref.read(notificationFilterProvider);
    final repo = ref.read(notificationRepositoryProvider);

    if (current != null) {
      final now = DateTime.now();
      state = AsyncData(
        current.copyWith(
          items: current.items
              .map((n) => n.isRead ? n : n.copyWith(isRead: true, readAt: now))
              .toList(growable: false),
        ),
      );
    }

    try {
      await repo.markAllRead(category: filter);
      ref.invalidate(unreadNotificationsCountAsyncProvider);
    } catch (_) {
      await refresh();
    }
  }

  /// Hides a non-security notification. Throws [NotificationFailure] if security.
  Future<void> hideNotification(NotificationItem item) async {
    if (!item.canHide) {
      throw const NotificationFailure(
        NotificationFailureCode.securityCannotBeDeleted,
      );
    }

    final current = state.asData?.value;
    final repo = ref.read(notificationRepositoryProvider);

    if (current != null) {
      state = AsyncData(
        current.copyWith(
          items: current.items
              .where((n) => n.id != item.id)
              .toList(growable: false),
        ),
      );
    }

    try {
      await repo.hideNotification(item.id);
      ref.invalidate(unreadNotificationsCountAsyncProvider);
    } on NotificationFailure {
      await refresh();
      rethrow;
    } catch (_) {
      await refresh();
      throw const NotificationFailure(NotificationFailureCode.unknown);
    }
  }
}

/// Live server unread count updated via Supabase Realtime + `get_unread_count()`.
final unreadNotificationsCountAsyncProvider =
    AsyncNotifierProvider<UnreadCountNotifier, int>(
  UnreadCountNotifier.new,
  retry: (retryCount, error) => null,
);

class UnreadCountNotifier extends AsyncNotifier<int> {
  @override
  Future<int> build() async {
    final authStatus = ref.watch(
      authControllerProvider.select((a) => a.asData?.value.status),
    );
    final repo = ref.watch(notificationRepositoryProvider);

    if (authStatus != AuthFlowStatus.authenticated) return 0;

    final sub = repo.watchNotifications().listen((event) async {
      if (event.type == NotificationRealtimeEventType.inserted) {
        ref.read(inAppAlertProvider.notifier).trigger(event.item);
      }
      try {
        final fresh = await repo.getUnreadCount();
        state = AsyncData(fresh);
      } catch (_) {}
    });
    ref.onDispose(sub.cancel);

    return repo.getUnreadCount();
  }
}

/// Synchronous convenience badge count for the Home bell icon.
final unreadNotificationsCountProvider = Provider<int>((ref) {
  final serverCount = ref.watch(unreadNotificationsCountAsyncProvider).asData?.value;
  if (serverCount != null) return serverCount;
  final centerItems = ref.watch(notificationCenterProvider).asData?.value.items;
  if (centerItems != null) {
    return centerItems.where((n) => !n.isRead).length;
  }
  return 0;
});

/// Backwards-compatible facade kept so existing Modules 1-4 screens that trigger
/// immediate in-app feedback continue compiling until Phase 3 migrates all
/// server triggers. Notice this NEVER writes to the database from the client.
final notificationsProvider =
    NotifierProvider<NotificationsNotifier, List<NotificationItem>>(
  NotificationsNotifier.new,
);

class NotificationsNotifier extends Notifier<List<NotificationItem>> {
  @override
  List<NotificationItem> build() {
    final center = ref.watch(notificationCenterProvider).asData?.value.items;
    return center ?? const [];
  }

  /// Displays a transient foreground banner without writing to the database
  /// (server triggers/RPCs are the sole source of persisted notifications).
  void addNotification(NotificationItem item) {
    ref.read(inAppAlertProvider.notifier).trigger(item);
    ref.invalidate(notificationCenterProvider);
    ref.invalidate(unreadNotificationsCountAsyncProvider);
  }

  Future<void> markAllAsRead() async {
    await ref.read(notificationCenterProvider.notifier).markAllAsRead();
  }
}
