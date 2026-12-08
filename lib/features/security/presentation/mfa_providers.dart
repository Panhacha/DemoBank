import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/notifications/presentation/push_providers.dart';
import 'package:demo_bank_app/features/security/data/supabase_mfa_repository.dart';
import 'package:demo_bank_app/features/security/domain/mfa_models.dart';
import 'package:demo_bank_app/features/security/domain/mfa_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final mfaRepositoryProvider = Provider<MfaRepository>((ref) {
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return SupabaseMfaRepository(Supabase.instance.client);
  }
  return const EmptyMfaRepository();
});

final mfaStatusProvider =
    AsyncNotifierProvider<MfaStatusNotifier, MfaStatusSummary>(
  MfaStatusNotifier.new,
  retry: (retryCount, error) => null,
);

class MfaStatusNotifier extends AsyncNotifier<MfaStatusSummary> {
  @override
  Future<MfaStatusSummary> build() async {
    final authStatus = ref.watch(
      authControllerProvider.select((a) => a.asData?.value.status),
    );
    if (authStatus != AuthFlowStatus.authenticated) {
      return const MfaStatusSummary(
        mfaEnabled: false,
        isDeviceRemembered: false,
        unusedRecoveryCodes: 0,
      );
    }
    final deviceId =
        await ref.read(pushNotificationServiceProvider).getOrCreateDeviceId();
    return ref.watch(mfaRepositoryProvider).getMfaStatus(deviceId: deviceId);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final deviceId =
          await ref.read(pushNotificationServiceProvider).getOrCreateDeviceId();
      return ref.read(mfaRepositoryProvider).getMfaStatus(deviceId: deviceId);
    });
  }
}

