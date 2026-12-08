class ProfileHistoryItem {
  final String id;
  final String userId;
  final String field;
  final String? oldValueMasked;
  final String? newValueMasked;
  final String changedBy;
  final String? deviceId;
  final DateTime createdAt;

  const ProfileHistoryItem({
    required this.id,
    required this.userId,
    required this.field,
    this.oldValueMasked,
    this.newValueMasked,
    this.changedBy = 'user',
    this.deviceId,
    required this.createdAt,
  });

  factory ProfileHistoryItem.fromJson(Map<String, dynamic> json) {
    return ProfileHistoryItem(
      id: json['id'] as String? ?? '',
      userId: json['user_id'] as String? ?? '',
      field: json['field'] as String? ?? '',
      oldValueMasked: json['old_value_masked'] as String?,
      newValueMasked: json['new_value_masked'] as String?,
      changedBy: json['changed_by'] as String? ?? 'user',
      deviceId: json['device_id'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  String fieldLabel(bool isKhmer) {
    switch (field.toLowerCase()) {
      case 'display_name':
        return isKhmer ? 'ឈ្មោះហៅក្រៅ' : 'Display Name';
      case 'phone_e164':
      case 'phone':
        return isKhmer ? 'លេខទូរស័ព្ទ' : 'Phone Number';
      case 'email':
        return isKhmer ? 'អាសយដ្ឋានអ៊ីមែល' : 'Email Address';
      case 'avatar':
      case 'avatar_path':
        return isKhmer ? 'រូបថតប្រវត្តិរូប' : 'Profile Picture';
      case 'address':
      case 'address_line':
      case 'province':
        return isKhmer ? 'អាសយដ្ឋាន' : 'Address';
      case 'gender':
        return isKhmer ? 'ភេទ' : 'Gender';
      case 'date_of_birth':
        return isKhmer ? 'ថ្ងៃខែឆ្នាំកំណើត' : 'Date of Birth';
      case 'nationality':
        return isKhmer ? 'សញ្ជាតិ' : 'Nationality';
      default:
        return field;
    }
  }
}

