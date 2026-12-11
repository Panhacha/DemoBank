import 'dart:async';

import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/features/auth/data/biometric_service.dart';
import 'package:demo_bank_app/features/auth/domain/auth_failure.dart';
import 'package:demo_bank_app/features/auth/domain/auth_repository.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestSecureStorage implements SecureStorageService {
  final Map<String, String> _map = {};
  bool biometricEnabled = false;

  @override
  Future<void> delete(String key) async => _map.remove(key);

  @override
  Future<bool> isBiometricEnabled() async => biometricEnabled;

  @override
  Future<String?> read(String key) async => _map[key];

  @override
  Future<void> setBiometricEnabled(bool enabled) async {
    biometricEnabled = enabled;
  }

  @override
  Future<void> write(String key, String value) async => _map[key] = value;
}

class _TestBiometricService implements BiometricService {
  _TestBiometricService({this.supported = false});

  bool supported;

  @override
  Future<bool> authenticate({required String localizedReason}) async => false;

  @override
  Future<bool> isBiometricAvailable() async => supported;
}

class _TestAuthRepository implements AuthRepository {
  _TestAuthRepository({this.profile, this.expectedPin = '123456'});

  final _stream = StreamController<String?>.broadcast();
  UserProfile? profile;
  String expectedPin;
  int failedAttempts = 0;

  @override
  Stream<String?> authUserIdStream() => _stream.stream;

  @override
  String? currentUserId() => profile?.id;

  @override
  Future<UserProfile?> fetchProfile() async => profile;

  @override
  Future<void> updateProfile({
    required String fullName,
    String? language,
  }) async {
    profile = profile?.copyWith(fullName: fullName, language: language);
  }

  @override
  Future<void> setPin(String pin) async {
    expectedPin = pin;
    profile = profile?.copyWith(hasPin: true);
  }

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    profile = UserProfile(
      id: 'u1',
      fullName: 'Dara Test',
      hasPin: false,
      createdAt: DateTime(2026),
      email: email,
    );
    _stream.add('u1');
  }

  @override
  Future<SignUpResult> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  }) async {
    profile = UserProfile(
      id: 'u1',
      fullName: fullName,
      hasPin: false,
      createdAt: DateTime(2026),
      email: email,
      phone: phone,
    );
    _stream.add('u1');
    return const SignUpResult(requiresEmailConfirmation: false);
  }

  @override
  Future<void> signOut() async {
    profile = null;
    _stream.add(null);
  }

  @override
  Future<bool> verifyPin(String pin) async {
    if (failedAttempts >= 5) {
      throw const AuthFailure(AuthFailureCode.pinLocked);
    }
    if (pin == expectedPin) {
      failedAttempts = 0;
      return true;
    }
    failedAttempts++;
    return false;
  }
}

