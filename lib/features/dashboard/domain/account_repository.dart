import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';

/// Repository contract for user account management and balance Realtime updates.
///
/// Balance alterations occur exclusively via Postgres `SECURITY DEFINER` RPCs.
abstract class AccountRepository {
  Future<List<BankAccount>> fetchAccounts();

  /// Emits whenever any of the user's account rows change in Realtime.
  Stream<void> watchAccountChanges(String userId);

  /// Opens a new bank account with the chosen type, currency, and optional nickname.
  Future<BankAccount> openAccount({
    required AccountType type,
    required CurrencyCode currency,
    String? nickname,
  });

  /// Updates the user-friendly nickname for an account.
  Future<void> updateNickname({
    required String accountId,
    required String nickname,
  });

  /// Marks the designated account as primary.
  Future<void> setPrimaryAccount({
    required String accountId,
  });

  /// Freezes an active account with 6-digit PIN verification.
  Future<void> freezeAccount({
    required String accountId,
    required String pin,
  });

  /// Unfreezes a frozen account with 6-digit PIN verification.
  Future<void> unfreezeAccount({
    required String accountId,
    required String pin,
  });

  /// Closes an account with 6-digit PIN verification (fails if balance > 0).
  Future<void> closeAccount({
    required String accountId,
    required String pin,
  });
}
