import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/payments/domain/payment_models.dart';

abstract class PaymentRepository {
  Future<PaymentReceipt> executePayment({
    required String fromAccountId,
    required Money amount,
    required String type, // 'top_up' or 'bill_payment'
    required String biller,
    required String reference,
    required String pin,
  });
}

