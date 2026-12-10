import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:demo_bank_app/core/widgets/async_state_view.dart';
import 'package:demo_bank_app/features/profile/domain/profile_history_item.dart';
import 'package:demo_bank_app/features/profile/presentation/profile_providers.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';

class ProfileHistoryScreen extends ConsumerWidget {
  const ProfileHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isKhmer = ref.watch(localeProvider).languageCode == 'km';
    final historyAsync = ref.watch(profileHistoryProvider);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? Colors.transparent : const Color(0xFF090D16),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          isKhmer ? 'ប្រវត្តិផ្លាស់ប្តូរព័ត៌មាន' : 'Profile Change History',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: AsyncStateView<List<ProfileHistoryItem>>(
        isLoading: historyAsync.isLoading,
        error: historyAsync.error,
        data: historyAsync.asData?.value,
        onRetry: () => ref.invalidate(profileHistoryProvider),
        builder: (context, items) {
          if (items.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.history, size: 54, color: Colors.white24),
                  const SizedBox(height: 12),
                  Text(
                    isKhmer
                        ? 'មិនទាន់មានប្រវត្តិផ្លាស់ប្តូរទេ'
                        : 'No profile history recorded yet',
                    style: const TextStyle(color: Colors.white54, fontSize: 15),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (ctx, index) {
              final item = items[index];
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF131D31),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white.withOpacity(0.04)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          item.fieldLabel(isKhmer),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          '${item.createdAt.year}-${item.createdAt.month.toString().padLeft(2, '0')}-${item.createdAt.day.toString().padLeft(2, '0')} ${item.createdAt.hour.toString().padLeft(2, '0')}:${item.createdAt.minute.toString().padLeft(2, '0')}',
                          style: const TextStyle(color: Colors.white38, fontSize: 11),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (item.oldValueMasked != null) ...[
                          Text(
                            item.oldValueMasked!,
                            style: const TextStyle(
                              color: Color(0xFFF87171),
                              decoration: TextDecoration.lineThrough,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.arrow_forward, size: 14, color: Colors.white38),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          item.newValueMasked ?? '---',
                          style: const TextStyle(
                            color: Color(0xFF34D399),
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
