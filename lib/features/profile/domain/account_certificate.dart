class AccountCertificate {
  final String id;
  final String userId;
  final String accountId;
  final String certNumber;
  final String purpose;
  final DateTime issuedAt;
  final String qrPayload;
  final String verificationHash;
  final String status;

  const AccountCertificate({
    required this.id,
    required this.userId,
    required this.accountId,
    required this.certNumber,
    required this.purpose,
    required this.issuedAt,
    required this.qrPayload,
    required this.verificationHash,
    this.status = 'valid',
  });

  factory AccountCertificate.fromJson(Map<String, dynamic> json) {
    return AccountCertificate(
      id: json['id'] as String? ?? '',
      userId: json['user_id'] as String? ?? '',
      accountId: json['account_id'] as String? ?? '',
      certNumber: json['cert_number'] as String? ?? '',
      purpose: json['purpose'] as String? ?? 'Proof of Account',
      issuedAt: json['issued_at'] != null
          ? DateTime.tryParse(json['issued_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      qrPayload: json['qr_payload'] as String? ?? '',
      verificationHash: json['verification_hash'] as String? ?? '',
      status: json['status'] as String? ?? 'valid',
    );
  }
}

