// test/features/security/kyc_phase4_test.dart
import 'dart:typed_data';
import 'package:demo_bank_app/core/theme/app_theme.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/security/data/mock_kyc_gateways.dart';
import 'package:demo_bank_app/features/security/domain/kyc_gateways.dart';
import 'package:demo_bank_app/features/security/domain/kyc_models.dart';
import 'package:demo_bank_app/features/security/presentation/kyc_admin_review_screen.dart';
import 'package:demo_bank_app/features/security/presentation/kyc_limits_screen.dart';
import 'package:demo_bank_app/features/security/presentation/kyc_providers.dart';
import 'package:demo_bank_app/features/security/presentation/kyc_wizard_screen.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthController extends AuthController {
  @override
  Future<AuthStateSnapshot> build() async => AuthStateSnapshot(
        status: AuthFlowStatus.authenticated,
        profile: UserProfile(
          id: 'test_user',
          fullName: 'SOKHA CHAN',
          phone: '+85512345678',
          hasPin: true,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
}

class _FixedLocaleNotifier extends LocaleNotifier {
  @override
  Locale build() => const Locale('km');
}

class _FakeKycRepository implements KycRepository {
  KycLimits limits;
  KycProfile? profile;
  bool submitCalled = false;
  bool reviewCalled = false;
  String? lastDecision;
  int? lastApprovedLevel;

  _FakeKycRepository({
    KycLimits? initialLimits,
    this.profile,
  }) : limits = initialLimits ?? KycLimits.defaultLevel0();

  @override
  Future<KycLimits> getKycLimits({String? userId}) async => limits;

  @override
  Future<KycProfile?> getKycProfile({String? userId}) async => profile;

  @override
  Future<String> uploadKycDocument({
    required Uint8List imageBytes,
    required String documentType,
    required String filename,
  }) async {
    return 'kyc/test_user/$filename';
  }

  @override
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
  }) async {
    submitCalled = true;
    profile = KycProfile(
      userId: 'test_user',
      level: KycLevel.fromInt(targetLevel),
      status: KycStatus.pendingReview,
      documentType: documentType,
      fullNameKm: fullNameKm,
      fullNameEn: fullNameEn,
      dateOfBirth: dateOfBirth,
      idNumber: idNumber,
      idExpiryDate: idExpiryDate,
      nationality: nationality,
      address: address,
      occupation: occupation,
      sourceOfFunds: sourceOfFunds,
      livenessScore: livenessScore,
      pepScreeningFlag: pepFlag,
      submittedAt: DateTime.now(),
    );
    limits = KycLimits(
      level: KycLevel.none,
      status: KycStatus.pendingReview,
      dailyLimitUsdMinor: limits.dailyLimitUsdMinor,
      perTxLimitUsdMinor: limits.perTxLimitUsdMinor,
      dailyLimitKhrMinor: limits.dailyLimitKhrMinor,
      perTxLimitKhrMinor: limits.perTxLimitKhrMinor,
      spentTodayUsdMinor: 0,
      spentTodayKhrMinor: 0,
      remainingTodayUsdMinor: limits.dailyLimitUsdMinor,
      remainingTodayKhrMinor: limits.dailyLimitKhrMinor,
      allowVirtualCard: false,
      allowPhysicalCard: false,
      allowInternational: false,
    );
    return {'status': 'pending_review'};
  }

  @override
  Future<Map<String, dynamic>> reviewKyc({
    required String targetUserId,
    required String decision,
    int approvedLevel = 1,
    String? reason,
  }) async {
    reviewCalled = true;
    lastDecision = decision;
    lastApprovedLevel = approvedLevel;

    if (decision == 'approve') {
      final lvl = KycLevel.fromInt(approvedLevel);
      profile = KycProfile(
        userId: targetUserId,
        level: lvl,
        status: KycStatus.verified,
        documentType: profile?.documentType ?? KycDocumentType.nationalId,
        fullNameKm: profile?.fullNameKm,
        fullNameEn: profile?.fullNameEn,
        idNumber: profile?.idNumber,
        reviewedAt: DateTime.now(),
      );
      limits = KycLimits(
        level: lvl,
        status: KycStatus.verified,
        dailyLimitUsdMinor: lvl == KycLevel.full ? 1000000 : 200000,
        perTxLimitUsdMinor: lvl == KycLevel.full ? 500000 : 100000,
        dailyLimitKhrMinor: lvl == KycLevel.full ? 40000000 : 8000000,
        perTxLimitKhrMinor: lvl == KycLevel.full ? 20000000 : 4000000,
        spentTodayUsdMinor: 0,
        spentTodayKhrMinor: 0,
        remainingTodayUsdMinor: lvl == KycLevel.full ? 1000000 : 200000,
        remainingTodayKhrMinor: lvl == KycLevel.full ? 40000000 : 8000000,
        allowVirtualCard: true,
        allowPhysicalCard: lvl == KycLevel.full,
        allowInternational: lvl == KycLevel.full,
      );
    } else {
      profile = KycProfile(
        userId: targetUserId,
        level: KycLevel.none,
        status: KycStatus.rejected,
        documentType: profile?.documentType ?? KycDocumentType.nationalId,
        rejectionReason: reason,
        reviewedAt: DateTime.now(),
      );
    }
    return {'status': decision};
  }
}

