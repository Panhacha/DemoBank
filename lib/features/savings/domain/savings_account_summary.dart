import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/savings/domain/savings_interest_calculator.dart';
import 'package:demo_bank_app/features/savings/domain/savings_product.dart';

/// Combined view of a user's `savings_accounts` row joined with `accounts` and `savings_products`.
class SavingsAccountSummary {
  const SavingsAccountSummary({
    required this.account,
    required this.product,
    required this.openedAt,
    required this.accruedInterest,
    this.lastInterestAt,
    this.lastPayoutAt,
  });

  factory SavingsAccountSummary.fromJoinedMap(Map<String, dynamic> map) {
    final accountMap = Map<String, dynamic>.from(map['accounts'] as Map);
    final productMap = Map<String, dynamic>.from(map['savings_products'] as Map);
    final account = BankAccount.fromMap(accountMap);
    final product = SavingsProduct.fromMap(productMap);

    final accruedMinor = BigInt.from(
      (map['accrued_interest_minor'] as num?)?.toInt() ?? 0,
    );

    return SavingsAccountSummary(
      account: account,
      product: product,
      openedAt: DateTime.parse(map['opened_at'] as String),
      accruedInterest: Money.fromMinorUnits(accruedMinor, account.currency),
      lastInterestAt: map['last_interest_at'] != null
          ? DateTime.tryParse(map['last_interest_at'] as String)
          : null,
      lastPayoutAt: map['last_payout_at'] != null
          ? DateTime.tryParse(map['last_payout_at'] as String)
          : null,
    );
  }

  factory SavingsAccountSummary.fromOpenRpcResponse(Map<String, dynamic> map) {
    final account = BankAccount.fromMap(
      Map<String, dynamic>.from(map['account'] as Map),
    );
    final product = SavingsProduct.fromMap(
      Map<String, dynamic>.from(map['product'] as Map),
    );
    final accruedMinor = BigInt.from(
      (map['accrued_interest_minor'] as num?)?.toInt() ?? 0,
    );
    return SavingsAccountSummary(
      account: account,
      product: product,
      openedAt: map['opened_at'] != null
          ? DateTime.parse(map['opened_at'] as String)
          : DateTime.now(),
      accruedInterest: Money.fromMinorUnits(accruedMinor, account.currency),
    );
  }

  final BankAccount account;
  final SavingsProduct product;
  final DateTime openedAt;
  final Money accruedInterest;
  final DateTime? lastInterestAt;
  final DateTime? lastPayoutAt;

  /// True when the savings balance is below the product's minimum balance threshold.
  bool get isBelowMinBalance =>
      account.balance.minorUnits < product.minBalance.minorUnits;

  /// Estimated 30-day demo interest at current balance (integer math).
  Money get estimatedMonthlyInterest =>
      SavingsInterestCalculator.estimateMonthlyInterest(
        balance: account.balance,
        annualRateBp: product.annualRateBp,
        minBalance: product.minBalance,
      );
}

