import 'package:demo_bank_app/core/theme/app_theme.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/security/domain/security_models.dart';
import 'package:demo_bank_app/features/security/domain/security_repository.dart';
import 'package:demo_bank_app/features/security/domain/security_validators.dart';
import 'package:demo_bank_app/features/security/presentation/change_password_screen.dart';
import 'package:demo_bank_app/features/security/presentation/forgot_pin_screen.dart';
import 'package:demo_bank_app/features/security/presentation/security_center_screen.dart';
import 'package:demo_bank_app/features/security/presentation/security_providers.dart';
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
          id: 'u-sec-1',
          fullName: 'Sokha Chan',
          phone: '+85512345678',
          hasPin: true,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
}

class _FakeSecurityRepository implements SecurityRepository {
  _FakeSecurityRepository({this.errorToThrow});

  final SecurityFailure? errorToThrow;
  bool resetCalled = false;

  @override
  Future<UserSecurityStatus> getSecurityStatus() async {
    if (errorToThrow != null) throw errorToThrow!;
    return const UserSecurityStatus(
      hasPin: true,
      pinAttempts: 0,
      lockoutRemainingSeconds: 0,
      biometricEnabled: false,
      mfaEnabled: false,
      securityLevel: 1,
      accountStatus: 'active',
    );
  }

  @override
  Future<PinVerifyResult> verifyPinWithStepUp({
    required String pin,
    String action = 'any',
  }) async {
    if (pin == '847291') {
      return PinVerifyResult(
        verified: true,
        locked: false,
        attemptsRemaining: 5,
        remainingSeconds: 0,
        stepUpToken: StepUpToken(
          token: 'step-up-token-abc',
          expiresAt: DateTime.now().add(const Duration(minutes: 5)),
          actionScope: action,
        ),
      );
    }
    return const PinVerifyResult(
      verified: false,
      locked: false,
      attemptsRemaining: 4,
      remainingSeconds: 0,
    );
  }

  @override
  Future<bool> verifyStepUp({
    required String token,
    String requiredAction = 'any',
  }) async =>
      token == 'step-up-token-abc';

  @override
  Future<void> changePin({
    required String oldPin,
    required String newPin,
    String? stepUpToken,
  }) async {}

  @override
  Future<void> setBiometricPreference({
    required bool enabled,
    String? stepUpToken,
  }) async {}

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    required String stepUpToken,
  }) async {}

  @override
  Future<MockOtpChallenge> requestMockPinResetOtp({
    String channel = 'sms',
  }) async =>
      MockOtpChallenge(
        challengeId: 'ch-1',
        channel: channel,
        destinationMasked: '***5678',
        expiresAt: DateTime.now().add(const Duration(minutes: 5)),
        isMock: true,
        demoMockCode: '492817',
      );

  @override
  Future<void> resetPinWithMockOtp({
    required String otp,
    required String newPin,
    required String kycNameConfirm,
  }) async {
    resetCalled = true;
  }
}

class _FixedLocaleNotifier extends LocaleNotifier {
  _FixedLocaleNotifier(this._locale);
  final Locale _locale;

  @override
  Locale build() => _locale;
}

