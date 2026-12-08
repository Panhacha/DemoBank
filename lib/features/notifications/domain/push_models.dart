import 'dart:convert';

import 'package:demo_bank_app/features/notifications/domain/notification_deep_link.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_template_renderer.dart';

/// OS-level push notification permission status.
enum PushPermissionState {
  notDetermined,
  authorized,
  provisional,
  denied,
  unsupported,
}

extension PushPermissionStateX on PushPermissionState {
  bool get isGranted =>
      this == PushPermissionState.authorized ||
      this == PushPermissionState.provisional;

  bool get isDenied => this == PushPermissionState.denied;
}

/// Platform-agnostic channel definition shared by Android channels and iOS categories.
class PushChannelSpec {
  const PushChannelSpec({
    required this.id,
    required this.iosCategoryId,
    required this.nameKm,
    required this.nameEn,
    required this.descriptionKm,
    required this.descriptionEn,
    required this.isHighImportance,
  });

  final String id;
  final String iosCategoryId;
  final String nameKm;
  final String nameEn;
  final String descriptionKm;
  final String descriptionEn;
  final bool isHighImportance;
}

/// Canonical Android notification channels & iOS categories for Module 7.
abstract final class NotificationChannelCatalog {
  static const PushChannelSpec transactions = PushChannelSpec(
    id: 'demo_bank_transactions',
    iosCategoryId: 'TRANSACTION_CATEGORY',
    nameKm: 'ប្រតិបត្តិការធនាគារ',
    nameEn: 'Transactions',
    descriptionKm: 'ការជូនដំណឹងអំពីការផ្ទេរ ទទួល និងទូទាត់ប្រាក់',
    descriptionEn: 'Money received, transfers, and payment confirmations',
    isHighImportance: false,
  );

  static const PushChannelSpec security = PushChannelSpec(
    id: 'demo_bank_security',
    iosCategoryId: 'SECURITY_CATEGORY',
    nameKm: 'សុវត្ថិភាពគណនី (សំខាន់បំផុត)',
    nameEn: 'Security Alerts (High Importance)',
    descriptionKm: 'ការព្រមានសុវត្ថិភាព ឧបករណ៍ថ្មី ការប្តូរ PIN និងបង្កកប័ណ្ណ',
    descriptionEn: 'Critical security alerts, new device logins, PIN & card alerts',
    isHighImportance: true,
  );

  static const PushChannelSpec reminders = PushChannelSpec(
    id: 'demo_bank_reminders',
    iosCategoryId: 'REMINDER_CATEGORY',
    nameKm: 'ការរំលឹក និងថវិកា',
    nameEn: 'Reminders & Budgets',
    descriptionKm: 'ការរំលឹកបង់វិក្កយបត្រ សមតុល្យទាប និងថវិកាប្រចាំខែ',
    descriptionEn: 'Bill due reminders, low balance, and monthly budget alerts',
    isHighImportance: false,
  );

  static const PushChannelSpec promotions = PushChannelSpec(
    id: 'demo_bank_promotions',
    iosCategoryId: 'PROMOTION_CATEGORY',
    nameKm: 'ព័ត៌មាន និងការផ្តល់ជូន',
    nameEn: 'Updates & Offers',
    descriptionKm: 'ព័ត៌មានថ្មីៗអំពីធនាគារសាកល្បង',
    descriptionEn: 'Demo bank updates and offers',
    isHighImportance: false,
  );

  static const List<PushChannelSpec> all = [
    transactions,
    security,
    reminders,
    promotions,
  ];

  static PushChannelSpec forCategory(
    NotificationCategory category, {
    NotificationPriority priority = NotificationPriority.normal,
  }) {
    if (category == NotificationCategory.security ||
        priority == NotificationPriority.critical) {
      return security;
    }
    return switch (category) {
      NotificationCategory.transaction => transactions,
      NotificationCategory.security => security,
      NotificationCategory.reminder => reminders,
      NotificationCategory.promotion => promotions,
    };
  }
}

/// Sanitized push notification content ready for lock-screen display.
class LockScreenSafePush {
  const LockScreenSafePush({
    required this.title,
    required this.body,
    required this.channel,
    required this.deepLinkRoute,
    required this.notificationId,
    required this.payloadJson,
  });

  final String title;
  final String body;
  final PushChannelSpec channel;
  final String deepLinkRoute;
  final String notificationId;
  final String payloadJson;
}

/// Builds lock-screen-safe push payloads from FCM data or [NotificationItem].
abstract final class PushPayloadSanitizer {
  static const _forbiddenKeys = {
    'pin',
    'otp',
    'token',
    'fcm_token',
    'password',
    'cvv',
    'card_number',
    'full_card_number',
    'full_account_no',
    'account_no',
    'balance',
    'balance_minor',
  };

