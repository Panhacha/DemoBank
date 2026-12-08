import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/features/security/domain/device_models.dart';
import 'package:demo_bank_app/features/security/domain/security_models.dart';
import 'package:demo_bank_app/features/security/presentation/device_providers.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// Immutable Login Activity Timeline Screen (Module 8 Phase 3).
class LoginActivityScreen extends ConsumerWidget {
  const LoginActivityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final localeCode = ref.watch(localeProvider).languageCode;
    final isKm = localeCode == 'km';
    final activeFilter = ref.watch(loginActivityFilterProvider);
    final activityAsync = ref.watch(loginActivityProvider);

    final filters = <(String, String)>[
      ('all', isKm ? 'ទាំងអស់' : 'All'),
      ('success', isKm ? 'ជោគជ័យ' : 'Success'),
      ('failed', isKm ? 'បរាជ័យ' : 'Failed'),
      ('security', isKm ? 'សុវត្ថិភាព' : 'Security'),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(isKm ? 'ប្រវត្តិការចូលគណនី' : 'Login Activity'),
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                for (var i = 0; i < filters.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(filters[i].$2),
                    selected: activeFilter == filters[i].$1,
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => ref
                        .read(loginActivityFilterProvider.notifier)
                        .setFilter(filters[i].$1),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: activityAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) {
                final f = err is SecurityFailure
                    ? err
                    : const SecurityFailure(SecurityFailureCode.unknown);
                final isOffline = f.code == SecurityFailureCode.network;
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isOffline
                              ? Icons.wifi_off_rounded
                              : Icons.error_outline_rounded,
                          size: 48,
                          color: isOffline
                              ? const Color(0xFF64748B)
                              : const Color(0xFFEF4444),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          isOffline
                              ? (isKm ? 'គ្មានការភ្ជាប់អ៊ីនធឺណិត' : 'You are offline')
                              : f.localizedMessage(isKm: isKm),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 14),
                        FilledButton(
                          onPressed: () =>
                              ref.read(loginActivityProvider.notifier).refresh(),
                          child: Text(isKm ? 'ព្យាយាមម្តងទៀត' : 'Try again'),
                        ),
                      ],
                    ),
                  ),
                );
              },
              data: (events) {
                if (events.isEmpty) {
                  return RefreshIndicator(
                    onRefresh: () =>
                        ref.read(loginActivityProvider.notifier).refresh(),
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 90),
                        Center(
                          child: Text(
                            isKm
                                ? 'មិនទាន់មានប្រវត្តិការចូលគណនីទេ'
                                : 'No login activity recorded yet',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: () =>
                      ref.read(loginActivityProvider.notifier).refresh(),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                    itemCount: events.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, idx) {
                      final ev = events[idx];
                      final color = !ev.success
                          ? const Color(0xFFEF4444)
                          : (ev.riskScore >= 40
                              ? const Color(0xFF38BDF8)
                              : const Color(0xFF10B981));
                      final timeStr = DateFormat.yMMMd(localeCode)
                          .add_jm()
                          .format(ev.createdAt.toLocal());

                      return GlassContainer(
                        borderRadius: 16,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  ev.success
                                      ? Icons.check_circle_outline_rounded
                                      : Icons.error_outline_rounded,
                                  size: 20,
                                  color: color,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    ev.localizedTitle(isKm: isKm),
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      _showNotMeDialog(context, ev, isKm),
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                  ),
                                  child: Text(
                                    isKm ? 'មិនមែនជាខ្ញុំ?' : 'Not me?',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFFEF4444),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${ev.deviceName} • ${ev.coarseLocation}',
                              style: theme.textTheme.bodySmall,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$timeStr (ICT)',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isDark ? Colors.white54 : Colors.black45,
                              ),
                            ),
                          ],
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

  void _showNotMeDialog(BuildContext context, LoginEvent ev, bool isKm) {
    final router = GoRouter.maybeOf(context);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isKm ? 'សកម្មភាពមិនស្គាល់?' : 'Unrecognized Activity?',
        ),
        content: Text(
          isKm
              ? 'សូមប្តូរលេខ PIN / ពាក្យសម្ងាត់ ហើយចាកចេញពីឧបករណ៍ផ្សេងទាំងអស់ភ្លាមៗ ដើម្បីការពារគណនីរបស់អ្នក។'
              : 'Immediately sign out all other devices and change your PIN/password to secure your account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(isKm ? 'បិទ' : 'Close'),
          ),
          OutlinedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              router?.push(AppRoutes.securityDevices);
            },
            child: Text(isKm ? 'គ្រប់គ្រងឧបករណ៍' : 'Manage Devices'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              router?.push(AppRoutes.securityChangePin);
            },
            child: Text(isKm ? 'ប្តូរ PIN ភ្លាម' : 'Change PIN Now'),
          ),
        ],
      ),
    );
  }
}

