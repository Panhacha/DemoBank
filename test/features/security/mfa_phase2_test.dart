import 'dart:convert';
import 'dart:typed_data';

import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/core/theme/app_theme.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/security/domain/mfa_models.dart';
import 'package:demo_bank_app/features/security/domain/mfa_repository.dart';
import 'package:demo_bank_app/features/security/domain/security_models.dart';
import 'package:demo_bank_app/features/security/domain/totp_rfc6238.dart';
import 'package:demo_bank_app/features/security/presentation/mfa_manage_screen.dart';
import 'package:demo_bank_app/features/security/presentation/mfa_providers.dart';
import 'package:demo_bank_app/features/security/presentation/mfa_setup_wizard_screen.dart';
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
          id: 'u-mfa-1',
          fullName: 'Dara Sok',
          phone: '+85512345678',
          hasPin: true,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
}

class _FakeMfaRepository implements MfaRepository {
  _FakeMfaRepository({this.initialEnabled = false});

  bool initialEnabled;
  final List<String> issuedCodes = const [
    'ABCD-1234',
    'EFGH-5678',
    'JKLM-9012',
    'NPQR-3456',
    'STUV-7890',
    'WXYZ-2345',
    'BCDE-6789',
    'FGHI-0123',
    'KLMP-4567',
    'QRST-8901',
  ];
  final Set<String> usedCodes = {};

  @override
  Future<MfaStatusSummary> getMfaStatus({String? deviceId}) async =>
      MfaStatusSummary(
        mfaEnabled: initialEnabled,
        method: initialEnabled ? MfaMethod.totp : null,
        isDeviceRemembered: initialEnabled,
        unusedRecoveryCodes:
            initialEnabled ? (issuedCodes.length - usedCodes.length) : 0,
      );

  @override
  Future<TotpEnrollmentPayload> enrollTotp({required String stepUpToken}) async =>
      const TotpEnrollmentPayload(
        factorId: 'factor-1',
        manualKey: 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ',
        otpauthUri:
            'otpauth://totp/DemoBank:dara@example.com?secret=GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ&issuer=DemoBank',
        issuer: 'DemoBank',
        accountLabel: 'dara@example.com',
      );

  @override
  Future<List<String>> verifyTotpEnrollment({
    required String factorId,
    required String code,
  }) async {
    if (code != '287082') {
      throw const SecurityFailure(SecurityFailureCode.invalidOtp);
    }
    initialEnabled = true;
    return issuedCodes;
  }

  @override
  Future<MockOtpChallenge> enrollMockSmsMfa({
    required String stepUpToken,
  }) async =>
      MockOtpChallenge(
        challengeId: 'sms-1',
        channel: 'sms',
        destinationMasked: '***5678',
        expiresAt: DateTime.now().add(const Duration(minutes: 5)),
        isMock: true,
        demoMockCode: '654321',
      );

  @override
  Future<List<String>> verifyMockSmsMfaEnrollment({
    required String code,
  }) async {
    initialEnabled = true;
    return issuedCodes;
  }

  @override
  Future<MockOtpChallenge> requestMfaSmsCode() async => MockOtpChallenge(
        challengeId: 'sms-2',
        channel: 'sms',
        destinationMasked: '***5678',
        expiresAt: DateTime.now().add(const Duration(minutes: 5)),
        isMock: true,
        demoMockCode: '111222',
      );

  @override
  Future<MfaVerifyResult> verifyMfa({
    required String code,
    String? deviceId,
    bool rememberDevice = false,
    String action = 'any',
  }) async =>
      const MfaVerifyResult(verified: true);

  @override
  Future<List<String>> generateRecoveryCodes({
    required String stepUpToken,
  }) async =>
      issuedCodes;

  @override
  Future<MfaVerifyResult> useRecoveryCode({
    required String code,
    String action = 'any',
  }) async {
    final norm = code.toUpperCase();
    if (!issuedCodes.contains(norm) || usedCodes.contains(norm)) {
      throw const SecurityFailure(SecurityFailureCode.invalidOtp);
    }
    usedCodes.add(norm);
    return MfaVerifyResult(
      verified: true,
      remainingRecoveryCodes: issuedCodes.length - usedCodes.length,
    );
  }

  @override
  Future<void> disableMfa({required String stepUpToken}) async {
    initialEnabled = false;
  }
}

class _FixedLocaleNotifier extends LocaleNotifier {
  _FixedLocaleNotifier(this._locale);
  final Locale _locale;

  @override
  Locale build() => _locale;
}

class _InMemorySecureStorage implements SecureStorageService {
  final Map<String, String> _data = {};

  @override
  Future<void> delete(String key) async => _data.remove(key);

  @override
  Future<bool> isBiometricEnabled() async => _data['bio'] == 'true';

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> setBiometricEnabled(bool enabled) async =>
      _data['bio'] = enabled ? 'true' : 'false';

  @override
  Future<void> write(String key, String value) async => _data[key] = value;
}

class _PreAuthorizedStepUpNotifier extends StepUpTokenNotifier {
  @override
  StepUpToken? build() => StepUpToken(
        token: 'valid-step-up-token',
        expiresAt: DateTime.now().add(const Duration(minutes: 5)),
        actionScope: 'any',
      );
}