void main() {
  group('Module 8 Phase 1 — Password Strength, Weak PIN Policy & Step-Up TTL', () {
    test('rejects short and breach-blacklisted passwords; scores strong passwords', () {
      expect(PasswordStrengthEvaluator.evaluate('short1').isValid, isFalse);
      expect(PasswordStrengthEvaluator.evaluate('password123').isValid, isFalse);
      expect(PasswordStrengthEvaluator.evaluate('12345678').isValid, isFalse);
      expect(PasswordStrengthEvaluator.evaluate('cambodia123').isValid, isFalse);

      final strong = PasswordStrengthEvaluator.evaluate('Khm3r!Bank#2026');
      expect(strong.isValid, isTrue);
      expect(strong.level, PasswordStrengthLevel.strong);
      expect(strong.score, 4);
    });

    test('rejects trivial, repeated, sequential, and birth-year PINs', () {
      for (final weak in [
        '000000',
        '111111',
        '123456',
        '654321',
        '121212',
        '112233',
        '199501',
        '200108',
        '000089',
        '123499',
      ]) {
        expect(PinPolicyValidator.isWeakPin(weak), isTrue, reason: '$weak should be weak');
      }

      for (final strong in ['847291', '509318', '738462']) {
        expect(PinPolicyValidator.isWeakPin(strong), isFalse, reason: '$strong should be accepted');
      }
    });

    test('enforces step-up token 5-minute expiry and action scope', () {
      final now = DateTime(2026, 11, 18, 12, 0, 0);
      final validToken = StepUpToken(
        token: 'tok-1',
        expiresAt: now.add(const Duration(minutes: 5)),
        actionScope: 'change_password',
      );
      expect(validToken.isValidFor('change_password', now: now), isTrue);
      expect(validToken.isValidFor('enable_biometric', now: now), isFalse);
      expect(
        validToken.isValidFor(
          'change_password',
          now: now.add(const Duration(minutes: 6)),
        ),
        isFalse,
      );
    });

    test('formats lockout remaining time cleanly in Khmer and English', () {
      expect(
        LockoutFormatter.formatRemaining(300, isKm: true),
        '5 នាទី',
      );
      expect(
        LockoutFormatter.formatRemaining(95, isKm: false),
        '1 min 35s',
      );
    });
  });

  group('Module 8 Phase 1 — Security Center, Root Warning & Forgot PIN UI', () {
    testWidgets(
      'SecurityCenterScreen displays rooted device warning (non-blocking) and security actions',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final fakeRepo = _FakeSecurityRepository();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(_FakeAuthController.new),
              securityRepositoryProvider.overrideWithValue(fakeRepo),
              isDeviceRootedProvider.overrideWith((ref) async => true),
              biometricSupportedProvider.overrideWith((ref) async => true),
              localeProvider.overrideWith(
                () => _FixedLocaleNotifier(const Locale('en')),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const SecurityCenterScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Security Notice: Rooted / Jailbroken Device Detected'),
          findsOneWidget,
        );
        expect(find.text('Account Protection Active'), findsOneWidget);
        expect(find.text('Change 6-Digit PIN'), findsOneWidget);
        expect(find.text('Change Password'), findsOneWidget);
        expect(find.text('Forgot / Reset PIN'), findsOneWidget);
      },
    );

    testWidgets(
      'ChangePasswordScreen displays live strength meter and blocks breached password',
      (tester) async {
        final fakeRepo = _FakeSecurityRepository();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(_FakeAuthController.new),
              securityRepositoryProvider.overrideWithValue(fakeRepo),
              localeProvider.overrideWith(
                () => _FixedLocaleNotifier(const Locale('en')),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const ChangePasswordScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('pwd-new-field')),
          'password123',
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('breach lists'), findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey('pwd-new-field')),
          'Str0ng!Bank#2026',
        );
        await tester.pumpAndSettle();
        expect(find.text('Strong'), findsOneWidget);
      },
    );

    testWidgets(
      'ForgotPinScreen issues MOCK OTP, validates strong PIN, and completes reset',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final fakeRepo = _FakeSecurityRepository();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(_FakeAuthController.new),
              securityRepositoryProvider.overrideWithValue(fakeRepo),
              localeProvider.overrideWith(
                () => _FixedLocaleNotifier(const Locale('en')),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const ForgotPinScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('forgot-pin-send-otp-btn')));
        await tester.pumpAndSettle();
        expect(find.textContaining('492817'), findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey('forgot-pin-otp-field')),
          '492817',
        );
        await tester.enterText(
          find.byKey(const ValueKey('forgot-pin-name-field')),
          'Sokha Chan',
        );
        await tester.enterText(
          find.byKey(const ValueKey('forgot-pin-newpin-field')),
          '847291',
        );
        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('forgot-pin-submit-btn')));
        await tester.pumpAndSettle();

        expect(fakeRepo.resetCalled, isTrue);
      },
    );

    testWidgets('SecurityCenterScreen shows Offline state on network error', (
      tester,
    ) async {
      final offlineRepo = _FakeSecurityRepository(
        errorToThrow: const SecurityFailure(SecurityFailureCode.network),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_FakeAuthController.new),
            securityRepositoryProvider.overrideWithValue(offlineRepo),
            localeProvider.overrideWith(
              () => _FixedLocaleNotifier(const Locale('en')),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const SecurityCenterScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('You are offline'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });
  });
}

