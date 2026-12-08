import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';

/// Resolves a notification to an in-app GoRouter destination path.
abstract final class NotificationDeepLink {
  static String resolveRoute(NotificationItem item) {
    // Low-balance quick action ALWAYS routes straight to Top Up / Transfer
    if (item.type == 'low_balance' ||
        item.params['action']?.toString() == 'top_up') {
      return AppRoutes.transfer;
    }

    final entityType = item.relatedEntityType?.toLowerCase().trim();
    final entityId = item.relatedEntityId?.trim();

    switch (entityType) {
      case 'transaction':
        return AppRoutes.history;
      case 'account':
        if (entityId != null && entityId.isNotEmpty) {
          return '/accounts/$entityId';
        }
        return AppRoutes.accounts;
      case 'savings_account':
        if (entityId != null && entityId.isNotEmpty) {
          return AppRoutes.savingsDetailPath(entityId);
        }
        return AppRoutes.savings;
      case 'savings_goal':
      case 'goal':
        if (entityId != null && entityId.isNotEmpty) {
          return AppRoutes.savingsGoalDetailPath(entityId);
        }
        return AppRoutes.savingsGoals;
      case 'auto_save':
      case 'auto_save_rule':
        return AppRoutes.autoSaveRules;
      case 'card':
      case 'bank_cards':
        return AppRoutes.cards;
      case 'support_tickets':
      case 'support_ticket':
        return AppRoutes.support;
      case 'international_transfers':
      case 'intl_transfer':
        return AppRoutes.internationalTransfer;
      case 'admin_notification':
      case 'admin_broadcast':
        return AppRoutes.notifications;
      case 'bill':
      case 'bill_reminder':
      case 'bill_payment':
        return AppRoutes.billPayment;
      case 'budget':
        return AppRoutes.budgets;
      case 'security':
      case 'suspicious_event':
        return AppRoutes.settings;
      default:
        break;
    }

    // Fallback routing based on notification type / category
    switch (item.type) {
      case 'low_balance':
        return AppRoutes.transfer;
      case 'bill_reminder':
      case 'bill_overdue':
        return AppRoutes.billPayment;
      case 'budget_warning':
      case 'budget_exceeded':
        return AppRoutes.budgets;
      case 'goal_completed':
        return AppRoutes.savingsGoals;
      case 'savings_opened':
      case 'savings_interest':
        return AppRoutes.savings;
      case 'card_frozen':
      case 'card_issued':
      case 'card_updated':
        return AppRoutes.cards;
      case 'support_reply':
        return AppRoutes.support;
      case 'suspicious_activity':
      case 'new_device_login':
      case 'pin_changed':
      case 'security_alert':
        return AppRoutes.settings;
      default:
        break;
    }

    return switch (item.category) {
      NotificationCategory.security => AppRoutes.settings,
      NotificationCategory.reminder => AppRoutes.budgets,
      NotificationCategory.transaction => AppRoutes.history,
      NotificationCategory.promotion => AppRoutes.home,
    };
  }
}

