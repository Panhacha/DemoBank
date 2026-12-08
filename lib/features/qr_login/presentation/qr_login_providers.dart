import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/core/demo/demo_sandbox.dart';
import 'package:demo_bank_app/features/qr_login/data/supabase_qr_login_repository.dart';
import 'package:demo_bank_app/features/qr_login/domain/qr_login_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final qrLoginRepositoryProvider = Provider<QrLoginRepository>((ref) {
  if (ref.watch(demoSandboxActiveProvider)) {
    return ref.watch(demoSandboxProvider);
  }
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return SupabaseQrLoginRepository(Supabase.instance.client);
  }
  return const EmptyQrLoginRepository();
});
