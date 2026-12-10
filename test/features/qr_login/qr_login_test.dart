import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/features/auth/data/biometric_service.dart';
import 'package:demo_bank_app/features/auth/domain/auth_repository.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/khqr/presentation/scan_qr_screen.dart';
import 'package:demo_bank_app/features/qr_login/domain/qr_login_failure.dart';
import 'package:demo_bank_app/features/qr_login/domain/qr_login_payload.dart';
import 'package:demo_bank_app/features/qr_login/domain/qr_login_repository.dart';
import 'package:demo_bank_app/features/qr_login/presentation/qr_login_approve_screen.dart';
import 'package:demo_bank_app/features/qr_login/presentation/qr_login_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:demo_bank_app/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _SignedInAuthController extends AuthController {
  @override
  Future<AuthStateSnapshot> build() async {
    return AuthStateSnapshot(
      status: AuthFlowStatus.authenticated,
      profile: UserProfile(
        id: 'u1',
        fullName: 'Sokha Tester',
        email: 'sokha@example.com',
        hasPin: true,
        createdAt: DateTime(2026),
      ),
    );
  }
}

class _FakeSecureStorage implements SecureStorageService {
  final Map<String, String> _store = {};

  @override
  Future<void> delete(String key) async => _store.remove(key);

  @override
  Future<bool> isBiometricEnabled() async => false;

  @override
  Future<String?> read(String key) async => _store[key];

  @override
  Future<void> setBiometricEnabled(bool enabled) async {}

  @override
  Future<void> write(String key, String value) async => _store[key] = value;
}

class _FakeBiometricService extends BiometricService {
  @override
  Future<bool> isBiometricAvailable() async => false;

  @override
  Future<bool> authenticate({required String localizedReason}) async => false;
}

class _NoopAuthRepository implements AuthRepository {
  @override
  Stream<String?> authUserIdStream() => const Stream.empty();

  @override
  String? currentUserId() => 'u1';

  @override
  Future<UserProfile?> fetchProfile() async => null;

  @override
  Future<void> updateProfile({required String fullName, String? language}) async {}

  @override
  Future<void> setPin(String pin) async {}

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {}

  @override
  Future<void> signOut() async {}

  @override
  Future<SignUpResult> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  }) async =>
      const SignUpResult(requiresEmailConfirmation: false);

  @override
  Future<bool> verifyPin(String pin) async => pin == '123456';
}

class _FakeQrLoginRepository implements QrLoginRepository {
  _FakeQrLoginRepository({this.failureToThrow});

  QrLoginFailure? failureToThrow;
  final List<String> approvedTokens = [];

  @override
  Future<void> approveQrSession(String token) async {
    approvedTokens.add(token);
    if (failureToThrow != null) {
      throw failureToThrow!;
    }
  }
}

Widget _buildRouterTestApp({
  required _FakeQrLoginRepository qrRepo,
  required String initialLocation,
  Widget Function(
    BuildContext context,
    Future<void> Function(String raw) onRawPayload,
  )? scannerBuilder,
}) {
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: AppRoutes.home,
        builder: (_, _) => const Scaffold(
          body: Center(child: Text('DASHBOARD_HOME')),
        ),
      ),
      GoRoute(
        path: AppRoutes.scanQr,
        builder: (_, _) => ScanQrScreen(scannerBuilder: scannerBuilder),
      ),
      GoRoute(
        path: AppRoutes.qrLoginApprove,
        builder: (_, state) => QrLoginApproveScreen(
          payload: state.extra! as QrLoginPayload,
        ),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(_SignedInAuthController.new),
      secureStorageProvider.overrideWithValue(_FakeSecureStorage()),
      biometricServiceProvider.overrideWithValue(_FakeBiometricService()),
      authRepositoryProvider.overrideWithValue(_NoopAuthRepository()),
      qrLoginRepositoryProvider.overrideWithValue(qrRepo),
    ],
    child: MaterialApp.router(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
    ),
  );
}

