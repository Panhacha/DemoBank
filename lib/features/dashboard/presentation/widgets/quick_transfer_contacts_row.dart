import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/router/app_router.dart';

/// Horizontal Quick Send / Favorite Contacts row popular in Cambodian banking apps (ABA / Wing).
/// Designed with a calm, eye-friendly neutral palette.
class QuickTransferContactsRow extends StatelessWidget {
  const QuickTransferContactsRow({super.key});

  static const _mockFavorites = [
    {'name': 'ម៉ាក់ (Mom)', 'initial': 'M', 'account': '001988223'},
    {'name': 'ដារ៉ា (Dara)', 'initial': 'D', 'account': '002144556'},
    {'name': 'សុខា (Sokha)', 'initial': 'S', 'account': '003778899'},
    {'name': 'កាហ្វេ (Coffee)', 'initial': 'C', 'account': '009112233'},
    {'name': 'បងប្រុស (Bro)', 'initial': 'B', 'account': '005443322'},
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isKm = Localizations.localeOf(context).languageCode == 'km';

    final avatarBg = isDark
        ? const Color(0xFF1E2026)
        : const Color(0xFFF1F3F5);
    final avatarBorder = isDark
        ? Colors.white.withValues(alpha: 0.10)
        : Colors.black.withValues(alpha: 0.08);
    final avatarTextColor = isDark
        ? Colors.white.withValues(alpha: 0.95)
        : const Color(0xFF111827);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                isKm ? 'ផ្ទេរប្រាក់រហ័ស (Quick Send)' : 'Favorite Recipients',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => context.push(AppRoutes.transfer),
              child: Text(
                isKm ? 'ទាំងអស់ >' : 'View all >',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: isDark ? Colors.white70 : Colors.black54,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: [
              // Add New Favorite Button
              GestureDetector(
                onTap: () => context.push(AppRoutes.transfer),
                child: Column(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: avatarBg,
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.18)
                              : Colors.black.withValues(alpha: 0.12),
                          style: BorderStyle.solid,
                        ),
                      ),
                      child: Icon(
                        Icons.add_rounded,
                        color: isDark ? Colors.white : Colors.black87,
                        size: 22,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isKm ? 'បន្ថែម' : 'Add New',
                      style: const TextStyle(fontSize: 10, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),

              // Favorites items with subtle gold outline
              ..._mockFavorites.map((contact) {
                return Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: GestureDetector(
                    onTap: () => context.push(AppRoutes.transfer),
                    child: Column(
                      children: [
                        Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: avatarBg,
                            border: Border.all(
                              color: avatarBorder,
                              width: 1.0,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              contact['initial'] as String,
                              style: TextStyle(
                                color: avatarTextColor,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: 56,
                          child: Text(
                            contact['name'] as String,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }
}
