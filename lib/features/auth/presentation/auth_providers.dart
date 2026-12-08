import 'dart:async';

import 'package:demo_bank_app/core/constants/app_config.dart';
import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/core/demo/demo_sandbox.dart';
import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/features/auth/data/biometric_service.dart';
import 'package:demo_bank_app/features/auth/data/supabase_auth_repository.dart';
import 'package:demo_bank_app/features/auth/domain/auth_failure.dart';
import 'package:demo_bank_app/features/auth/domain/auth_repository.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/notifications/presentation/push_providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum AuthFlowStatus {
  unauthenticated,
  needsPinSetup,
  locked,
  authenticated,
}

class AuthStateSnapshot {
  const AuthStateSnapshot({
    required this.status,
    this.profile,
  });

  const AuthStateSnapshot.unauthenticated()
      : status = AuthFlowStatus.unauthenticated,
        profile = null;

  final AuthFlowStatus status;
  final UserProfile? profile;

  AuthStateSnapshot copyWith({
    AuthFlowStatus? status,
    UserProfile? profile,
  }) {
    return AuthStateSnapshot(
      status: status ?? this.status,
      profile: profile ?? this.profile,
    );
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return SupabaseAuthRepository(Supabase.instance.client);
  }
  return const UnconfiguredAuthRepository();
});

final biometricServiceProvider = Provider<BiometricService>((ref) {
  return LocalAuthBiometricService();
});

final biometricSupportedProvider = FutureProvider<bool>((ref) {
  return ref.watch(biometricServiceProvider).isBiometricAvailable();
});

const String kBiometricCachedPinKey = 'biometric_cached_pin';

class BiometricEnabledNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final supported = await ref.watch(biometricSupportedProvider.future);
    if (!supported) return false;
    return ref.read(secureStorageProvider).isBiometricEnabled();
  }

  Future<void> setEnabled(bool enabled) async {
    final storage = ref.read(secureStorageProvider);
    await storage.setBiometricEnabled(enabled);
    if (!enabled) {
      await storage.delete(kBiometricCachedPinKey);
    }
    state = AsyncData(enabled);
  }
}

final biometricEnabledProvider =
    AsyncNotifierProvider<BiometricEnabledNotifier, bool>(
  BiometricEnabledNotifier.new,
);

/// Controls whether launching the app without a signed-in session enters
/// the pre-seeded Demo Account directly instead of blocking on LoginScreen.
final instantDemoLaunchProvider = Provider<bool>((ref) => true);

/// Minimum display duration for the branded Bank Logo splash screen.
final splashDurationProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 1500),
);

class SplashHoldNotifier extends Notifier<bool> {
  Timer? _timer;

  @override
  bool build() {
    final duration = ref.watch(splashDurationProvider);
    if (duration <= Duration.zero) {
      return true;
    }
    _timer?.cancel();
    _timer = Timer(duration, () {
      state = true;
    });
    ref.onDispose(() {
      _timer?.cancel();
    });
    return false;
  }
}

final splashHoldReadyProvider = NotifierProvider<SplashHoldNotifier, bool>(
  SplashHoldNotifier.new,
);

/// Injectable clock for testing lifecycle timing.
final appClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

class AuthController extends AsyncNotifier<AuthStateSnapshot> {
  static const Duration lockTimeout = Duration(minutes: 2);

  StreamSubscription<String?>? _authSub;
  DateTime? _pausedAt;
  bool _isBiometricPromptActive = false;
  bool _isDemoSession = false;
  bool _explicitlySignedOut = false;

  AuthRepository get _activeAuthRepo => _isDemoSession
      ? ref.read(demoSandboxProvider)
      : ref.read(authRepositoryProvider);

  @override
  Future<AuthStateSnapshot> build() async {
    final repo = ref.watch(authRepositoryProvider);
    final instantDemo = ref.watch(instantDemoLaunchProvider);

    _authSub?.cancel();
    _authSub = repo.authUserIdStream().listen((userId) {
      if (userId == null && !_isDemoSession) {
        state = const AsyncData(AuthStateSnapshot.unauthenticated());
      }
    });
    ref.onDispose(() {
      _authSub?.cancel();
    });

    final userId = repo.currentUserId();
    if (userId != null) {
      final profile = await repo.fetchProfile();
      if (profile != null) {
        _isDemoSession = false;
        if (!profile.hasPin) {
          return AuthStateSnapshot(
            status: AuthFlowStatus.needsPinSetup,
            profile: profile,
          );
        }
        // Returning signed-in users enter the app directly without a launch PIN gate.
        return AuthStateSnapshot(
          status: AuthFlowStatus.authenticated,
          profile: profile,
        );
      }
    }

    if (instantDemo && !_explicitlySignedOut) {
      final demoRepo = ref.read(demoSandboxProvider);
      var demoProfile = await demoRepo.fetchProfile();
      if (demoProfile == null) {
        await demoRepo.signInWithEmail(
          email: 'demo@gmail.com',
          password: 'demo',
        );
        demoProfile = await demoRepo.fetchProfile();
      }
      _isDemoSession = true;
      await Future<void>.delayed(Duration.zero);
      ref.read(demoSandboxActiveProvider.notifier).setActive(true);
      return AuthStateSnapshot(
        status: AuthFlowStatus.authenticated,
        profile: demoProfile,
      );
    }

    return const AuthStateSnapshot.unauthenticated();
  }

