import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/savings/domain/savings_goal.dart';

enum GoalPaceStatus {
  completed,
  onTrack,
  behind,
  overdue,
  noDeadline;

  String localizedLabel({required bool isKm}) {
    return switch (this) {
      GoalPaceStatus.completed => isKm ? 'សម្រេច 100%' : 'Completed',
      GoalPaceStatus.onTrack => isKm ? 'តាមផែនការ' : 'On Track',
      GoalPaceStatus.behind => isKm ? 'យឺតជាងផែនការ' : 'Behind',
      GoalPaceStatus.overdue => isKm ? 'ផុតកំណត់' : 'Overdue',
      GoalPaceStatus.noDeadline => isKm ? 'គ្មានកំណត់ថ្ងៃ' : 'Flexible',
    };
  }
}

class GoalProjection {
  const GoalProjection({
    required this.progressRatio,
    required this.progressPercent,
    required this.paceStatus,
    this.daysLeft,
    this.projectedCompletionDate,
    this.requiredMonthlySaving,
  });

  /// Clamped 0.0 .. 1.0
  final double progressRatio;

  /// Integer percentage 0 .. 100 (round half up)
  final int progressPercent;

  final GoalPaceStatus paceStatus;

  /// Calendar days remaining until deadline (negative if past deadline).
  final int? daysLeft;

  /// Estimated date the goal will reach 100% at the current daily saving pace.
  final DateTime? projectedCompletionDate;

  /// Minimum monthly saving required from today to hit the deadline (integer ceiling).
  final Money? requiredMonthlySaving;
}

/// Pure deterministic calculator for savings goal progress, pace, projected
/// completion date, and required monthly savings (using integer minor-unit math).
abstract final class GoalProjectionCalculator {
  static const int _maxProjectedDays = 365 * 50; // Cap at 50 years

  static GoalProjection compute(SavingsGoal goal, {DateTime? now}) {
    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);
    final createdDay = DateTime(
      goal.createdAt.year,
      goal.createdAt.month,
      goal.createdAt.day,
    );

    final targetMinor = goal.target.minorUnits;
    final savedMinor = goal.saved.minorUnits;
    final remainingMinor =
        targetMinor > savedMinor ? (targetMinor - savedMinor) : BigInt.zero;

    // Progress ratio & rounded integer percent (round half up)
    int percent = 0;
    double ratio = 0.0;
    if (targetMinor > BigInt.zero) {
      if (savedMinor >= targetMinor) {
        percent = 100;
        ratio = 1.0;
      } else if (savedMinor > BigInt.zero) {
        percent = (((savedMinor * BigInt.from(100)) + (targetMinor ~/ BigInt.two)) ~/
                targetMinor)
            .toInt()
            .clamp(0, 100);
        ratio = (savedMinor.toDouble() / targetMinor.toDouble()).clamp(0.0, 1.0);
      }
    }

    int? daysLeft;
    DateTime? deadlineDay;
    if (goal.deadline != null) {
      deadlineDay = DateTime(
        goal.deadline!.year,
        goal.deadline!.month,
        goal.deadline!.day,
      );
      daysLeft = deadlineDay.difference(today).inDays;
    }

    // Completed shortcut
    if (goal.isCompleted) {
      return GoalProjection(
        progressRatio: 1.0,
        progressPercent: 100,
        paceStatus: GoalPaceStatus.completed,
        daysLeft: daysLeft,
        projectedCompletionDate: goal.completedAt ?? today,
        requiredMonthlySaving: Money.fromMinorUnits(BigInt.zero, goal.currency),
      );
    }

    // Projected completion date based on current saving pace since creation.
    // elapsedDays >= 1 so day-0 deposits immediately yield a meaningful projection.
    final elapsedDays = (today.difference(createdDay).inDays).clamp(1, _maxProjectedDays);
    DateTime? projectedDate;
    if (savedMinor > BigInt.zero && remainingMinor > BigInt.zero) {
      // remainingDays = ceil(remainingMinor * elapsedDays / savedMinor)
      final numerator = remainingMinor * BigInt.from(elapsedDays);
      final remainingDaysBig = (numerator + savedMinor - BigInt.one) ~/ savedMinor;
      final cappedDays = remainingDaysBig > BigInt.from(_maxProjectedDays)
          ? _maxProjectedDays
          : remainingDaysBig.toInt();
      projectedDate = today.add(Duration(days: cappedDays));
    }

    // Required monthly saving to hit deadline (integer ceiling)
    Money? requiredMonthly;
    if (deadlineDay != null && daysLeft != null && remainingMinor > BigInt.zero) {
      if (daysLeft <= 0) {
        requiredMonthly = Money.fromMinorUnits(remainingMinor, goal.currency);
      } else if (daysLeft <= 30) {
        requiredMonthly = Money.fromMinorUnits(remainingMinor, goal.currency);
      } else {
        // ceil(remainingMinor * 30 / daysLeft)
        final daysBig = BigInt.from(daysLeft);
        final monthlyMinor =
            ((remainingMinor * BigInt.from(30)) + daysBig - BigInt.one) ~/ daysBig;
        requiredMonthly = Money.fromMinorUnits(monthlyMinor, goal.currency);
      }
    }

    // Determine pace status: onTrack vs behind vs overdue vs noDeadline
    GoalPaceStatus paceStatus;
    if (deadlineDay == null || daysLeft == null) {
      paceStatus = GoalPaceStatus.noDeadline;
    } else if (daysLeft < 0) {
      paceStatus = GoalPaceStatus.overdue;
    } else {
      final totalSpanDays = deadlineDay.difference(createdDay).inDays;
      final daysSinceCreation = today.difference(createdDay).inDays;

      if (totalSpanDays <= 0) {
        paceStatus = remainingMinor == BigInt.zero
            ? GoalPaceStatus.onTrack
            : GoalPaceStatus.behind;
      } else if (daysSinceCreation <= 0) {
        // Created today: on track unless overdue
        paceStatus = GoalPaceStatus.onTrack;
      } else {
        // Expected saved so far = target * elapsed / totalSpan (integer math)
        // On track if savedMinor * totalSpanDays >= targetMinor * daysSinceCreation
        final actualScaled = savedMinor * BigInt.from(totalSpanDays);
        final expectedScaled = targetMinor * BigInt.from(daysSinceCreation);
        paceStatus = actualScaled >= expectedScaled
            ? GoalPaceStatus.onTrack
            : GoalPaceStatus.behind;
      }
    }

    return GoalProjection(
      progressRatio: ratio,
      progressPercent: percent,
      paceStatus: paceStatus,
      daysLeft: daysLeft,
      projectedCompletionDate: projectedDate,
      requiredMonthlySaving: requiredMonthly,
    );
  }
}

