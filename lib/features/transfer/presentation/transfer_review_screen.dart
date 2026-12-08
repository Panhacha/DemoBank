import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/presentation/notifications_providers.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_receipt.dart';
import 'package:demo_bank_app/features/transfer/presentation/transfer_providers.dart';
import 'package:demo_bank_app/features/transfer/presentation/widgets/pin_confirm_sheet.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class TransferReviewScreen extends ConsumerStatefulWidget {
  const TransferReviewScreen({
    super.key,
    required this.args,
  });

  final TransferReviewArgs args;

  @override
  ConsumerState<TransferReviewScreen> createState() =>
      _TransferReviewScreenState();
}

class _TransferReviewScreenState extends ConsumerState<TransferReviewScreen> {
  bool _saveToContacts = false;
  bool _isSubmitting = false;
  String? _errorMessage;

  Future<void> _confirmAndSend() async {
    if (_isSubmitting) return;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final formattedAmount = widget.args.amount.format(locale: locale);

    setState(() {
      _errorMessage = null;
    });

    final result = await PinConfirmSheet.show(
      context,
      formattedAmount: formattedAmount,
      onAuthorizePin: (pin) {
        final repo = ref.read(transferRepositoryProvider);
        if (widget.args.recipient.isInterbank) {
          return repo.transferInterbank(
            fromAccountId: widget.args.fromAccount.id,
            toBankCode: widget.args.recipient.bankCode!,
            toAccountNo: widget.args.recipient.accountNo,
            toName: widget.args.recipient.ownerName,
            amount: widget.args.amount,
            note: widget.args.note,
            pin: pin,
          );
        }
        return repo.transferFunds(
          fromAccountId: widget.args.fromAccount.id,
          toAccountNo: widget.args.recipient.accountNo,
          amount: widget.args.amount,
          note: widget.args.note,
          pin: pin,
        );
      },
    );

    if (!mounted || result == null) return;

    switch (result) {
      case PinConfirmFailed(:final failure):
        setState(() {
          _errorMessage = failure.localizedMessage(l10n);
        });
      case PinConfirmAuthorized(:final transactionId, :final verifiedPin):
        setState(() {
          _isSubmitting = true;
        });
        try {
          final storage = ref.read(secureStorageProvider);
          if (await storage.isBiometricEnabled()) {
            await storage.write(kBiometricCachedPinKey, verifiedPin);
            ref.invalidate(biometricTransferReadyProvider);
          }

          if (_saveToContacts) {
            try {
              await ref.read(contactsProvider.notifier).addContact(
                    contactName: widget.args.recipient.ownerName,
                    accountNo: widget.args.recipient.accountNo,
                  );
            } catch (_) {
              // Contact save failure must not block displaying a completed transfer receipt.
            }
          }

          final isKm = locale == 'km';
          final notif = NotificationItem(
            id: 'notif-$transactionId',
            title: isKm ? 'ផ្ទេរប្រាក់ជោគជ័យ' : 'Transfer Sent',
            body: isKm
                ? 'អ្នកបានផ្ទេរប្រាក់ ${widget.args.amount.formatBanking(locale: locale)} ទៅកាន់ ${widget.args.recipient.ownerName} (${widget.args.recipient.formattedAccountNo}) ជោគជ័យ។'
                : 'You successfully transferred ${widget.args.amount.formatBanking(locale: locale)} to ${widget.args.recipient.ownerName} (${widget.args.recipient.formattedAccountNo}).',
            timestamp: DateTime.now(),
            isRead: false,
          );
          ref.read(notificationsProvider.notifier).addNotification(notif);

          await Future.wait([
            ref.read(accountsProvider.notifier).refresh(),
            ref.read(recentTransactionsProvider.notifier).refresh(),
          ]);

          if (!mounted) return;
          context.go(
            AppRoutes.transferReceipt,
            extra: TransferReceipt(
              transactionId: transactionId,
              fromAccountNo: widget.args.fromAccount.accountNo,
              toAccountNo: widget.args.recipient.accountNo,
              recipientName: widget.args.recipient.ownerName,
              amount: widget.args.amount,
              createdAt: DateTime.now(),
              note: widget.args.note,
            ),
          );
        } finally {
          if (mounted) {
            setState(() {
              _isSubmitting = false;
            });
          }
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final contacts = ref.watch(contactsProvider).asData?.value ?? const [];
    final alreadyInContacts = contacts.any(
      (c) => c.accountNo == widget.args.recipient.accountNo,
    );

    final isDark = theme.brightness == Brightness.dark;
    final isKm = locale == 'km';

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.reviewTransferTitle),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF131722) : Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : colorScheme.outlineVariant.withValues(alpha: 0.5),
                  ),
                  boxShadow: [
                    if (!isDark)
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                  ],
                ),
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          l10n.amountLabel,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: isDark ? Colors.white70 : colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Center(
                      child: Text(
                        widget.args.amount.format(locale: locale),
                        style: theme.textTheme.headlineLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : colorScheme.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Divider(
                      height: 1,
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : colorScheme.outlineVariant.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 20),
                    _ReviewRow(
                      label: l10n.receiptFromAccountLabel,
                      value:
                          '${widget.args.fromAccount.formattedAccountNo} (${widget.args.fromAccount.currency.code})',
                    ),
                    const SizedBox(height: 14),
                    _ReviewRow(
                      label: l10n.receiptRecipientLabel,
                      value: widget.args.recipient.isInterbank
                          ? '${widget.args.recipient.ownerName} (${widget.args.recipient.bankCode})'
                          : widget.args.recipient.ownerName,
                    ),
                    const SizedBox(height: 14),
                    _ReviewRow(
                      label: l10n.receiptToAccountLabel,
                      value:
                          '${widget.args.recipient.formattedAccountNo} (${widget.args.recipient.currency.code})',
                    ),
                    const SizedBox(height: 14),
                    _ReviewRow(
                      label: isKm ? 'កម្រៃសេវា' : 'Transfer Fee',
                      value: isKm ? 'ឥតគិតថ្លៃ (Free)' : 'Free (\$0.00)',
                      isHighlighted: true,
                    ),
                    if (widget.args.note != null &&
                        widget.args.note!.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _ReviewRow(
                        label: l10n.receiptNoteLabel,
                        value: widget.args.note!,
                      ),
                    ],
                  ],
                ),
              ),
              if (!alreadyInContacts) ...[
                const SizedBox(height: 12),
                SwitchListTile.adaptive(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  title: Text(l10n.saveToContactsLabel),
                  value: _saveToContacts,
                  onChanged: _isSubmitting
                      ? null
                      : (value) => setState(() => _saveToContacts = value),
                ),
              ],
              if (_errorMessage != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF26151A) : colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFFF87171).withValues(alpha: 0.25)
                          : Colors.transparent,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline,
                        color: isDark ? const Color(0xFFF87171) : colorScheme.onErrorContainer,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: isDark ? const Color(0xFFF87171) : colorScheme.onErrorContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 14,
                    color: isDark ? Colors.white38 : Colors.black38,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isKm
                        ? 'ការពារសុវត្ថិភាពដោយលេខកូដសម្ងាត់ PIN ៦ ខ្ទង់'
                        : 'Secured by 6-digit PIN verification',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isDark ? Colors.white38 : Colors.black45,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _isSubmitting ? null : _confirmAndSend,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  backgroundColor: isDark ? Colors.white : null,
                  foregroundColor: isDark ? Colors.black : null,
                ),
                child: _isSubmitting
                    ? SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: isDark ? Colors.black : Colors.white,
                        ),
                      )
                    : Text(
                        l10n.confirmAndSendButton,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({
    required this.label,
    required this.value,
    this.isHighlighted = false,
  });

  final String label;
  final String value;
  final bool isHighlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: isDark ? Colors.white60 : theme.colorScheme.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: isHighlighted ? FontWeight.w700 : FontWeight.w600,
              color: isHighlighted
                  ? (isDark ? const Color(0xFF34D399) : const Color(0xFF059669))
                  : (isDark ? Colors.white : theme.colorScheme.onSurface),
              fontSize: 13.5,
            ),
          ),
        ),
      ],
    );
  }
}
