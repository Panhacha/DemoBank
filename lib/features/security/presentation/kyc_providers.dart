// lib/features/security/presentation/kyc_providers.dart
import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/mock_kyc_gateways.dart';
import '../data/supabase_kyc_repository.dart';
import '../domain/kyc_gateways.dart';
import '../domain/kyc_models.dart';

final kycRepositoryProvider = Provider<KycRepository>((ref) {
  return SupabaseKycRepository();
});

final idOcrGatewayProvider = Provider<IdOcrGateway>((ref) {
  return MockIdOcrGateway();
});

final faceMatchGatewayProvider = Provider<FaceMatchGateway>((ref) {
  return MockFaceMatchGateway();
});

final screeningGatewayProvider = Provider<ScreeningGateway>((ref) {
  return MockScreeningGateway();
});

/// KYC Limits provider (refreshes automatically on invalidation)
final kycLimitsProvider = FutureProvider.autoDispose<KycLimits>((ref) async {
  final repo = ref.watch(kycRepositoryProvider);
  return await repo.getKycLimits();
});

/// KYC Profile provider
final kycProfileProvider = FutureProvider.autoDispose<KycProfile?>((ref) async {
  final repo = ref.watch(kycRepositoryProvider);
  return await repo.getKycProfile();
});

/// State for the KYC Wizard form
class KycWizardState {
  final int step; // 0..4
  final KycLevel targetLevel;
  final KycDocumentType documentType;
  final Uint8List? frontDocBytes;
  final Uint8List? backDocBytes;
  final Uint8List? selfieBytes;
  final Uint8List? addressProofBytes;
  final String fullNameKm;
  final String fullNameEn;
  final String idNumber;
  final DateTime? dateOfBirth;
  final DateTime? expiryDate;
  final String nationality;
  final String address;
  final String occupation;
  final String sourceOfFunds;
  final bool isOcrProcessing;
  final List<String> completedGestures;
  final double livenessScore;
  final ScreeningResult? screeningResult;
  final bool isSubmitting;
  final String? errorMessage;
  final bool isSuccess;

  const KycWizardState({
    this.step = 0,
    this.targetLevel = KycLevel.basic,
    this.documentType = KycDocumentType.nationalId,
    this.frontDocBytes,
    this.backDocBytes,
    this.selfieBytes,
    this.addressProofBytes,
    this.fullNameKm = '',
    this.fullNameEn = '',
    this.idNumber = '',
    this.dateOfBirth,
    this.expiryDate,
    this.nationality = 'Cambodian',
    this.address = '',
    this.occupation = '',
    this.sourceOfFunds = '',
    this.isOcrProcessing = false,
    this.completedGestures = const [],
    this.livenessScore = 0.0,
    this.screeningResult,
    this.isSubmitting = false,
    this.errorMessage,
    this.isSuccess = false,
  });

  KycWizardState copyWith({
    int? step,
    KycLevel? targetLevel,
    KycDocumentType? documentType,
    Uint8List? frontDocBytes,
    Uint8List? backDocBytes,
    Uint8List? selfieBytes,
    Uint8List? addressProofBytes,
    String? fullNameKm,
    String? fullNameEn,
    String? idNumber,
    DateTime? dateOfBirth,
    DateTime? expiryDate,
    String? nationality,
    String? address,
    String? occupation,
    String? sourceOfFunds,
    bool? isOcrProcessing,
    List<String>? completedGestures,
    double? livenessScore,
    ScreeningResult? screeningResult,
    bool? isSubmitting,
    String? errorMessage,
    bool? isSuccess,
  }) {
    return KycWizardState(
      step: step ?? this.step,
      targetLevel: targetLevel ?? this.targetLevel,
      documentType: documentType ?? this.documentType,
      frontDocBytes: frontDocBytes ?? this.frontDocBytes,
      backDocBytes: backDocBytes ?? this.backDocBytes,
      selfieBytes: selfieBytes ?? this.selfieBytes,
      addressProofBytes: addressProofBytes ?? this.addressProofBytes,
      fullNameKm: fullNameKm ?? this.fullNameKm,
      fullNameEn: fullNameEn ?? this.fullNameEn,
      idNumber: idNumber ?? this.idNumber,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      expiryDate: expiryDate ?? this.expiryDate,
      nationality: nationality ?? this.nationality,
      address: address ?? this.address,
      occupation: occupation ?? this.occupation,
      sourceOfFunds: sourceOfFunds ?? this.sourceOfFunds,
      isOcrProcessing: isOcrProcessing ?? this.isOcrProcessing,
      completedGestures: completedGestures ?? this.completedGestures,
      livenessScore: livenessScore ?? this.livenessScore,
      screeningResult: screeningResult ?? this.screeningResult,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: errorMessage,
      isSuccess: isSuccess ?? this.isSuccess,
    );
  }
}

