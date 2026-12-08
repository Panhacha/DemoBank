// lib/features/security/domain/kyc_gateways.dart
import 'dart:typed_data';
import 'kyc_models.dart';

/// Abstract OCR Gateway to extract text and details from ID documents.
/// In production, this would be an external engine like Google Cloud Vision / HyperVerge / Onfido.
abstract class IdOcrGateway {
  Future<IdOcrResult> extractDocumentData({
    required Uint8List imageBytes,
    required KycDocumentType documentType,
  });
}

/// Abstract Face Match & Liveness Gateway.
/// Verifies user presence (blink, smile, head turn) and compares selfie against ID photo.
abstract class FaceMatchGateway {
  Future<FaceMatchResult> verifyLivenessAndMatch({
    required Uint8List selfieBytes,
    Uint8List? documentImageBytes,
    required List<String> completedGestures,
  });
}

/// Abstract Sanctions / PEP / Watchlist Screening Gateway.
/// Checks user against prohibited lists (AML/CFT screening).
abstract class ScreeningGateway {
  Future<ScreeningResult> screenPerson({
    required String fullName,
    required String idNumber,
    required DateTime dob,
    required String nationality,
  });
}

/// Repository for KYC profile, documents, limits, and submission.
abstract class KycRepository {
  Future<KycLimits> getKycLimits({String? userId});

  Future<KycProfile?> getKycProfile({String? userId});

  Future<String> uploadKycDocument({
    required Uint8List imageBytes,
    required String documentType,
    required String filename,
  });

  Future<Map<String, dynamic>> submitKyc({
    required int targetLevel,
    required KycDocumentType documentType,
    required String fullNameKm,
    required String fullNameEn,
    required DateTime dateOfBirth,
    required String idNumber,
    required DateTime idExpiryDate,
    String nationality = 'Cambodian',
    String? address,
    String? occupation,
    String? sourceOfFunds,
    double livenessScore = 0.95,
    bool pepFlag = false,
    List<Map<String, dynamic>> documents = const [],
  });

  Future<Map<String, dynamic>> reviewKyc({
    required String targetUserId,
    required String decision, // 'approve' or 'reject'
    int approvedLevel = 1,
    String? reason,
  });
}

