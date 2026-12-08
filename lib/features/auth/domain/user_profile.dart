/// Authenticated user's public profile summary (never includes `pin_hash`).
class UserProfile {
  const UserProfile({
    required this.id,
    required this.fullName,
    required this.hasPin,
    required this.createdAt,
    this.phone,
    this.email,
    this.language = 'km',
  });

  factory UserProfile.fromMap(
    Map<String, dynamic> map, {
    String? email,
  }) {
    return UserProfile(
      id: map['id'] as String,
      fullName: (map['full_name'] as String?) ?? '',
      phone: map['phone'] as String?,
      language: (map['language'] as String?) ?? 'km',
      hasPin: (map['has_pin'] as bool?) ?? false,
      createdAt: DateTime.parse(map['created_at'] as String),
      email: email,
    );
  }

  final String id;
  final String fullName;
  final String? phone;
  final String language;
  final bool hasPin;
  final DateTime createdAt;
  final String? email;

  UserProfile copyWith({
    String? fullName,
    String? phone,
    String? language,
    bool? hasPin,
    String? email,
  }) {
    return UserProfile(
      id: id,
      fullName: fullName ?? this.fullName,
      phone: phone ?? this.phone,
      language: language ?? this.language,
      hasPin: hasPin ?? this.hasPin,
      createdAt: createdAt,
      email: email ?? this.email,
    );
  }
}