void main() {
  final l10n = AppLocalizationsEn();

  group('QrLoginPayload.tryParse', () {
    test('parses valid demobank://qr-login URI', () {
      final parsed = QrLoginPayload.tryParse(
        '  demobank://qr-login?token=abc123def456  ',
      );
      expect(parsed, isNotNull);
      expect(parsed!.token, 'abc123def456');
      expect(parsed.maskedToken, 'abc123...f456');
    });

    test('parses valid JSON payload', () {
      final parsed = QrLoginPayload.tryParse(
        '{"type":"demobank_qr_login","token":"shorttok"}',
      );
      expect(parsed, isNotNull);
      expect(parsed!.token, 'shorttok');
      expect(parsed.maskedToken, 'shorttok');
    });

    test('rejects empty, missing token, other URIs, and EMVCo KHQR strings', () {
      expect(QrLoginPayload.tryParse(''), isNull);
      expect(QrLoginPayload.tryParse('demobank://qr-login'), isNull);
      expect(QrLoginPayload.tryParse('demobank://qr-login?token='), isNull);
      expect(QrLoginPayload.tryParse('https://example.com?token=abc'), isNull);
      expect(
        QrLoginPayload.tryParse('00020101021129200010demobank'),
        isNull,
      );
      expect(
        QrLoginPayload.tryParse('{"type":"other","token":"abc"}'),
        isNull,
      );
    });
  });

  group('QR Login flow widget tests', () {
    testWidgets(
      'scans demobank://qr-login?token=tok123 via scannerBuilder, approves, and returns home',
      (tester) async {
        final fakeRepo = _FakeQrLoginRepository();

        await tester.pumpWidget(
          _buildRouterTestApp(
            qrRepo: fakeRepo,
            initialLocation: AppRoutes.scanQr,
            scannerBuilder: (context, onRawPayload) {
              return Center(
                child: ElevatedButton(
                  onPressed: () => onRawPayload('demobank://qr-login?token=tok123'),
                  child: const Text('Simulate Scan'),
                ),
              );
            },
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Simulate Scan'));
        await tester.pumpAndSettle();

        expect(find.text(l10n.qrLoginApproveTitle), findsOneWidget);
        expect(find.text('tok123'), findsOneWidget);

        await tester.tap(find.text(l10n.qrLoginApproveButton));
        await tester.pumpAndSettle();

        expect(fakeRepo.approvedTokens, ['tok123']);
        expect(find.text(l10n.qrLoginSuccessTitle), findsOneWidget);

        await tester.tap(find.text(l10n.doneButton));
        await tester.pumpAndSettle();

        expect(find.text('DASHBOARD_HOME'), findsOneWidget);
      },
    );

    testWidgets(
      'omits Paste KHQR controls on clean scanner view',
      (tester) async {
        final fakeRepo = _FakeQrLoginRepository();

        await tester.pumpWidget(
          _buildRouterTestApp(
            qrRepo: fakeRepo,
            initialLocation: AppRoutes.scanQr,
            scannerBuilder: (_, onRawPayload) => Center(
              child: ElevatedButton(
                onPressed: () =>
                    onRawPayload('demobank://qr-login?token=tok123'),
                child: const Text('Scan Login QR'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byTooltip(l10n.pasteQrButton), findsNothing);
        expect(find.text(l10n.pasteQrButton), findsNothing);

        await tester.tap(find.text('Scan Login QR'));
        await tester.pumpAndSettle();

        expect(find.text(l10n.qrLoginApproveTitle), findsOneWidget);
      },
    );

    testWidgets(
      'displays localized errors for expired, notFound, and alreadyApproved',
      (tester) async {
        final cases = <(QrLoginFailureCode, String)>[
          (QrLoginFailureCode.expired, l10n.qrLoginErrorExpired),
          (QrLoginFailureCode.notFound, l10n.qrLoginErrorNotFound),
          (QrLoginFailureCode.alreadyApproved, l10n.qrLoginErrorAlreadyApproved),
        ];

        for (final (code, expectedText) in cases) {
          final fakeRepo = _FakeQrLoginRepository(
            failureToThrow: QrLoginFailure(code),
          );

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                authControllerProvider.overrideWith(_SignedInAuthController.new),
                secureStorageProvider.overrideWithValue(_FakeSecureStorage()),
                biometricServiceProvider.overrideWithValue(_FakeBiometricService()),
                authRepositoryProvider.overrideWithValue(_NoopAuthRepository()),
                qrLoginRepositoryProvider.overrideWithValue(fakeRepo),
              ],
              child: MaterialApp(
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: const QrLoginApproveScreen(
                  payload: QrLoginPayload(
                    token: 'tok123',
                    rawPayload: 'demobank://qr-login?token=tok123',
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text(l10n.qrLoginApproveButton));
          await tester.pumpAndSettle();

          expect(find.text(expectedText), findsOneWidget);
        }
      },
    );
  });
}
