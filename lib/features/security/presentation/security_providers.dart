import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/security/data/device_security_service.dart';
import 'package:demo_bank_app/features/security/data/supabase_security_repository.dart';
import 'package:demo_bank_app/features/security/domain/security_models.dart';
import 'package:demo_bank_app/features/security/domain/security_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final securityRepositoryProvider = Provider<SecurityRepository>((ref) {
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return SupabaseSecurityRepository(Supabase.instance.client);
  }
  return const EmptySecurityRepository();
});

final deviceSecurityServiceProvider = Provider<DeviceSecurityService>((ref) {
  return DeviceSecurityService(
    secureStorage: ref.watch(secureStorageProvider),
  );
});

/// Clearly marked MOCK SMS OTP gateway (never sends real SMS messages).
final smsOtpGatewayProvider = Provider<SmsOtpGateway>((ref) {
  final repo = ref.watch(securityRepositoryProvider);
  return MockSmsOtpGateway((channel) => repo.requestMockPinResetOtp(channel: channel));
});

/// Detects rooted/jailbroken devices (demo rule: warn user, never block).
final isDeviceRootedProvider = FutureProvider<bool>((ref) {
  return ref.watch(deviceSecurityServiceProvider).isDeviceRootedOrJailbroken();
});

/// In-memory 5-minute step-up authorization token (NEVER persisted to disk).
final stepUpTokenProvider = NotifierProvider<StepUpTokenNotifier, StepUpToken?>(
  StepUpTokenNotifier.new,
);

class StepUpTokenNotifier extends Notifier<StepUpToken?> {
  @override
  StepUpToken? build() {
    // Clear in-memory step-up token automatically on sign-out or lock
    final status = ref.watch(
      authControllerProvider.select((a) => a.asData?.value.status),
    );
    if (status != AuthFlowStatus.authenticated) return null;
    return null;
  }

  void setToken(StepUpToken token) {
    state = token;
  }

  void clear() {
    state = null;
  }

  StepUpToken? validTokenFor(String action) {
    final current = state;
    if (current == null) return null;
    if (!current.isValidFor(action)) {
      state = null;
      return null;
    }
    return current;
  }
}

/// Safe server-side security status (`get_my_security_status` RPC).
final userSecurityStatusProvider =
    AsyncNotifierProvider<UserSecurityStatusNotifier, UserSecurityStatus>(
  UserSecurityStatusNotifier.new,
  retry: (retryCount, error) => null,
);

class UserSecurityStatusNotifier extends AsyncNotifier<UserSecurityStatus> {
  @override
  Future<UserSecurityStatus> build() async {
    final authStatus = ref.watch(
      authControllerProvider.select((a) => a.asData?.value.status),
    );
    if (authStatus != AuthFlowStatus.authenticated) {
      return const UserSecurityStatus(
        hasPin: false,
        pinAttempts: 0,
        lockoutRemainingSeconds: 0,
        biometricEnabled: false,
        mfaEnabled: false,
        securityLevel: 1,
        accountStatus: 'active',
      );
    }
    return ref.watch(securityRepositoryProvider).getSecurityStatus();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(securityRepositoryProvider).getSecurityStatus(),
    );
  }
}

