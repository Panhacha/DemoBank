import 'package:demo_bank_app/features/security/presentation/security_providers.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Non-blocking rooted/jailbroken warning banner (Module 8 demo policy: warn, do not block).
class RootedDeviceWarningBanner extends ConsumerWidget {
  const RootedDeviceWarningBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isRooted = ref.watch(isDeviceRootedProvider).asData?.value ?? false;
    if (!isRooted) return const SizedBox.shrink();

    final isKm = ref.watch(localeProvider).languageCode == 'km';
    final theme = Theme.of(context);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFF59E0B).withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: Color(0xFFF59E0B),
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isKm
                      ? 'ការព្រមាន៖ ឧបករណ៍អាចត្រូវបាន Root ឬ Jailbreak'
                      : 'Security Notice: Rooted / Jailbroken Device Detected',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFFF59E0B),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  isKm
                      ? 'ឧបករណ៍ដែលបាន Root/Jailbreak អាចកាត់បន្ថយសុវត្ថិភាពទិន្នន័យធនាគារ។ (Demo Mode៖ បង្ហាញការព្រមានតែមិនបិទការប្រើប្រាស់ទេ)'
                      : 'Modified devices reduce banking security. In this learning app, access remains open with a warning.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

