import 'dart:io';

import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/transfer/domain/recipient_lookup.dart';
import 'package:demo_bank_app/features/transfer/domain/saved_contact.dart';
import 'package:demo_bank_app/features/transfer/domain/saved_recipient.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_failure.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_limit.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

class SupabaseTransferRepository implements TransferRepository {
  SupabaseTransferRepository(this._client);

  final SupabaseClient _client;
  final _uuid = const Uuid();

  String _normalizeAccountNo(String raw) => raw.replaceAll(RegExp(r'\s+'), '');

  @override
  Future<RecipientLookup?> lookupAccount(String accountNo) async {
    final clean = _normalizeAccountNo(accountNo);
    if (clean.length < 8) return null;

    try {
      final result = await _client.rpc(
        'lookup_account',
        params: {'p_account_no': clean},
      );
      if (result is List) {
        if (result.isEmpty) return null;
        return RecipientLookup.fromMap(
          Map<String, dynamic>.from(result.first as Map),
        );
      }
      if (result is Map) {
        return RecipientLookup.fromMap(Map<String, dynamic>.from(result));
      }
      return null;
    } on PostgrestException catch (error) {
      throw _mapPostgrestException(error);
    } on SocketException catch (error) {
      throw TransferFailure(
        TransferFailureCode.network,
        details: error.message,
      );
    } catch (error) {
      if (error is TransferFailure) rethrow;
      throw TransferFailure(
        TransferFailureCode.unknown,
        details: error.toString(),
      );
    }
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
    final cleanToAccount = _normalizeAccountNo(toAccountNo);
    final trimmedNote = note?.trim();

    try {
      // 1. Verify PIN first
      final pinResult = await _client.rpc(
        'verify_pin',
        params: {'p_pin': pin},
      );
      if (pinResult != true) {
        throw const TransferFailure(TransferFailureCode.invalidPin);
      }

      // 2. Call atomic transfer_internal RPC
      final result = await _client.rpc(
        'transfer_internal',
        params: {
          'p_from_account_id': fromAccountId,
          'p_to_account_no': cleanToAccount,
          'p_amount_minor': amount.minorUnits.toInt(),
          'p_note': (trimmedNote == null || trimmedNote.isEmpty) ? null : trimmedNote,
          'p_idempotency_key': idempotencyKey,
        },
      );
      return result.toString();
    } on PostgrestException catch (error) {
      throw _mapPostgrestException(error);
    } on SocketException catch (error) {
      throw TransferFailure(
        TransferFailureCode.network,
        details: error.message,
      );
    } catch (error) {
      if (error is TransferFailure) rethrow;
      throw TransferFailure(
        TransferFailureCode.unknown,
        details: error.toString(),
      );
    }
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
    final idempotencyKey = _uuid.v4();
    return transferInternal(
      fromAccountId: fromAccountId,
      toAccountNo: toAccountNo,
      amount: amount,
      pin: pin,
      idempotencyKey: idempotencyKey,
      note: note,
    );
  }

