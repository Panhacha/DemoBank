import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:demo_bank_app/features/profile/data/profile_repository.dart';
import 'package:demo_bank_app/features/profile/data/supabase_profile_repository.dart';
import 'package:demo_bank_app/features/profile/domain/account_detailed_info.dart';
import 'package:demo_bank_app/features/profile/domain/contact_verification_result.dart';
import 'package:demo_bank_app/features/profile/domain/customer_profile.dart';
import 'package:demo_bank_app/features/profile/domain/profile_change_request.dart';
import 'package:demo_bank_app/features/profile/domain/profile_history_item.dart';

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return SupabaseProfileRepository();
});

class CustomerProfileNotifier extends AsyncNotifier<CustomerProfile> {
  @override
  Future<CustomerProfile> build() async {
    final repo = ref.watch(profileRepositoryProvider);
    return await repo.getProfile();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(profileRepositoryProvider);
      return await repo.getProfile();
    });
  }

  Future<void> updateBasic({
    String? displayName,
    String? gender,
    String? nationality,
    String? addressLine,
    String? sangkatCommune,
    String? khanDistrict,
    String? province,
    String? country,
    String? postalCode,
  }) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(profileRepositoryProvider);
      final updated = await repo.updateProfileBasic(
        displayName: displayName,
        gender: gender,
        nationality: nationality,
        addressLine: addressLine,
        sangkatCommune: sangkatCommune,
        khanDistrict: khanDistrict,
        province: province,
        country: country,
        postalCode: postalCode,
      );
      ref.invalidate(profileHistoryProvider);
      return updated;
    });
  }

  Future<void> uploadAvatar(Uint8List imageBytes, String fileExt) async {
    final repo = ref.read(profileRepositoryProvider);
    await repo.uploadAvatar(imageBytes, fileExt);
    await refresh();
    ref.invalidate(profileHistoryProvider);
  }

  Future<void> removeAvatar() async {
    final repo = ref.read(profileRepositoryProvider);
    await repo.removeAvatar();
    await refresh();
    ref.invalidate(profileHistoryProvider);
  }

  Future<ContactVerificationResult> requestContactChange({
    required String channel,
    required String newValue,
  }) async {
    final repo = ref.read(profileRepositoryProvider);
    return await repo.requestContactChange(channel: channel, newValue: newValue);
  }

  Future<bool> verifyContactChange({
    required String requestId,
    required String otp,
    String? stepUpToken,
  }) async {
    final repo = ref.read(profileRepositoryProvider);
    final success = await repo.verifyContactChange(
      requestId: requestId,
      otp: otp,
      stepUpToken: stepUpToken,
    );
    if (success) {
      await refresh();
      ref.invalidate(profileHistoryProvider);
      ref.invalidate(profileChangeRequestsProvider);
    }
    return success;
  }

  Future<String> submitIdentityChangeRequest({
    required Map<String, dynamic> newValues,
    required String reason,
    String? docPath,
  }) async {
    final repo = ref.read(profileRepositoryProvider);
    final id = await repo.requestIdentityChange(
      newValues: newValues,
      reason: reason,
      docPath: docPath,
    );
    ref.invalidate(profileChangeRequestsProvider);
    return id;
  }
}

final customerProfileProvider =
    AsyncNotifierProvider<CustomerProfileNotifier, CustomerProfile>(() {
  return CustomerProfileNotifier();
});

final profileHistoryProvider =
    FutureProvider<List<ProfileHistoryItem>>((ref) async {
  final repo = ref.watch(profileRepositoryProvider);
  return await repo.getProfileHistory();
});

final profileChangeRequestsProvider =
    FutureProvider<List<ProfileChangeRequest>>((ref) async {
  final repo = ref.watch(profileRepositoryProvider);
  return await repo.getChangeRequests();
});

final accountDetailedInfoProvider =
    FutureProvider.family<AccountDetailedInfo, String>((ref, accountId) async {
  final repo = ref.watch(profileRepositoryProvider);
  return await repo.getAccountDetailedInfo(accountId);
});
