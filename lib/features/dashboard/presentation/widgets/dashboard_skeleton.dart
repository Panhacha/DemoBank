import 'package:flutter/material.dart';

/// Subtle animated skeleton placeholder used while loading dashboard cards
/// and recent transaction rows.
class SkeletonBox extends StatefulWidget {
  const SkeletonBox({
    super.key,
    required this.height,
    this.width = double.infinity,
    this.borderRadius = 12,
  });

  final double height;
  final double width;
  final double borderRadius;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseColor = Theme.of(context).colorScheme.surfaceContainerHighest;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final opacity = 0.35 + (_controller.value * 0.35);
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: baseColor.withValues(alpha: opacity),
            borderRadius: BorderRadius.circular(widget.borderRadius),
          ),
        );
      },
    );
  }
}

class BalanceCardSkeleton extends StatelessWidget {
  const BalanceCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SkeletonBox(height: 32, width: 72, borderRadius: 20),
                SizedBox(width: 8),
                SkeletonBox(height: 32, width: 72, borderRadius: 20),
              ],
            ),
            SizedBox(height: 20),
            SkeletonBox(height: 14, width: 120),
            SizedBox(height: 10),
            SkeletonBox(height: 34, width: 200),
            SizedBox(height: 18),
            SkeletonBox(height: 14, width: 160),
          ],
        ),
      ),
    );
  }
}

class TransactionsListSkeleton extends StatelessWidget {
  const TransactionsListSkeleton({super.key, this.itemCount = 4});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: List.generate(itemCount, (index) {
          return Column(
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    SkeletonBox(height: 40, width: 40, borderRadius: 20),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SkeletonBox(height: 14, width: 140),
                          SizedBox(height: 6),
                          SkeletonBox(height: 12, width: 90),
                        ],
                      ),
                    ),
                    SizedBox(width: 12),
                    SkeletonBox(height: 16, width: 72),
                  ],
                ),
              ),
              if (index < itemCount - 1) const Divider(height: 1),
            ],
          );
        }),
      ),
    );
  }
}