  @override
  Future<RecipientLookup?> lookupPartnerAccount({
    required String bankCode,
    required String accountNo,
    CurrencyCode? currency,
  }) async {
    final clean = _normalizeAccountNo(accountNo);
    if (clean.length < 8) return null;

    try {
      final resp = await _client.functions.invoke(
        'interbank_gateway',
        body: {
          'action': 'outbound_lookup',
          'toBankCode': bankCode.trim().toUpperCase(),
          'accountNo': clean,
          if (currency != null) 'currency': currency.code,
        },
      );
      final data = resp.data;
      if (data is Map) {
        final map = Map<String, dynamic>.from(data);
        if (map['exists'] == true) {
          return RecipientLookup(
            accountNo: (map['accountNo'] as String?) ?? clean,
            ownerName: (map['ownerName'] as String?) ?? clean,
            currency: CurrencyCode.fromCode(
              (map['currency'] as String?) ?? currency?.code ?? 'USD',
            ),
            bankCode: (map['bankCode'] as String?) ?? bankCode.toUpperCase(),
            bankName: bankCode.toUpperCase() == 'MYBANK' ? 'My Bank' : bankCode,
          );
        }
        final err = (map['error'] ?? '').toString().toUpperCase();
        if (err.contains('CURRENCY_MISMATCH')) {
          throw const TransferFailure(TransferFailureCode.currencyMismatch);
        }
        if (err.contains('ACCOUNT_NOT_FOUND')) {
          return null;
        }
      }
      return null;
    } on FunctionException catch (e) {
      final details = '${e.details ?? ''} ${e.reasonPhrase ?? ''}'.toUpperCase();
      if (details.contains('CURRENCY_MISMATCH')) {
        throw const TransferFailure(TransferFailureCode.currencyMismatch);
      }
      if (details.contains('ACCOUNT_NOT_FOUND')) {
        return null;
      }
      throw TransferFailure(
        TransferFailureCode.network,
        details: details,
      );
    } on SocketException catch (error) {
      throw TransferFailure(
        TransferFailureCode.network,
        details: error.message,
      );
    } catch (error) {
      if (error is TransferFailure) rethrow;
      throw TransferFailure(
        TransferFailureCode.unknown,
        details: error.toString(),
      );
    }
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
    final cleanToAccount = _normalizeAccountNo(toAccountNo);
    final trimmedNote = note?.trim();

    try {
      final resp = await _client.functions.invoke(
        'interbank_gateway',
        body: {
          'action': 'outbound_transfer',
          'fromAccountId': fromAccountId,
          'toBankCode': toBankCode.trim().toUpperCase(),
          'toAccountNo': cleanToAccount,
          'toName': toName.trim(),
          'amountMinor': amount.minorUnits.toInt(),
          'note': (trimmedNote == null || trimmedNote.isEmpty)
              ? null
              : trimmedNote,
          'pin': pin,
          'idempotencyKey': _uuid.v4(),
        },
      );

      final data = resp.data;
      if (data is Map) {
        final map = Map<String, dynamic>.from(data);
        if (map['status'] == 'success') {
          return (map['transferId'] ?? map['transactionId'] ?? '').toString();
        }
        final err = (map['error'] ?? '').toString().toUpperCase();
        throw _mapErrorCodeString(err);
      }
      throw const TransferFailure(TransferFailureCode.unknown);
    } on FunctionException catch (e) {
      final details = '${e.details ?? ''} ${e.reasonPhrase ?? ''}'.toUpperCase();
      throw _mapErrorCodeString(details);
    } on SocketException catch (error) {
      throw TransferFailure(
        TransferFailureCode.network,
        details: error.message,
      );
    } catch (error) {
      if (error is TransferFailure) rethrow;
      throw TransferFailure(
        TransferFailureCode.unknown,
        details: error.toString(),
      );
    }
  }

  TransferFailure _mapErrorCodeString(String message) {
    if (message.contains('INSUFFICIENT_FUNDS')) {
      return const TransferFailure(TransferFailureCode.insufficientFunds);
    }
    if (message.contains('ACCOUNT_NOT_FOUND')) {
      return const TransferFailure(TransferFailureCode.accountNotFound);
    }
    if (message.contains('ACCOUNT_FROZEN')) {
      return const TransferFailure(TransferFailureCode.accountFrozen);
    }
    if (message.contains('RECIPIENT_FROZEN')) {
      return const TransferFailure(TransferFailureCode.recipientFrozen);
    }
    if (message.contains('INVALID_PIN')) {
      return const TransferFailure(TransferFailureCode.invalidPin);
    }
    if (message.contains('PIN_LOCKED')) {
      return const TransferFailure(TransferFailureCode.pinLocked);
    }
    if (message.contains('CURRENCY_MISMATCH')) {
      return const TransferFailure(TransferFailureCode.currencyMismatch);
    }
    if (message.contains('SAME_ACCOUNT')) {
      return const TransferFailure(TransferFailureCode.sameAccount);
    }
    if (message.contains('INVALID_AMOUNT')) {
      return const TransferFailure(TransferFailureCode.invalidAmount);
    }
    if (message.contains('PARTNER_GATEWAY_NOT_CONFIGURED') ||
        message.contains('PARTNER_UNREACHABLE') ||
        message.contains('NETWORK_TIMEOUT')) {
      return TransferFailure(
        TransferFailureCode.network,
        details: message,
      );
    }
    return TransferFailure(TransferFailureCode.unknown, details: message);
  }

