import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

/// Reusable status badge displaying Active / Frozen / Closed states with
/// color-coded chip styling matching the blur-black glass design system.
class AccountStatusChip extends StatelessWidget {
  const AccountStatusChip({
    super.key,
    required this.status,
    this.compact = false,
  });

  final AccountStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final (Color bg, Color fg, IconData icon) = switch (status) {
      AccountStatus.active => (
          const Color(0xFF10B981).withValues(alpha: isDark ? 0.18 : 0.12),
          const Color(0xFF10B981),
          Icons.check_circle_rounded,
        ),
      AccountStatus.frozen => (
          const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.20 : 0.14),
          const Color(0xFFF59E0B),
          Icons.ac_unit_rounded,
        ),
      AccountStatus.closed => (
          const Color(0xFFEF4444).withValues(alpha: isDark ? 0.20 : 0.12),
          const Color(0xFFEF4444),
          Icons.cancel_rounded,
        ),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 12 : 14, color: fg),
          const SizedBox(width: 5),
          Text(
            status.localizedName(l10n),
            style: TextStyle(
              color: fg,
              fontSize: compact ? 11 : 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

