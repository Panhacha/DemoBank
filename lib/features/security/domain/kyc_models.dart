// lib/features/security/domain/kyc_models.dart
import '../../../../core/utils/money.dart';

enum KycLevel {
  none(0, 'Level 0 (មិនទាន់ផ្ទៀងផ្ទាត់)', 'Level 0 (Unverified)'),
  basic(1, 'Level 1 (មូលដ្ឋាន)', 'Level 1 (Basic)'),
  full(2, 'Level 2 (កម្រិតខ្ពស់)', 'Level 2 (Full)');

  final int value;
  final String labelKm;
  final String labelEn;

  const KycLevel(this.value, this.labelKm, this.labelEn);

  static KycLevel fromInt(int val) {
    switch (val) {
      case 2:
        return KycLevel.full;
      case 1:
        return KycLevel.basic;
      default:
        return KycLevel.none;
    }
  }
}

enum KycStatus {
  notStarted('not_started', 'មិនទាន់ចាប់ផ្ដើម', 'Not Started'),
  inProgress('in_progress', 'កំពុងដំណើរការ', 'In Progress'),
  pendingReview('pending_review', 'រង់ចាំការត្រួតពិនិត្យ', 'Pending Review'),
  verified('verified', 'បានផ្ទៀងផ្ទាត់ជោគជ័យ', 'Verified'),
  rejected('rejected', 'ត្រូវបានបដិសេធ', 'Rejected'),
  expired('expired', 'ផុតសុពលភាព', 'Expired');

  final String code;
  final String labelKm;
  final String labelEn;

  const KycStatus(this.code, this.labelKm, this.labelEn);

  static KycStatus fromCode(String? code) {
    switch (code) {
      case 'in_progress':
        return KycStatus.inProgress;
      case 'pending_review':
        return KycStatus.pendingReview;
      case 'verified':
        return KycStatus.verified;
      case 'rejected':
        return KycStatus.rejected;
      case 'expired':
        return KycStatus.expired;
      default:
        return KycStatus.notStarted;
    }
  }
}

enum KycDocumentType {
  nationalId('national_id', 'អត្តសញ្ញាណប័ណ្ណសញ្ជាតិខ្មែរ', 'Cambodian National ID'),
  passport('passport', 'លិខិតឆ្លងដែន', 'Passport'),
  driverLicense('driver_license', 'ប័ណ្ណបើកបរ', "Driver's License");

  final String code;
  final String labelKm;
  final String labelEn;

  const KycDocumentType(this.code, this.labelKm, this.labelEn);

  static KycDocumentType fromCode(String? code) {
    switch (code) {
      case 'passport':
        return KycDocumentType.passport;
      case 'driver_license':
        return KycDocumentType.driverLicense;
      default:
        return KycDocumentType.nationalId;
    }
  }
}

class KycLimits {
  final KycLevel level;
  final KycStatus status;
  final int dailyLimitUsdMinor;
  final int perTxLimitUsdMinor;
  final int dailyLimitKhrMinor;
  final int perTxLimitKhrMinor;
  final int spentTodayUsdMinor;
  final int spentTodayKhrMinor;
  final int remainingTodayUsdMinor;
  final int remainingTodayKhrMinor;
  final bool allowVirtualCard;
  final bool allowPhysicalCard;
  final bool allowInternational;

  const KycLimits({
    required this.level,
    required this.status,
    required this.dailyLimitUsdMinor,
    required this.perTxLimitUsdMinor,
    required this.dailyLimitKhrMinor,
    required this.perTxLimitKhrMinor,
    required this.spentTodayUsdMinor,
    required this.spentTodayKhrMinor,
    required this.remainingTodayUsdMinor,
    required this.remainingTodayKhrMinor,
    required this.allowVirtualCard,
    required this.allowPhysicalCard,
    required this.allowInternational,
  });

  Money get dailyLimitUsd => Money.fromMinorUnits(BigInt.from(dailyLimitUsdMinor), CurrencyCode.usd);
  Money get perTxLimitUsd => Money.fromMinorUnits(BigInt.from(perTxLimitUsdMinor), CurrencyCode.usd);
  Money get dailyLimitKhr => Money.fromMinorUnits(BigInt.from(dailyLimitKhrMinor), CurrencyCode.khr);
  Money get perTxLimitKhr => Money.fromMinorUnits(BigInt.from(perTxLimitKhrMinor), CurrencyCode.khr);

  Money get spentTodayUsd => Money.fromMinorUnits(BigInt.from(spentTodayUsdMinor), CurrencyCode.usd);
  Money get remainingTodayUsd => Money.fromMinorUnits(BigInt.from(remainingTodayUsdMinor), CurrencyCode.usd);
  Money get spentTodayKhr => Money.fromMinorUnits(BigInt.from(spentTodayKhrMinor), CurrencyCode.khr);
  Money get remainingTodayKhr => Money.fromMinorUnits(BigInt.from(remainingTodayKhrMinor), CurrencyCode.khr);

  double get usdUsagePercent {
    if (dailyLimitUsdMinor <= 0) return 0.0;
    final pct = spentTodayUsdMinor / dailyLimitUsdMinor;
    return pct > 1.0 ? 1.0 : pct;
  }