  @override
  Future<List<SavedRecipient>> fetchSavedRecipients() async {
    try {
      final rows = await _client
          .from('saved_recipients')
          .select()
          .order('is_favorite', ascending: false)
          .order('created_at', ascending: false);

      return (rows as List)
          .map((r) => SavedRecipient.fromMap(Map<String, dynamic>.from(r as Map)))
          .toList();
    } on PostgrestException catch (error) {
      throw _mapPostgrestException(error);
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<SavedRecipient> saveRecipient({
    required RecipientType type,
    String? bankCode,
    required String accountNumber,
    required String accountName,
    String? nickname,
    bool isFavorite = false,
  }) async {
    final cleanNo = _normalizeAccountNo(accountNumber);
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const TransferFailure(TransferFailureCode.unauthorized);
    }

    try {
      final data = {
        'user_id': user.id,
        'type': type.value,
        'bank_code': bankCode,
        'account_number': cleanNo,
        'account_name': accountName.trim(),
        'nickname': nickname?.trim().isEmpty == true ? null : nickname?.trim(),
        'is_favorite': isFavorite,
      };

      final row = await _client
          .from('saved_recipients')
          .upsert(data)
          .select()
          .single();

      return SavedRecipient.fromMap(Map<String, dynamic>.from(row));
    } on PostgrestException catch (error) {
      throw _mapPostgrestException(error);
    }
  }

  @override
  Future<void> updateRecipient({
    required String id,
    String? nickname,
    bool? isFavorite,
  }) async {
    final updates = <String, dynamic>{};
    if (nickname != null) {
      updates['nickname'] = nickname.trim().isEmpty ? null : nickname.trim();
    }
    if (isFavorite != null) {
      updates['is_favorite'] = isFavorite;
    }
    if (updates.isEmpty) return;

    try {
      await _client.from('saved_recipients').update(updates).eq('id', id);
    } on PostgrestException catch (error) {
      throw _mapPostgrestException(error);
    }
  }

  @override
  Future<void> deleteRecipient(String recipientId) async {
    try {
      await _client.from('saved_recipients').delete().eq('id', recipientId);
    } on PostgrestException catch (error) {
      throw _mapPostgrestException(error);
    }
  }

  @override
  Future<TransferLimit> fetchTransferLimits(CurrencyCode currency) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      return TransferLimit.defaultLimit(currency);
    }

