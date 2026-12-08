import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/transfer/domain/recipient_lookup.dart';
import 'package:demo_bank_app/features/transfer/domain/saved_contact.dart';
import 'package:demo_bank_app/features/transfer/domain/saved_recipient.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_failure.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_limit.dart';

abstract class TransferRepository {
  /// Looks up a public recipient account by account number.
  /// Returns `null` when no account matches.
  Future<RecipientLookup?> lookupAccount(String accountNo);

  /// Executes an atomic internal transfer via `transfer_internal` RPC with idempotency key
  Future<String> transferInternal({
    required String fromAccountId,
    required String toAccountNo,
    required Money amount,
    required String pin,
    required String idempotencyKey,
    String? note,
  });

  /// Legacy method for backwards compatibility
  Future<String> transferFunds({
    required String fromAccountId,
    required String toAccountNo,
    required Money amount,
    required String pin,
    String? note,
    String transactionType = 'transfer',
  });

  /// Looks up a recipient account at a connected partner bank (e.g., `MYBANK`)
  /// via the `interbank_gateway` Edge Function.
  Future<RecipientLookup?> lookupPartnerAccount({
    required String bankCode,
    required String accountNo,
    CurrencyCode? currency,
  });

  /// Sends an atomic cross-bank transfer (with Saga refund on partner failure).
  Future<String> transferInterbank({
    required String fromAccountId,
    required String toBankCode,
    required String toAccountNo,
    required String toName,
    required Money amount,
    required String pin,
    String? note,
  });

  /// Fetches saved recipients (internal and interbank)
  Future<List<SavedRecipient>> fetchSavedRecipients();

  /// Adds a saved recipient
  Future<SavedRecipient> saveRecipient({
    required RecipientType type,
    String? bankCode,
    required String accountNumber,
    required String accountName,
    String? nickname,
    bool isFavorite = false,
  });

  /// Updates a saved recipient
  Future<void> updateRecipient({
    required String id,
    String? nickname,
    bool? isFavorite,
  });

  /// Deletes a saved recipient
  Future<void> deleteRecipient(String recipientId);

  /// Fetches transfer limits for a specific currency
  Future<TransferLimit> fetchTransferLimits(CurrencyCode currency);

  /// Fetches recently transferred recipients
  Future<List<SavedRecipient>> fetchRecentRecipients();

  /// Legacy contacts support
  Future<List<SavedContact>> fetchContacts();
  Future<SavedContact> addContact({
    required String contactName,
    required String accountNo,
  });
  Future<void> deleteContact(String contactId);
}

/// Safe fallback repository used when Supabase is not configured.
class EmptyTransferRepository implements TransferRepository {
  const EmptyTransferRepository();

  @override
  Future<RecipientLookup?> lookupAccount(String accountNo) async {
    throw const TransferFailure(TransferFailureCode.notConfigured);
  }

  @override
  Future<String> transferInternal({
    required String fromAccountId,
    required String toAccountNo,
    required Money amount,
    required String pin,
    required String idempotencyKey,
    String? note,
  }) async {
    throw const TransferFailure(TransferFailureCode.notConfigured);
  }

  @override
  Future<String> transferFunds({
    required String fromAccountId,
    required String toAccountNo,
    required Money amount,
    required String pin,
    String? note,
    String transactionType = 'transfer',
  }) async {
    throw const TransferFailure(TransferFailureCode.notConfigured);
  }

  @override
  Future<RecipientLookup?> lookupPartnerAccount({
    required String bankCode,
    required String accountNo,
    CurrencyCode? currency,
  }) async {
    throw const TransferFailure(TransferFailureCode.notConfigured);
  }

  @override
  Future<String> transferInterbank({
    required String fromAccountId,
    required String toBankCode,
    required String toAccountNo,
    required String toName,
    required Money amount,
    required String pin,
    String? note,
  }) async {
    throw const TransferFailure(TransferFailureCode.notConfigured);
  }

  @override
  Future<List<SavedRecipient>> fetchSavedRecipients() async => const [];

  @override
  Future<SavedRecipient> saveRecipient({
    required RecipientType type,
    String? bankCode,
    required String accountNumber,
    required String accountName,
    String? nickname,
    bool isFavorite = false,
  }) async {
    throw const TransferFailure(TransferFailureCode.notConfigured);
  }

  @override
  Future<void> updateRecipient({
    required String id,
    String? nickname,
    bool? isFavorite,
  }) async {
    throw const TransferFailure(TransferFailureCode.notConfigured);
  }

  @override
  Future<void> deleteRecipient(String recipientId) async {
    throw const TransferFailure(TransferFailureCode.notConfigured);
  }

  @override
  Future<TransferLimit> fetchTransferLimits(CurrencyCode currency) async {
    return TransferLimit.defaultLimit(currency);
  }

  @override
  Future<List<SavedRecipient>> fetchRecentRecipients() async => const [];

  @override
  Future<List<SavedContact>> fetchContacts() async => const [];

  @override
  Future<SavedContact> addContact({
    required String contactName,
    required String accountNo,
  }) async {
    throw const TransferFailure(TransferFailureCode.notConfigured);
  }

  @override
  Future<void> deleteContact(String contactId) async {
    throw const TransferFailure(TransferFailureCode.notConfigured);
  }
}