void main() {
  group('Module 8 Phase 2 — RFC 6238 TOTP & Step-Up 2FA Policy', () {
    test('matches official RFC 6238 SHA-1 test vector and +/-1 time-step window', () {
      // RFC 6238 / RFC 4226 standard ASCII secret: "12345678901234567890"
      final rawSecret = Uint8List.fromList(utf8.encode('12345678901234567890'));
      final base32 = TotpRfc6238.base32Encode(rawSecret);
      expect(base32, 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ');
      expect(TotpRfc6238.base32Decode(base32), rawSecret);

      // RFC 6238 test vector: T = 59s -> counter = 1 -> 8-digit = 94287082 -> 6-digit = 287082
      final t59 = DateTime.fromMillisecondsSinceEpoch(59 * 1000, isUtc: true);
      final codeAt59 = TotpRfc6238.generateCode(
        base32Secret: base32,
        timestamp: t59,
      );
      expect(codeAt59, '287082');

      // Exact step matches
      expect(
        TotpRfc6238.verifyCode(
          base32Secret: base32,
          code: '287082',
          timestamp: t59,
        ),
        isTrue,
      );

      // +1 step (t = 89s) still accepts previous step's code (within +/-1 window)
      final t89 = DateTime.fromMillisecondsSinceEpoch(89 * 1000, isUtc: true);
      expect(
        TotpRfc6238.verifyCode(
          base32Secret: base32,
          code: '287082',
          timestamp: t89,
        ),
        isTrue,
      );

      // +2 steps (t = 120s) rejects stale code outside +/-1 window
      final t120 = DateTime.fromMillisecondsSinceEpoch(120 * 1000, isUtc: true);
      expect(
        TotpRfc6238.verifyCode(
          base32Secret: base32,
          code: '287082',
          timestamp: t120,
        ),
        isFalse,
      );
    });

    test('enforces step-up 2FA policy for critical actions and 30-day remembered device', () {
      // Remembered device skips login 2FA, but NEVER skips disable_mfa / unfreeze / large transfer
      expect(
        MfaStepUpPolicy.requiresMfa(
          action: 'login',
          mfaEnabled: true,
          isDeviceRemembered: true,
        ),
        isFalse,
      );
      expect(
        MfaStepUpPolicy.requiresMfa(
          action: 'login',
          mfaEnabled: true,
          isDeviceRemembered: false,
        ),
        isTrue,
      );
      expect(
        MfaStepUpPolicy.requiresMfa(
          action: 'disable_mfa',
          mfaEnabled: true,
          isDeviceRemembered: true,
        ),
        isTrue,
      );
      expect(
        MfaStepUpPolicy.requiresMfa(
          action: 'transfer',
          mfaEnabled: true,
          isDeviceRemembered: true,
          transferAmountMinor: BigInt.from(60000), // $600 >= $500 threshold
          currency: 'USD',
        ),
        isTrue,
      );
    });

    test('recovery codes are single-use only', () async {
      final repo = _FakeMfaRepository(initialEnabled: true);
      final firstUse = await repo.useRecoveryCode(code: 'ABCD-1234');
      expect(firstUse.verified, isTrue);
      expect(firstUse.remainingRecoveryCodes, 9);

      expect(
        () => repo.useRecoveryCode(code: 'ABCD-1234'),
        throwsA(isA<SecurityFailure>()),
      );
    });
  });

  group('Module 8 Phase 2 — 2FA Setup Wizard & Manage Screen UI', () {
    testWidgets(
      'MfaSetupWizardScreen shows QR + manual key, verifies first code, and requires "I saved them" confirmation for 10 recovery codes',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final fakeRepo = _FakeMfaRepository();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(_FakeAuthController.new),
              secureStorageProvider.overrideWithValue(_InMemorySecureStorage()),
              mfaRepositoryProvider.overrideWithValue(fakeRepo),
              stepUpTokenProvider.overrideWith(_PreAuthorizedStepUpNotifier.new),
              localeProvider.overrideWith(
                () => _FixedLocaleNotifier(const Locale('en')),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.dark,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const MfaSetupWizardScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Step 1: Authenticator App (Recommended) selected by default
        expect(find.text('Authenticator App (TOTP)'), findsOneWidget);
        expect(find.text('Recommended'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('mfa-start-btn')));
        await tester.pumpAndSettle();

        // Step 2: Manual key visible + enter first valid code
        expect(find.text('GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ'), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey('mfa-setup-code-field')),
          '287082',
        );
        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('mfa-verify-first-btn')));
        await tester.pumpAndSettle();

        // Step 3: 10 recovery codes shown ONCE; finish button disabled until checkbox ticked
        expect(find.text('ABCD-1234'), findsOneWidget);
        expect(find.text('QRST-8901'), findsOneWidget);
        final finishBtn = tester.widget<FilledButton>(
          find.byKey(const ValueKey('mfa-finish-btn')),
        );
        expect(finishBtn.onPressed, isNull);

        await tester.drag(find.byType(ListView), const Offset(0, -350));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('mfa-saved-codes-checkbox')));
        await tester.pumpAndSettle();

        final enabledFinishBtn = tester.widget<FilledButton>(
          find.byKey(const ValueKey('mfa-finish-btn')),
        );
        expect(enabledFinishBtn.onPressed, isNotNull);
      },
    );

    testWidgets('MfaManageScreen displays active 2FA status and policy summary', (
      tester,
    ) async {
      final fakeRepo = _FakeMfaRepository(initialEnabled: true);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_FakeAuthController.new),
            secureStorageProvider.overrideWithValue(_InMemorySecureStorage()),
            mfaRepositoryProvider.overrideWithValue(fakeRepo),
            localeProvider.overrideWith(
              () => _FixedLocaleNotifier(const Locale('en')),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const MfaManageScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2FA Active (Authenticator)'), findsOneWidget);
      expect(find.text('Regenerate 10 Recovery Codes'), findsOneWidget);
      expect(find.text('Step-Up 2FA Policy'), findsOneWidget);
    });
  });
}

