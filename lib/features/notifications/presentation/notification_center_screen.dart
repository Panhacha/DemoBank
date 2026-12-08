import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_deep_link.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_failure.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/domain/push_models.dart';
import 'package:demo_bank_app/features/notifications/presentation/notifications_providers.dart';
import 'package:demo_bank_app/features/notifications/presentation/push_providers.dart';
import 'package:demo_bank_app/features/notifications/presentation/widgets/transaction_alert_receipt_sheet.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

enum _DateSection { today, yesterday, earlier }

/// Full-screen Notification Center (Module 7 Phase 1).
///
/// Features:
/// - Grouped by Today / Yesterday / Earlier
/// - Category filter chips (All / Transactions / Security / Reminders)
/// - Swipe right to mark read, swipe left to hide (security alerts cannot be hidden)
/// - Pull to refresh + cursor-based infinite scroll
/// - Deep links via go_router on tap
/// - Localized Khmer/English template rendering + Loading / Empty / Error / Offline states
class NotificationCenterScreen extends ConsumerStatefulWidget {
  const NotificationCenterScreen({super.key});

  @override
  ConsumerState<NotificationCenterScreen> createState() =>
      _NotificationCenterScreenState();
}

class _NotificationCenterScreenState
    extends ConsumerState<NotificationCenterScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 220) {
      ref.read(notificationCenterProvider.notifier).loadMore();
    }
  }

  _DateSection _sectionFor(DateTime timestamp, DateTime now) {
    final local = timestamp.toLocal();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final date = DateTime(local.year, local.month, local.day);
    if (date == today) return _DateSection.today;
    if (date == yesterday) return _DateSection.yesterday;
    return _DateSection.earlier;
  }

  String _sectionLabel(_DateSection section, bool isKm) {
    return switch (section) {
      _DateSection.today => isKm ? 'ថ្ងៃនេះ' : 'Today',
      _DateSection.yesterday => isKm ? 'ម្សិលមិញ' : 'Yesterday',
      _DateSection.earlier => isKm ? 'មុននេះ' : 'Earlier',
    };
  }

  IconData _categoryIcon(NotificationCategory category, String type) {
    if (type == 'low_balance') return Icons.account_balance_wallet_outlined;
    if (type == 'bill_reminder' || type == 'bill_overdue') {
      return Icons.receipt_long_rounded;
    }
    if (type == 'card_frozen') return Icons.credit_card_off_rounded;
    if (type == 'goal_completed') return Icons.emoji_events_rounded;
    return switch (category) {
      NotificationCategory.transaction => Icons.swap_horiz_rounded,
      NotificationCategory.security => Icons.shield_outlined,
      NotificationCategory.reminder => Icons.notifications_active_outlined,
      NotificationCategory.promotion => Icons.local_offer_outlined,
    };
  }

  Color _categoryColor(NotificationCategory category, NotificationPriority priority) {
    if (priority == NotificationPriority.critical ||
        category == NotificationCategory.security) {
      return const Color(0xFFEF4444);
    }
    return switch (category) {
      NotificationCategory.transaction => const Color(0xFF10B981),
      NotificationCategory.security => const Color(0xFFEF4444),
      NotificationCategory.reminder => const Color(0xFF38BDF8),
      NotificationCategory.promotion => const Color(0xFF60A5FA),
    };
  }

  Future<void> _onTapNotification(NotificationItem item) async {
    final router = GoRouter.of(context);
    final localeCode = ref.read(localeProvider).languageCode;
    if (!item.isRead) {
      await ref.read(notificationCenterProvider.notifier).markAsRead(item.id);
    }
    if (!mounted) return;
    if (item.type == 'payment_confirmed' ||
        item.type == 'payment_failed' ||
        item.type == 'scheduled_transfer_failed') {
      await TransactionAlertReceiptSheet.show(
        context,
        item: item,
        localeCode: localeCode,
      );
      return;
    }
    final route = NotificationDeepLink.resolveRoute(item);
    router.push(route);
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? const Color(0xFFB91C1C) : null,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final localeCode = ref.watch(localeProvider).languageCode;
    final isKm = localeCode == 'km';

    final activeFilter = ref.watch(notificationFilterProvider);
    final centerAsync = ref.watch(notificationCenterProvider);
    final unreadCount = ref.watch(unreadNotificationsCountProvider);
    final pushPerm = ref.watch(pushPermissionStateProvider).asData?.value;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF070B14) : null,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF070B14) : null,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 4,
        title: Row(
          children: [
            Flexible(
              child: Text(
                isKm ? 'ការជូនដំណឹង' : 'Notifications',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (unreadCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF0EA5E9).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  '$unreadCount',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF38BDF8),
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            tooltip: isKm ? 'ការជូនដំណឹងសមតុល្យ' : 'Balance alerts',
            onPressed: () => context.push(AppRoutes.alertRules),
            icon: Icon(
              Icons.account_balance_wallet_outlined,
              color: isDark ? const Color(0xFF94A3B8) : null,
            ),
          ),
          IconButton(
            tooltip: isKm ? 'ការជូនដំណឹង Push' : 'Push notifications',
            onPressed: () => context.push(AppRoutes.pushPermission),
            icon: Icon(
              pushPerm?.isDenied == true
                  ? Icons.notifications_off_outlined
                  : Icons.tune_rounded,
              color: pushPerm?.isDenied == true
                  ? const Color(0xFFEF4444)
                  : (isDark ? const Color(0xFF94A3B8) : null),
            ),
          ),
          if (unreadCount > 0)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: IconButton(
                tooltip: isKm ? 'អានទាំងអស់' : 'Mark all read',
                style: IconButton.styleFrom(
                  backgroundColor:
                      const Color(0xFF0EA5E9).withValues(alpha: 0.16),
                  foregroundColor: const Color(0xFF38BDF8),
                ),
                onPressed: () async {
                  await ref
                      .read(notificationCenterProvider.notifier)
                      .markAllAsRead();
                  _showSnack(
                    isKm
                        ? 'បានសម្គាល់ការជូនដំណឹងទាំងអស់ថាបានអាន'
                        : 'Marked all notifications as read',
                  );
                },
                icon: const Icon(Icons.check_rounded, size: 20),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          if (pushPerm == PushPermissionState.denied)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => context.push(AppRoutes.pushPermission),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.notifications_off_rounded,
                        size: 18,
                        color: Color(0xFFEF4444),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          isKm
                              ? 'ការជូនដំណឹង Push ត្រូវបានបិទ។ ចុចដើម្បីបើកឡើងវិញ។'
                              : 'Push notifications are blocked. Tap to enable.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, size: 18),
                    ],
                  ),
                ),
              ),
            ),
          if (unreadCount > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF0E1628)
                      : colorScheme.primaryContainer.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF38BDF8).withValues(alpha: 0.25)
                        : colorScheme.primary.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFF38BDF8),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        isKm
                            ? 'អ្នកមានការជូនដំណឹងថ្មី $unreadCount ច្បាប់'
                            : '$unreadCount unread notification${unreadCount == 1 ? '' : 's'}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isDark ? Colors.white : colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () async {
                        await ref
                            .read(notificationCenterProvider.notifier)
                            .markAllAsRead();
                        _showSnack(
                          isKm
                              ? 'បានសម្គាល់ការជូនដំណឹងទាំងអស់ថាបានអាន'
                              : 'Marked all notifications as read',
                        );
                      },
                      child: Text(
                        isKm ? 'អានទាំងអស់' : 'Mark all read',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? const Color(0xFF38BDF8)
                              : colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          _FilterChipBar(
            activeFilter: activeFilter,
            isKm: isKm,
            isDark: isDark,
            onSelect: (category) {
              ref.read(notificationFilterProvider.notifier).setFilter(category);
            },
          ),
          Expanded(
            child: centerAsync.when(
              loading: () => _LoadingState(isDark: isDark),
              error: (err, _) {
                final failure = err is NotificationFailure
                    ? err
                    : const NotificationFailure(NotificationFailureCode.unknown);
                final isOffline =
                    failure.code == NotificationFailureCode.network;
                return _ErrorOrOfflineState(
                  isOffline: isOffline,
                  isKm: isKm,
                  isDark: isDark,
                  message: failure.localizedMessage(isKm: isKm),
                  onRetry: () =>
                      ref.read(notificationCenterProvider.notifier).refresh(),
                );
              },
              data: (state) {
                if (state.items.isEmpty) {
                  return RefreshIndicator(
                    onRefresh: () => ref
                        .read(notificationCenterProvider.notifier)
                        .refresh(),
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 96),
                        _EmptyState(
                          isKm: isKm,
                          isDark: isDark,
                          hasFilter: activeFilter != null,
                          onClearFilter: activeFilter != null
                              ? () => ref
                                  .read(notificationFilterProvider.notifier)
                                  .setFilter(null)
                              : null,
                        ),
                      ],
                    ),
                  );
                }

                final now = DateTime.now();
                final entries = <Object>[];
                _DateSection? lastSection;
                for (final item in state.items) {
                  final sec = _sectionFor(item.createdAt, now);
                  if (sec != lastSection) {
                    entries.add(sec);
                    lastSection = sec;
                  }
                  entries.add(item);
                }

                final showFooter = state.isLoadingMore ||
                    state.hasMore ||
                    state.loadMoreError != null;

                return RefreshIndicator(
                  onRefresh: () =>
                      ref.read(notificationCenterProvider.notifier).refresh(),
                  child: ListView.builder(
                    controller: _scrollController,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                    itemCount: entries.length + (showFooter ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index >= entries.length) {
                        return _InfiniteScrollFooter(
                          isLoading: state.isLoadingMore,
                          hasMore: state.hasMore,
                          error: state.loadMoreError,
                          isKm: isKm,
                          onLoadMore: () => ref
                              .read(notificationCenterProvider.notifier)
                              .loadMore(),
                        );
                      }

                      final entry = entries[index];
                      if (entry is _DateSection) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
                          child: Text(
                            _sectionLabel(entry, isKm),
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? Colors.white60
                                  : colorScheme.onSurfaceVariant,
                            ),
                          ),
                        );
                      }

                      final item = entry as NotificationItem;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _NotificationSwipeTile(
                          item: item,
                          localeCode: localeCode,
                          isKm: isKm,
                          isDark: isDark,
                          icon: _categoryIcon(item.category, item.type),
                          accentColor:
                              _categoryColor(item.category, item.priority),
                          onTap: () => _onTapNotification(item),
                          onMarkRead: () async {
                            await ref
                                .read(notificationCenterProvider.notifier)
                                .markAsRead(item.id);
                            _showSnack(
                              isKm ? 'បានសម្គាល់ថាបានអាន' : 'Marked as read',
                            );
                          },
                          onAttemptHide: () async {
                            if (!item.canHide) {
                              _showSnack(
                                const NotificationFailure(
                                  NotificationFailureCode
                                      .securityCannotBeDeleted,
                                ).localizedMessage(isKm: isKm),
                                isError: true,
                              );
                              return false;
                            }
                            try {
                              await ref
                                  .read(notificationCenterProvider.notifier)
                                  .hideNotification(item);
                              _showSnack(
                                isKm
                                    ? 'បានលាក់ការជូនដំណឹង'
                                    : 'Notification hidden',
                              );
                              return true;
                            } on NotificationFailure catch (f) {
                              _showSnack(
                                f.localizedMessage(isKm: isKm),
                                isError: true,
                              );
                              return false;
                            }
                          },
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChipBar extends StatelessWidget {
  const _FilterChipBar({
    required this.activeFilter,
    required this.isKm,
    required this.isDark,
    required this.onSelect,
  });

  final NotificationCategory? activeFilter;
  final bool isKm;
  final bool isDark;
  final ValueChanged<NotificationCategory?> onSelect;

  @override
  Widget build(BuildContext context) {
    final options = <(NotificationCategory?, String)>[
      (null, isKm ? 'ទាំងអស់' : 'All'),
      (NotificationCategory.transaction, isKm ? 'ប្រតិបត្តិការ' : 'Transactions'),
      (NotificationCategory.security, isKm ? 'សុវត្ថិភាព' : 'Security'),
      (NotificationCategory.reminder, isKm ? 'ការរំលឹក' : 'Reminders'),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            ChoiceChip(
              label: Text(options[i].$2),
              selected: activeFilter == options[i].$1,
              onSelected: (_) => onSelect(options[i].$1),
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              labelPadding: const EdgeInsets.symmetric(horizontal: 10),
              backgroundColor: isDark ? const Color(0xFF0E1628) : null,
              selectedColor: isDark ? const Color(0xFF0EA5E9) : null,
              side: BorderSide(
                color: activeFilter == options[i].$1
                    ? const Color(0xFF38BDF8)
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : Colors.black12),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
              labelStyle: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: activeFilter == options[i].$1
                    ? Colors.white
                    : (isDark ? const Color(0xFF94A3B8) : null),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NotificationSwipeTile extends StatelessWidget {
  const _NotificationSwipeTile({
    required this.item,
    required this.localeCode,
    required this.isKm,
    required this.isDark,
    required this.icon,
    required this.accentColor,
    required this.onTap,
    required this.onMarkRead,
    required this.onAttemptHide,
  });

  final NotificationItem item;
  final String localeCode;
  final bool isKm;
  final bool isDark;
  final IconData icon;
  final Color accentColor;
  final VoidCallback onTap;
  final Future<void> Function() onMarkRead;
  final Future<bool> Function() onAttemptHide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final title = item.localizedTitle(localeCode: localeCode);
    final body = item.localizedBody(localeCode: localeCode);
    final timeStr =
        DateFormat.MMMd(localeCode).add_jm().format(item.createdAt.toLocal());

    return Dismissible(
      key: ValueKey('notif-dismiss-${item.id}'),
      direction: DismissDirection.horizontal,
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          if (!item.isRead) {
            await onMarkRead();
          }
          // Keep item in list after marking read
          return false;
        }
        return onAttemptHide();
      },
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: const Color(0xFF10B981).withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            const Icon(Icons.mark_email_read_rounded, color: Color(0xFF10B981)),
            const SizedBox(width: 8),
            Text(
              isKm ? 'សម្គាល់ថាបានអាន' : 'Mark read',
              style: const TextStyle(
                color: Color(0xFF10B981),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: (item.canHide
                  ? const Color(0xFFEF4444)
                  : const Color(0xFF6B7280))
              .withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              item.canHide
                  ? (isKm ? 'លាក់' : 'Hide')
                  : (isKm ? 'មិនអាចលុបបាន' : 'Protected'),
              style: TextStyle(
                color: item.canHide
                    ? const Color(0xFFEF4444)
                    : (isDark ? Colors.white70 : Colors.black54),
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              item.canHide
                  ? Icons.visibility_off_outlined
                  : Icons.lock_outline_rounded,
              color: item.canHide
                  ? const Color(0xFFEF4444)
                  : (isDark ? Colors.white70 : Colors.black54),
            ),
          ],
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: isDark
              ? (item.isRead
                  ? const Color(0xFF0B1220)
                  : const Color(0xFF0E1628))
              : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: item.isRead
                ? (isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.08))
                : (isDark
                    ? const Color(0xFF38BDF8).withValues(alpha: 0.42)
                    : Theme.of(context).colorScheme.primary.withValues(alpha: 0.35)),
            width: item.isRead ? 1 : 1.3,
          ),
          boxShadow: [
            if (isDark && !item.isRead)
              BoxShadow(
                color: const Color(0xFF0EA5E9).withValues(alpha: 0.10),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
          ],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            accentColor.withValues(alpha: 0.24),
                            accentColor.withValues(alpha: 0.10),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: accentColor.withValues(alpha: 0.38),
                        ),
                      ),
                      child: Icon(icon, size: 21, color: accentColor),
                    ),
                    if (!item.isRead)
                      Positioned(
                        top: -2,
                        right: -2,
                        child: Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: const Color(0xFF38BDF8),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF0E1628)
                                  : Colors.white,
                              width: 1.8,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: item.isRead
                                    ? FontWeight.w600
                                    : FontWeight.w700,
                                height: 1.25,
                              ),
                            ),
                          ),
                          if (item.category.isSecurity) ...[
                            const SizedBox(width: 6),
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Icon(
                                Icons.lock_rounded,
                                size: 14,
                                color: accentColor,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        body,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isDark
                              ? Colors.white70
                              : colorScheme.onSurfaceVariant,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              timeStr,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isDark
                                    ? Colors.white38
                                    : colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (item.priority == NotificationPriority.critical ||
                              item.priority == NotificationPriority.high)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: accentColor.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                item.priority == NotificationPriority.critical
                                    ? (isKm ? 'បន្ទាន់' : 'CRITICAL')
                                    : (isKm ? 'សំខាន់' : 'HIGH'),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: accentColor,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final base = isDark ? Colors.white10 : Colors.black12;
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: 6,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, _) => Container(
        height: 88,
        decoration: BoxDecoration(
          color: base,
          borderRadius: BorderRadius.circular(18),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.isKm,
    required this.isDark,
    required this.hasFilter,
    this.onClearFilter,
  });

  final bool isKm;
  final bool isDark;
  final bool hasFilter;
  final VoidCallback? onClearFilter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        children: [
          Icon(
            Icons.notifications_none_rounded,
            size: 56,
            color: isDark ? Colors.white30 : Colors.black26,
          ),
          const SizedBox(height: 14),
          Text(
            hasFilter
                ? (isKm
                    ? 'មិនមានការជូនដំណឹងក្នុងប្រភេទនេះទេ'
                    : 'No notifications in this category')
                : (isKm ? 'មិនទាន់មានការជូនដំណឹងទេ' : 'No notifications yet'),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isKm
                ? 'រាល់ការជូនដំណឹងអំពីប្រតិបត្តិការ សុវត្ថិភាព និងការរំលឹកនឹងបង្ហាញនៅទីនេះ។'
                : 'Transaction, security, and reminder alerts will appear here automatically.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
          if (onClearFilter != null) ...[
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: onClearFilter,
              child: Text(isKm ? 'បង្ហាញទាំងអស់' : 'Show all'),
            ),
          ],
        ],
      ),
    );
  }
}

