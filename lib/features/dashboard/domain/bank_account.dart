import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';

/// Supported types of bank accounts in the Core Banking module.
enum AccountType {
  savings('savings'),
  current('current'),
  fixed('fixed');

  const AccountType(this.value);
  final String value;

  static AccountType fromString(String? val) {
    return switch (val?.toLowerCase()) {
      'current' => AccountType.current,
      'fixed' => AccountType.fixed,
      _ => AccountType.savings,
    };
  }

  String localizedName(AppLocalizations l10n) {
    return switch (this) {
      AccountType.savings => l10n.accountTypeSavings,
      AccountType.current => l10n.accountTypeCurrent,
      AccountType.fixed => l10n.accountTypeFixed,
    };
  }
}

/// Operational status of a bank account.
enum AccountStatus {
  active('active'),
  frozen('frozen'),
  closed('closed');

  const AccountStatus(this.value);
  final String value;

  static AccountStatus fromString(String? val) {
    return switch (val?.toLowerCase()) {
      'frozen' => AccountStatus.frozen,
      'closed' => AccountStatus.closed,
      _ => AccountStatus.active,
    };
  }

  String localizedName(AppLocalizations l10n) {
    return switch (this) {
      AccountStatus.active => l10n.accountStatusActive,
      AccountStatus.frozen => l10n.accountStatusFrozen,
      AccountStatus.closed => l10n.accountStatusClosed,
    };
  }
}

/// Core Banking account entity mapping to `public.accounts`.
class BankAccount {
  const BankAccount({
    required this.id,
    required this.userId,
    required this.accountNo,
    required this.currency,
    required this.balance,
    required this.createdAt,
    this.availableBalance,
    this.accountNumber,
    this.nickname,
    this.type = AccountType.savings,
    this.status = AccountStatus.active,
    this.isPrimary = false,
  });

  factory BankAccount.fromMap(Map<String, dynamic> map) {
    final currency = CurrencyCode.fromCode(map['currency'] as String);
    final rawBalanceMinor = map['balance_minor'];
    final Money balance;
    if (rawBalanceMinor != null) {
      balance = Money.fromMinorUnits(
        rawBalanceMinor is BigInt
            ? rawBalanceMinor
            : BigInt.from(rawBalanceMinor as num),
        currency,
      );
    } else {
      final rawBalance = map['balance']?.toString() ?? '0';
      balance = Money.parse(rawBalance, currency);
    }

    final rawAvailMinor = map['available_balance_minor'];
    final Money availBalance;
    if (rawAvailMinor != null) {
      availBalance = Money.fromMinorUnits(
        rawAvailMinor is BigInt
            ? rawAvailMinor
            : BigInt.from(rawAvailMinor as num),
        currency,
      );
    } else {
      availBalance = balance;
    }

    final rawNumber =
        ((map['account_number'] ?? map['account_no']) as String?) ?? '';

    return BankAccount(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      accountNo: rawNumber,
      accountNumber: rawNumber,
      nickname: map['nickname'] as String?,
      type: AccountType.fromString(map['type'] as String?),
      status: AccountStatus.fromString(map['status'] as String?),
      isPrimary: (map['is_primary'] as bool?) ?? false,
      currency: currency,
      balance: balance,
      availableBalance: availBalance,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }

  final String id;
  final String userId;
  final String accountNo;
  final String? accountNumber;
  final String? nickname;
  final AccountType type;
  final AccountStatus status;
  final bool isPrimary;
  final CurrencyCode currency;
  final Money balance;
  final Money? availableBalance;
  final DateTime createdAt;

  Money get currentBalance => balance;
  Money get effectiveAvailableBalance => availableBalance ?? balance;

  String get effectiveAccountNumber => accountNumber ?? accountNo;

  /// Formats a 9-digit account number as `123 456 789`.
  String get formattedAccountNo {
    final num = effectiveAccountNumber;
    if (num.length != 9) return num;
    return '${num.substring(0, 3)} ${num.substring(3, 6)} ${num.substring(6, 9)}';
  }

  /// Formats as masked account number, e.g. `123 ••• 789`.
  String get maskedAccountNo {
    final num = effectiveAccountNumber;
    if (num.length <= 4) return '•••• $num';
    final firstPart = num.substring(0, 3);
    final lastPart = num.substring(num.length - 3);
    return '$firstPart ••• $lastPart';
  }

  /// Display name preferring user nickname, with type and formatted number fallback.
  String get displayName {
    if (nickname != null && nickname!.trim().isNotEmpty) {
      return nickname!.trim();
    }
    return '${type.name.toUpperCase()} ($formattedAccountNo)';
  }

  BankAccount copyWith({
    String? id,
    String? userId,
    String? accountNo,
    String? accountNumber,
    String? nickname,
    AccountType? type,
    AccountStatus? status,
    bool? isPrimary,
    CurrencyCode? currency,
    Money? balance,
    Money? availableBalance,
    DateTime? createdAt,
  }) {
    return BankAccount(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      accountNo: accountNo ?? this.accountNo,
      accountNumber: accountNumber ?? this.accountNumber,
      nickname: nickname ?? this.nickname,
      type: type ?? this.type,
      status: status ?? this.status,
      isPrimary: isPrimary ?? this.isPrimary,
      currency: currency ?? this.currency,
      balance: balance ?? this.balance,
      availableBalance: availableBalance ?? this.availableBalance,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
