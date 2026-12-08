import 'dart:async';

import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/core/demo/demo_sandbox.dart';
import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/transfer/data/supabase_transfer_repository.dart';
import 'package:demo_bank_app/features/transfer/domain/saved_contact.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final transferRepositoryProvider = Provider<TransferRepository>((ref) {
  if (ref.watch(demoSandboxActiveProvider)) {
    return ref.watch(demoSandboxProvider);
  }
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return SupabaseTransferRepository(Supabase.instance.client);
  }
  return const EmptyTransferRepository();
});

class ContactsNotifier extends AsyncNotifier<List<SavedContact>> {
  @override
  Future<List<SavedContact>> build() async {
    final authStatus = ref.watch(
      authControllerProvider.select((async) => async.asData?.value.status),
    );
    if (authStatus != AuthFlowStatus.authenticated) {
      return const [];
    }
    return ref.read(transferRepositoryProvider).fetchContacts();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(transferRepositoryProvider).fetchContacts(),
    );
  }

  Future<SavedContact> addContact({
    required String contactName,
    required String accountNo,
  }) async {
    final saved = await ref.read(transferRepositoryProvider).addContact(
          contactName: contactName,
          accountNo: accountNo,
        );
    await refresh();
    return saved;
  }

  Future<void> deleteContact(String contactId) async {
    await ref.read(transferRepositoryProvider).deleteContact(contactId);
    final current = state.asData?.value;
    if (current != null) {
      state = AsyncData(current.where((c) => c.id != contactId).toList());
    } else {
      await refresh();
    }
  }
}

final contactsProvider =
    AsyncNotifierProvider<ContactsNotifier, List<SavedContact>>(
  ContactsNotifier.new,
);

/// Whether a verified PIN is cached in secure storage for biometric transfer
/// authorization.
final biometricTransferReadyProvider = FutureProvider<bool>((ref) async {
  final enabled = await ref.watch(biometricEnabledProvider.future);
  if (!enabled) return false;
  final cachedPin = await ref.read(secureStorageProvider).read(
        kBiometricCachedPinKey,
      );
  return cachedPin != null && cachedPin.length == 6;
});

