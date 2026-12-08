import 'package:demo_bank_app/features/profile/domain/profile_formatters.dart';

enum ProfileGender {
  male,
  female,
  other,
  preferNotToSay;

  static ProfileGender fromString(String? val) {
    if (val == null) return ProfileGender.preferNotToSay;
    switch (val.toLowerCase().trim()) {
      case 'male':
        return ProfileGender.male;
      case 'female':
        return ProfileGender.female;
      case 'other':
        return ProfileGender.other;
      default:
        return ProfileGender.preferNotToSay;
    }
  }

  String get code {
    switch (this) {
      case ProfileGender.male:
        return 'male';
      case ProfileGender.female:
        return 'female';
      case ProfileGender.other:
        return 'other';
      case ProfileGender.preferNotToSay:
        return 'prefer_not_to_say';
    }
  }

  String label(bool isKhmer) {
    switch (this) {
      case ProfileGender.male:
        return isKhmer ? 'ប្រុស' : 'Male';
      case ProfileGender.female:
        return isKhmer ? 'ស្រី' : 'Female';
      case ProfileGender.other:
        return isKhmer ? 'ផ្សេងទៀត' : 'Other';
      case ProfileGender.preferNotToSay:
        return isKhmer ? 'មិនបញ្ជាក់' : 'Prefer not to say';
    }
  }
}

class CustomerProfile {
  final String userId;
  final String customerId;
  final String? fullNameKm;
  final String? fullNameEn;
  final String displayName;
  final String email;
  final DateTime? emailVerifiedAt;
  final String? phoneE164;
  final DateTime? phoneVerifiedAt;
  final DateTime? dateOfBirth;
  final ProfileGender gender;
  final String nationality;
  final String? addressLine;
  final String? sangkatCommune;
  final String? khanDistrict;
  final String? province;
  final String country;
  final String? postalCode;
  final String? avatarPath;
  final String? avatarUrl;
  final bool identityLocked;
  final int kycLevel;
  final String kycStatus;
  final DateTime createdAt;
  final DateTime updatedAt;

  const CustomerProfile({
    required this.userId,
    required this.customerId,
    this.fullNameKm,
    this.fullNameEn,
    required this.displayName,
    required this.email,
    this.emailVerifiedAt,
    this.phoneE164,
    this.phoneVerifiedAt,
    this.dateOfBirth,
    this.gender = ProfileGender.preferNotToSay,
    this.nationality = 'KHM',
    this.addressLine,
    this.sangkatCommune,
    this.khanDistrict,
    this.province,
    this.country = 'Cambodia',
    this.postalCode,
    this.avatarPath,
    this.avatarUrl,
    this.identityLocked = false,
    this.kycLevel = 0,
    this.kycStatus = 'unverified',
    required this.createdAt,
    required this.updatedAt,
  });

