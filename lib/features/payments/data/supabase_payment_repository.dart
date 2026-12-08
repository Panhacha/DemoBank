import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/payments/domain/payment_models.dart';
import 'package:demo_bank_app/features/payments/domain/payment_repository.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabasePaymentRepository implements PaymentRepository {
  SupabasePaymentRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<PaymentReceipt> executePayment({
    required String fromAccountId,
    required Money amount,
    required String type,
    required String biller,
    required String reference,
    required String pin,
  }) async {
    try {
      final res = await _client.rpc(
        'pay_bill_or_topup',
        params: {
          'p_from_account': fromAccountId,
          'p_amount': double.parse(amount.toDecimalString()),
          'p_type': type,
          'p_biller': biller,
          'p_reference': reference,
          'p_pin': pin,
        },
      );

      final map = res as Map<String, dynamic>;
      final txId = map['transaction_id'] as String;
      final tsStr = map['timestamp'] as String?;
      final ts = tsStr != null ? DateTime.parse(tsStr) : DateTime.now();

      return PaymentReceipt(
        transactionId: txId,
        billerName: biller,
        reference: reference,
        amount: amount,
        timestamp: ts,
        isTopUp: type == 'top_up',
      );
    } on PostgrestException catch (e) {
      final msg = e.message;
      if (msg.contains('INVALID_PIN')) {
        throw const TransferFailure(TransferFailureCode.invalidPin);
      }
      if (msg.contains('INSUFFICIENT_FUNDS')) {
        throw const TransferFailure(TransferFailureCode.insufficientFunds);
      }
      if (msg.contains('ACCOUNT_NOT_FOUND')) {
        throw const TransferFailure(TransferFailureCode.accountNotFound);
      }
      if (msg.contains('PIN_LOCKED')) {
        throw const TransferFailure(TransferFailureCode.pinLocked);
      }
      throw TransferFailure(TransferFailureCode.unknown, details: msg);
    } catch (e) {
      throw TransferFailure(TransferFailureCode.unknown, details: e.toString());
    }
  }
}

class EmptyPaymentRepository implements PaymentRepository {
  const EmptyPaymentRepository();

  @override
  Future<PaymentReceipt> executePayment({
    required String fromAccountId,
    required Money amount,
    required String type,
    required String biller,
    required String reference,
    required String pin,
  }) {
    throw const TransferFailure(TransferFailureCode.network);
  }
}