  /// Strips forbidden sensitive keys and hides amounts when [showAmountInPush] is false.
  static Map<String, dynamic> sanitizeParams(
    Map<String, dynamic> raw, {
    required bool showAmountInPush,
  }) {
    final clean = <String, dynamic>{};
    for (final entry in raw.entries) {
      final k = entry.key.toLowerCase().trim();
      if (_forbiddenKeys.contains(k)) continue;
      if (!showAmountInPush &&
          (k == 'amount' || k == 'amount_formatted' || k == 'amount_minor')) {
        continue;
      }
      clean[entry.key] = entry.value;
    }
    return clean;
  }

  /// Creates a lock-screen-safe push representation from a [NotificationItem].
  static LockScreenSafePush fromNotificationItem(
    NotificationItem item, {
    required String localeCode,
    required bool showAmountInPush,
  }) {
    final isKm = localeCode.toLowerCase().startsWith('km');
    final safeParams = sanitizeParams(
      item.params,
      showAmountInPush: showAmountInPush,
    );

    var title = NotificationTemplateRenderer.renderTitle(
      titleKey: item.titleKey,
      params: safeParams,
      localeCode: localeCode,
      fallback: item.title,
    );
    var body = NotificationTemplateRenderer.renderBody(
      bodyKey: item.bodyKey,
      params: safeParams,
      localeCode: localeCode,
      fallback: showAmountInPush
          ? item.body
          : (isKm
              ? 'មានការជូនដំណឹងថ្មី។ បើកកម្មវិធីដើម្បីមើលព័ត៌មានលម្អិត។'
              : 'You have a new banking alert. Open app to view details.'),
      maskAmount: !showAmountInPush,
    );

    if (NotificationTemplateRenderer.containsSensitiveData(title)) {
      title = isKm ? 'ការជូនដំណឹងធនាគារសាកល្បង' : 'Demo Bank Alert';
    }
    if (NotificationTemplateRenderer.containsSensitiveData(body)) {
      body = isKm
          ? 'បើកកម្មវិធីដើម្បីមើលព័ត៌មានលម្អិត។'
          : 'Open Demo Bank to view details.';
    }

    final route = NotificationDeepLink.resolveRoute(item);
    final channel = NotificationChannelCatalog.forCategory(
      item.category,
      priority: item.priority,
    );

    return LockScreenSafePush(
      title: title,
      body: body,
      channel: channel,
      deepLinkRoute: route,
      notificationId: item.id,
      payloadJson: jsonEncode({
        'notification_id': item.id,
        'route': route,
        'category': item.category.value,
        'type': item.type,
      }),
    );
  }

  /// Parses an incoming FCM `RemoteMessage.data` map into a [NotificationItem].
  static NotificationItem parseFcmData(
    Map<String, dynamic> data, {
    String? fallbackTitle,
    String? fallbackBody,
  }) {
    Map<String, dynamic> parsedParams = const {};
    final rawParams = data['safe_params'] ?? data['params'];
    if (rawParams is String && rawParams.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawParams);
        if (decoded is Map) {
          parsedParams = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    } else if (rawParams is Map) {
      parsedParams = Map<String, dynamic>.from(rawParams);
    }

    return NotificationItem(
      id: data['notification_id']?.toString() ??
          'fcm-${DateTime.now().millisecondsSinceEpoch}',
      type: data['type']?.toString() ?? 'general',
      category: NotificationCategory.fromString(data['category']?.toString()),
      priority: NotificationPriority.fromString(data['priority']?.toString()),
      titleKey: data['title_key']?.toString() ?? '',
      bodyKey: data['body_key']?.toString() ?? '',
      params: parsedParams,
      renderedTitle: fallbackTitle ?? '',
      renderedBody: fallbackBody ?? '',
      relatedEntityType: _nonEmpty(data['related_entity_type']?.toString()),
      relatedEntityId: _nonEmpty(data['related_entity_id']?.toString()),
      timestamp: DateTime.now(),
    );
  }

  /// Extracts a safe deep-link route from a local notification JSON payload.
  static String? extractRouteFromPayload(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map && decoded['route'] is String) {
        final route = (decoded['route'] as String).trim();
        if (route.startsWith('/')) return route;
      }
    } catch (_) {}
    return null;
  }

  static String? _nonEmpty(String? v) =>
      (v != null && v.trim().isNotEmpty) ? v.trim() : null;
}

/// Repository for registering and unregistering device push tokens.
abstract interface class PushRepository {
  Future<String?> registerDeviceToken({
    required String deviceId,
    required String fcmToken,
    required String platform,
    String appVersion = '1.0.0',
  });

  Future<int> unregisterDeviceToken({
    String? deviceId,
    String? fcmToken,
  });
}

