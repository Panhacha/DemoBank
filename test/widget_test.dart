import 'dart:async';

import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/features/auth/data/biometric_service.dart';
import 'package:demo_bank_app/features/auth/domain/auth_repository.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _InMemorySecureStorage implements SecureStorageService {
  final Map<String, String> _store = {};
  bool _biometricEnabled = false;

  @override
  Future<void> delete(String key) async => _store.remove(key);

  @override
  Future<bool> isBiometricEnabled() async => _biometricEnabled;

  @override
  Future<String?> read(String key) async => _store[key];

  @override
  Future<void> setBiometricEnabled(bool enabled) async {
    _biometricEnabled = enabled;
  }

  @override
  Future<void> write(String key, String value) async => _store[key] = value;
}

class _FakeBiometricService implements BiometricService {
  @override
  Future<bool> authenticate({required String localizedReason}) async => false;

  @override
  Future<bool> isBiometricAvailable() async => false;
}

class _FakeAuthRepository implements AuthRepository {
  final _controller = StreamController<String?>.broadcast();
  UserProfile? _profile;

  @override
  Stream<String?> authUserIdStream() => _controller.stream;

  @override
  String? currentUserId() => _profile?.id;

  @override
  Future<UserProfile?> fetchProfile() async => _profile;

  @override
  Future<void> updateProfile({
    required String fullName,
    String? language,
  }) async {
    _profile = _profile?.copyWith(fullName: fullName, language: language);
  }

  @override
  Future<void> setPin(String pin) async {
    _profile = _profile?.copyWith(hasPin: true);
  }

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    _profile = UserProfile(
      id: 'user-1',
      fullName: 'Sokha Demo',
      hasPin: false,
      createdAt: DateTime(2026),
      email: email,
    );
    _controller.add('user-1');
  }

  @override
  Future<SignUpResult> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  }) async {
    return const SignUpResult(requiresEmailConfirmation: false);
  }

  @override
  Future<void> signOut() async {
    _profile = null;
    _controller.add(null);
  }

  @override
  Future<bool> verifyPin(String pin) async => true;
}

void main() {
  testWidgets(
    'Instant launch shows Bank Logo splash then enters Home without password',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            instantDemoLaunchProvider.overrideWithValue(true),
            secureStorageProvider.overrideWithValue(_InMemorySecureStorage()),
            biometricServiceProvider.overrideWithValue(_FakeBiometricService()),
          ],
          child: const DemoBankApp(),
        ),
      );
      await tester.pump();
      expect(find.text('Demo Bank'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hello,'), findsOneWidget);
    },
  );

  testWidgets(
    'Login screen shows branded sign-in without social login or language toggle',
    (WidgetTester tester) async {
      final repo = _FakeAuthRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            instantDemoLaunchProvider.overrideWithValue(false),
            splashDurationProvider.overrideWithValue(Duration.zero),
            authRepositoryProvider.overrideWithValue(repo),
            secureStorageProvider.overrideWithValue(_InMemorySecureStorage()),
            biometricServiceProvider.overrideWithValue(_FakeBiometricService()),
          ],
          child: const DemoBankApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Sign In'));
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(find.text('Welcome Back'), findsOneWidget);
      expect(find.text('Phone Number or Email'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);
      expect(find.text('Forgot password?'), findsOneWidget);
      expect(find.text('Try demo mode'), findsOneWidget);
      expect(find.text('ខ្មែរ'), findsNothing);
      expect(find.text('Continue with'), findsNothing);
    },
  );
}
