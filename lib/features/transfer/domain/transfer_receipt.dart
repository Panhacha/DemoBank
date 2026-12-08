import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/transfer/domain/recipient_lookup.dart';

/// Navigation arguments passed to the transfer confirmation/review screen.
class TransferReviewArgs {
  const TransferReviewArgs({
    required this.fromAccount,
    required this.recipient,
    required this.amount,
    this.note,
  });

  final BankAccount fromAccount;
  final RecipientLookup recipient;
  final Money amount;
  final String? note;
}

/// Completed transfer receipt rendered after a successful `transfer_funds` RPC.
class TransferReceipt {
  const TransferReceipt({
    required this.transactionId,
    required this.fromAccountNo,
    required this.toAccountNo,
    required this.recipientName,
    required this.amount,
    required this.createdAt,
    this.note,
  });

  final String transactionId;
  final String fromAccountNo;
  final String toAccountNo;
  final String recipientName;
  final Money amount;
  final DateTime createdAt;
  final String? note;

  String get formattedFromAccountNo => _formatAccountNo(fromAccountNo);
  String get formattedToAccountNo => _formatAccountNo(toAccountNo);

  static String _formatAccountNo(String accountNo) {
    if (accountNo.length != 9) return accountNo;
    return '${accountNo.substring(0, 3)} ${accountNo.substring(3, 6)} ${accountNo.substring(6, 9)}';
  }
}

