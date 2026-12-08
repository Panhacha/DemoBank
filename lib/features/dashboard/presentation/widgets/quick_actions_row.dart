import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

class QuickActionsRow extends StatelessWidget {
  const QuickActionsRow({
    super.key,
    required this.onTransferTap,
    required this.onScanQrTap,
    required this.onReceiveTap,
    this.onMoreTap,
  });

  final VoidCallback onTransferTap;
  final VoidCallback onScanQrTap;
  final VoidCallback onReceiveTap;
  final VoidCallback? onMoreTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: _QuickActionCircle(
            icon: Icons.swap_horiz_rounded,
            label: l10n.actionTransfer,
            onTap: onTransferTap,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _QuickActionCircle(
            icon: Icons.qr_code_scanner_rounded,
            label: l10n.actionScanQr,
            onTap: onScanQrTap,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _QuickActionCircle(
            icon: Icons.qr_code_2_rounded,
            label: l10n.actionReceive,
            onTap: onReceiveTap,
          ),
        ),
        if (onMoreTap != null) ...[
          const SizedBox(width: 8),
          Expanded(
            child: _QuickActionCircle(
              icon: Icons.grid_view_rounded,
              label: l10n.actionMore,
              onTap: onMoreTap!,
            ),
          ),
        ],
      ],
    );
  }
}

class _QuickActionCircle extends StatelessWidget {
  const _QuickActionCircle({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final circleBg = isDark
        ? const Color(0xFF16171B)
        : theme.colorScheme.surfaceContainerHighest;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.09)
        : theme.colorScheme.outlineVariant;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: circleBg,
          shape: CircleBorder(side: BorderSide(color: borderColor)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: SizedBox(
              width: 60,
              height: 60,
              child: Icon(
                icon,
                size: 24,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w500,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
