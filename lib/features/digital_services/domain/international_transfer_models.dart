import 'package:flutter/material.dart';

/// SWIFT charge type according to ISO 20022 / MT103 standard
enum SwiftChargeType {
  our('OUR', 'អ្នកផ្ញើចេញថ្លៃសេវាទាំងអស់ (OUR)', 'Sender pays all fees (OUR)'),
  sha('SHA', 'ចែកគ្នាចេញថ្លៃសេវា (SHA)', 'Shared fees (SHA)'),
  ben('BEN', 'អ្នកទទួលចេញថ្លៃសេវា (BEN)', 'Beneficiary pays all fees (BEN)');

  final String code;
  final String labelKm;
  final String labelEn;

  const SwiftChargeType(this.code, this.labelKm, this.labelEn);

  static SwiftChargeType fromString(String val) {
    return SwiftChargeType.values.firstWhere(
      (e) => e.code.toUpperCase() == val.toUpperCase(),
      orElse: () => SwiftChargeType.our,
    );
  }
}

/// Regulatory purpose of cross-border transfer
enum TransferPurposeCode {
  familySupport('family_support', 'ជំនួយគ្រួសារ / ញាតិសន្តាន', 'Family Support / Maintenance'),
  educationTuition('education_tuition', 'ថ្លៃសិក្សា / ថ្លៃសាលារៀន', 'Education & Tuition Fees'),
  goodsServices('goods_services', 'ទូទាត់ទំនិញ ឬសេវាកម្ម', 'Payment for Goods or Services'),
  medical('medical', 'ថ្លៃព្យាបាលជំងឺ', 'Medical Treatment'),
  travel('travel', 'ការធ្វើដំណើរ / ទេសចរណ៍', 'Travel & Tourism'),
  investment('investment', 'ការវិនិយោគទុន', 'Capital & Investment'),
  other('other', 'ផ្សេងៗ', 'Other');

  final String code;
  final String labelKm;
  final String labelEn;

  const TransferPurposeCode(this.code, this.labelKm, this.labelEn);

  static TransferPurposeCode fromString(String val) {
    return TransferPurposeCode.values.firstWhere(
      (e) => e.code.toLowerCase() == val.toLowerCase(),
      orElse: () => TransferPurposeCode.familySupport,
    );
  }
}

/// Source of funds declared for AML compliance
enum SourceOfFundsCode {
  salary('salary', 'ប្រាក់បៀវត្សរ៍ / ប្រាក់ខែ', 'Salary / Employment Income'),
  business('business', 'ប្រាក់ចំណូលអាជីវកម្ម', 'Business Revenue'),
  savings('savings', 'ប្រាក់សន្សំផ្ទាល់ខ្លួន', 'Personal Savings'),
  family('family', 'ជំនួយពីគ្រួសារ', 'Family Allowance'),
  investment('investment', 'ផលចំណេញពីការវិនិយោគ', 'Investment Returns'),
  other('other', 'ប្រភពផ្សេងទៀត', 'Other Source');

  final String code;
  final String labelKm;
  final String labelEn;

  const SourceOfFundsCode(this.code, this.labelKm, this.labelEn);

  static SourceOfFundsCode fromString(String val) {
    return SourceOfFundsCode.values.firstWhere(
      (e) => e.code.toLowerCase() == val.toLowerCase(),
      orElse: () => SourceOfFundsCode.salary,
    );
  }
}

/// Live lifecycle status of an international wire
enum InternationalTransferStatus {
  draft('draft', 'សេចក្តីព្រាង', 'Draft', Colors.grey),
  screening('screening', 'កំពុងពិនិត្យបទបញ្ញត្តិ', 'Compliance Screening', Colors.amber),
  held('held', 'ជាប់ផ្អាកផ្ទៀងផ្ទាត់', 'On Hold', Colors.orange),
  submitted('submitted', 'បានដាក់ស្នើ', 'Submitted', Colors.blue),
  inTransit('in_transit', 'កំពុងបញ្ជូនតាម SWIFT', 'In Transit', Colors.indigo),
  completed('completed', 'ជោគជ័យ', 'Completed', Colors.green),
  failed('failed', 'បរាជ័យ', 'Failed', Colors.red),
  returned('returned', 'បង្វិលសងវិញ', 'Returned & Refunded', Colors.deepOrange),
  cancelled('cancelled', 'បានលុបចោល', 'Cancelled', Colors.blueGrey);

  final String code;
  final String labelKm;
  final String labelEn;
  final Color color;

  const InternationalTransferStatus(this.code, this.labelKm, this.labelEn, this.color);

  static InternationalTransferStatus fromString(String val) {
    return InternationalTransferStatus.values.firstWhere(
      (e) => e.code.toLowerCase() == val.toLowerCase(),
      orElse: () => InternationalTransferStatus.submitted,
    );
  }
}

