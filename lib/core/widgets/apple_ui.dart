import 'dart:ui';

import 'package:flutter/material.dart';

/// Apple iOS system palette and grouped surface tokens.
abstract final class AppleColors {
  static const Color blue = Color(0xFF0A84FF);
  static const Color green = Color(0xFF30D158);
  static const Color red = Color(0xFFFF453A);
  static const Color orange = Color(0xFFFF9F0A);
  static const Color purple = Color(0xFFBF5AF2);
  static const Color indigo = Color(0xFF5E5CE6);
  static const Color teal = Color(0xFF64D2FF);

  static const Color groupedBackgroundLight = Color(0xFFF2F2F7);
  static const Color groupedSurfaceDark = Color(0xFF1C1C1E);
  static const Color groupedElevatedDark = Color(0xFF2C2C2E);
  static const Color secondaryLabelDark = Color(0xFF8E8E93);

  static Color scaffoldBg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? Colors.transparent
          : groupedBackgroundLight;

  static Color cardSurface(BuildContext context, {double darkAlpha = 0.84}) =>
      Theme.of(context).brightness == Brightness.dark
          ? groupedSurfaceDark.withValues(alpha: darkAlpha)
          : Colors.white;

  static Color hairline(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? Colors.white.withValues(alpha: 0.11)
          : Colors.black.withValues(alpha: 0.08);

  static Color secondaryText(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? Colors.white.withValues(alpha: 0.62)
          : const Color(0xFF6C6C70);

  static const List<FontFeature> tabularNums = [FontFeature.tabularFigures()];
}

/// iOS grouped inset card with subtle translucent glass fill and 0.6px hairline border.
class AppleGroupedCard extends StatelessWidget {
  const AppleGroupedCard({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius = 18,
    this.blur = false,
    this.sigma = 14,
    this.color,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double borderRadius;
  final bool blur;
  final double sigma;
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final bg = color ?? AppleColors.cardSurface(context);
    final border = borderColor ?? AppleColors.hairline(context);

    final inner = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: border, width: 0.7),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: child,
      ),
    );

    if (!blur) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: inner,
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: inner,
      ),
    );
  }
}

/// Uppercase/clean iOS Settings grouped section header.
class AppleSectionHeader extends StatelessWidget {
  const AppleSectionHeader(
    this.title, {
    super.key,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 8),
  });

  final String title;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: padding,
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
          color: isDark
              ? Colors.white.withValues(alpha: 0.62)
              : const Color(0xFF6C6C70),
        ),
      ),
    );
  }
}

/// Square-rounded iOS Settings/Notification icon badge.
class AppleIconBadge extends StatelessWidget {
  const AppleIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 30,
    this.iconSize,
    this.filled = false,
  });

  final IconData icon;
  final Color color;
  final double size;
  final double? iconSize;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(size * 0.28),
        border: filled
            ? null
            : Border.all(color: color.withValues(alpha: 0.28), width: 0.6),
      ),
      child: Icon(
        icon,
        size: iconSize ?? (size * 0.56),
        color: filled ? Colors.white : color,
      ),
    );
  }
}

/// Crisp iOS 0.6px hairline divider.
class AppleHairlineDivider extends StatelessWidget {
  const AppleHairlineDivider({
    super.key,
    this.indent = 0,
    this.endIndent = 0,
  });

  final double indent;
  final double endIndent;

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 0.6,
      thickness: 0.6,
      indent: indent,
      endIndent: endIndent,
      color: AppleColors.hairline(context),
    );
  }
}

/// Apple-style sliding segmented control track for concise option switching.
class AppleSegmentedControl<T> extends StatelessWidget {
  const AppleSegmentedControl({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.compact = false,
  });

  final List<({T value, String label})> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final trackColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE5E5EA);
    final activeColor = isDark ? const Color(0xFF3A3A3C) : Colors.white;

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(compact ? 11 : 12),
      ),
      child: Row(
        mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
        children: [
          for (final option in options)
            compact
                ? _buildSegment(context, option, activeColor, isDark)
                : Expanded(
                    child: _buildSegment(context, option, activeColor, isDark),
                  ),
        ],
      ),
    );
  }

  Widget _buildSegment(
    BuildContext context,
    ({T value, String label}) option,
    Color activeColor,
    bool isDark,
  ) {
    final isSelected = option.value == selected;
    return GestureDetector(
      onTap: () => onSelected(option.value),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 8,
          vertical: compact ? 5 : 8,
        ),
        decoration: BoxDecoration(
          color: isSelected ? activeColor : Colors.transparent,
          borderRadius: BorderRadius.circular(compact ? 8 : 9),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.08),
                    blurRadius: 6,
                    offset: const Offset(0, 1.5),
                  ),
                ]
              : null,
        ),
        child: Text(
          option.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: compact ? 11.5 : 13,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            color: isSelected
                ? (isDark ? Colors.white : Colors.black)
                : (isDark
                    ? Colors.white.withValues(alpha: 0.65)
                    : const Color(0xFF6C6C70)),
          ),
        ),
      ),
    );
  }
}

/// Apple ContentUnavailableView-inspired frosted card for error, offline, and empty states.
class AppleContentUnavailableCard extends StatelessWidget {
  const AppleContentUnavailableCard({
    super.key,
    required this.icon,
    required this.accentColor,
    required this.title,
    required this.message,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
  });

  final IconData icon;
  final Color accentColor;
  final String title;
  final String message;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: AppleGroupedCard(
          blur: isDark,
          borderRadius: 24,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.30),
                  ),
                ),
                child: Icon(icon, size: 30, color: accentColor),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppleColors.secondaryText(context),
                  height: 1.4,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: onAction,
                  style: FilledButton.styleFrom(
                    backgroundColor: isDark ? Colors.white : AppleColors.blue,
                    foregroundColor: isDark ? Colors.black : Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 12,
                    ),
                    shape: const StadiumBorder(),
                  ),
                  icon: actionIcon != null
                      ? Icon(actionIcon, size: 18)
                      : const SizedBox.shrink(),
                  label: Text(
                    actionLabel!,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

