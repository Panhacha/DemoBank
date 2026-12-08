import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';

enum DateFilterPreset {
  all,
  today,
  thisWeek,
  thisMonth,
  custom,
}

class TransactionFilter {
  const TransactionFilter({
    this.searchQuery,
    this.accountId,
    this.currency,
    this.type,
    this.status,
    this.preset = DateFilterPreset.all,
    this.customStartDate,
    this.customEndDate,
    this.minAmountMinor,
    this.maxAmountMinor,
  });

  final String? searchQuery;
  final String? accountId;
  final CurrencyCode? currency;
  final TransactionType? type;
  final TransactionStatus? status;
  final DateFilterPreset preset;
  final DateTime? customStartDate;
  final DateTime? customEndDate;
  final BigInt? minAmountMinor;
  final BigInt? maxAmountMinor;

  bool get isDefault =>
      (searchQuery == null || searchQuery!.trim().isEmpty) &&
      accountId == null &&
      currency == null &&
      type == null &&
      status == null &&
      preset == DateFilterPreset.all &&
      customStartDate == null &&
      customEndDate == null &&
      minAmountMinor == null &&
      maxAmountMinor == null;

  int get activeFilterCount {
    var count = 0;
    if (accountId != null) count++;
    if (currency != null) count++;
    if (type != null) count++;
    if (status != null) count++;
    if (preset != DateFilterPreset.all || customStartDate != null) count++;
    if (minAmountMinor != null || maxAmountMinor != null) count++;
    return count;
  }

  DateTime? get effectiveStartDate {
    final now = DateTime.now();
    return switch (preset) {
      DateFilterPreset.all => customStartDate,
      DateFilterPreset.custom => customStartDate,
      DateFilterPreset.today => DateTime(now.year, now.month, now.day),
      DateFilterPreset.thisWeek =>
        DateTime(now.year, now.month, now.day).subtract(
          Duration(days: now.weekday - 1),
        ),
      DateFilterPreset.thisMonth => DateTime(now.year, now.month, 1),
    };
  }

  DateTime? get effectiveEndDate {
    final now = DateTime.now();
    return switch (preset) {
      DateFilterPreset.all => customEndDate,
      DateFilterPreset.custom => customEndDate,
      DateFilterPreset.today =>
        DateTime(now.year, now.month, now.day, 23, 59, 59, 999),
      DateFilterPreset.thisWeek =>
        DateTime(now.year, now.month, now.day, 23, 59, 59, 999),
      DateFilterPreset.thisMonth =>
        DateTime(now.year, now.month, now.day, 23, 59, 59, 999),
    };
  }

  TransactionFilter copyWith({
    String? searchQuery,
    String? accountId,
    CurrencyCode? currency,
    TransactionType? type,
    TransactionStatus? status,
    DateFilterPreset? preset,
    DateTime? customStartDate,
    DateTime? customEndDate,
    BigInt? minAmountMinor,
    BigInt? maxAmountMinor,
    bool clearSearch = false,
    bool clearAccount = false,
    bool clearCurrency = false,
    bool clearType = false,
    bool clearStatus = false,
    bool clearDateRange = false,
    bool clearAmountRange = false,
  }) {
    return TransactionFilter(
      searchQuery: clearSearch ? null : (searchQuery ?? this.searchQuery),
      accountId: clearAccount ? null : (accountId ?? this.accountId),
      currency: clearCurrency ? null : (currency ?? this.currency),
      type: clearType ? null : (type ?? this.type),
      status: clearStatus ? null : (status ?? this.status),
      preset: clearDateRange ? DateFilterPreset.all : (preset ?? this.preset),
      customStartDate: clearDateRange ? null : (customStartDate ?? this.customStartDate),
      customEndDate: clearDateRange ? null : (customEndDate ?? this.customEndDate),
      minAmountMinor: clearAmountRange ? null : (minAmountMinor ?? this.minAmountMinor),
      maxAmountMinor: clearAmountRange ? null : (maxAmountMinor ?? this.maxAmountMinor),
    );
  }
}