  Future<void> refreshProfile({bool unlockIfHasPin = false}) async {
    final repo = _activeAuthRepo;
    final userId = repo.currentUserId();
    if (userId == null) {
      state = const AsyncData(AuthStateSnapshot.unauthenticated());
      return;
    }

    final profile = await repo.fetchProfile();
    if (profile == null) {
      state = const AsyncData(AuthStateSnapshot.unauthenticated());
      return;
    }

    if (!profile.hasPin) {
      state = AsyncData(
        AuthStateSnapshot(
          status: AuthFlowStatus.needsPinSetup,
          profile: profile,
        ),
      );
      return;
    }

    final currentStatus = state.asData?.value.status;
    final nextStatus = unlockIfHasPin ||
            currentStatus == AuthFlowStatus.authenticated ||
            currentStatus == AuthFlowStatus.needsPinSetup
        ? AuthFlowStatus.authenticated
        : AuthFlowStatus.locked;

    state = AsyncData(
      AuthStateSnapshot(status: nextStatus, profile: profile),
    );
  }

  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    _explicitlySignedOut = false;
    final repo = ref.read(authRepositoryProvider);
    final supportsBypass =
        repo is SupabaseAuthRepository || repo is UnconfiguredAuthRepository;

    if (AppConfig.allowAnyLogin && supportsBypass) {
      final trimmedEmail = email.trim();
      final canTrySupabase = repo is SupabaseAuthRepository &&
          trimmedEmail.contains('@') &&
          password.length >= 6;
      if (canTrySupabase) {
        try {
          await repo.signInWithEmail(email: email, password: password);
          _isDemoSession = false;
          ref.read(demoSandboxActiveProvider.notifier).setActive(false);
          await refreshProfile(unlockIfHasPin: true);
          return;
        } catch (_) {
          // Fall through into demo sandbox when allowAnyLogin is enabled.
        }
      }

      _isDemoSession = true;
      final demoRepo = ref.read(demoSandboxProvider);
      await demoRepo.signInWithEmail(email: email, password: password);
      ref.read(demoSandboxActiveProvider.notifier).setActive(true);
      await refreshProfile(unlockIfHasPin: true);
      return;
    }

