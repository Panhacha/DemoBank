import 'package:demo_bank_app/features/notifications/domain/notification_template_renderer.dart';

/// Canonical Module 7 notification category.
enum NotificationCategory {
  transaction('transaction'),
  security('security'),
  reminder('reminder'),
  promotion('promotion');

  const NotificationCategory(this.value);
  final String value;

  static NotificationCategory fromString(String? raw) {
    switch (raw?.toLowerCase().trim()) {
      case 'security':
        return NotificationCategory.security;
      case 'reminder':
      case 'budget':
      case 'bill':
        return NotificationCategory.reminder;
      case 'promotion':
      case 'promo':
        return NotificationCategory.promotion;
      case 'transaction':
      default:
        return NotificationCategory.transaction;
    }
  }

  /// Security notifications can never be hidden/deleted or disabled.
  bool get isSecurity => this == NotificationCategory.security;
}

/// Priority levels supported by the server notification engine.
enum NotificationPriority {
  low('low'),
  normal('normal'),
  high('high'),
  critical('critical');

  const NotificationPriority(this.value);
  final String value;

  static NotificationPriority fromString(String? raw) {
    switch (raw?.toLowerCase().trim()) {
      case 'low':
        return NotificationPriority.low;
      case 'high':
        return NotificationPriority.high;
      case 'critical':
        return NotificationPriority.critical;
      case 'normal':
      default:
        return NotificationPriority.normal;
    }
  }

  bool get isCritical => this == NotificationPriority.critical;
}

/// Immutable notification record rendered in the user's active language.
class NotificationItem {
  const NotificationItem({
    required this.id,
    this.type = 'general',
    this.category = NotificationCategory.transaction,
    this.priority = NotificationPriority.normal,
    this.titleKey = '',
    this.bodyKey = '',
    this.params = const {},
    this.renderedTitle = '',
    this.renderedBody = '',
    this.relatedEntityType,
    this.relatedEntityId,
    this.dedupeKey,
    this.isRead = false,
    this.readAt,
    required DateTime timestamp,
    String? title,
    String? body,
  })  : createdAt = timestamp,
        _fallbackTitle = title,
        _fallbackBody = body;

  final String id;
  final String type;
  final NotificationCategory category;
  final NotificationPriority priority;
  final String titleKey;
  final String bodyKey;
  final Map<String, dynamic> params;
  final String renderedTitle;
  final String renderedBody;
  final String? relatedEntityType;
  final String? relatedEntityId;
  final String? dedupeKey;
  final bool isRead;
  final DateTime? readAt;
  final DateTime createdAt;
  final String? _fallbackTitle;
  final String? _fallbackBody;

  /// Backwards-compatible alias for [createdAt].
  DateTime get timestamp => createdAt;

  /// Backwards-compatible default title (uses renderedTitle or fallback).
  String get title =>
      _fallbackTitle?.isNotEmpty == true
          ? _fallbackTitle!
          : (renderedTitle.isNotEmpty ? renderedTitle : titleKey);

  /// Backwards-compatible default body (uses renderedBody or fallback).
  String get body =>
      _fallbackBody?.isNotEmpty == true
          ? _fallbackBody!
          : (renderedBody.isNotEmpty ? renderedBody : bodyKey);

  /// Whether this notification is allowed to be hidden/swiped away.
  bool get canHide => !category.isSecurity;

  /// Renders the localized title for [localeCode] ('km' or 'en').
  String localizedTitle({required String localeCode}) {
    return NotificationTemplateRenderer.renderTitle(
      titleKey: titleKey,
      params: params,
      localeCode: localeCode,
      fallback: title,
    );
  }

  /// Renders the localized body for [localeCode] ('km' or 'en').
  String localizedBody({
    required String localeCode,
    bool maskAmount = false,
  }) {
    return NotificationTemplateRenderer.renderBody(
      bodyKey: bodyKey,
      params: params,
      localeCode: localeCode,
      fallback: body,
      maskAmount: maskAmount,
    );
  }

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    final rawParams = json['params'] ?? json['metadata'];
    final parsedParams = rawParams is Map
        ? Map<String, dynamic>.from(rawParams)
        : const <String, dynamic>{};

    final createdStr = json['created_at']?.toString();
    final readAtStr = json['read_at']?.toString();

    return NotificationItem(
      id: json['id']?.toString() ?? '',
      type: json['type']?.toString() ?? 'general',
      category: NotificationCategory.fromString(json['category']?.toString()),
      priority: NotificationPriority.fromString(json['priority']?.toString()),
      titleKey: json['title_key']?.toString() ?? '',
      bodyKey: json['body_key']?.toString() ?? '',
      params: parsedParams,
      renderedTitle: (json['rendered_title'] ?? json['title'] ?? '').toString(),
      renderedBody: (json['rendered_body'] ?? json['body'] ?? '').toString(),
      relatedEntityType: json['related_entity_type']?.toString(),
      relatedEntityId: json['related_entity_id']?.toString(),
      dedupeKey: json['dedupe_key']?.toString(),
      isRead: json['is_read'] == true,
      readAt: readAtStr != null ? DateTime.tryParse(readAtStr) : null,
      timestamp:
          (createdStr != null ? DateTime.tryParse(createdStr) : null) ??
              DateTime.now(),
    );
  }

  NotificationItem copyWith({
    String? id,
    String? type,
    NotificationCategory? category,
    NotificationPriority? priority,
    String? titleKey,
    String? bodyKey,
    Map<String, dynamic>? params,
    String? renderedTitle,
    String? renderedBody,
    String? relatedEntityType,
    String? relatedEntityId,
    String? dedupeKey,
    bool? isRead,
    DateTime? readAt,
    DateTime? timestamp,
    String? title,
    String? body,
  }) {
    return NotificationItem(
      id: id ?? this.id,
      type: type ?? this.type,
      category: category ?? this.category,
      priority: priority ?? this.priority,
      titleKey: titleKey ?? this.titleKey,
      bodyKey: bodyKey ?? this.bodyKey,
      params: params ?? this.params,
      renderedTitle: renderedTitle ?? this.renderedTitle,
      renderedBody: renderedBody ?? this.renderedBody,
      relatedEntityType: relatedEntityType ?? this.relatedEntityType,
      relatedEntityId: relatedEntityId ?? this.relatedEntityId,
      dedupeKey: dedupeKey ?? this.dedupeKey,
      isRead: isRead ?? this.isRead,
      readAt: readAt ?? this.readAt,
      timestamp: timestamp ?? createdAt,
      title: title ?? _fallbackTitle,
      body: body ?? _fallbackBody,
    );
  }
}
