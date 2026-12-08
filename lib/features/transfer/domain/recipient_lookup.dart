import 'package:demo_bank_app/core/utils/money.dart';

/// Public recipient details returned by the `lookup_account` RPC without
/// exposing any balance or private profile fields.
class RecipientLookup {
  const RecipientLookup({
    required this.accountNo,
    required this.ownerName,
    required this.currency,
    this.maskedName,
    this.accountType = 'savings',
    this.bankCode,
    this.bankName,
  });

  factory RecipientLookup.fromMap(Map<String, dynamic> map) {
    final ownerName = (map['owner_name'] as String?) ??
        (map['ownerName'] as String?) ??
        '';
    final accountNo = (map['account_no'] as String?) ??
        (map['accountNo'] as String?) ??
        '';
    final rawBankCode =
        (map['bank_code'] as String?) ?? (map['bankCode'] as String?);
    return RecipientLookup(
      accountNo: accountNo,
      ownerName: ownerName,
      maskedName: map['masked_name'] as String? ?? _maskName(ownerName),
      accountType: (map['account_type'] as String?) ?? 'savings',
      currency: CurrencyCode.fromCode(map['currency'] as String),
      bankCode: rawBankCode,
      bankName: map['bank_name'] as String? ?? map['bankName'] as String?,
    );
  }

  final String accountNo;
  final String ownerName;
  final String? maskedName;
  final String accountType;
  final CurrencyCode currency;
  final String? bankCode;
  final String? bankName;

  bool get isInterbank {
    final c = bankCode?.trim().toUpperCase();
    return c != null && c.isNotEmpty && c != 'DEMO' && c != 'DEMOBANK';
  }

  String get displayMaskedName => maskedName ?? _maskName(ownerName);

  static String _maskName(String name) {
    if (name.trim().isEmpty) return '';
    return name
        .trim()
        .split(RegExp(r'\s+'))
        .map((p) => p.isEmpty ? '' : '${p[0]}***')
        .join(' ');
  }

  String get formattedAccountNo {
    if (accountNo.length != 9) return accountNo;
    return '${accountNo.substring(0, 3)} ${accountNo.substring(3, 6)} ${accountNo.substring(6, 9)}';
  }
}

