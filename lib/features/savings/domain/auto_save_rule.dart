import 'package:demo_bank_app/core/utils/money.dart';

enum AutoSaveType {
  fixed('fixed'),
  percentOfIncome('percent_of_income'),
  roundUp('round_up');

  const AutoSaveType(this.wire);
  final String wire;

  static AutoSaveType fromWire(String? raw) {
    return switch ((raw ?? '').toLowerCase()) {
      'percent_of_income' => AutoSaveType.percentOfIncome,
      'round_up' => AutoSaveType.roundUp,
      _ => AutoSaveType.fixed,
    };
  }

  String localizedLabel({required bool isKm}) {
    return switch (this) {
      AutoSaveType.fixed => isKm ? 'ទឹកប្រាក់ថេរ' : 'Fixed Amount',
      AutoSaveType.percentOfIncome => isKm ? '% នៃចំណូល' : '% of Income',
      AutoSaveType.roundUp => isKm ? 'បង្គត់ចំណាយ (Round-Up)' : 'Round-Up',
    };
  }
}

enum AutoSaveFrequency {
  daily('daily'),
  weekly('weekly'),
  monthly('monthly');

  const AutoSaveFrequency(this.wire);
  final String wire;

  static AutoSaveFrequency fromWire(String? raw) {
    return switch ((raw ?? '').toLowerCase()) {
      'daily' => AutoSaveFrequency.daily,
      'weekly' => AutoSaveFrequency.weekly,
      _ => AutoSaveFrequency.monthly,
    };
  }

  String localizedLabel({required bool isKm}) {
    return switch (this) {
      AutoSaveFrequency.daily => isKm ? 'ប្រចាំថ្ងៃ' : 'Daily',
      AutoSaveFrequency.weekly => isKm ? 'ប្រចាំសប្តាហ៍' : 'Weekly',
      AutoSaveFrequency.monthly => isKm ? 'ប្រចាំខែ' : 'Monthly',
    };
  }
}

enum AutoSaveStatus {
  active('active'),
  paused('paused'),
  cancelled('cancelled');

  const AutoSaveStatus(this.wire);
  final String wire;

  static AutoSaveStatus fromWire(String? raw) {
    return switch ((raw ?? '').toLowerCase()) {
      'paused' => AutoSaveStatus.paused,
      'cancelled' => AutoSaveStatus.cancelled,
      _ => AutoSaveStatus.active,
    };
  }

  String localizedLabel({required bool isKm}) {
    return switch (this) {
      AutoSaveStatus.active => isKm ? 'កំពុងដំណើរការ' : 'Active',
      AutoSaveStatus.paused => isKm ? 'ផ្អាក' : 'Paused',
      AutoSaveStatus.cancelled => isKm ? 'បានលុប' : 'Cancelled',
    };
  }
}

enum AutoSaveRunStatus {
  success('success'),
  skipped('skipped'),
  failed('failed');

  const AutoSaveRunStatus(this.wire);
  final String wire;

  static AutoSaveRunStatus? fromWireOrNull(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return switch (raw.toLowerCase()) {
      'success' => AutoSaveRunStatus.success,
      'skipped' => AutoSaveRunStatus.skipped,
      'failed' => AutoSaveRunStatus.failed,
      _ => null,
    };
  }

  String localizedLabel({required bool isKm}) {
    return switch (this) {
      AutoSaveRunStatus.success => isKm ? 'ជោគជ័យ' : 'Success',
      AutoSaveRunStatus.skipped => isKm ? 'បានរំលង' : 'Skipped',
      AutoSaveRunStatus.failed => isKm ? 'បរាជ័យ' : 'Failed',
    };
  }
}

class AutoSaveRule {
  const AutoSaveRule({
    required this.id,
    required this.userId,
    required this.goalId,
    required this.fromAccountId,
    required this.type,
    required this.currency,
    required this.amount,
    required this.percentBp,
    required this.frequency,
    required this.status,
    required this.minSourceBalance,
    required this.createdAt,
    this.nextRunAt,
    this.lastRunAt,
    this.lastStatus,
    this.lastReason,
    this.maxPerRun,
    this.goalName,
    this.fromAccountLabel,
  });

  final String id;
  final String userId;
  final String goalId;
  final String fromAccountId;
  final AutoSaveType type;
  final CurrencyCode currency;

  /// For `fixed`: amount per run. For `round_up`: rounding step.
  final Money amount;

  /// Basis points for `percent_of_income` (100 bp = 1.00%).
  final int percentBp;
  final AutoSaveFrequency frequency;
  final AutoSaveStatus status;
  final Money minSourceBalance;
  final DateTime createdAt;
  final DateTime? nextRunAt;
  final DateTime? lastRunAt;
  final AutoSaveRunStatus? lastStatus;
  final String? lastReason;

  /// Per-run cap for `fixed`/`percent_of_income`; daily cap for `round_up`.
  final Money? maxPerRun;
  final String? goalName;
  final String? fromAccountLabel;

  String get percentDisplay {
    final whole = percentBp ~/ 100;
    final frac = percentBp % 100;
    if (frac == 0) return '$whole%';
    return '$whole.${frac.toString().padLeft(2, '0')}%';
  }

