import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:demo_bank_app/core/theme/app_colors.dart';
import 'package:demo_bank_app/features/digital_services/domain/currency_models.dart';
import 'package:demo_bank_app/features/digital_services/presentation/multicurrency_providers.dart';

class RateHistoryBottomSheet extends ConsumerWidget {
  final FxRate rate;

  const RateHistoryBottomSheet({super.key, required this.rate});

  static Future<void> show(BuildContext context, FxRate rate) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => RateHistoryBottomSheet(rate: rate),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final params = RateHistoryParams(
      base: rate.baseCurrency,
      quote: rate.quoteCurrency,
      days: 30,
    );
    final historyAsync = ref.watch(rateHistoryProvider(params));

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.backgroundSecondary,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Header with flags and pair name
          Row(
            children: [
              Text(
                rate.flagEmoji ?? '💱',
                style: const TextStyle(fontSize: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${rate.baseCurrency}/${rate.quoteCurrency}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      '${rate.nameKm} (${rate.nameEn})',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white70),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Current Rates Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Expanded(
                  child: _RateCol(
                    label: 'ទិញចូល (Buy)',
                    rateStr: rate.formatRate(rate.buyRate),
                    color: AppColors.success,
                  ),
                ),
                Container(width: 1, height: 36, color: Colors.white10),
                Expanded(
                  child: _RateCol(
                    label: 'តម្លៃកណ្តាល (Mid)',
                    rateStr: rate.formatRate(rate.midRate),
                    color: AppColors.primary,
                  ),
                ),
                Container(width: 1, height: 36, color: Colors.white10),
                Expanded(
                  child: _RateCol(
                    label: 'លក់ចេញ (Sell)',
                    rateStr: rate.formatRate(rate.sellRate),
                    color: AppColors.warning,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // 30-Day Trend History title
          Row(
            children: [
              Icon(Icons.show_chart, color: AppColors.primary, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'និន្នាការ ៣០ ថ្ងៃកន្លងមក (30-Day Rate Trend)',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Trend Chart / Points
          historyAsync.when(
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              ),
            ),
            error: (err, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'មិនអាចទាញទិន្នន័យអត្រាប្តូរប្រាក់: $err',
                  style: TextStyle(color: AppColors.error),
                ),
              ),
            ),
            data: (points) {
              if (points.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('គ្មានទិន្នន័យប្រវត្តិអត្រាប្តូរប្រាក់ឡើយ',
                        style: TextStyle(color: Colors.white54)),
                  ),
                );
              }

              final minMid = points
                  .map((p) => p.midRate)
                  .reduce((a, b) => a < b ? a : b);
              final maxMid = points
                  .map((p) => p.midRate)
                  .reduce((a, b) => a > b ? a : b);
              final range = maxMid - minMid == 0 ? 1.0 : (maxMid - minMid);

              return Column(
                children: [
                  // High / Low stats pill
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'ទាបបំផុត: ${rate.formatRate(minMid)}',
                            style: const TextStyle(fontSize: 12, color: Colors.white70),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            'ខ្ពស់បំផុត: ${rate.formatRate(maxMid)}',
                            textAlign: TextAlign.end,
                            style: const TextStyle(fontSize: 12, color: Colors.white70),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Sparkline graph
                  Container(
                    height: 100,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: CustomPaint(
                      painter: _SparklinePainter(
                        points: points.map((p) => (p.midRate - minMid) / range).toList(),
                        color: AppColors.primary,
                      ),
                      child: Container(),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),

          // Disclaimer note
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surface.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 16, color: Colors.white54),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'អត្រាប្តូរប្រាក់នេះគឺសម្រាប់ជាព័ត៌មាន (Demo Market Rates)។ អត្រាពិតប្រាកដនឹងត្រូវចាក់សោ (Locked Quote) នៅពេលលោកអ្នកធ្វើប្រតិបត្តិការប្តូរប្រាក់។',
                    style: TextStyle(fontSize: 12, color: Colors.white54, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RateCol extends StatelessWidget {
  final String label;
  final String rateStr;
  final Color color;

  const _RateCol({
    required this.label,
    required this.rateStr,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Colors.white54),
        ),
        const SizedBox(height: 4),
        Text(
          rateStr,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double> points; // normalized 0.0 to 1.0
  final Color color;

  _SparklinePainter({required this.points, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;

    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path();
    final dx = size.width / (points.length - 1);

    for (int i = 0; i < points.length; i++) {
      final x = i * dx;
      final y = size.height - (points[i] * (size.height - 16)) - 8;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    canvas.drawPath(path, paint);

    // Draw last point dot
    final lastX = size.width;
    final lastY = size.height - (points.last * (size.height - 16)) - 8;
    final dotPaint = Paint()..color = color;
    canvas.drawCircle(Offset(lastX, lastY), 4, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) {
    return oldDelegate.points != points || oldDelegate.color != color;
  }
}
