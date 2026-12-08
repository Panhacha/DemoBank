import 'package:demo_bank_app/core/utils/money.dart';

enum CategoryKind {
  expense('expense'),
  income('income');

  const CategoryKind(this.wire);
  final String wire;

  static CategoryKind fromWire(String? raw) {
    return (raw ?? '').toLowerCase() == 'income'
        ? CategoryKind.income
        : CategoryKind.expense;
  }

  String localizedLabel({required bool isKm}) {
    return switch (this) {
      CategoryKind.expense => isKm ? 'ចំណាយ' : 'Expense',
      CategoryKind.income => isKm ? 'ចំណូល' : 'Income',
    };
  }
}

enum TrackingPeriod {
  daily('daily'),
  weekly('weekly'),
  monthly('monthly');

  const TrackingPeriod(this.wire);
  final String wire;

  String localizedLabel({required bool isKm}) {
    return switch (this) {
      TrackingPeriod.daily => isKm ? 'ប្រចាំថ្ងៃ' : 'Daily',
      TrackingPeriod.weekly => isKm ? 'ប្រចាំសប្តាហ៍' : 'Weekly',
      TrackingPeriod.monthly => isKm ? 'ប្រចាំខែ' : 'Monthly',
    };
  }
}

enum TransactionFlowKind {
  income('income'),
  expense('expense'),
  savings('savings'),
  internal('internal');

  const TransactionFlowKind(this.wire);
  final String wire;

  static TransactionFlowKind fromWire(String? raw) {
    return switch ((raw ?? '').toLowerCase()) {
      'income' => TransactionFlowKind.income,
      'savings' => TransactionFlowKind.savings,
      'internal' => TransactionFlowKind.internal,
      _ => TransactionFlowKind.expense,
    };
  }

  bool get isExcludedFromCashflow =>
      this == TransactionFlowKind.savings ||
      this == TransactionFlowKind.internal;

  String localizedLabel({required bool isKm}) {
    return switch (this) {
      TransactionFlowKind.income => isKm ? 'ចំណូល' : 'Income',
      TransactionFlowKind.expense => isKm ? 'ចំណាយ' : 'Expense',
      TransactionFlowKind.savings => isKm ? 'សន្សំ' : 'Savings',
      TransactionFlowKind.internal => isKm ? 'ផ្ទេរផ្ទៃក្នុង' : 'Internal',
    };
  }
}

class SpendingCategory {
  const SpendingCategory({
    required this.id,
    required this.nameKm,
    required this.nameEn,
    required this.icon,
    required this.colorHex,
    required this.kind,
    required this.isDefault,
    required this.isHidden,
    this.code,
    this.userId,
  });

  final String id;
  final String? code;
  final String? userId;
  final String nameKm;
  final String nameEn;
  final String icon;
  final String colorHex;
  final CategoryKind kind;
  final bool isDefault;
  final bool isHidden;

  String localizedName({required bool isKm}) => isKm ? nameKm : nameEn;

  factory SpendingCategory.fromMap(
    Map<String, dynamic> map, {
    bool hiddenByUserOverride = false,
  }) {
    return SpendingCategory(
      id: (map['id'] ?? '').toString(),
      code: map['code']?.toString(),
      userId: map['user_id']?.toString(),
      nameKm: (map['name_km'] ?? '').toString(),
      nameEn: (map['name_en'] ?? '').toString(),
      icon: (map['icon'] as String?) ?? 'category',
      colorHex: (map['color'] as String?) ?? '#94A3B8',
      kind: CategoryKind.fromWire(map['kind'] as String?),
      isDefault: map['is_default'] == true,
      isHidden: map['is_hidden'] == true || hiddenByUserOverride,
    );
  }
}

class CashflowBucket {
  const CashflowBucket({
    required this.label,
    required this.income,
    required this.expense,
  });

  final String label;
  final Money income;
  final Money expense;