/// Beneficiary contact for international wires
class InternationalBeneficiary {
  final String id;
  final String userId;
  final String fullName;
  final String country;
  final String address;
  final String bankName;
  final String swiftBic;
  final String ibanOrAccount;
  final String currency;
  final String relationship;
  final String? nickname;
  final String status;
  final DateTime createdAt;

  const InternationalBeneficiary({
    required this.id,
    required this.userId,
    required this.fullName,
    required this.country,
    required this.address,
    required this.bankName,
    required this.swiftBic,
    required this.ibanOrAccount,
    required this.currency,
    required this.relationship,
    this.nickname,
    required this.status,
    required this.createdAt,
  });

  factory InternationalBeneficiary.fromJson(Map<String, dynamic> json) {
    return InternationalBeneficiary(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      fullName: json['full_name'] as String,
      country: json['country'] as String,
      address: json['address'] as String? ?? '',
      bankName: json['bank_name'] as String,
      swiftBic: json['swift_bic'] as String,
      ibanOrAccount: json['iban_or_account'] as String,
      currency: json['currency'] as String,
      relationship: json['relationship'] as String? ?? 'other',
      nickname: json['nickname'] as String?,
      status: json['status'] as String? ?? 'active',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'full_name': fullName,
    'country': country,
    'address': address,
    'bank_name': bankName,
    'swift_bic': swiftBic,
    'iban_or_account': ibanOrAccount,
    'currency': currency,
    'relationship': relationship,
    'nickname': nickname,
    'status': status,
    'created_at': createdAt.toIso8601String(),
  };

  String get displayName => (nickname != null && nickname!.trim().isNotEmpty)
      ? '$nickname ($fullName)'
      : fullName;

  String get maskedAccount {
    if (ibanOrAccount.length <= 4) return ibanOrAccount;
    return '•••• ${ibanOrAccount.substring(ibanOrAccount.length - 4)}';
  }
}

/// Locked quote before execution
class InternationalQuote {
  final String quoteId;
  final String fromAccountId;
  final String fromCurrency;
  final String beneficiaryId;
  final String beneficiaryName;
  final String beneficiaryBank;
  final String beneficiaryCountry;
  final String toCurrency;
  final int sendAmountMinor;
  final int receiveAmountMinor;
  final int rateScaled;
  final double rateDisplay;
  final int feeMinor;
  final int intermediaryFeeMinor;
  final SwiftChargeType chargeType;
  final int totalDebitMinor;
  final DateTime expiresAt;
  final DateTime estimatedArrival;

  const InternationalQuote({
    required this.quoteId,
    required this.fromAccountId,
    required this.fromCurrency,
    required this.beneficiaryId,
    required this.beneficiaryName,
    required this.beneficiaryBank,
    required this.beneficiaryCountry,
    required this.toCurrency,
    required this.sendAmountMinor,
    required this.receiveAmountMinor,
    required this.rateScaled,
    required this.rateDisplay,
    required this.feeMinor,
    required this.intermediaryFeeMinor,
    required this.chargeType,
    required this.totalDebitMinor,
    required this.expiresAt,
    required this.estimatedArrival,
  });

  factory InternationalQuote.fromJson(Map<String, dynamic> json) {
    return InternationalQuote(
      quoteId: json['quote_id'] as String,
      fromAccountId: json['from_account_id'] as String,
      fromCurrency: json['from_currency'] as String,
      beneficiaryId: json['beneficiary_id'] as String,
      beneficiaryName: json['beneficiary_name'] as String? ?? '',
      beneficiaryBank: json['beneficiary_bank'] as String? ?? '',
      beneficiaryCountry: json['beneficiary_country'] as String? ?? '',
      toCurrency: json['to_currency'] as String,
      sendAmountMinor: (json['send_amount_minor'] as num).toInt(),
      receiveAmountMinor: (json['receive_amount_minor'] as num).toInt(),
      rateScaled: (json['rate_scaled'] as num).toInt(),
      rateDisplay: (json['rate_display'] as num?)?.toDouble() ??
          ((json['rate_scaled'] as num).toDouble() / 1000000.0),
      feeMinor: (json['fee_minor'] as num?)?.toInt() ?? 0,
      intermediaryFeeMinor: (json['intermediary_fee_minor'] as num?)?.toInt() ?? 0,
      chargeType: SwiftChargeType.fromString(json['charge_type'] as String? ?? 'OUR'),
      totalDebitMinor: (json['total_debit_minor'] as num).toInt(),
      expiresAt: DateTime.tryParse(json['expires_at']?.toString() ?? '') ??
          DateTime.now().add(const Duration(seconds: 60)),
      estimatedArrival: DateTime.tryParse(json['estimated_arrival']?.toString() ?? '') ??
          DateTime.now().add(const Duration(days: 2)),
    );
  }
}

/// History log entry within an international wire
class TransferStatusHistoryEntry {
  final String status;
  final DateTime timestamp;
  final String noteKm;
  final String noteEn;