Future<void> _enterPin(WidgetTester tester, String pin) async {
  for (final digit in pin.split('')) {
    final target = find.text(digit);
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Sign up -> create 6-digit PIN -> reach authenticated home', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final repo = _TestAuthRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          instantDemoLaunchProvider.overrideWithValue(false),
          splashDurationProvider.overrideWithValue(Duration.zero),
          authRepositoryProvider.overrideWithValue(repo),
          secureStorageProvider.overrideWithValue(_TestSecureStorage()),
          biometricServiceProvider.overrideWithValue(_TestBiometricService()),
        ],
        child: const DemoBankApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Sign In'));
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Register'));
    await tester.tap(find.text('Register'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Dara Chan');
    await tester.enterText(fields.at(1), '012345678');
    await tester.enterText(fields.at(2), 'dara@example.com');
    await tester.enterText(fields.at(3), 'secret123');
    await tester.enterText(fields.at(4), 'secret123');

    final sendCodeBtn = find.text('Send demo SMS code');
    await tester.ensureVisible(sendCodeBtn);
    await tester.tap(sendCodeBtn);
    await tester.pump();

    await tester.enterText(
      find.byKey(const ValueKey('registration-demo-otp')),
      '000000',
    );
    await tester.tap(find.text('Verify code'));
    await tester.pump();
    expect(find.text('Incorrect demo code.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('registration-demo-otp')),
      '246810',
    );
    await tester.tap(find.text('Verify code'));
    await tester.pump();
    expect(find.text('Verified in demo mode only'), findsOneWidget);

    await tester.tap(find.text('I agree to the Demo Bank terms'));
    await tester.pump();
    final submitBtn = find.widgetWithText(FilledButton, 'Create Account');
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pumpAndSettle();

    expect(find.text('Create Your 6-Digit PIN'), findsOneWidget);
    // Weak sequential PIN (123456) is rejected by Module 8 PIN policy
    await _enterPin(tester, '123456');
    expect(find.text('Confirm Your PIN'), findsNothing);

    await _enterPin(tester, '847291');

    expect(find.text('Confirm Your PIN'), findsOneWidget);
    await _enterPin(tester, '847291');

    expect(find.text('Hello, Dara Chan'), findsOneWidget);
  });

  testWidgets(
    'Returning user enters home directly without LockScreen and verifyPin enforces attempts',
    (WidgetTester tester) async {
      final repo = _TestAuthRepository(
        profile: UserProfile(
          id: 'u1',
          fullName: 'Sokha',
          hasPin: true,
          createdAt: DateTime(2026),
          email: 'sokha@example.com',
        ),
        expectedPin: '654321',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            splashDurationProvider.overrideWithValue(Duration.zero),
            authRepositoryProvider.overrideWithValue(repo),
            secureStorageProvider.overrideWithValue(_TestSecureStorage()),
            biometricServiceProvider.overrideWithValue(
              _TestBiometricService(supported: false),
            ),
          ],
          child: const DemoBankApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unlock Demo Bank'), findsNothing);
      expect(find.text('Hello, Sokha'), findsOneWidget);

      for (var i = 0; i < 5; i++) {
        expect(await repo.verifyPin('000000'), isFalse);
      }

      await expectLater(
        () => repo.verifyPin('654321'),
        throwsA(isA<AuthFailure>()),
      );
    },
  );

  testWidgets(
    'App stays unlocked when resumed after background and can sign out or re-enter demo',
    (WidgetTester tester) async {
      var now = DateTime(2026, 11, 12, 10, 0, 0);
      final repo = _TestAuthRepository(
        profile: UserProfile(
          id: 'u1',
          fullName: 'Bopha',
          hasPin: true,
          createdAt: DateTime(2026),
          email: 'bopha@example.com',
        ),
        expectedPin: '112233',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            splashDurationProvider.overrideWithValue(Duration.zero),
            authRepositoryProvider.overrideWithValue(repo),
            secureStorageProvider.overrideWithValue(_TestSecureStorage()),
            biometricServiceProvider.overrideWithValue(_TestBiometricService()),
            appClockProvider.overrideWithValue(() => now),
          ],
          child: const DemoBankApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hello, Bopha'), findsOneWidget);

      // Pause for 5 minutes -> stays unlocked when returning to app
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = now.add(const Duration(minutes: 5));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Hello, Bopha'), findsOneWidget);
      expect(find.text('Unlock Demo Bank'), findsNothing);

      await tester.tap(find.byIcon(Icons.settings_outlined).first);
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Sign Out'), 200);
      await tester.ensureVisible(find.text('Sign Out'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Sign Out'));
      await tester.pumpAndSettle();

      expect(find.text('Welcome Back'), findsOneWidget);
    },
  );

  testWidgets(
    'Real Supabase mode rejects short password and does not bypass to fake demo',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            instantDemoLaunchProvider.overrideWithValue(false),
            splashDurationProvider.overrideWithValue(Duration.zero),
            secureStorageProvider.overrideWithValue(_TestSecureStorage()),
            biometricServiceProvider.overrideWithValue(_TestBiometricService()),
          ],
          child: const DemoBankApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Sign In'));
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'panha@gmail.com');
      await tester.enterText(fields.at(1), '123');
      await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
      await tester.pumpAndSettle();

      // Must remain on login screen and never enter fake demo dashboard
      expect(find.text('Hello, panha'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Sign In'), findsOneWidget);
    },
  );
}
