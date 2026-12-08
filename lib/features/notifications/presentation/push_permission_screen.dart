import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/domain/push_models.dart';
import 'package:demo_bank_app/features/notifications/presentation/notifications_providers.dart';
import 'package:demo_bank_app/features/notifications/presentation/push_providers.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Friendly Khmer/English pre-permission & push status screen (Module 7 Phase 2).
///
/// Explains why banking notifications matter, highlights lock-screen privacy
/// (amounts hidden by default), and handles the OS denied state cleanly.
class PushPermissionScreen extends ConsumerStatefulWidget {
  const PushPermissionScreen({super.key});

  @override
  ConsumerState<PushPermissionScreen> createState() =>
      _PushPermissionScreenState();
}

class _PushPermissionScreenState extends ConsumerState<PushPermissionScreen>
    with WidgetsBindingObserver {
  bool _isRequesting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(pushPermissionStateProvider.notifier).refresh();
    }
  }

  Future<void> _onEnablePressed(bool isKm) async {
    setState(() => _isRequesting = true);
    try {
      final result = await ref
          .read(pushPermissionStateProvider.notifier)
          .requestPermission();
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      if (result.isGranted) {
        messenger.showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              isKm
                  ? 'បានបើកការជូនដំណឹង Push ដោយជោគជ័យ!'
                  : 'Push notifications enabled!',
            ),
          ),
        );
      } else {
        messenger.showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              isKm
                  ? 'ការជូនដំណឹងត្រូវបានបដិសេធ។ សូមបើកក្នុងការកំណត់ប្រព័ន្ធទូរស័ព្ទ។'
                  : 'Notifications were denied. Enable them in System Settings.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isRequesting = false);
    }
  }

  Future<void> _sendLocalPreview(bool isKm) async {
    final service = ref.read(pushNotificationServiceProvider);
    final preview = NotificationItem(
      id: 'local-preview-${DateTime.now().millisecondsSinceEpoch}',
      type: 'money_received',
      category: NotificationCategory.transaction,
      priority: NotificationPriority.normal,
      titleKey: 'notif.money_received.title',
      bodyKey: 'notif.money_received.body',
      params: const {
        'amount_formatted': r'$25.00',
        'counterparty': 'Sokha',
        'account_last4': '1234',
      },
      relatedEntityType: 'transaction',
      timestamp: DateTime.now(),
    );
    await service.showLocalNotification(preview);
    ref.read(inAppAlertProvider.notifier).trigger(preview);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            isKm
                ? 'បានផ្ញើការជូនដំណឹងសាកល្បង (លាក់ទឹកប្រាក់លើ Lock Screen ជាលំនាំដើម)'
                : 'Preview sent (exact amount hidden on lock screen by default)',
          ),
        ),
      );
  }

  void _showSystemSettingsHelp(BuildContext context, bool isKm) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isKm ? 'របៀបបើកការជូនដំណឹងក្នុងប្រព័ន្ធ' : 'Open System Settings',
        ),
        content: Text(
          isKm
              ? '1. បើក Settings របស់ទូរស័ព្ទអ្នក\n'
                  '2. ជ្រើសរើស Apps → Demo Bank\n'
                  '3. ចុច Notifications ហើយបើក Allow notifications\n'
                  '4. ត្រឡប់មកកម្មវិធីវិញ ស្ថានភាពនឹងធ្វើបច្ចុប្បន្នភាពដោយស្វ័យប្រវត្តិ។'
              : '1. Open your phone Settings\n'
                  '2. Go to Apps → Demo Bank\n'
                  '3. Tap Notifications and turn ON Allow notifications\n'
                  '4. Return to this screen to refresh automatically.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(
                const ClipboardData(text: 'Settings > Apps > Demo Bank > Notifications'),
              );
              Navigator.of(ctx).pop();
            },
            child: Text(isKm ? 'ចម្លងជំហាន' : 'Copy steps'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(isKm ? 'យល់ព្រម' : 'Got it'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final localeCode = ref.watch(localeProvider).languageCode;
    final isKm = localeCode == 'km';
    final permAsync = ref.watch(pushPermissionStateProvider);
    final service = ref.watch(pushNotificationServiceProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(isKm ? 'ការជូនដំណឹង Push' : 'Push Notifications'),
      ),
      body: SafeArea(
        child: permAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline_rounded, size: 48),
                  const SizedBox(height: 12),
                  Text(
                    isKm
                        ? 'មិនអាចពិនិត្យសិទ្ធិជូនដំណឹងបានទេ'
                        : 'Could not check notification permission',
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => ref
                        .read(pushPermissionStateProvider.notifier)
                        .refresh(),
                    child: Text(isKm ? 'ព្យាយាមម្តងទៀត' : 'Try again'),
                  ),
                ],
              ),
            ),
          ),
          data: (permState) {
            final isGranted = permState.isGranted;
            final isDenied = permState.isDenied;

            return ListView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
              children: [
                GlassContainer(
                  borderRadius: 22,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: (isGranted
                                  ? const Color(0xFF10B981)
                                  : isDenied
                                      ? const Color(0xFFEF4444)
                                      : Colors.white)
                              .withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isGranted
                              ? Icons.notifications_active_rounded
                              : isDenied
                                  ? Icons.notifications_off_rounded
                                  : Icons.notifications_outlined,
                          size: 34,
                          color: isGranted
                              ? const Color(0xFF10B981)
                              : isDenied
                                  ? const Color(0xFFEF4444)
                                  : (isDark
                                      ? Colors.white
                                      : theme.colorScheme.primary),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        isGranted
                            ? (isKm
                                ? 'ការជូនដំណឹង Push កំពុងដំណើរការ'
                                : 'Push notifications are active')
                            : isDenied
                                ? (isKm
                                    ? 'ការជូនដំណឹងត្រូវបានបិទនៅលើប្រព័ន្ធ'
                                    : 'Notifications are blocked')
                                : (isKm
                                    ? 'ទទួលដំណឹងភ្លាមៗអំពីគណនីរបស់អ្នក'
                                    : 'Stay instantly informed'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isKm
                            ? 'ទទួលការជូនដំណឹងភ្លាមៗពេលមានប្រាក់ចូល ប្រតិបត្តិការថ្មី ការព្រមានសុវត្ថិភាព និងថ្ងៃផុតកំណត់បង់វិក្កយបត្រ។'
                            : 'Get instant alerts for money received, transfers, critical security activity, and upcoming bills.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Benefits + Privacy explanation
                GlassContainer(
                  borderRadius: 20,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _BenefitRow(
                        icon: Icons.swap_horiz_rounded,
                        color: const Color(0xFF10B981),
                        title: isKm ? 'ប្រតិបត្តិការភ្លាមៗ' : 'Instant transactions',
                        subtitle: isKm
                            ? 'ដឹងភ្លាមៗពេលទទួល ឬផ្ទេរប្រាក់ជោគជ័យ'
                            : 'Know immediately when money arrives or leaves',
                      ),
                      const SizedBox(height: 12),
                      _BenefitRow(
                        icon: Icons.shield_outlined,
                        color: const Color(0xFFEF4444),
                        title: isKm
                            ? 'សុវត្ថិភាពខ្ពស់ (High Importance)'
                            : 'Critical security alerts',
                        subtitle: isKm
                            ? 'ការព្រមានការចូលពីឧបករណ៍ថ្មី ឬសកម្មភាពគួរឲ្យសង្ស័យ'
                            : 'High-priority alerts for new logins or suspicious activity',
                      ),
                      const SizedBox(height: 12),
                      _BenefitRow(
                        icon: Icons.lock_outline_rounded,
                        color: const Color(0xFFF59E0B),
                        title: isKm
                            ? 'ឯកជនភាពលើ Lock Screen'
                            : 'Lock-screen privacy by default',
                        subtitle: isKm
                            ? 'មិនបង្ហាញចំនួនទឹកប្រាក់ លេខគណនីពេញ ឬ PIN លើអេក្រង់ចាក់សោរឡើយ (បិទជាលំនាំដើម)'
                            : 'Amounts, full account numbers, and PINs are never shown on the lock screen unless enabled',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Firebase status notice (transparent real vs demo info)
                if (!service.isFirebaseAvailable)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: Color(0xFFF59E0B),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            isKm
                                ? 'Firebase (google-services.json) មិនទាន់បានភ្ជាប់ទេ — Local & In-app notifications នៅតែដំណើរការធម្មតា។'
                                : 'Firebase config is not attached yet — Local & In-app notifications still work. See docs/FIREBASE_PUSH_SETUP.md to enable remote FCM.',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 20),

                // Primary CTA
                if (isDenied) ...[
                  FilledButton.icon(
                    onPressed: () => _showSystemSettingsHelp(context, isKm),
                    icon: const Icon(Icons.settings_outlined),
                    label: Text(
                      isKm
                          ? 'របៀបបើកក្នុងការកំណត់ប្រព័ន្ធ'
                          : 'How to enable in System Settings',
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () => ref
                        .read(pushPermissionStateProvider.notifier)
                        .refresh(),
                    child: Text(
                      isKm ? 'ពិនិត្យស្ថានភាពម្តងទៀត' : 'Re-check permission',
                    ),
                  ),
                ] else if (!isGranted) ...[
                  FilledButton.icon(
                    onPressed:
                        _isRequesting ? null : () => _onEnablePressed(isKm),
                    icon: _isRequesting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.notifications_active_rounded),
                    label: Text(
                      isKm ? 'អនុញ្ញាតការជូនដំណឹង' : 'Enable notifications',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () {
                      if (context.canPop()) context.pop();
                    },
                    child: Text(isKm ? 'ពេលក្រោយ' : 'Maybe later'),
                  ),
                ] else ...[
                  FilledButton.icon(
                    onPressed: () => _sendLocalPreview(isKm),
                    icon: const Icon(Icons.send_rounded),
                    label: Text(
                      isKm
                          ? 'សាកល្បងការជូនដំណឹងលើឧបករណ៍នេះ'
                          : 'Preview local notification',
                    ),
                  ),
                ],
                if (!isGranted) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => _sendLocalPreview(isKm),
                    icon: const Icon(Icons.science_outlined, size: 18),
                    label: Text(
                      isKm
                          ? 'សាកល្បងបង្ហាញការជូនដំណឹង'
                          : 'Test in-app / local preview',
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BenefitRow extends StatelessWidget {
  const _BenefitRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 18, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