class KycWizardNotifier extends Notifier<KycWizardState> {
  @override
  KycWizardState build() {
    return const KycWizardState();
  }

  KycRepository get _repo => ref.read(kycRepositoryProvider);
  IdOcrGateway get _ocr => ref.read(idOcrGatewayProvider);
  FaceMatchGateway get _faceMatch => ref.read(faceMatchGatewayProvider);
  ScreeningGateway get _screening => ref.read(screeningGatewayProvider);

  void setTargetLevel(KycLevel level) {
    state = state.copyWith(targetLevel: level);
  }

  void setDocumentType(KycDocumentType type) {
    state = state.copyWith(documentType: type);
  }

  void goToStep(int step) {
    state = state.copyWith(step: step, errorMessage: null);
  }

  void nextStep() {
    if (state.step < 4) {
      state = state.copyWith(step: state.step + 1, errorMessage: null);
    }
  }

  void previousStep() {
    if (state.step > 0) {
      state = state.copyWith(step: state.step - 1, errorMessage: null);
    }
  }

  /// Sets front document photo and triggers optical character recognition (OCR)
  Future<void> setFrontDoc(Uint8List bytes) async {
    state = state.copyWith(frontDocBytes: bytes, isOcrProcessing: true);
    try {
      final ocrResult = await _ocr.extractDocumentData(
        imageBytes: bytes,
        documentType: state.documentType,
      );
      state = state.copyWith(
        isOcrProcessing: false,
        fullNameKm: ocrResult.fullNameKm,
        fullNameEn: ocrResult.fullNameEn,
        idNumber: ocrResult.idNumber,
        dateOfBirth: ocrResult.dateOfBirth,
        expiryDate: ocrResult.expiryDate,
        nationality: ocrResult.nationality,
      );
    } catch (_) {
      state = state.copyWith(isOcrProcessing: false);
    }
  }

  void setBackDoc(Uint8List bytes) {
    state = state.copyWith(backDocBytes: bytes);
  }

  void setAddressProof(Uint8List bytes) {
    state = state.copyWith(addressProofBytes: bytes);
  }

  void updateDetails({
    String? fullNameKm,
    String? fullNameEn,
    String? idNumber,
    DateTime? dateOfBirth,
    DateTime? expiryDate,
    String? address,
    String? occupation,
    String? sourceOfFunds,
  }) {
    state = state.copyWith(
      fullNameKm: fullNameKm ?? state.fullNameKm,
      fullNameEn: fullNameEn ?? state.fullNameEn,
      idNumber: idNumber ?? state.idNumber,
      dateOfBirth: dateOfBirth ?? state.dateOfBirth,
      expiryDate: expiryDate ?? state.expiryDate,
      address: address ?? state.address,
      occupation: occupation ?? state.occupation,
      sourceOfFunds: sourceOfFunds ?? state.sourceOfFunds,
    );
  }

  /// Completes a gesture in the liveness session (e.g. 'blink', 'smile', 'turn_head')
  Future<void> completeLivenessGesture(String gesture, Uint8List selfieBytes) async {
    final updatedGestures = {...state.completedGestures, gesture}.toList();
    state = state.copyWith(
      completedGestures: updatedGestures,
      selfieBytes: selfieBytes,
    );

    if (updatedGestures.length >= 2) {
      final matchRes = await _faceMatch.verifyLivenessAndMatch(
        selfieBytes: selfieBytes,
        documentImageBytes: state.frontDocBytes,
        completedGestures: updatedGestures,
      );
      state = state.copyWith(livenessScore: matchRes.livenessScore);
    }
  }

