enum RecipientType {
  internal('internal'),
  interbank('interbank');

  const RecipientType(this.value);
  final String value;

  static RecipientType fromString(String? val) {
    return val == 'interbank' ? RecipientType.interbank : RecipientType.internal;
  }
}

class SavedRecipient {
  const SavedRecipient({
    required this.id,
    required this.userId,
    required this.type,
    this.bankCode,
    required this.accountNumber,
    required this.accountName,
    this.nickname,
    this.isFavorite = false,
    required this.createdAt,
  });

  factory SavedRecipient.fromMap(Map<String, dynamic> map) {
    return SavedRecipient(
      id: map['id'] as String,
      userId: (map['user_id'] as String?) ?? '',
      type: RecipientType.fromString(map['type'] as String?),
      bankCode: map['bank_code'] as String?,
      accountNumber: (map['account_number'] ?? map['account_no']) as String,
      accountName: (map['account_name'] ?? map['name'] ?? map['contact_name']) as String,
      nickname: map['nickname'] as String?,
      isFavorite: (map['is_favorite'] as bool?) ?? false,
      createdAt: map['created_at'] != null
          ? DateTime.parse(map['created_at'] as String)
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'type': type.value,
      'bank_code': bankCode,
      'account_number': accountNumber,
      'account_name': accountName,
      'nickname': nickname,
      'is_favorite': isFavorite,
      'created_at': createdAt.toIso8601String(),
    };
  }

  final String id;
  final String userId;
  final RecipientType type;
  final String? bankCode;
  final String accountNumber;
  final String accountName;
  final String? nickname;
  final bool isFavorite;
  final DateTime createdAt;

  String get displayName => (nickname != null && nickname!.trim().isNotEmpty)
      ? nickname!.trim()
      : accountName;

  String get formattedAccountNumber {
    final clean = accountNumber.replaceAll(RegExp(r'\s+'), '');
    if (clean.length == 9) {
      return '${clean.substring(0, 3)} ${clean.substring(3, 6)} ${clean.substring(6, 9)}';
    }
    return clean;
  }

  SavedRecipient copyWith({
    String? nickname,
    bool? isFavorite,
  }) {
    return SavedRecipient(
      id: id,
      userId: userId,
      type: type,
      bankCode: bankCode,
      accountNumber: accountNumber,
      accountName: accountName,
      nickname: nickname ?? this.nickname,
      isFavorite: isFavorite ?? this.isFavorite,
      createdAt: createdAt,
    );
  }
}