class _ErrorOrOfflineState extends StatelessWidget {
  const _ErrorOrOfflineState({
    required this.isOffline,
    required this.isKm,
    required this.isDark,
    required this.message,
    required this.onRetry,
  });

  final bool isOffline;
  final bool isKm;
  final bool isDark;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isOffline
                  ? Icons.wifi_off_rounded
                  : Icons.error_outline_rounded,
              size: 54,
              color: isOffline
                  ? const Color(0xFFF59E0B)
                  : const Color(0xFFEF4444),
            ),
            const SizedBox(height: 14),
            Text(
              isOffline
                  ? (isKm ? 'គ្មានការភ្ជាប់អ៊ីនធឺណិត' : 'You are offline')
                  : (isKm ? 'មានបញ្ហាក្នុងការផ្ទុក' : 'Something went wrong'),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(isKm ? 'ព្យាយាមម្តងទៀត' : 'Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfiniteScrollFooter extends StatelessWidget {
  const _InfiniteScrollFooter({
    required this.isLoading,
    required this.hasMore,
    required this.error,
    required this.isKm,
    required this.onLoadMore,
  });

  final bool isLoading;
  final bool hasMore;
  final NotificationFailure? error;
  final bool isKm;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          ),
        ),
      );
    }
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: TextButton.icon(
            onPressed: onLoadMore,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(
              isKm ? 'ផ្ទុកបន្ថែមម្តងទៀត' : 'Retry loading more',
            ),
          ),
        ),
      );
    }
    if (hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: TextButton(
            onPressed: onLoadMore,
            child: Text(isKm ? 'ផ្ទុកបន្ថែម' : 'Load more'),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