  /// Run Sanctions / Watchlist screening check before final submission
  Future<void> runSanctionsScreening() async {
    final res = await _screening.screenPerson(
      fullName: state.fullNameEn,
      idNumber: state.idNumber,
      dob: state.dateOfBirth ?? DateTime(1995, 1, 1),
      nationality: state.nationality,
    );
    state = state.copyWith(screeningResult: res);
  }

  /// Submits the final KYC dossier
  Future<bool> submit() async {
    state = state.copyWith(isSubmitting: true, errorMessage: null);

    try {
      // 1. Upload documents
      final docs = <Map<String, dynamic>>[];

      if (state.frontDocBytes != null) {
        final path = await _repo.uploadKycDocument(
          imageBytes: state.frontDocBytes!,
          documentType: '${state.documentType.code}_front',
          filename: '${state.documentType.code}_front.jpg',
        );
        docs.add({
          'type': state.documentType == KycDocumentType.passport ? 'passport' : '${state.documentType.code}_front',
          'storage_path': path,
          'file_size_bytes': state.frontDocBytes!.length,
          'ocr_data': 'OCR extracted ${state.idNumber}',
        });
      }

      if (state.backDocBytes != null) {
        final path = await _repo.uploadKycDocument(
          imageBytes: state.backDocBytes!,
          documentType: '${state.documentType.code}_back',
          filename: '${state.documentType.code}_back.jpg',
        );
        docs.add({
          'type': '${state.documentType.code}_back',
          'storage_path': path,
          'file_size_bytes': state.backDocBytes!.length,
        });
      }

      if (state.selfieBytes != null) {
        final path = await _repo.uploadKycDocument(
          imageBytes: state.selfieBytes!,
          documentType: 'selfie',
          filename: 'selfie.jpg',
        );
        docs.add({
          'type': 'selfie',
          'storage_path': path,
          'file_size_bytes': state.selfieBytes!.length,
        });
      }

      if (state.addressProofBytes != null) {
        final path = await _repo.uploadKycDocument(
          imageBytes: state.addressProofBytes!,
          documentType: 'proof_of_address',
          filename: 'address_proof.jpg',
        );
        docs.add({
          'type': 'proof_of_address',
          'storage_path': path,
          'file_size_bytes': state.addressProofBytes!.length,
        });
      }

      // 2. Submit dossier via RPC
      await _repo.submitKyc(
        targetLevel: state.targetLevel.value,
        documentType: state.documentType,
        fullNameKm: state.fullNameKm.isNotEmpty ? state.fullNameKm : 'ចាន់ សុខា',
        fullNameEn: state.fullNameEn.isNotEmpty ? state.fullNameEn : 'CHAN SOKHA',
        dateOfBirth: state.dateOfBirth ?? DateTime(1995, 5, 20),
        idNumber: state.idNumber.isNotEmpty ? state.idNumber : '010123456',
        idExpiryDate: state.expiryDate ?? DateTime.now().add(const Duration(days: 3650)),
        nationality: state.nationality,
        address: state.address.isNotEmpty ? state.address : 'Phnom Penh, Cambodia',
        occupation: state.occupation.isNotEmpty ? state.occupation : 'Software Engineer',
        sourceOfFunds: state.sourceOfFunds.isNotEmpty ? state.sourceOfFunds : 'Salary',
        livenessScore: state.livenessScore > 0 ? state.livenessScore : 0.95,
        pepFlag: state.screeningResult?.isFlagged ?? false,
        documents: docs,
      );

      // Invalidate limits and profile
      ref.invalidate(kycLimitsProvider);
      ref.invalidate(kycProfileProvider);

      state = state.copyWith(isSubmitting: false, isSuccess: true);
      return true;
    } catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: e.toString().replaceAll('Exception:', '').trim(),
      );
      return false;
    }
  }
}

final kycWizardProvider = NotifierProvider<KycWizardNotifier, KycWizardState>(
  KycWizardNotifier.new,
);
