import 'package:demo_bank_app/core/utils/money.dart';

class AccountDetailedInfo {
  final String accountId;
  final String accountNumberMasked;
  final String accountType;
  final String currency;
  final double balance;
  final int balanceMinor;
  final String status;
  final bool isPrimary;
  final String? nickname;
  final DateTime openingDate;
  final String customerId;
  final String? fullNameKm;
  final String? fullNameEn;
  final String displayName;
  final int kycLevel;
  final String kycStatus;
  final double dailyLimit;
  final double singleTransferLimit;
  final double usedToday;
  final double remainingLimitToday;
  final String branchName;
  final String swiftCode;

  const AccountDetailedInfo({
    required this.accountId,
    required this.accountNumberMasked,
    required this.accountType,
    required this.currency,
    required this.balance,
    required this.balanceMinor,
    required this.status,
    required this.isPrimary,
    this.nickname,
    required this.openingDate,
    required this.customerId,
    this.fullNameKm,
    this.fullNameEn,
    required this.displayName,
    required this.kycLevel,
    required this.kycStatus,
    required this.dailyLimit,
    required this.singleTransferLimit,
    required this.usedToday,
    required this.remainingLimitToday,
    required this.branchName,
    required this.swiftCode,
  });

  factory AccountDetailedInfo.fromJson(Map<String, dynamic> json) {
    return AccountDetailedInfo(
      accountId: json['account_id'] as String? ?? '',
      accountNumberMasked: json['account_number_masked'] as String? ?? '**** 0000',
      accountType: json['account_type'] as String? ?? 'savings',
      currency: json['currency'] as String? ?? 'USD',
      balance: (json['balance'] as num?)?.toDouble() ?? 0.0,
      balanceMinor: json['balance_minor'] as int? ?? 0,
      status: json['status'] as String? ?? 'active',
      isPrimary: json['is_primary'] as bool? ?? false,
      nickname: json['nickname'] as String?,
      openingDate: json['opening_date'] != null
          ? DateTime.tryParse(json['opening_date'].toString()) ?? DateTime.now()
          : DateTime.now(),
      customerId: json['customer_id'] as String? ?? 'CUST-00000000',
      fullNameKm: json['full_name_km'] as String?,
      fullNameEn: json['full_name_en'] as String?,
      displayName: json['display_name'] as String? ?? 'User',
      kycLevel: json['kyc_level'] as int? ?? 0,
      kycStatus: json['kyc_status'] as String? ?? 'unverified',
      dailyLimit: (json['daily_limit'] as num?)?.toDouble() ?? 500.0,
      singleTransferLimit: (json['single_transfer_limit'] as num?)?.toDouble() ?? 200.0,
      usedToday: (json['used_today'] as num?)?.toDouble() ?? 0.0,
      remainingLimitToday: (json['remaining_limit_today'] as num?)?.toDouble() ?? 500.0,
      branchName: json['branch_name'] as String? ?? 'Phnom Penh Main Branch',
      swiftCode: json['swift_code'] as String? ?? 'DEMOKHPPXXX',
    );
  }

  double get limitUsageRatio {
    if (dailyLimit <= 0) return 0.0;
    return (usedToday / dailyLimit).clamp(0.0, 1.0);
  }

  int get limitUsagePercent => (limitUsageRatio * 100).round();

  String get primaryOwnerName {
    if (fullNameEn != null && fullNameEn!.isNotEmpty) return fullNameEn!;
    if (fullNameKm != null && fullNameKm!.isNotEmpty) return fullNameKm!;
    return displayName;
  }

  String formatCurrency(double amount) {
    final curr = currency.toUpperCase();
    final currCode = curr == 'KHR' ? CurrencyCode.khr : CurrencyCode.usd;
    try {
      final str = curr == 'KHR' ? amount.round().toString() : amount.toStringAsFixed(2);
      return Money.parse(str, currCode).formatBanking();
    } catch (_) {
      return '$curr ${amount.toStringAsFixed(2)}';
    }
  }
}