Widget _wrap(Widget child, {List<dynamic> overrides = const []}) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(_FakeAuthController.new),
      localeProvider.overrideWith(_FixedLocaleNotifier.new),
      ...overrides.cast(),
    ],
    child: MaterialApp(
      theme: AppTheme.dark,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    ),
  );
}

void main() {
  group('Module 8 Phase 4 — KYC Models & Gateways', () {
    test('KycLimits correctly converts minor units and computes usage', () {
      final limits = KycLimits(
        level: KycLevel.basic,
        status: KycStatus.verified,
        dailyLimitUsdMinor: 200000, // $2,000.00
        perTxLimitUsdMinor: 100000, // $1,000.00
        dailyLimitKhrMinor: 8000000, // 8,000,000 KHR
        perTxLimitKhrMinor: 4000000, // 4,000,000 KHR
        spentTodayUsdMinor: 50000, // $500.00
        spentTodayKhrMinor: 0,
        remainingTodayUsdMinor: 150000, // $1,500.00
        remainingTodayKhrMinor: 8000000,
        allowVirtualCard: true,
        allowPhysicalCard: false,
        allowInternational: false,
      );

      expect(limits.dailyLimitUsd.minorUnits, BigInt.from(200000));
      expect(limits.perTxLimitUsd.minorUnits, BigInt.from(100000));
      expect(limits.spentTodayUsd.minorUnits, BigInt.from(50000));
      expect(limits.remainingTodayUsd.minorUnits, BigInt.from(150000));
      expect(limits.usdUsagePercent, 0.25);
      expect(limits.allowVirtualCard, isTrue);
      expect(limits.allowPhysicalCard, isFalse);
    });

    test('MockIdOcrGateway extracts mock Cambodian ID data', () async {
      final ocr = MockIdOcrGateway();
      final dummyBytes = Uint8List(128);

      final result = await ocr.extractDocumentData(
        imageBytes: dummyBytes,
        documentType: KycDocumentType.nationalId,
      );

      expect(result.fullNameEn, 'SOKHA CHAN');
      expect(result.fullNameKm, 'ចាន់ សុខា');
      expect(result.idNumber.startsWith('010'), isTrue);
      expect(result.nationality, 'Cambodian');
      expect(result.confidence, greaterThan(0.9));
    });

    test('MockFaceMatchGateway validates liveness with at least 2 gestures', () async {
      final faceMatch = MockFaceMatchGateway();
      final dummyBytes = Uint8List(64);

      final passResult = await faceMatch.verifyLivenessAndMatch(
        selfieBytes: dummyBytes,
        completedGestures: ['blink', 'smile'],
      );
      expect(passResult.isLive, isTrue);
      expect(passResult.livenessScore, greaterThan(0.9));

      final failResult = await faceMatch.verifyLivenessAndMatch(
        selfieBytes: dummyBytes,
        completedGestures: ['blink'],
      );
      expect(failResult.isLive, isFalse);
    });

    test('MockScreeningGateway detects blacklisted names', () async {
      final screening = MockScreeningGateway();

      final cleanResult = await screening.screenPerson(
        fullName: 'SOKHA CHAN',
        idNumber: '010999999',
        dob: DateTime(1995, 1, 1),
        nationality: 'Cambodian',
      );
      expect(cleanResult.isFlagged, isFalse);
      expect(cleanResult.riskRating, 'low');

      final flaggedResult = await screening.screenPerson(
        fullName: 'SANCTIONED ENTITY USER',
        idNumber: '010000000',
        dob: DateTime(1980, 1, 1),
        nationality: 'Cambodian',
      );
      expect(flaggedResult.isFlagged, isTrue);
      expect(flaggedResult.riskRating, 'high');
    });

    test('ImageCompressionService compresses raw bytes without throwing', () async {
      final testBytes = Uint8List(2048);
      final compressed = await ImageCompressionService.compressImage(testBytes);
      expect(compressed, isNotEmpty);
    });
  });

  group('Module 8 Phase 4 — KYC UI Screens', () {
    testWidgets('KycLimitsScreen renders current level, limits and upgrade button', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeRepo = _FakeKycRepository();

      await tester.pumpWidget(
        _wrap(
          const KycLimitsScreen(),
          overrides: [
            kycRepositoryProvider.overrideWithValue(fakeRepo),
          ],
        ),
      );

      await tester.pumpAndSettle();

      // Verified Level 0
      expect(find.textContaining('Level 0'), findsWidgets);
      expect(find.textContaining('Current Limits'), findsOneWidget);
      expect(find.textContaining('Upgrade Verification'), findsOneWidget);
      expect(find.textContaining('Tier Comparison'), findsOneWidget);
    });

    testWidgets('KycWizardScreen completes multi-step journey to submission', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeRepo = _FakeKycRepository();

      await tester.pumpWidget(
        _wrap(
          const KycWizardScreen(),
          overrides: [
            kycRepositoryProvider.overrideWithValue(fakeRepo),
          ],
        ),
      );

      await tester.pumpAndSettle();

      // Step 0: Tier and Doc Type
      expect(find.textContaining('Target Level'), findsOneWidget);
      expect(find.textContaining('Level 1: មូលដ្ឋាន'), findsOneWidget);
      expect(find.textContaining('អត្តសញ្ញាណប័ណ្ណសញ្ជាតិខ្មែរ'), findsWidgets);

      // Tap Next to Step 1 (Capture Doc)
      await tester.tap(find.textContaining('បន្តបន្ទាប់'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Capture Document'), findsOneWidget);
      expect(find.textContaining('ផ្នែកខាងមុខ'), findsOneWidget);

      // Tap Next to Step 2 (Review Details)
      await tester.tap(find.textContaining('បន្តបន្ទាប់'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Review Details'), findsOneWidget);
      expect(find.textContaining('Full Name KM'), findsOneWidget);

      // Tap Next to Step 3 (Liveness Check)
      await tester.tap(find.textContaining('បន្តបន្ទាប់'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Liveness Check'), findsOneWidget);
      expect(find.textContaining('ព្រិចភ្នែក'), findsOneWidget);

      // Tap gesture tasks
      await tester.tap(find.text('អនុវត្ត').first);
      await tester.pumpAndSettle();

      // Tap Next to Step 4 (Final Submit)
      await tester.tap(find.textContaining('បន្តបន្ទាប់'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Review & Submit'), findsOneWidget);
      expect(find.textContaining('Clean, Low Risk'), findsOneWidget);

      // Tap Final Submit
      await tester.tap(find.text('បញ្ជូនសំណើផ្ទៀងផ្ទាត់ / Submit'));
      await tester.pumpAndSettle();

      expect(fakeRepo.submitCalled, isTrue);
      expect(find.textContaining('បានបញ្ជូនជោគជ័យ'), findsOneWidget);
    });

    testWidgets('KycAdminReviewScreen approves KYC and elevates limits', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeRepo = _FakeKycRepository(
        profile: KycProfile(
          userId: 'test_user',
          level: KycLevel.none,
          status: KycStatus.pendingReview,
          documentType: KycDocumentType.nationalId,
          fullNameKm: 'ចាន់ សុខា',
          fullNameEn: 'SOKHA CHAN',
          idNumber: '010123456',
          livenessScore: 0.96,
          pepScreeningFlag: false,
          submittedAt: DateTime.now(),
        ),
      );

      await tester.pumpWidget(
        _wrap(
          const KycAdminReviewScreen(),
          overrides: [
            kycRepositoryProvider.overrideWithValue(fakeRepo),
          ],
        ),
      );

      await tester.pumpAndSettle();

      expect(find.textContaining('ផ្ទាំងត្រួតពិនិត្យ KYC'), findsOneWidget);
      expect(find.textContaining('SOKHA CHAN'), findsOneWidget);
      expect(find.textContaining('96%'), findsOneWidget);

      // Click Approve Level 2
      await tester.tap(find.text('អនុម័ត Level 2'));
      await tester.pumpAndSettle();

      expect(fakeRepo.reviewCalled, isTrue);
      expect(fakeRepo.lastDecision, 'approve');
      expect(fakeRepo.lastApprovedLevel, 2);
    });
  });
}
