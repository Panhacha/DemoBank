/// A saved transfer contact belonging to the signed-in user (`public.contacts`).
class SavedContact {
  const SavedContact({
    required this.id,
    required this.userId,
    required this.contactName,
    required this.accountNo,
    required this.createdAt,
  });

  factory SavedContact.fromMap(Map<String, dynamic> map) {
    return SavedContact(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      contactName: (map['name'] as String?) ?? (map['contact_name'] as String),
      accountNo: map['account_no'] as String,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }

  final String id;
  final String userId;
  final String contactName;
  final String accountNo;
  final DateTime createdAt;

  String get formattedAccountNo {
    if (accountNo.length != 9) return accountNo;
    return '${accountNo.substring(0, 3)} ${accountNo.substring(3, 6)} ${accountNo.substring(6, 9)}';
  }
}
