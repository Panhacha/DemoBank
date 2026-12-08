// lib/features/security/data/mock_kyc_gateways.dart
import 'dart:math';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import '../domain/kyc_gateways.dart';
import '../domain/kyc_models.dart';

// ==============================================================================
// MOCK IMPLEMENTATIONS (Behind abstract interfaces for learning/demo app)
// ==============================================================================

/// MOCK implementation of IdOcrGateway.
/// Simulates optical character recognition (OCR) extracting details from a Cambodian National ID or Passport.
class MockIdOcrGateway implements IdOcrGateway {
  final Random _rnd = Random();

  @override
  Future<IdOcrResult> extractDocumentData({
    required Uint8List imageBytes,
    required KycDocumentType documentType,
  }) async {
    // Simulate OCR processing latency
    await Future.delayed(const Duration(milliseconds: 900));

    // Generate realistic Cambodian mock identity data
    final suffix = (_rnd.nextInt(899999) + 100000).toString();
    final year = 1990 + _rnd.nextInt(15);
    final month = 1 + _rnd.nextInt(12);
    final day = 1 + _rnd.nextInt(28);

    if (documentType == KycDocumentType.passport) {
      return IdOcrResult(
        fullNameEn: 'SOKHA CHAN',
        fullNameKm: 'ចាន់ សុខា',
        idNumber: 'N$suffix',
        dateOfBirth: DateTime(year, month, day),
        expiryDate: DateTime(DateTime.now().year + 5, month, day),
        nationality: 'Cambodian',
        confidence: 0.98,
      );
    } else if (documentType == KycDocumentType.driverLicense) {
      return IdOcrResult(
        fullNameEn: 'SOKHA CHAN',
        fullNameKm: 'ចាន់ សុខា',
        idNumber: 'DL-$suffix',
        dateOfBirth: DateTime(year, month, day),
        expiryDate: DateTime(DateTime.now().year + 3, month, day),
        nationality: 'Cambodian',
        confidence: 0.96,
      );
    }

    // Default: Cambodian National ID (9 digits)
    return IdOcrResult(
      fullNameEn: 'SOKHA CHAN',
      fullNameKm: 'ចាន់ សុខា',
      idNumber: '010$suffix',
      dateOfBirth: DateTime(year, month, day),
      expiryDate: DateTime(DateTime.now().year + 10, month, day),
      nationality: 'Cambodian',
      confidence: 0.97,
    );
  }
}

/// MOCK implementation of FaceMatchGateway.
/// Simulates 3D liveness detection (blink, head turn, smile) and face comparison.
class MockFaceMatchGateway implements FaceMatchGateway {
  @override
  Future<FaceMatchResult> verifyLivenessAndMatch({
    required Uint8List selfieBytes,
    Uint8List? documentImageBytes,
    required List<String> completedGestures,
  }) async {
    // Simulate biometric matching latency
    await Future.delayed(const Duration(milliseconds: 800));

    // Ensure gestures were completed (at least 2 gestures e.g. blink, smile)
    final hasEnoughGestures = completedGestures.length >= 2;
    final livenessScore = hasEnoughGestures ? 0.96 : 0.65;
    final matchScore = 0.94;

    return FaceMatchResult(
      isLive: hasEnoughGestures,
      livenessScore: livenessScore,
      matchScore: matchScore,
      message: hasEnoughGestures
          ? 'Liveness confirmed and selfie matches document photo'
          : 'Incomplete liveness gestures detected',
    );
  }
}

/// MOCK implementation of ScreeningGateway.
/// Simulates AML/CFT Watchlist & PEP (Politically Exposed Persons) screening.
class MockScreeningGateway implements ScreeningGateway {
  // Prohibited/Sanctioned names mock test list
  static const List<String> _mockSanctionsBlacklist = [
    'BLOCKED TERRORIST',
    'SANCTIONED ENTITY',
    'CRIMINAL FRAUDSTER',
  ];

  @override
  Future<ScreeningResult> screenPerson({
    required String fullName,
    required String idNumber,
    required DateTime dob,
    required String nationality,
  }) async {
    // Simulate screening check latency
    await Future.delayed(const Duration(milliseconds: 400));

    final normalized = fullName.trim().toUpperCase();
    for (final blacklisted in _mockSanctionsBlacklist) {
      if (normalized.contains(blacklisted)) {
        return ScreeningResult(
          isFlagged: true,
          riskRating: 'high',
          matchedListName: 'OFAC / UN Sanctions List (Simulated)',
          summary: 'Person matched mock high-risk sanctions watchlist.',
        );
      }
    }

    return const ScreeningResult(
      isFlagged: false,
      riskRating: 'low',
      summary: 'Clean screening against PEP and sanctions databases.',
    );
  }
}

/// Helper service for client-side image compression (<1MB JPEG constraint)
class ImageCompressionService {
  /// Compresses the image bytes to JPEG under [maxSizeBytes] (default: 1,000,000 bytes = ~1MB).
  static Future<Uint8List> compressImage(
    Uint8List rawBytes, {
    int maxSizeBytes = 1000000,
    int maxDimension = 1920,
  }) async {
    try {
      final image = img.decodeImage(rawBytes);
      if (image == null) return rawBytes;

      // Downscale if width or height exceeds maxDimension
      img.Image processed = image;
      if (image.width > maxDimension || image.height > maxDimension) {
        if (image.width > image.height) {
          processed = img.copyResize(image, width: maxDimension);
        } else {
          processed = img.copyResize(image, height: maxDimension);
        }
      }

      // Progressively compress quality if needed
      int quality = 85;
      List<int> compressed = img.encodeJpg(processed, quality: quality);

      while (compressed.length > maxSizeBytes && quality > 40) {
        quality -= 15;
        compressed = img.encodeJpg(processed, quality: quality);
      }

      return Uint8List.fromList(compressed);
    } catch (_) {
      // Fallback to original bytes if image decoding fails in test mocks
      return rawBytes;
    }
  }
}