  factory CustomerProfile.fromJson(Map<String, dynamic> json) {
    return CustomerProfile(
      userId: json['user_id'] as String? ?? '',
      customerId: json['customer_id'] as String? ?? 'CUST-00000000',
      fullNameKm: json['full_name_km'] as String?,
      fullNameEn: json['full_name_en'] as String?,
      displayName: json['display_name'] as String? ?? 'User',
      email: json['email'] as String? ?? '',
      emailVerifiedAt: json['email_verified_at'] != null
          ? DateTime.tryParse(json['email_verified_at'].toString())
          : null,
      phoneE164: json['phone_e164'] as String?,
      phoneVerifiedAt: json['phone_verified_at'] != null
          ? DateTime.tryParse(json['phone_verified_at'].toString())
          : null,
      dateOfBirth: json['date_of_birth'] != null
          ? DateTime.tryParse(json['date_of_birth'].toString())
          : null,
      gender: ProfileGender.fromString(json['gender'] as String?),
      nationality: json['nationality'] as String? ?? 'KHM',
      addressLine: json['address_line'] as String?,
      sangkatCommune: json['sangkat_commune'] as String?,
      khanDistrict: json['khan_district'] as String?,
      province: json['province'] as String?,
      country: json['country'] as String? ?? 'Cambodia',
      postalCode: json['postal_code'] as String?,
      avatarPath: json['avatar_path'] as String?,
      avatarUrl: json['avatar_signed_url'] as String? ?? json['avatar_url'] as String?,
      identityLocked: json['identity_locked'] as bool? ?? false,
      kycLevel: json['kyc_level'] as int? ?? 0,
      kycStatus: json['kyc_status'] as String? ?? 'unverified',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'user_id': userId,
        'customer_id': customerId,
        'full_name_km': fullNameKm,
        'full_name_en': fullNameEn,
        'display_name': displayName,
        'email': email,
        'email_verified_at': emailVerifiedAt?.toIso8601String(),
        'phone_e164': phoneE164,
        'phone_verified_at': phoneVerifiedAt?.toIso8601String(),
        'date_of_birth': dateOfBirth?.toIso8601String(),
        'gender': gender.code,
        'nationality': nationality,
        'address_line': addressLine,
        'sangkat_commune': sangkatCommune,
        'khan_district': khanDistrict,
        'province': province,
        'country': country,
        'postal_code': postalCode,
        'avatar_path': avatarPath,
        'avatar_url': avatarUrl,
        'identity_locked': identityLocked,
        'kyc_level': kycLevel,
        'kyc_status': kycStatus,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  String get maskedEmail => ProfileFormatters.maskEmail(email);
  String get maskedPhone => phoneE164 != null
      ? ProfileFormatters.maskPhone(phoneE164!)
      : '---';

  String get primaryName {
    if (displayName.isNotEmpty && displayName != 'User') return displayName;
    if (fullNameEn != null && fullNameEn!.isNotEmpty) return fullNameEn!;
    if (fullNameKm != null && fullNameKm!.isNotEmpty) return fullNameKm!;
    return email.split('@').first;
  }

  String get fullAddressString {
    final parts = <String>[];
    if (addressLine != null && addressLine!.isNotEmpty) parts.add(addressLine!);
    if (sangkatCommune != null && sangkatCommune!.isNotEmpty) parts.add(sangkatCommune!);
    if (khanDistrict != null && khanDistrict!.isNotEmpty) parts.add(khanDistrict!);
    if (province != null && province!.isNotEmpty) parts.add(province!);
    if (country.isNotEmpty) parts.add(country);
    return parts.isEmpty ? '---' : parts.join(', ');
  }

  /// Profile completeness score (0 to 100%)
  int get completenessPercent {
    int score = 0;
    // 1. Email (required) + 15
    if (email.isNotEmpty) score += 15;
    // 2. Email verified + 10
    if (emailVerifiedAt != null) score += 10;
    // 3. Phone + 15
    if (phoneE164 != null && phoneE164!.isNotEmpty) score += 15;
    // 4. Phone verified + 10
    if (phoneVerifiedAt != null) score += 10;
    // 5. Full name (En or Km) + 15
    if ((fullNameEn != null && fullNameEn!.isNotEmpty) ||
        (fullNameKm != null && fullNameKm!.isNotEmpty)) {
      score += 15;
    }
    // 6. Date of birth + 10
    if (dateOfBirth != null) score += 10;
    // 7. Address details + 10
    if (province != null && province!.isNotEmpty) score += 10;
    // 8. Profile avatar + 15
    if (avatarPath != null && avatarPath!.isNotEmpty) score += 15;

    return score.clamp(0, 100);
  }

  /// Checklist of incomplete items for the profile ring UI
  List<CompletenessItem> get completenessChecklist {
    return [
      CompletenessItem(
        id: 'avatar',
        titleKm: 'រូបថតប្រវត្តិរូប',
        titleEn: 'Profile picture',
        isCompleted: avatarPath != null && avatarPath!.isNotEmpty,
        weight: 15,
      ),
      CompletenessItem(
        id: 'name',
        titleKm: 'ឈ្មោះផ្លូវការ',
        titleEn: 'Legal full name',
        isCompleted: (fullNameEn != null && fullNameEn!.isNotEmpty) ||
            (fullNameKm != null && fullNameKm!.isNotEmpty),
        weight: 15,
      ),
      CompletenessItem(
        id: 'phone',
        titleKm: 'លេខទូរស័ព្ទមានសុពលភាព',
        titleEn: 'Verified phone number',
        isCompleted: phoneVerifiedAt != null ||
            (phoneE164 != null && phoneE164!.isNotEmpty),
        weight: 25,
      ),
      CompletenessItem(
        id: 'email',
        titleKm: 'ផ្ទៀងផ្ទាត់អ៊ីមែល',
        titleEn: 'Verified email',
        isCompleted: emailVerifiedAt != null,
        weight: 10,
      ),
      CompletenessItem(
        id: 'dob',
        titleKm: 'ថ្ងៃខែឆ្នាំកំណើត (១៨+ ឆ្នាំ)',
        titleEn: 'Date of birth (18+)',
        isCompleted: dateOfBirth != null,
        weight: 10,
      ),
      CompletenessItem(
        id: 'address',
        titleKm: 'អាសយដ្ឋានបច្ចុប្បន្ន',
        titleEn: 'Residential address',
        isCompleted: province != null && province!.isNotEmpty,
        weight: 10,
      ),
      CompletenessItem(
        id: 'kyc',
        titleKm: 'ផ្ទៀងផ្ទាត់អត្តសញ្ញាណ (KYC)',
        titleEn: 'Identity verification (KYC)',
        isCompleted: kycStatus == 'verified',
        weight: 15,
      ),
    ];
  }
}

class CompletenessItem {
  final String id;
  final String titleKm;
  final String titleEn;
  final bool isCompleted;
  final int weight;

  const CompletenessItem({
    required this.id,
    required this.titleKm,
    required this.titleEn,
    required this.isCompleted,
    required this.weight,
  });

  String title(bool isKhmer) => isKhmer ? titleKm : titleEn;
}

