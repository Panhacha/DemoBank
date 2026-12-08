import 'dart:async';

import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/notifications/data/push_notification_service.dart';
import 'package:demo_bank_app/features/notifications/data/supabase_push_repository.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_repository.dart';
import 'package:demo_bank_app/features/notifications/domain/push_models.dart';
import 'package:demo_bank_app/features/notifications/presentation/notifications_providers.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Singleton [PushNotificationService] instance initialized during app startup.
final pushNotificationServiceProvider = Provider<PushNotificationService>((ref) {
  final service = PushNotificationService(
    secureStorage: ref.watch(secureStorageProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

final pushRepositoryProvider = Provider<PushRepository>((ref) {
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return SupabasePushRepository(Supabase.instance.client);
  }
  return const EmptyPushRepository();
});

/// Tracks and requests OS-level push notification permission.
final pushPermissionStateProvider =
    AsyncNotifierProvider<PushPermissionNotifier, PushPermissionState>(
  PushPermissionNotifier.new,
  retry: (retryCount, error) => null,
);

class PushPermissionNotifier extends AsyncNotifier<PushPermissionState> {
  @override
  Future<PushPermissionState> build() async {
    final service = ref.watch(pushNotificationServiceProvider);
    return service.getPermissionState();
  }

  Future<void> refresh() async {
    final service = ref.read(pushNotificationServiceProvider);
    state = AsyncData(await service.getPermissionState());
  }

  Future<PushPermissionState> requestPermission() async {
    final service = ref.read(pushNotificationServiceProvider);
    final result = await service.requestPermission();
    state = AsyncData(result);
    if (result.isGranted) {
      final repo = ref.read(pushRepositoryProvider);
      await service.syncDeviceToken(repo);
    }
    return result;
  }
}

bool _requestedPermissionThisSession = false;

/// Keeps FCM token lifecycle, session-wide Supabase Realtime notifications,
/// locale preferences, foreground banners, and deep links synchronized with Auth & GoRouter.
final pushBootstrapProvider = Provider<void>((ref) {
  final service = ref.watch(pushNotificationServiceProvider);
  final repo = ref.watch(pushRepositoryProvider);
  final notifRepo = ref.watch(notificationRepositoryProvider);
  final initState = ref.watch(supabaseInitStateProvider);
  final localeCode = ref.watch(localeProvider).languageCode;
  final authStatus = ref.watch(
    authControllerProvider.select((a) => a.asData?.value.status),
  );

  service.updatePreferences(localeCode: localeCode);

  final seenIds = <String>{};

  final fgSub = service.foregroundItems.listen((item) {
    if (item.id.isEmpty || seenIds.add(item.id)) {
      ref.read(inAppAlertProvider.notifier).trigger(item);
      ref.invalidate(notificationCenterProvider);
      ref.invalidate(unreadNotificationsCountAsyncProvider);
    }
  });

  StreamSubscription<NotificationRealtimeEvent>? rtSub;
  if (authStatus == AuthFlowStatus.authenticated) {
    rtSub = notifRepo.watchNotifications().listen((event) {
      if (event.type == NotificationRealtimeEventType.inserted) {
        final item = event.item;
        if (item.id.isNotEmpty && !seenIds.add(item.id)) {
          return;
        }
        if (seenIds.length > 200) {
          seenIds.remove(seenIds.first);
        }
        ref.read(inAppAlertProvider.notifier).trigger(item);
        unawaited(service.showLocalNotification(item));
        ref.invalidate(unreadNotificationsCountAsyncProvider);
        ref.invalidate(notificationCenterProvider);
      } else if (event.type == NotificationRealtimeEventType.updated) {
        ref.invalidate(unreadNotificationsCountAsyncProvider);
        ref.invalidate(notificationCenterProvider);
      }
    });
  }

  final routeSub = service.deepLinkRoutes.listen((route) {
    if (ref.read(authControllerProvider).asData?.value.status ==
        AuthFlowStatus.authenticated) {
      ref.read(appRouterProvider).push(route);
    }
  });

  ref.onDispose(() {
    fgSub.cancel();
    rtSub?.cancel();
    routeSub.cancel();
  });

  if (authStatus == AuthFlowStatus.authenticated) {
    Future.microtask(() async {
      await service.syncDeviceToken(repo);
      if (initState is SupabaseInitReady && !_requestedPermissionThisSession) {
        _requestedPermissionThisSession = true;
        final perm = await service.getPermissionState();
        if (perm == PushPermissionState.notDetermined) {
          await ref
              .read(pushPermissionStateProvider.notifier)
              .requestPermission();
        }
      }
      final initialRoute = service.consumePendingInitialRoute();
      if (initialRoute != null) {
        ref.read(appRouterProvider).push(initialRoute);
      }
    });
  }
});