    try {
      final limitRow = await _client
          .from('transfer_limits')
          .select()
          .eq('user_id', user.id)
          .eq('currency', currency.code)
          .maybeSingle();

      // Calculate today's spent amount from transfers
      final todayStart = DateTime.now().toUtc().toIso8601String().substring(0, 10);
      final transfersToday = await _client
          .from('transfers')
          .select('amount_minor')
          .eq('user_id', user.id)
          .eq('currency', currency.code)
          .eq('status', 'success')
          .gte('created_at', '${todayStart}T00:00:00Z');

      BigInt usedToday = BigInt.zero;
      for (final t in (transfersToday as List)) {
        usedToday += BigInt.from(t['amount_minor'] as num? ?? 0);
      }

      if (limitRow != null) {
        return TransferLimit.fromMap(
          Map<String, dynamic>.from(limitRow),
          usedTodayMinor: usedToday,
        );
      }

      return TransferLimit(
        userId: user.id,
        currency: currency,
        dailyLimit: currency == CurrencyCode.usd
            ? Money.fromMinorUnits(BigInt.from(50000000), currency)
            : Money.fromMinorUnits(BigInt.from(2000000000), currency),
        perTransactionLimit: currency == CurrencyCode.usd
            ? Money.fromMinorUnits(BigInt.from(10000000), currency)
            : Money.fromMinorUnits(BigInt.from(400000000), currency),
        usedToday: Money.fromMinorUnits(usedToday, currency),
      );
    } catch (_) {
      return TransferLimit.defaultLimit(currency, userId: user.id);
    }
  }

  @override
  Future<List<SavedRecipient>> fetchRecentRecipients() async {
    final user = _client.auth.currentUser;
    if (user == null) return const [];

    try {
      final rows = await _client
          .from('transfers')
          .select('to_account_number, to_name, to_bank_code, type, created_at')
          .eq('user_id', user.id)
          .eq('status', 'success')
          .order('created_at', ascending: false)
          .limit(10);

      final seen = <String>{};
      final list = <SavedRecipient>[];
      for (final r in (rows as List)) {
        final accNo = r['to_account_number'] as String;
        if (seen.contains(accNo)) continue;
        seen.add(accNo);
        list.add(
          SavedRecipient(
            id: 'recent-$accNo',
            userId: user.id,
            type: RecipientType.fromString(r['type'] as String?),
            bankCode: r['to_bank_code'] as String?,
            accountNumber: accNo,
            accountName: (r['to_name'] as String?) ?? accNo,
            createdAt: DateTime.parse(r['created_at'] as String),
          ),
        );
      }
      return list;
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<SavedContact>> fetchContacts() async {
    final recipients = await fetchSavedRecipients();
    return recipients
        .map(
          (r) => SavedContact(
            id: r.id,
            userId: r.userId,
            contactName: r.displayName,
            accountNo: r.accountNumber,
            createdAt: r.createdAt,
          ),
        )
        .toList();
  }

  @override
  Future<SavedContact> addContact({
    required String contactName,
    required String accountNo,
  }) async {
    final saved = await saveRecipient(
      type: RecipientType.internal,
      accountNumber: accountNo,
      accountName: contactName,
      nickname: contactName,
    );
    return SavedContact(
      id: saved.id,
      userId: saved.userId,
      contactName: saved.displayName,
      accountNo: saved.accountNumber,
      createdAt: saved.createdAt,
    );
  }

  @override
  Future<void> deleteContact(String contactId) async {
    await deleteRecipient(contactId);
  }

  TransferFailure _mapPostgrestException(PostgrestException error) {
    final message = (error.message).toUpperCase();
    if (message.contains('INSUFFICIENT_FUNDS')) {
      return const TransferFailure(TransferFailureCode.insufficientFunds);
    }
    if (message.contains('ACCOUNT_NOT_FOUND')) {
      return const TransferFailure(TransferFailureCode.accountNotFound);
    }
    if (message.contains('ACCOUNT_FROZEN')) {
      return const TransferFailure(TransferFailureCode.accountFrozen);
    }
    if (message.contains('RECIPIENT_FROZEN')) {
      return const TransferFailure(TransferFailureCode.recipientFrozen);
    }
    if (message.contains('INVALID_PIN')) {
      return const TransferFailure(TransferFailureCode.invalidPin);
    }
    if (message.contains('PIN_LOCKED')) {
      return const TransferFailure(TransferFailureCode.pinLocked);
    }
    if (message.contains('PIN_NOT_SET')) {
      return const TransferFailure(TransferFailureCode.pinNotSet);
    }
    if (message.contains('CURRENCY_MISMATCH')) {
      return const TransferFailure(TransferFailureCode.currencyMismatch);
    }
    if (message.contains('SAME_ACCOUNT')) {
      return const TransferFailure(TransferFailureCode.sameAccount);
    }
    if (message.contains('INVALID_AMOUNT')) {
      return const TransferFailure(TransferFailureCode.invalidAmount);
    }
    if (message.contains('DAILY_LIMIT_EXCEEDED')) {
      return const TransferFailure(TransferFailureCode.dailyLimitExceeded);
    }
    if (message.contains('PER_TRANSACTION_LIMIT_EXCEEDED')) {
      return const TransferFailure(TransferFailureCode.perTransactionLimitExceeded);
    }
    if (message.contains('KYC_LIMIT_EXCEEDED')) {
      return const TransferFailure(TransferFailureCode.kycLimitExceeded);
    }
    if (message.contains('IDEMPOTENCY')) {
      return const TransferFailure(TransferFailureCode.duplicateRequest);
    }
    if (message.contains('UNAUTHORIZED')) {
      return const TransferFailure(TransferFailureCode.unauthorized);
    }
    return TransferFailure(
      TransferFailureCode.unknown,
      details: '${error.code}: ${error.message}',
    );
  }
}
