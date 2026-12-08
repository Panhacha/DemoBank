import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/features/accounts/presentation/widgets/account_action_pin_sheet.dart';
import 'package:demo_bank_app/features/accounts/presentation/widgets/account_status_chip.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Screen detailing a specific bank account with nickname editing,
/// primary designation, freeze/unfreeze, and balance-guarded account closure.
class AccountDetailScreen extends ConsumerStatefulWidget {
  const AccountDetailScreen({
    super.key,
    required this.accountId,
  });

  final String accountId;

  @override
  ConsumerState<AccountDetailScreen> createState() =>
      _AccountDetailScreenState();
}

class _AccountDetailScreenState extends ConsumerState<AccountDetailScreen> {
  bool _isActionBusy = false;

  Future<void> _copyAccountNumber(String number) async {
    final l10n = AppLocalizations.of(context);
    await Clipboard.setData(ClipboardData(text: number));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.accountNumberCopied),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _showEditNicknameDialog(BankAccount account) async {
    final l10n = AppLocalizations.of(context);
    final controller = TextEditingController(text: account.nickname ?? '');

    final newNickname = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.editNicknameTitle),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            hintText: l10n.accountNicknameHint,
            labelText: l10n.accountNicknameLabel,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: Text(l10n.cancelButton),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: Text(l10n.saveButton),
          ),
        ],
      ),
    );

    if (newNickname != null && mounted) {
      try {
        await ref.read(accountsProvider.notifier).updateNickname(
              accountId: account.id,
              nickname: newNickname,
            );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.nicknameUpdatedSuccess)),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString()),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  Future<void> _handleSetPrimary(BankAccount account) async {
    final l10n = AppLocalizations.of(context);
    setState(() => _isActionBusy = true);
    try {
      await ref
          .read(accountsProvider.notifier)
          .setPrimaryAccount(accountId: account.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.setPrimaryAccountSuccess),
          backgroundColor: const Color(0xFF10B981),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => _isActionBusy = false);
    }
  }

  Future<void> _handleFreeze(BankAccount account) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await AccountActionPinSheet.show(
      context,
      title: l10n.freezeAccountConfirmTitle,
      message: l10n.freezeAccountConfirmMessage,
      onConfirmPin: (pin) => ref
          .read(accountsProvider.notifier)
          .freezeAccount(accountId: account.id, pin: pin),
    );

    if (confirmed == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.accountFrozenSuccess),
          backgroundColor: const Color(0xFFF59E0B),
        ),
      );
    }
  }

  Future<void> _handleUnfreeze(BankAccount account) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await AccountActionPinSheet.show(
      context,
      title: l10n.unfreezeAccountConfirmTitle,
      message: l10n.unfreezeAccountConfirmMessage,
      onConfirmPin: (pin) => ref
          .read(accountsProvider.notifier)
          .unfreezeAccount(accountId: account.id, pin: pin),
    );

    if (confirmed == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.accountUnfrozenSuccess),
          backgroundColor: const Color(0xFF10B981),
        ),
      );
    }
  }

  Future<void> _handleClose(BankAccount account) async {
    final l10n = AppLocalizations.of(context);

    // Business rule: Cannot close account if balance > 0
    if (!account.balance.isZero && !account.balance.isNegative) {
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.warning_amber_rounded, size: 40, color: Colors.orange),
          title: Text(l10n.closeAccountButton),
          content: Text(l10n.accountErrorPositiveBalance),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(l10n.doneButton),
            ),
          ],
        ),
      );
      return;
    }

    final confirmed = await AccountActionPinSheet.show(
      context,
      title: l10n.closeAccountConfirmTitle,
      message: l10n.closeAccountConfirmMessage,
      onConfirmPin: (pin) => ref
          .read(accountsProvider.notifier)
          .closeAccount(accountId: account.id, pin: pin),
    );

    if (confirmed == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.accountClosedSuccess),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final accounts = ref.watch(accountsProvider).asData?.value ?? [];
    final account = accounts.cast<BankAccount?>().firstWhere(
          (a) => a?.id == widget.accountId,
          orElse: () => null,
        );

    if (account == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.accountDetailTitle)),
        body: Center(
          child: Text(
            l10n.accountErrorNotFound,
            style: theme.textTheme.bodyLarge,
          ),
        ),
      );
    }

    final dateFormat = DateFormat.yMMMMd(Localizations.localeOf(context).languageCode);
    final openedDate = dateFormat.format(account.createdAt);

    return Scaffold(
      appBar: AppBar(
        title: Text(account.displayName),
        actions: [
          IconButton(
            onPressed: () => _copyAccountNumber(account.effectiveAccountNumber),
            tooltip: l10n.accountNumberCopied,
            icon: const Icon(Icons.copy_rounded, size: 20),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Hero Balance Card
              GlassContainer(
                borderRadius: 24,
                padding: const EdgeInsets.all(22),
                color: isDark ? const Color(0xFF141518) : Colors.white,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            AccountStatusChip(status: account.status),
                            if (account.isPrimary) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.12)
                                      : colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  l10n.primaryAccountBadge,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? Colors.white
                                        : colorScheme.onPrimaryContainer,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF1E2129)
                                : colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            account.currency.code,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      l10n.availableBalanceLabel,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: isDark ? const Color(0xFF9E9EA7) : Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      account.balance.formatBanking(),
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : Colors.black,
                      ),
                    ),
                    const SizedBox(height: 14),
                    InkWell(
                      onTap: () => _copyAccountNumber(account.effectiveAccountNumber),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              account.maskedAccountNo,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: isDark ? Colors.white70 : Colors.black87,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.2,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              Icons.copy_rounded,
                              size: 15,
                              color: isDark ? Colors.white54 : Colors.black54,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Account Details Info Card
              Text(
                l10n.accountSummaryTitle,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Column(
                    children: [
                      _DetailRow(
                        label: l10n.accountNumberTitle,
                        value: account.formattedAccountNo,
                        trailing: IconButton(
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              _copyAccountNumber(account.effectiveAccountNumber),
                        ),
                      ),
                      const Divider(height: 16),
                      _DetailRow(
                        label: l10n.accountNicknameLabel,
                        value: account.nickname ?? '-',
                        trailing: IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _showEditNicknameDialog(account),
                        ),
                      ),
                      const Divider(height: 16),
                      _DetailRow(
                        label: l10n.accountTypeLabel,
                        value: account.type.localizedName(l10n),
                      ),
                      const Divider(height: 16),
                      _DetailRow(
                        label: l10n.accountCurrencyLabel,
                        value: '${account.currency.code} (${account.currency.symbol})',
                      ),
                      const Divider(height: 16),
                      _DetailRow(
                        label: l10n.openedOnLabel,
                        value: openedDate,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 28),

              // Account Management Actions
              if (account.status != AccountStatus.closed) ...[
                // Set Primary Button
                if (!account.isPrimary && account.status == AccountStatus.active) ...[
                  OutlinedButton.icon(
                    onPressed: _isActionBusy ? null : () => _handleSetPrimary(account),
                    icon: const Icon(Icons.star_outline_rounded),
                    label: Text(l10n.setPrimaryAccountButton),
                    style: OutlinedButton.styleFrom(
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // Freeze or Unfreeze Button
                if (account.status == AccountStatus.active)
                  OutlinedButton.icon(
                    onPressed: _isActionBusy ? null : () => _handleFreeze(account),
                    icon: const Icon(Icons.ac_unit_rounded, color: Color(0xFFF59E0B)),
                    label: Text(
                      l10n.freezeAccountButton,
                      style: const TextStyle(color: Color(0xFFF59E0B)),
                    ),
                    style: OutlinedButton.styleFrom(
                      shape: const StadiumBorder(),
                      side: const BorderSide(color: Color(0xFFF59E0B)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  )
                else if (account.status == AccountStatus.frozen)
                  FilledButton.icon(
                    onPressed: _isActionBusy ? null : () => _handleUnfreeze(account),
                    icon: const Icon(Icons.lock_open_rounded),
                    label: Text(l10n.unfreezeAccountButton),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                const SizedBox(height: 12),

                // Close Account Button
                OutlinedButton.icon(
                  onPressed: _isActionBusy ? null : () => _handleClose(account),
                  icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444)),
                  label: Text(
                    l10n.closeAccountButton,
                    style: const TextStyle(color: Color(0xFFEF4444)),
                  ),
                  style: OutlinedButton.styleFrom(
                    shape: const StadiumBorder(),
                    side: const BorderSide(color: Color(0xFFEF4444)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ],
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.trailing,
  });

  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: isDark ? const Color(0xFF9E9EA7) : colorScheme.onSurfaceVariant,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 4),
                trailing!,
              ],
            ],
          ),
        ],
      ),
    );
  }
}