  const TransferStatusHistoryEntry({
    required this.status,
    required this.timestamp,
    required this.noteKm,
    required this.noteEn,
  });

  factory TransferStatusHistoryEntry.fromJson(Map<String, dynamic> json) {
    return TransferStatusHistoryEntry(
      status: json['status'] as String? ?? 'submitted',
      timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? '') ?? DateTime.now(),
      noteKm: json['note_km'] as String? ?? '',
      noteEn: json['note_en'] as String? ?? '',
    );
  }
}

/// Fully recorded international cross-border transfer
class InternationalTransfer {
  final String id;
  final String userId;
  final String fromAccountId;
  final String beneficiaryId;
  final String? beneficiaryName;
  final String? beneficiaryBank;
  final String? beneficiaryCountry;
  final String? swiftBic;
  final String? ibanOrAccount;
  final int sendAmountMinor;
  final String sendCurrency;
  final int receiveAmountMinor;
  final String receiveCurrency;
  final int rateScaled;
  final int feeMinor;
  final int intermediaryFeeMinor;
  final SwiftChargeType chargeType;
  final TransferPurposeCode purposeCode;
  final String? purposeText;
  final SourceOfFundsCode sourceOfFunds;
  final String? reference;
  final InternationalTransferStatus status;
  final List<TransferStatusHistoryEntry> statusHistory;
  final DateTime estimatedArrival;
  final String swiftReference;
  final String? failureReason;
  final DateTime createdAt;
  final DateTime? completedAt;

  const InternationalTransfer({
    required this.id,
    required this.userId,
    required this.fromAccountId,
    required this.beneficiaryId,
    this.beneficiaryName,
    this.beneficiaryBank,
    this.beneficiaryCountry,
    this.swiftBic,
    this.ibanOrAccount,
    required this.sendAmountMinor,
    required this.sendCurrency,
    required this.receiveAmountMinor,
    required this.receiveCurrency,
    required this.rateScaled,
    required this.feeMinor,
    required this.intermediaryFeeMinor,
    required this.chargeType,
    required this.purposeCode,
    this.purposeText,
    required this.sourceOfFunds,
    this.reference,
    required this.status,
    required this.statusHistory,
    required this.estimatedArrival,
    required this.swiftReference,
    this.failureReason,
    required this.createdAt,
    this.completedAt,
  });

  factory InternationalTransfer.fromJson(Map<String, dynamic> json) {
    final rawHistory = json['status_history'];
    final historyList = <TransferStatusHistoryEntry>[];
    if (rawHistory is List) {
      for (final item in rawHistory) {
        if (item is Map<String, dynamic>) {
          historyList.add(TransferStatusHistoryEntry.fromJson(item));
        }
      }
    }

    return InternationalTransfer(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      fromAccountId: json['from_account_id'] as String,
      beneficiaryId: json['beneficiary_id'] as String,
      beneficiaryName: json['beneficiary_name'] as String?,
      beneficiaryBank: json['beneficiary_bank'] as String?,
      beneficiaryCountry: json['beneficiary_country'] as String?,
      swiftBic: json['swift_bic'] as String?,
      ibanOrAccount: json['iban_or_account'] as String?,
      sendAmountMinor: (json['send_amount_minor'] as num).toInt(),
      sendCurrency: json['send_currency'] as String,
      receiveAmountMinor: (json['receive_amount_minor'] as num).toInt(),
      receiveCurrency: json['receive_currency'] as String,
      rateScaled: (json['rate_scaled'] as num?)?.toInt() ?? 1000000,
      feeMinor: (json['fee_minor'] as num?)?.toInt() ?? 0,
      intermediaryFeeMinor: (json['intermediary_fee_minor'] as num?)?.toInt() ?? 0,
      chargeType: SwiftChargeType.fromString(json['charge_type'] as String? ?? 'OUR'),
      purposeCode: TransferPurposeCode.fromString(json['purpose_code'] as String? ?? 'family_support'),
      purposeText: json['purpose_text'] as String?,
      sourceOfFunds: SourceOfFundsCode.fromString(json['source_of_funds'] as String? ?? 'salary'),
      reference: json['reference'] as String?,
      status: InternationalTransferStatus.fromString(json['status'] as String? ?? 'submitted'),
      statusHistory: historyList,
      estimatedArrival: DateTime.tryParse(json['estimated_arrival']?.toString() ?? '') ??
          DateTime.now().add(const Duration(days: 2)),
      swiftReference: json['swift_reference'] as String? ?? '',
      failureReason: json['failure_reason'] as String?,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
      completedAt: DateTime.tryParse(json['completed_at']?.toString() ?? ''),
    );
  }

  bool get canCancel =>
      status == InternationalTransferStatus.submitted ||
      status == InternationalTransferStatus.screening ||
      status == InternationalTransferStatus.held ||
      status == InternationalTransferStatus.draft;
}