    _isDemoSession = false;
    await repo.signInWithEmail(email: email, password: password);
    await refreshProfile(unlockIfHasPin: true);
  }

  Future<SignUpResult> signUp({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  }) async {
    _explicitlySignedOut = false;
    final repo = ref.read(authRepositoryProvider);
    final supportsBypass =
        repo is SupabaseAuthRepository || repo is UnconfiguredAuthRepository;

    if (AppConfig.allowAnyLogin && supportsBypass) {
      if (repo is SupabaseAuthRepository) {
        try {
          final result = await repo.signUpWithEmail(
            email: email,
            password: password,
            fullName: fullName,
            phone: phone,
          );
          if (!result.requiresEmailConfirmation) {
            _isDemoSession = false;
            ref.read(demoSandboxActiveProvider.notifier).setActive(false);
            await refreshProfile(unlockIfHasPin: true);
            return result;
          }
        } catch (_) {
          // Fall through into demo sandbox when allowAnyLogin is enabled.
        }
      }

      _isDemoSession = true;
      final demoRepo = ref.read(demoSandboxProvider);
      final result = await demoRepo.signUpWithEmail(
        email: email,
        password: password,
        fullName: fullName,
        phone: phone,
      );
      ref.read(demoSandboxActiveProvider.notifier).setActive(true);
      await refreshProfile(unlockIfHasPin: true);
      return result;
    }

    final result = await repo.signUpWithEmail(
      email: email,
      password: password,
      fullName: fullName,
      phone: phone,
    );
    if (!result.requiresEmailConfirmation) {
      await refreshProfile(unlockIfHasPin: true);
    }
    return result;
  }

  Future<void> updateProfile({
    required String fullName,
    String? language,
  }) async {
    final repo = _activeAuthRepo;
    await repo.updateProfile(
      fullName: fullName,
      language: language,
    );
    await refreshProfile(unlockIfHasPin: false);
  }

  Future<void> setPin(String pin) async {
    final repo = _activeAuthRepo;
    await repo.setPin(pin);
    final storage = ref.read(secureStorageProvider);
    if (await storage.isBiometricEnabled()) {
      await storage.write(kBiometricCachedPinKey, pin);
    } else {
      await storage.delete(kBiometricCachedPinKey);
    }
    await refreshProfile(unlockIfHasPin: true);
  }

  /// Enters the pre-seeded Demo Account directly without requiring Email/Password.
  Future<void> continueAsDemo() async {
    _explicitlySignedOut = false;
    _isDemoSession = true;
    final demoRepo = ref.read(demoSandboxProvider);
    var demoProfile = await demoRepo.fetchProfile();
    if (demoProfile == null) {
      await demoRepo.signInWithEmail(email: 'demo@gmail.com', password: 'demo');
      demoProfile = await demoRepo.fetchProfile();
    }
    ref.read(demoSandboxActiveProvider.notifier).setActive(true);
    state = AsyncData(
      AuthStateSnapshot(
        status: AuthFlowStatus.authenticated,
        profile: demoProfile,
      ),
    );
  }

  /// Verifies the active session's 6-digit PIN (works in both Supabase and Demo mode).
  Future<bool> verifyPin(String pin) => _activeAuthRepo.verifyPin(pin);

  Future<void> unlockWithPin(String pin) async {
    final repo = _activeAuthRepo;
    final ok = await repo.verifyPin(pin);
    if (!ok) {
      throw const AuthFailure(AuthFailureCode.wrongPin);
    }
    final storage = ref.read(secureStorageProvider);
    if (await storage.isBiometricEnabled()) {
      await storage.write(kBiometricCachedPinKey, pin);
    }
    final current = state.asData?.value;
    if (current != null) {
      state = AsyncData(
        current.copyWith(status: AuthFlowStatus.authenticated),
      );
    }
  }

  Future<String?> authorizeTransferWithBiometrics(String localizedReason) async {
    final bioService = ref.read(biometricServiceProvider);
    final storage = ref.read(secureStorageProvider);
    final cachedPin = await storage.read(kBiometricCachedPinKey);
    if (cachedPin == null || cachedPin.length != 6) {
      return null;
    }
    _isBiometricPromptActive = true;
    try {
      final ok = await bioService.authenticate(localizedReason: localizedReason);
      return ok ? cachedPin : null;
    } finally {
      _isBiometricPromptActive = false;
      _pausedAt = null;
    }
  }

  Future<bool> unlockWithBiometrics(String localizedReason) async {
    final bioService = ref.read(biometricServiceProvider);
    _isBiometricPromptActive = true;
    try {
      final ok = await bioService.authenticate(localizedReason: localizedReason);
      if (ok) {
        final current = state.asData?.value;
        if (current != null) {
          state = AsyncData(
            current.copyWith(status: AuthFlowStatus.authenticated),
          );
        }
      }
      return ok;
    } finally {
      _isBiometricPromptActive = false;
      _pausedAt = null;
    }
  }

  void onAppPaused() {
    if (_isBiometricPromptActive) return;
    final current = state.asData?.value;
    if (current?.status == AuthFlowStatus.authenticated) {
      _pausedAt ??= ref.read(appClockProvider)();
    }
  }

  void onAppResumed() {
    _pausedAt = null;
    // Keep app unlocked when returning from background; sensitive transfers,
    // card updates, and cash withdrawals prompt for PIN individually.
  }

  void lockApp() {
    final current = state.asData?.value;
    if (current != null && current.profile?.hasPin == true) {
      state = AsyncData(current.copyWith(status: AuthFlowStatus.locked));
    }
  }

  Future<void> signOut() async {
    try {
      await ref
          .read(pushNotificationServiceProvider)
          .unregisterOnSignOut(ref.read(pushRepositoryProvider));
    } catch (_) {
      // Never block sign-out if push unregistration fails offline.
    }
    await _activeAuthRepo.signOut();
    _isDemoSession = false;
    _explicitlySignedOut = true;
    ref.read(demoSandboxActiveProvider.notifier).setActive(false);
    await ref.read(secureStorageProvider).delete(kBiometricCachedPinKey);
    _pausedAt = null;
    state = const AsyncData(AuthStateSnapshot.unauthenticated());
  }
}

final authControllerProvider =
    AsyncNotifierProvider<AuthController, AuthStateSnapshot>(
  AuthController.new,
);

/// Bridges Riverpod auth state & splash readiness changes into [GoRouter.refreshListenable].
class RouterRefreshNotifier extends ChangeNotifier {
  RouterRefreshNotifier(Ref ref) {
    _authSub = ref.listen<AsyncValue<AuthStateSnapshot>>(
      authControllerProvider,
      (_, _) => notifyListeners(),
    );
    _splashSub = ref.listen<bool>(
      splashHoldReadyProvider,
      (_, _) => notifyListeners(),
    );
  }

  late final ProviderSubscription<AsyncValue<AuthStateSnapshot>> _authSub;
  late final ProviderSubscription<bool> _splashSub;

  @override
  void dispose() {
    _authSub.close();
    _splashSub.close();
    super.dispose();
  }
}