  factory CashflowBucket.fromMap(
    Map<String, dynamic> map,
    CurrencyCode currency,
  ) {
    return CashflowBucket(
      label: (map['label'] ?? '').toString(),
      income: Money.fromMinorUnits(
        BigInt.from((map['income_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      expense: Money.fromMinorUnits(
        BigInt.from((map['expense_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
    );
  }
}

class MonthlyCashflowSummary {
  const MonthlyCashflowSummary({
    required this.currency,
    required this.period,
    required this.income,
    required this.expense,
    required this.net,
    required this.savingsMoved,
    required this.internalMoved,
    required this.transactionCount,
    required this.buckets,
  });

  final CurrencyCode currency;
  final TrackingPeriod period;
  final Money income;
  final Money expense;
  final Money net;
  final Money savingsMoved;
  final Money internalMoved;
  final int transactionCount;
  final List<CashflowBucket> buckets;

  factory MonthlyCashflowSummary.empty(
    CurrencyCode currency,
    TrackingPeriod period,
  ) {
    final zero = Money.fromMinorUnits(BigInt.zero, currency);
    return MonthlyCashflowSummary(
      currency: currency,
      period: period,
      income: zero,
      expense: zero,
      net: zero,
      savingsMoved: zero,
      internalMoved: zero,
      transactionCount: 0,
      buckets: const [],
    );
  }

  factory MonthlyCashflowSummary.fromMap(
    Map<String, dynamic> map,
    TrackingPeriod fallbackPeriod,
  ) {
    final currency =
        CurrencyCode.fromCode((map['currency'] as String?) ?? 'USD');
    final rawBuckets = map['buckets'] as List<dynamic>? ?? const [];
    return MonthlyCashflowSummary(
      currency: currency,
      period: fallbackPeriod,
      income: Money.fromMinorUnits(
        BigInt.from((map['income_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      expense: Money.fromMinorUnits(
        BigInt.from((map['expense_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      net: Money.fromMinorUnits(
        BigInt.from((map['net_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      savingsMoved: Money.fromMinorUnits(
        BigInt.from((map['savings_moved_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      internalMoved: Money.fromMinorUnits(
        BigInt.from((map['internal_moved_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      transactionCount: (map['transaction_count'] as num?)?.toInt() ?? 0,
      buckets: rawBuckets
          .map(
            (b) => CashflowBucket.fromMap(
              Map<String, dynamic>.from(b as Map),
              currency,
            ),
          )
          .toList(),
    );
  }
}

class CategoryBreakdownItem {
  const CategoryBreakdownItem({
    required this.categoryId,
    required this.nameKm,
    required this.nameEn,
    required this.icon,
    required this.colorHex,
    required this.kind,
    required this.total,
    required this.txCount,
    required this.shareBp,
    this.code,
  });

  final String categoryId;
  final String? code;
  final String nameKm;
  final String nameEn;
  final String icon;
  final String colorHex;
  final CategoryKind kind;
  final Money total;
  final int txCount;

  /// Share of total in basis points (0..10000, where 100 bp = 1.00%).
  final int shareBp;

  double get shareRatio => (shareBp / 10000.0).clamp(0.0, 1.0);

  String get sharePercentDisplay {
    final whole = shareBp ~/ 100;
    final tenths = (shareBp % 100) ~/ 10;
    if (tenths == 0) return '$whole%';
    return '$whole.$tenths%';
  }

  String localizedName({required bool isKm}) => isKm ? nameKm : nameEn;

  factory CategoryBreakdownItem.fromMap(
    Map<String, dynamic> map,
    CurrencyCode currency,
  ) {
    return CategoryBreakdownItem(
      categoryId: (map['category_id'] ?? '').toString(),
      code: map['code']?.toString(),
      nameKm: (map['name_km'] ?? '').toString(),
      nameEn: (map['name_en'] ?? '').toString(),
      icon: (map['icon'] as String?) ?? 'category',
      colorHex: (map['color'] as String?) ?? '#94A3B8',
      kind: CategoryKind.fromWire(map['kind'] as String?),
      total: Money.fromMinorUnits(
        BigInt.from((map['total_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      txCount: (map['tx_count'] as num?)?.toInt() ?? 0,
      shareBp: (map['share_bp'] as num?)?.toInt() ?? 0,
    );
  }
}

class CategorizedTransaction {
  const CategorizedTransaction({
    required this.id,
    required this.amount,
    required this.type,
    required this.flowKind,
    required this.createdAt,
    required this.categorySource,
    this.counterpartyName,
    this.note,
    this.reference,
    this.categoryId,
    this.categoryNameKm,
    this.categoryNameEn,
    this.categoryIcon,
    this.categoryColorHex,
  });

  final String id;
  final Money amount;
  final String type;
  final TransactionFlowKind flowKind;
  final DateTime createdAt;
  final String categorySource; // 'auto' | 'manual'
  final String? counterpartyName;
  final String? note;
  final String? reference;
  final String? categoryId;
  final String? categoryNameKm;
  final String? categoryNameEn;
  final String? categoryIcon;
  final String? categoryColorHex;

  bool get isManualCategory => categorySource == 'manual';

  String displayTitle({required bool isKm}) {
    if (counterpartyName != null && counterpartyName!.trim().isNotEmpty) {
      return counterpartyName!.trim();
    }
    if (note != null && note!.trim().isNotEmpty) return note!.trim();
    return flowKind.localizedLabel(isKm: isKm);
  }

  String categoryLabel({required bool isKm}) {
    if (flowKind.isExcludedFromCashflow) {
      return flowKind.localizedLabel(isKm: isKm);
    }
    final name = isKm ? categoryNameKm : categoryNameEn;
    if (name != null && name.isNotEmpty) return name;
    return isKm ? 'ផ្សេងៗ' : 'Other';
  }

  factory CategorizedTransaction.fromMap(Map<String, dynamic> map) {
    final currency =
        CurrencyCode.fromCode((map['currency'] as String?) ?? 'USD');
    return CategorizedTransaction(
      id: (map['id'] ?? '').toString(),
      amount: Money.fromMinorUnits(
        BigInt.from((map['amount_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      type: (map['type'] ?? '').toString(),
      flowKind: TransactionFlowKind.fromWire(map['flow_kind'] as String?),
      createdAt: DateTime.tryParse((map['created_at'] ?? '').toString()) ??
          DateTime.now(),
      categorySource: (map['category_source'] as String?) ?? 'auto',
      counterpartyName: map['counterparty_name']?.toString(),
      note: map['note']?.toString(),
      reference: map['reference']?.toString(),
      categoryId: map['category_id']?.toString(),
      categoryNameKm: map['category_name_km']?.toString(),
      categoryNameEn: map['category_name_en']?.toString(),
      categoryIcon: map['category_icon']?.toString(),
      categoryColorHex: map['category_color']?.toString(),
    );
  }
}

class SetCategoryResult {
  const SetCategoryResult({
    required this.transactionId,
    required this.categoryId,
    required this.ruleCreated,
    required this.similarUpdated,
  });

  final String transactionId;
  final String categoryId;
  final bool ruleCreated;
  final int similarUpdated;
}

