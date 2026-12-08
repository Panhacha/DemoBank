import 'package:demo_bank_app/core/utils/money.dart';

enum TransactionType {
  transfer,
  qrPayment,
  deposit,
  withdraw,
  payment,
  fee,
  transferIn,
  transferOut,
  interest;

  static TransactionType fromRaw(String raw) {
    return switch (raw.toLowerCase()) {
      'qr_payment' => TransactionType.qrPayment,
      'deposit' => TransactionType.deposit,
      'withdraw' => TransactionType.withdraw,
      'payment' => TransactionType.payment,
      'fee' => TransactionType.fee,
      'transfer_in' => TransactionType.transferIn,
      'transfer_out' => TransactionType.transferOut,
      'interest' => TransactionType.interest,
      _ => TransactionType.transfer,
    };
  }

  String toRaw() {
    return switch (this) {
      TransactionType.qrPayment => 'qr_payment',
      TransactionType.deposit => 'deposit',
      TransactionType.withdraw => 'withdraw',
      TransactionType.payment => 'payment',
      TransactionType.fee => 'fee',
      TransactionType.transferIn => 'transfer_in',
      TransactionType.transferOut => 'transfer_out',
      TransactionType.interest => 'interest',
      TransactionType.transfer => 'transfer',
    };
  }
}

enum TransactionStatus {
  success,
  pending,
  failed;

  static TransactionStatus fromRaw(String raw) {
    return switch (raw.toLowerCase()) {
      'pending' => TransactionStatus.pending,
      'failed' => TransactionStatus.failed,
      _ => TransactionStatus.success,
    };
  }
}

/// Read-only view of a ledger entry from `public.transactions`.
class BankTransaction {
  const BankTransaction({
    required this.id,
    required this.fromAccount,
    required this.toAccount,
    required this.amount,
    required this.currency,
    required this.type,
    required this.status,
    required this.createdAt,
    this.accountId,
    this.counterpartyName,
    this.counterpartyAccount,
    this.reference,
    this.note,
    this.balanceAfter,
  });

  factory BankTransaction.fromMap(Map<String, dynamic> map) {
    final currency = CurrencyCode.fromCode(map['currency'] as String);

    final rawAmountMinor = map['amount_minor'];
    final Money amount;
    if (rawAmountMinor != null) {
      amount = Money.fromMinorUnits(
        rawAmountMinor is BigInt
            ? rawAmountMinor
            : BigInt.from(rawAmountMinor as num),
        currency,
      );
    } else {
      amount = Money.parse(map['amount'].toString(), currency);
    }

    final rawBalanceAfter = map['balance_after_minor'];
    final Money? balanceAfter;
    if (rawBalanceAfter != null) {
      balanceAfter = Money.fromMinorUnits(
        rawBalanceAfter is BigInt
            ? rawBalanceAfter
            : BigInt.from(rawBalanceAfter as num),
        currency,
      );
    } else {
      balanceAfter = null;
    }

    return BankTransaction(
      id: map['id'] as String,
      accountId: map['account_id'] as String?,
      fromAccount: map['from_account'] as String?,
      toAccount: map['to_account'] as String?,
      amount: amount,
      currency: currency,
      type: TransactionType.fromRaw(map['type'] as String),
      status: TransactionStatus.fromRaw(map['status'] as String),
      counterpartyName: map['counterparty_name'] as String?,
      counterpartyAccount: map['counterparty_account'] as String?,
      reference: map['reference'] as String?,
      note: map['note'] as String?,
      balanceAfter: balanceAfter,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }

  final String id;
  final String? accountId;
  final String? fromAccount;
  final String? toAccount;
  final Money amount;
  final CurrencyCode currency;
  final TransactionType type;
  final TransactionStatus status;
  final String? counterpartyName;
  final String? counterpartyAccount;
  final String? reference;
  final String? note;
  final Money? balanceAfter;
  final DateTime createdAt;

  bool isOutgoingFor(String accountId) {
    if (type == TransactionType.transferOut ||
        type == TransactionType.payment ||
        type == TransactionType.withdraw ||
        type == TransactionType.fee) {
      return true;
    }
    if (type == TransactionType.deposit ||
        type == TransactionType.transferIn ||
        type == TransactionType.interest) {
      return false;
    }
    return fromAccount == accountId || this.accountId == accountId;
  }

  bool isIncomingFor(String? activeAccountId) {
    if (type == TransactionType.deposit ||
        type == TransactionType.transferIn ||
        type == TransactionType.interest) {
      return true;
    }
    if (type == TransactionType.withdraw ||
        type == TransactionType.transferOut ||
        type == TransactionType.payment ||
        type == TransactionType.fee) {
      return false;
    }
    if (activeAccountId != null) {
      return toAccount == activeAccountId;
    }
    return fromAccount == null;
  }

  String get effectiveCounterparty {
    if (counterpartyName != null && counterpartyName!.trim().isNotEmpty) {
      return counterpartyName!.trim();
    }
    if (toAccount != null &&
        toAccount!.trim().isNotEmpty &&
        !toAccount!.startsWith('demo-acc')) {
      return toAccount!;
    }
    if (fromAccount != null &&
        fromAccount!.trim().isNotEmpty &&
        !fromAccount!.startsWith('demo-acc')) {
      return fromAccount!;
    }
    if (note != null && note!.trim().isNotEmpty) {
      return note!.trim();
    }
    return switch (type) {
      TransactionType.deposit => 'Deposit',
      TransactionType.withdraw => 'Withdrawal',
      TransactionType.payment => 'Payment',
      TransactionType.fee => 'Bank Fee',
      TransactionType.qrPayment => 'QR Payment',
      TransactionType.transferIn => 'Transfer Received',
      TransactionType.transferOut => 'Transfer Sent',
      TransactionType.interest => 'Savings Interest',
      _ => 'Transfer',
    };
  }
}
