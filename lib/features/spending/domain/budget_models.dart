import 'package:demo_bank_app/core/utils/money.dart';

enum BudgetHealthLevel {
  healthy, // Green (< alertPercent)
  warning, // Amber (>= alertPercent and < 100%)
  exceeded; // Red (>= 100%)

  String localizedLabel({required bool isKm}) {
    return switch (this) {
      BudgetHealthLevel.healthy => isKm ? 'សុវត្ថិភាព' : 'On Track',
      BudgetHealthLevel.warning => isKm ? 'ជិតដល់ដែនកំណត់' : 'Near Limit',
      BudgetHealthLevel.exceeded => isKm ? 'លើសថវិកា' : 'Over Budget',
    };
  }
}

class OverBudgetTransaction {
  const OverBudgetTransaction({
    required this.id,
    required this.amount,
    required this.createdAt,
    this.counterpartyName,
    this.note,
  });

  final String id;
  final Money amount;
  final DateTime createdAt;
  final String? counterpartyName;
  final String? note;

  String displayTitle({required bool isKm}) {
    if (counterpartyName != null && counterpartyName!.trim().isNotEmpty) {
      return counterpartyName!.trim();
    }
    if (note != null && note!.trim().isNotEmpty) return note!.trim();
    return isKm ? 'ប្រតិបត្តិការចំណាយ' : 'Expense';
  }

  factory OverBudgetTransaction.fromMap(Map<String, dynamic> map) {
    final currency =
        CurrencyCode.fromCode((map['currency'] as String?) ?? 'USD');
    return OverBudgetTransaction(
      id: (map['id'] ?? '').toString(),
      amount: Money.fromMinorUnits(
        BigInt.from((map['amount_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      counterpartyName: map['counterparty_name']?.toString(),
      note: map['note']?.toString(),
      createdAt: DateTime.tryParse((map['created_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

class BudgetStatusItem {
  const BudgetStatusItem({
    required this.id,
    required this.month,
    required this.currency,
    required this.limit,
    required this.rollover,
    required this.rolloverBonus,
    required this.effectiveLimit,
    required this.spent,
    required this.remaining,
    required this.alertPercent,
    required this.warningSent,
    required this.exceededSent,
    this.categoryId,
    this.categoryNameKm,
    this.categoryNameEn,
    this.categoryIcon,
    this.categoryColorHex,
    this.overBudgetTransactions = const [],
  });

  final String id;
  final String? categoryId;
  final String? categoryNameKm;
  final String? categoryNameEn;
  final String? categoryIcon;
  final String? categoryColorHex;
  final DateTime month;
  final CurrencyCode currency;
  final Money limit;
  final bool rollover;
  final Money rolloverBonus;
  final Money effectiveLimit;
  final Money spent;

  /// May be negative when spent > effectiveLimit.
  final Money remaining;
  final int alertPercent;
  final bool warningSent;
  final bool exceededSent;
  final List<OverBudgetTransaction> overBudgetTransactions;

  bool get isOverall => categoryId == null;

  bool get isExceeded => spent.minorUnits >= effectiveLimit.minorUnits;

  String localizedTitle({required bool isKm}) {
    if (isOverall) {
      return isKm ? 'ថវិកាសរុបប្រចាំខែ' : 'Overall Monthly Budget';
    }
    return isKm
        ? (categoryNameKm ?? categoryNameEn ?? 'ប្រភេទ')
        : (categoryNameEn ?? categoryNameKm ?? 'Category');
  }

  factory BudgetStatusItem.fromMap(Map<String, dynamic> map) {
    final currency =
        CurrencyCode.fromCode((map['currency'] as String?) ?? 'USD');
    final rawCulprits =
        map['over_budget_transactions'] as List<dynamic>? ?? const [];

    return BudgetStatusItem(
      id: (map['id'] ?? '').toString(),
      categoryId: map['category_id']?.toString(),
      categoryNameKm: map['category_name_km']?.toString(),
      categoryNameEn: map['category_name_en']?.toString(),
      categoryIcon: map['category_icon']?.toString(),
      categoryColorHex: map['category_color']?.toString(),
      month: DateTime.tryParse((map['month'] ?? '').toString()) ??
          DateTime(DateTime.now().year, DateTime.now().month, 1),
      currency: currency,
      limit: Money.fromMinorUnits(
        BigInt.from((map['limit_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      rollover: map['rollover'] == true,
      rolloverBonus: Money.fromMinorUnits(
        BigInt.from((map['rollover_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      effectiveLimit: Money.fromMinorUnits(
        BigInt.from((map['effective_limit_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      spent: Money.fromMinorUnits(
        BigInt.from((map['spent_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      remaining: Money.fromMinorUnits(
        BigInt.from((map['remaining_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      alertPercent: (map['alert_percent'] as num?)?.toInt() ?? 80,
      warningSent: map['warning_sent'] == true,
      exceededSent: map['exceeded_sent'] == true,
      overBudgetTransactions: rawCulprits
          .map(
            (e) => OverBudgetTransaction.fromMap(
              Map<String, dynamic>.from(e as Map),
            ),
          )
          .toList(),
    );
  }
}

class BudgetHistoryEntry {
  const BudgetHistoryEntry({
    required this.month,
    required this.currency,
    required this.totalLimit,
    required this.totalSpent,
    required this.budgetCount,
    required this.exceededCount,
  });

  final DateTime month;
  final CurrencyCode currency;
  final Money totalLimit;
  final Money totalSpent;
  final int budgetCount;
  final int exceededCount;

  bool get isExceeded =>
      exceededCount > 0 || totalSpent.minorUnits > totalLimit.minorUnits;

  factory BudgetHistoryEntry.fromMap(Map<String, dynamic> map) {
    final currency =
        CurrencyCode.fromCode((map['currency'] as String?) ?? 'USD');
    return BudgetHistoryEntry(
      month: DateTime.tryParse((map['month'] ?? '').toString()) ??
          DateTime(DateTime.now().year, DateTime.now().month, 1),
      currency: currency,
      totalLimit: Money.fromMinorUnits(
        BigInt.from((map['total_limit_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      totalSpent: Money.fromMinorUnits(
        BigInt.from((map['total_spent_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      budgetCount: (map['budget_count'] as num?)?.toInt() ?? 0,
      exceededCount: (map['exceeded_count'] as num?)?.toInt() ?? 0,
    );
  }
}