  factory AutoSaveRule.fromMap(Map<String, dynamic> map) {
    String? goalName;
    String? currencyWire;
    if (map['savings_goals'] is Map) {
      final g = Map<String, dynamic>.from(map['savings_goals'] as Map);
      goalName = g['name']?.toString();
      currencyWire = g['currency']?.toString();
    }

    String? fromLabel;
    if (map['accounts'] is Map) {
      final a = Map<String, dynamic>.from(map['accounts'] as Map);
      final nick = a['nickname']?.toString();
      final no = (a['account_no'] ?? a['account_number'])?.toString();
      fromLabel = (nick != null && nick.isNotEmpty) ? nick : no;
      currencyWire ??= a['currency']?.toString();
    }

    final currency = CurrencyCode.fromCode(currencyWire ?? 'USD');
    final maxMinor = (map['max_per_run_minor'] as num?)?.toInt();

    return AutoSaveRule(
      id: (map['id'] ?? '').toString(),
      userId: (map['user_id'] ?? '').toString(),
      goalId: (map['goal_id'] ?? '').toString(),
      fromAccountId: (map['from_account_id'] ?? '').toString(),
      type: AutoSaveType.fromWire(map['type'] as String?),
      currency: currency,
      amount: Money.fromMinorUnits(
        BigInt.from((map['amount_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      percentBp: (map['percent_bp'] as num?)?.toInt() ?? 0,
      frequency: AutoSaveFrequency.fromWire(map['frequency'] as String?),
      status: AutoSaveStatus.fromWire(map['status'] as String?),
      minSourceBalance: Money.fromMinorUnits(
        BigInt.from((map['min_source_balance_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      nextRunAt: map['next_run_at'] != null
          ? DateTime.tryParse(map['next_run_at'].toString())
          : null,
      lastRunAt: map['last_run_at'] != null
          ? DateTime.tryParse(map['last_run_at'].toString())
          : null,
      lastStatus: AutoSaveRunStatus.fromWireOrNull(map['last_status'] as String?),
      lastReason: map['last_reason']?.toString(),
      maxPerRun: maxMinor != null
          ? Money.fromMinorUnits(BigInt.from(maxMinor), currency)
          : null,
      createdAt: DateTime.tryParse((map['created_at'] ?? '').toString()) ??
          DateTime.now(),
      goalName: goalName,
      fromAccountLabel: fromLabel,
    );
  }
}

class AutoSaveRun {
  const AutoSaveRun({
    required this.id,
    required this.ruleId,
    required this.goalId,
    required this.fromAccountId,
    required this.amount,
    required this.status,
    required this.createdAt,
    this.reason,
    this.triggerTxId,
    this.goalName,
    this.ruleType,
  });

  final String id;
  final String ruleId;
  final String goalId;
  final String fromAccountId;
  final Money amount;
  final AutoSaveRunStatus status;
  final DateTime createdAt;
  final String? reason;
  final String? triggerTxId;
  final String? goalName;
  final AutoSaveType? ruleType;

  factory AutoSaveRun.fromMap(Map<String, dynamic> map) {
    final currency = CurrencyCode.fromCode((map['currency'] as String?) ?? 'USD');
    String? goalName;
    if (map['savings_goals'] is Map) {
      goalName = (map['savings_goals'] as Map)['name']?.toString();
    }
    AutoSaveType? ruleType;
    if (map['auto_save_rules'] is Map) {
      ruleType = AutoSaveType.fromWire(
        (map['auto_save_rules'] as Map)['type']?.toString(),
      );
    }

    return AutoSaveRun(
      id: (map['id'] ?? '').toString(),
      ruleId: (map['rule_id'] ?? '').toString(),
      goalId: (map['goal_id'] ?? '').toString(),
      fromAccountId: (map['from_account_id'] ?? '').toString(),
      amount: Money.fromMinorUnits(
        BigInt.from((map['amount_minor'] as num?)?.toInt() ?? 0),
        currency,
      ),
      status: AutoSaveRunStatus.fromWireOrNull(map['status'] as String?) ??
          AutoSaveRunStatus.skipped,
      reason: map['reason']?.toString(),
      triggerTxId: map['trigger_tx_id']?.toString(),
      createdAt: DateTime.tryParse((map['created_at'] ?? '').toString()) ??
          DateTime.now(),
      goalName: goalName,
      ruleType: ruleType,
    );
  }

  static String localizedReason(String? code, {required bool isKm}) {
    final upper = (code ?? '').toUpperCase();
    if (upper.isEmpty) return '';
    return switch (upper) {
      'INSUFFICIENT_FUNDS' => isKm
          ? 'សមតុល្យមិនគ្រប់គ្រាន់ (មិនកាត់លើសសមតុល្យ)'
          : 'Insufficient funds (never overdraws)',
      'BELOW_SAFETY_FLOOR' => isKm
          ? 'សមតុល្យនឹងទាបជាងកម្រិតសុវត្ថិភាព ឬសមតុល្យអប្បបរមា'
          : 'Would drop below safety floor or minimum balance',
      'DAILY_CAP_REACHED' => isKm
          ? 'បានឈានដល់ដែនកំណត់ Round-Up ប្រចាំថ្ងៃ'
          : 'Daily round-up cap reached',
      'NO_NEW_INCOME' => isKm
          ? 'មិនមានចំណូលថ្មីក្នុងរយៈពេលនេះ'
          : 'No new qualifying income in period',
      'GOAL_NOT_ACTIVE' => isKm
          ? 'គោលដៅបានបញ្ចប់ ឬផ្អាកដំណើរការ'
          : 'Goal is completed or paused',
      'ACCOUNT_FROZEN' => isKm
          ? 'គណនីកំពុងផ្អាកដំណើរការ'
          : 'Source or savings account is frozen',
      'ZERO_AMOUNT' =>
        isKm ? 'ចំនួនទឹកប្រាក់ស្មើ 0' : 'Calculated amount was 0',
      _ => code!,
    };
  }
}

class AutoSaveRunResult {
  const AutoSaveRunResult({
    required this.status,
    required this.amount,
    this.reason,
    this.completedNow = false,
  });

  final AutoSaveRunStatus status;
  final Money amount;
  final String? reason;
  final bool completedNow;
}