  factory KycLimits.fromMap(Map<String, dynamic> map) {
    return KycLimits(
      level: KycLevel.fromInt((map['level'] as num?)?.toInt() ?? 0),
      status: KycStatus.fromCode(map['status'] as String?),
      dailyLimitUsdMinor: (map['daily_limit_usd_minor'] as num?)?.toInt() ?? 10000,
      perTxLimitUsdMinor: (map['per_tx_limit_usd_minor'] as num?)?.toInt() ?? 5000,
      dailyLimitKhrMinor: (map['daily_limit_khr_minor'] as num?)?.toInt() ?? 400000,
      perTxLimitKhrMinor: (map['per_tx_limit_khr_minor'] as num?)?.toInt() ?? 200000,
      spentTodayUsdMinor: (map['spent_today_usd_minor'] as num?)?.toInt() ?? 0,
      spentTodayKhrMinor: (map['spent_today_khr_minor'] as num?)?.toInt() ?? 0,
      remainingTodayUsdMinor: (map['remaining_today_usd_minor'] as num?)?.toInt() ?? 10000,
      remainingTodayKhrMinor: (map['remaining_today_khr_minor'] as num?)?.toInt() ?? 400000,
      allowVirtualCard: map['allow_virtual_card'] as bool? ?? false,
      allowPhysicalCard: map['allow_physical_card'] as bool? ?? false,
      allowInternational: map['allow_international'] as bool? ?? false,
    );
  }

  factory KycLimits.defaultLevel0() {
    return const KycLimits(
      level: KycLevel.none,
      status: KycStatus.notStarted,
      dailyLimitUsdMinor: 10000,     // $100.00
      perTxLimitUsdMinor: 5000,      // $50.00
      dailyLimitKhrMinor: 400000,    // 400,000 KHR
      perTxLimitKhrMinor: 200000,    // 200,000 KHR
      spentTodayUsdMinor: 0,
      spentTodayKhrMinor: 0,
      remainingTodayUsdMinor: 10000,
      remainingTodayKhrMinor: 400000,
      allowVirtualCard: false,
      allowPhysicalCard: false,
      allowInternational: false,
    );
  }
}

class KycProfile {
  final String userId;
  final KycLevel level;
  final KycStatus status;
  final KycDocumentType documentType;
  final String? fullNameKm;
  final String? fullNameEn;
  final DateTime? dateOfBirth;
  final String? idNumber;
  final DateTime? idExpiryDate;
  final String nationality;
  final String? address;
  final String? occupation;
  final String? sourceOfFunds;
  final double livenessScore;
  final bool pepScreeningFlag;
  final String? rejectionReason;
  final DateTime? submittedAt;
  final DateTime? reviewedAt;

  const KycProfile({
    required this.userId,
    required this.level,
    required this.status,
    required this.documentType,
    this.fullNameKm,
    this.fullNameEn,
    this.dateOfBirth,
    this.idNumber,
    this.idExpiryDate,
    this.nationality = 'Cambodian',
    this.address,
    this.occupation,
    this.sourceOfFunds,
    this.livenessScore = 0.0,
    this.pepScreeningFlag = false,
    this.rejectionReason,
    this.submittedAt,
    this.reviewedAt,
  });

  factory KycProfile.fromMap(Map<String, dynamic> map) {
    return KycProfile(
      userId: map['user_id'] as String? ?? '',
      level: KycLevel.fromInt((map['level'] as num?)?.toInt() ?? 0),
      status: KycStatus.fromCode(map['status'] as String?),
      documentType: KycDocumentType.fromCode(map['document_type'] as String?),
      fullNameKm: map['full_name_km'] as String?,
      fullNameEn: map['full_name_en'] as String?,
      dateOfBirth: map['date_of_birth'] != null ? DateTime.tryParse(map['date_of_birth'] as String) : null,
      idNumber: map['id_number'] as String?,
      idExpiryDate: map['id_expiry_date'] != null ? DateTime.tryParse(map['id_expiry_date'] as String) : null,
      nationality: map['nationality'] as String? ?? 'Cambodian',
      address: map['address'] as String?,
      occupation: map['occupation'] as String?,
      sourceOfFunds: map['source_of_funds'] as String?,
      livenessScore: (map['liveness_score'] as num?)?.toDouble() ?? 0.0,
      pepScreeningFlag: map['pep_screening_flag'] as bool? ?? false,
      rejectionReason: map['rejection_reason'] as String?,
      submittedAt: map['submitted_at'] != null ? DateTime.tryParse(map['submitted_at'] as String) : null,
      reviewedAt: map['reviewed_at'] != null ? DateTime.tryParse(map['reviewed_at'] as String) : null,
    );
  }
}

class IdOcrResult {
  final String fullNameEn;
  final String fullNameKm;
  final String idNumber;
  final DateTime dateOfBirth;
  final DateTime expiryDate;
  final String nationality;
  final double confidence;

  const IdOcrResult({
    required this.fullNameEn,
    required this.fullNameKm,
    required this.idNumber,
    required this.dateOfBirth,
    required this.expiryDate,
    required this.nationality,
    required this.confidence,
  });
}

class FaceMatchResult {
  final bool isLive;
  final double livenessScore;
  final double matchScore;
  final String message;

  const FaceMatchResult({
    required this.isLive,
    required this.livenessScore,
    required this.matchScore,
    required this.message,
  });
}

class ScreeningResult {
  final bool isFlagged;
  final String riskRating;
  final String matchedListName;
  final String summary;

  const ScreeningResult({
    required this.isFlagged,
    required this.riskRating,
    this.matchedListName = '',
    required this.summary,
  });
}
