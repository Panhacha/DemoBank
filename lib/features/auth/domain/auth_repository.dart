import 'package:demo_bank_app/features/auth/domain/user_profile.dart';

/// Result of registering a new user.
class SignUpResult {
  const SignUpResult({required this.requiresEmailConfirmation});

  final bool requiresEmailConfirmation;
}

/// Domain repository contract for authentication, profile summary, and PIN RPCs.
abstract class AuthRepository {
  /// Emits whenever the authenticated user ID changes (or `null` on sign-out).
  Stream<String?> authUserIdStream();

  /// Currently authenticated user ID, if any.
  String? currentUserId();

  Future<void> signInWithEmail({
    required String email,
    required String password,
  });

  Future<SignUpResult> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  });

  Future<UserProfile?> fetchProfile();

  Future<void> updateProfile({
    required String fullName,
    String? language,
  });

  Future<void> setPin(String pin);

  Future<bool> verifyPin(String pin);

  Future<void> signOut();
}

