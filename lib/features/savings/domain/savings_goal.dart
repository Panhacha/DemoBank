import 'package:demo_bank_app/core/utils/money.dart';

enum SavingsGoalStatus {
  active,
  completed,
  paused,
  cancelled;

  static SavingsGoalStatus fromWire(String? raw) {
    return switch ((raw ?? '').toLowerCase()) {
      'completed' => SavingsGoalStatus.completed,
      'paused' => SavingsGoalStatus.paused,
      'cancelled' => SavingsGoalStatus.cancelled,
      _ => SavingsGoalStatus.active,
    };
  }

  String localizedLabel({required bool isKm}) {
    return switch (this) {
      SavingsGoalStatus.active => isKm ? 'កំពុងសន្សំ' : 'Active',
      SavingsGoalStatus.completed => isKm ? 'សម្រេចគោលដៅ' : 'Completed',
      SavingsGoalStatus.paused => isKm ? 'ផ្អាកបណ្តោះអាសន្ន' : 'Paused',
      SavingsGoalStatus.cancelled => isKm ? 'បានលុបចោល' : 'Cancelled',
    };
  }
}

enum GoalEntryType {
  deposit,
  withdraw,
  autoSave,
  interest,
  adjustment;

  static GoalEntryType fromWire(String? raw) {
    return switch ((raw ?? '').toLowerCase()) {
      'withdraw' => GoalEntryType.withdraw,
      'auto_save' => GoalEntryType.autoSave,
      'interest' => GoalEntryType.interest,
      'adjustment' => GoalEntryType.adjustment,
      _ => GoalEntryType.deposit,
    };
  }

  bool get isCredit =>
      this == GoalEntryType.deposit ||
      this == GoalEntryType.autoSave ||
      this == GoalEntryType.interest;

  String localizedLabel({required bool isKm}) {
    return switch (this) {
      GoalEntryType.deposit => isKm ? 'ដាក់ប្រាក់ចូលគោលដៅ' : 'Deposit',
      GoalEntryType.withdraw => isKm ? 'ដកប្រាក់ពីគោលដៅ' : 'Withdrawal',
      GoalEntryType.autoSave => isKm ? 'សន្សំស្វ័យប្រវត្តិ' : 'Auto Save',
      GoalEntryType.interest => isKm ? 'ការប្រាក់' : 'Interest',
      GoalEntryType.adjustment => isKm ? 'ដោះលែងទឹកប្រាក់ / កែសម្រួល' : 'Adjustment',
    };
  }
}

/// Virtual savings goal bucket earmarked inside a real savings account.
class SavingsGoal {
  const SavingsGoal({
    required this.id,
    required this.userId,
    required this.accountId,
    required this.name,
    required this.icon,
    required this.colorHex,
    required this.target,
    required this.saved,
    required this.currency,
    required this.status,
    required this.createdAt,
    this.deadline,
    this.completedAt,
    this.accountNo,
    this.accountNickname,
    this.accountBalance,
  });

  final String id;
  final String userId;
  final String accountId;
  final String name;
  final String icon;
  final String colorHex;
  final Money target;
  final Money saved;
  final CurrencyCode currency;
  final SavingsGoalStatus status;
  final DateTime createdAt;
  final DateTime? deadline;
  final DateTime? completedAt;
  final String? accountNo;
  final String? accountNickname;
  final Money? accountBalance;

  Money get remaining {
    final diff = target.minorUnits - saved.minorUnits;
    return Money.fromMinorUnits(diff > BigInt.zero ? diff : BigInt.zero, currency);
  }

  bool get isCompleted =>
      status == SavingsGoalStatus.completed || saved.minorUnits >= target.minorUnits;

  bool get isCancelled => status == SavingsGoalStatus.cancelled;

  factory SavingsGoal.fromMap(Map<String, dynamic> map) {
    final currency = CurrencyCode.fromCode((map['currency'] as String?) ?? 'USD');
    final targetMinor = BigInt.from((map['target_minor'] as num?)?.toInt() ?? 0);
    final savedMinor = BigInt.from((map['saved_minor'] as num?)?.toInt() ?? 0);

    DateTime? deadline;
    final rawDeadline = map['deadline'];
    if (rawDeadline is String && rawDeadline.isNotEmpty) {
      deadline = DateTime.tryParse(rawDeadline);
    }

    String? accountNo;
    String? accountNickname;
    Money? accountBalance;
    final accMap = map['accounts'];
    if (accMap is Map) {
      final acc = Map<String, dynamic>.from(accMap);
      accountNo = (acc['account_no'] ?? acc['account_number'])?.toString();
      accountNickname = acc['nickname']?.toString();
      final balMinor = (acc['balance_minor'] as num?)?.toInt();
      if (balMinor != null) {
        accountBalance = Money.fromMinorUnits(BigInt.from(balMinor), currency);
      }
    }

    return SavingsGoal(
      id: (map['id'] ?? '').toString(),
      userId: (map['user_id'] ?? '').toString(),
      accountId: (map['account_id'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      icon: (map['icon'] as String?) ?? 'savings',
      colorHex: (map['color'] as String?) ?? '#10B981',
      target: Money.fromMinorUnits(targetMinor, currency),
      saved: Money.fromMinorUnits(savedMinor, currency),
      currency: currency,
      status: SavingsGoalStatus.fromWire(map['status'] as String?),
      createdAt: DateTime.tryParse((map['created_at'] ?? '').toString()) ??
          DateTime.now(),
      deadline: deadline,
      completedAt: map['completed_at'] != null
          ? DateTime.tryParse(map['completed_at'].toString())
          : null,
      accountNo: accountNo,
      accountNickname: accountNickname,
      accountBalance: accountBalance,
    );
  }
}

/// Immutable ledger entry for every movement into or out of a [SavingsGoal].
class GoalEntry {
  const GoalEntry({
    required this.id,
    required this.goalId,
    required this.type,
    required this.amount,
    required this.balanceAfter,
    required this.createdAt,
    this.sourceAccountId,
    this.note,
    this.idempotencyKey,
  });

  final String id;
  final String goalId;
  final GoalEntryType type;
  final Money amount;
  final Money balanceAfter;
  final DateTime createdAt;
  final String? sourceAccountId;
  final String? note;
  final String? idempotencyKey;

  factory GoalEntry.fromMap(Map<String, dynamic> map, CurrencyCode currency) {
    return GoalEntry(
      id: (map['id'] ?? '').toString(),
      goalId: (map['goal_id'] ?? '').toString(),
      type: GoalEntryType.fromWire(map['type'] as String?),
      amount: Money.fromMinorUnits(
        BigInt.from((map['amount_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      balanceAfter: Money.fromMinorUnits(
        BigInt.from((map['balance_after_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      sourceAccountId: map['source_account_id']?.toString(),
      note: map['note']?.toString(),
      idempotencyKey: map['idempotency_key']?.toString(),
      createdAt: DateTime.tryParse((map['created_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

/// Result returned from goal deposit, withdrawal, or status change RPCs.
class GoalOperationResult {
  const GoalOperationResult({
    required this.goal,
    this.entry,
    this.completedNow = false,
    this.releasedMinor,
  });

  final SavingsGoal goal;
  final GoalEntry? entry;
  final bool completedNow;
  final BigInt? releasedMinor;
}
