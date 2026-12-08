import 'dart:typed_data';
import 'package:demo_bank_app/features/profile/domain/account_certificate.dart';
import 'package:demo_bank_app/features/profile/domain/account_detailed_info.dart';
import 'package:demo_bank_app/features/profile/domain/contact_verification_result.dart';
import 'package:demo_bank_app/features/profile/domain/customer_profile.dart';
import 'package:demo_bank_app/features/profile/domain/profile_change_request.dart';
import 'package:demo_bank_app/features/profile/domain/profile_history_item.dart';

abstract class ProfileRepository {
  Future<CustomerProfile> getProfile();

  Future<CustomerProfile> updateProfileBasic({
    String? displayName,
    String? gender,
    String? nationality,
    String? addressLine,
    String? sangkatCommune,
    String? khanDistrict,
    String? province,
    String? country,
    String? postalCode,
  });

  Future<String> uploadAvatar(Uint8List imageBytes, String fileExt);

  Future<void> removeAvatar();

  Future<ContactVerificationResult> requestContactChange({
    required String channel,
    required String newValue,
  });

  Future<bool> verifyContactChange({
    required String requestId,
    required String otp,
    String? stepUpToken,
  });

  Future<String> requestIdentityChange({
    required Map<String, dynamic> newValues,
    required String reason,
    String? docPath,
  });

  Future<List<ProfileHistoryItem>> getProfileHistory({int limit = 50});

  Future<List<ProfileChangeRequest>> getChangeRequests();

  Future<bool> cancelChangeRequest(String requestId);

  // Phase 2: Account Details, Limits, Certificate & Closure
  Future<AccountDetailedInfo> getAccountDetailedInfo(String accountId);

  Future<String> revealAccountNumber(String accountId, {String? stepUpToken});

  Future<AccountCertificate> generateCertificate(String accountId, {String? purpose});

  Future<bool> closeAccount(String accountId, {required String reason, required String pin});
}
