import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/transfer/domain/recipient_lookup.dart';
import 'package:demo_bank_app/features/transfer/domain/saved_contact.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_failure.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_receipt.dart';
import 'package:demo_bank_app/features/transfer/presentation/transfer_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class TransferScreen extends ConsumerStatefulWidget {
  const TransferScreen({super.key});

  @override
  ConsumerState<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends ConsumerState<TransferScreen> {
  final _formKey = GlobalKey<FormState>();
  final _accountController = TextEditingController();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  String? _selectedFromAccountId;
  String _selectedBankCode = 'DEMO';
  bool _isLookingUp = false;
  RecipientLookup? _lookupResult;
  String? _lookupError;
  String? _lastLookedUpAccountNo;

  @override
  void dispose() {
    _accountController.dispose();
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  BankAccount? _resolveSelectedAccount(List<BankAccount> accounts) {
    if (accounts.isEmpty) return null;
    if (_selectedFromAccountId != null) {
      for (final account in accounts) {
        if (account.id == _selectedFromAccountId) return account;
      }
    }
    final dashboardSelected = ref.read(selectedAccountProvider);
    if (dashboardSelected != null) {
      for (final account in accounts) {
        if (account.id == dashboardSelected.id) return account;
      }
    }
    return accounts.first;
  }

  Future<void> _performLookup([String? explicitAccountNo]) async {
    final l10n = AppLocalizations.of(context);
    final raw = explicitAccountNo ?? _accountController.text;
    final clean = raw.replaceAll(RegExp(r'\s+'), '');

    if (clean.length != 9) {
      setState(() {
        _lookupResult = null;
        _lookupError = l10n.validationAccountNo;
        _lastLookedUpAccountNo = null;
      });
      return;
    }

    setState(() {
      _isLookingUp = true;
      _lookupResult = null;
      _lookupError = null;
      _lastLookedUpAccountNo = clean;
    });

    try {
      final repo = ref.read(transferRepositoryProvider);
      final selectedCurrency =
          _resolveSelectedAccount(ref.read(accountsProvider).asData?.value ?? const [])
              ?.currency;
      final result = _selectedBankCode == 'DEMO'
          ? await repo.lookupAccount(clean)
          : await repo.lookupPartnerAccount(
              bankCode: _selectedBankCode,
              accountNo: clean,
              currency: selectedCurrency,
            );
      if (!mounted) return;
      if (_accountController.text.replaceAll(RegExp(r'\s+'), '') != clean) {
        return;
      }
      setState(() {
        _isLookingUp = false;
        _lookupResult = result;
        _lookupError = result == null ? l10n.recipientNotFoundError : null;
      });
    } on TransferFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isLookingUp = false;
        _lookupResult = null;
        _lookupError = failure.localizedMessage(l10n);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLookingUp = false;
        _lookupResult = null;
        _lookupError = l10n.transferErrorUnknown;
      });
    }
  }

  void _onAccountTextChanged(String value) {
    final clean = value.replaceAll(RegExp(r'\s+'), '');
    if (clean != _lastLookedUpAccountNo &&
        (_lookupResult != null || _lookupError != null)) {
      setState(() {
        _lookupResult = null;
        _lookupError = null;
        _lastLookedUpAccountNo = null;
      });
    }
    if (clean.length == 9 && clean != _lastLookedUpAccountNo) {
      _performLookup(clean);
    }
  }

  Future<void> _selectContact(SavedContact contact) async {
    _accountController.text = contact.accountNo;
    await _performLookup(contact.accountNo);
  }

  Future<void> _openAddContactDialog() async {
    final l10n = AppLocalizations.of(context);
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _AddContactDialog(
        initialAccountNo: _accountController.text,
      ),
    );

    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.contactSavedNotice)));
    }
  }

  String? _recipientCompatibilityError(
    AppLocalizations l10n,
    BankAccount? fromAccount,
    RecipientLookup? recipient,
  ) {
    if (fromAccount == null || recipient == null) return null;
    if (!recipient.isInterbank && recipient.accountNo == fromAccount.accountNo) {
      return l10n.sameAccountError;
    }
    if (recipient.currency != fromAccount.currency) {
      return l10n.currencyMismatchError(recipient.currency.code);
    }
    return null;
  }

  void _onReviewPressed(BankAccount fromAccount) {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final recipient = _lookupResult;
    if (recipient == null) {
      _performLookup();
      return;
    }

    final l10n = AppLocalizations.of(context);
    final compatError = _recipientCompatibilityError(
      l10n,
      fromAccount,
      recipient,
    );
    if (compatError != null) return;

    final Money amount;
    try {
      amount = Money.parse(_amountController.text, fromAccount.currency);
      if (amount.minorUnits <= BigInt.zero) {
        return;
      }
    } on FormatException {
      return;
    }

    context.push(
      AppRoutes.transferReview,
      extra: TransferReviewArgs(
        fromAccount: fromAccount,
        recipient: recipient,
        amount: amount,
        note: _noteController.text.trim().isEmpty
            ? null
            : _noteController.text.trim(),
      ),
    );
  }

  Widget _buildQuickAmountChip(String amountVal, String label) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isSelected = _amountController.text.trim() == amountVal;

    return ActionChip(
      label: Text(label),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
        color: isSelected
            ? Colors.white
            : (isDark ? const Color(0xFFCBD5E1) : theme.colorScheme.onSurface),
      ),
      backgroundColor: isSelected
          ? (isDark ? const Color(0xFF0EA5E9) : theme.colorScheme.primary)
          : (isDark
              ? const Color(0xFF0B1220)
              : theme.colorScheme.surfaceContainerHighest),
      side: BorderSide(
        color: isSelected
            ? const Color(0xFF38BDF8)
            : (isDark
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.transparent),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      onPressed: () {
        _amountController.text = amountVal;
        _formKey.currentState?.validate();
        setState(() {});
      },
    );
  }

  Widget _buildSectionCard({
    required BuildContext context,
    required Widget child,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E1628) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
        ),
        boxShadow: [
          if (isDark)
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.22),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
        ],
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isKm = locale == 'km';

    final accountsAsync = ref.watch(accountsProvider);
    final contactsAsync = ref.watch(contactsProvider);

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF070B14) : null,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF070B14) : null,
        surfaceTintColor: Colors.transparent,
        title: Text(
          l10n.transferTitle,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        child: accountsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(l10n.accountsLoadError, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton.tonal(
                    onPressed: () =>
                        ref.read(accountsProvider.notifier).refresh(),
                    child: Text(l10n.lookupRecipientButton),
                  ),
                ],
              ),
            ),
          ),
          data: (accounts) {
            final selectedAccount = _resolveSelectedAccount(accounts);
            if (selectedAccount == null) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(l10n.noAccountsEmpty, textAlign: TextAlign.center),
                ),
              );
            }

            final compatError = _recipientCompatibilityError(
              l10n,
              selectedAccount,
              _lookupResult,
            );
            final canProceed = _lookupResult != null &&
                compatError == null &&
                !_isLookingUp;

            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Section 1: From Account Card
                    _buildSectionCard(
                      context: context,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0EA5E9)
                                      .withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  Icons.account_balance_wallet_outlined,
                                  size: 16,
                                  color: isDark
                                      ? const Color(0xFF38BDF8)
                                      : colorScheme.primary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                l10n.fromAccountLabel,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Column(
                            children: [
                              for (var i = 0; i < accounts.length; i++) ...[
                                if (i > 0) const SizedBox(height: 8),
                                Builder(
                                  builder: (context) {
                                    final account = accounts[i];
                                    final isSelected =
                                        account.id == selectedAccount.id;
                                    final isUsd =
                                        account.currency == CurrencyCode.usd;
                                    final badgeColor = isUsd
                                        ? const Color(0xFF38BDF8)
                                        : const Color(0xFF10B981);
                                    return InkWell(
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: () {
                                        setState(() {
                                          _selectedFromAccountId = account.id;
                                        });
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 11,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? (isDark
                                                  ? const Color(0xFF0EA5E9)
                                                      .withValues(alpha: 0.14)
                                                  : colorScheme.primary
                                                      .withValues(alpha: 0.08))
                                              : (isDark
                                                  ? const Color(0xFF0B1220)
                                                  : colorScheme
                                                      .surfaceContainerHighest
                                                      .withValues(alpha: 0.5)),
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                            color: isSelected
                                                ? (isDark
                                                    ? const Color(0xFF38BDF8)
                                                    : colorScheme.primary)
                                                : (isDark
                                                    ? Colors.white
                                                        .withValues(alpha: 0.08)
                                                    : Colors.black12),
                                            width: isSelected ? 1.4 : 1,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: badgeColor.withValues(
                                                  alpha: 0.16,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                account.currency.code,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w800,
                                                  color: badgeColor,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    account.balance.format(
                                                      locale: locale,
                                                    ),
                                                    style: theme
                                                        .textTheme.titleSmall
                                                        ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                                  ),
                                                  Text(
                                                    account.formattedAccountNo,
                                                    style: theme
                                                        .textTheme.labelSmall
                                                        ?.copyWith(
                                                      color: isDark
                                                          ? const Color(
                                                              0xFF94A3B8)
                                                          : colorScheme
                                                              .onSurfaceVariant,
                                                      letterSpacing: 0.4,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Icon(
                                              isSelected
                                                  ? Icons.check_circle_rounded
                                                  : Icons
                                                      .radio_button_unchecked,
                                              size: 20,
                                              color: isSelected
                                                  ? (isDark
                                                      ? const Color(0xFF38BDF8)
                                                      : colorScheme.primary)
                                                  : (isDark
                                                      ? Colors.white24
                                                      : Colors.black26),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                          // Quick-select user's other active accounts of the same currency
                          Builder(
                            builder: (context) {
                              final ownOtherSameCurrency = accounts
                                  .where(
                                    (a) =>
                                        a.id != selectedAccount.id &&
                                        a.status == AccountStatus.active &&
                                        a.currency == selectedAccount.currency,
                                  )
                                  .toList();
                              if (ownOtherSameCurrency.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      isKm
                                          ? 'ផ្ទេរទៅគណនីផ្ទាល់ខ្លួន (${selectedAccount.currency.code})'
                                          : 'My Other Accounts (${selectedAccount.currency.code})',
                                      style: theme.textTheme.labelMedium?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: isDark ? Colors.white70 : colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: ownOtherSameCurrency.map((acc) {
                                        final labelName =
                                            acc.nickname?.isNotEmpty == true
                                                ? acc.nickname!
                                                : acc.formattedAccountNo;
                                        return ActionChip(
                                          avatar: Icon(
                                            Icons.account_balance_wallet_outlined,
                                            size: 16,
                                            color: isDark ? Colors.white : null,
                                          ),
                                          label: Text(
                                            '$labelName (${acc.formattedAccountNo})',
                                          ),
                                          onPressed: () {
                                            _accountController.text = acc.accountNo;
                                            _performLookup(acc.accountNo);
                                          },
                                        );
                                      }).toList(),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),

                    // Section 2: Recipient & Contacts Card
                    _buildSectionCard(
                      context: context,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.person_outline_rounded,
                                size: 18,
                                color: isDark ? Colors.white70 : colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  l10n.savedContactsTitle,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: _openAddContactDialog,
                                icon: Icon(
                                  Icons.person_add_alt_1,
                                  size: 16,
                                  color: isDark ? Colors.white : null,
                                ),
                                label: Text(l10n.addContactTitle),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          contactsAsync.when(
                            loading: () => const LinearProgressIndicator(),
                            error: (_, _) => Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: colorScheme.errorContainer.withValues(alpha: 0.4),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      l10n.transferErrorUnknown,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        ref.read(contactsProvider.notifier).refresh(),
                                    child: Text(l10n.lookupRecipientButton),
                                  ),
                                ],
                              ),
                            ),
                            data: (contacts) {
                              if (contacts.isEmpty) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  child: Text(
                                    l10n.savedContactsEmpty,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                );
                              }
                              return Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: contacts.map((contact) {
                                  return InputChip(
                                    avatar: Icon(
                                      Icons.person_outline,
                                      size: 18,
                                      color: isDark ? Colors.white : null,
                                    ),
                                    label: Text(
                                      '${contact.contactName} (${contact.formattedAccountNo})',
                                    ),
                                    onPressed: () => _selectContact(contact),
                                    deleteButtonTooltipMessage:
                                        l10n.deleteContactTooltip,
                                    onDeleted: () => ref
                                        .read(contactsProvider.notifier)
                                        .deleteContact(contact.id),
                                  );
                                }).toList(),
                              );
                            },
                          ),
                          const SizedBox(height: 14),
                          // Bank selector: Internal Demo Bank vs Partner MYBANK
                          Text(
                            isKm ? 'ធនាគារទទួលប្រាក់' : 'Destination Bank',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? Colors.white70
                                  : colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              ChoiceChip(
                                label: Text(
                                  isKm ? 'Demo Bank (ក្នុងធនាគារ)' : 'Demo Bank',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: _selectedBankCode == 'DEMO'
                                        ? Colors.white
                                        : (isDark
                                            ? Colors.white70
                                            : colorScheme.onSurface),
                                  ),
                                ),
                                selected: _selectedBankCode == 'DEMO',
                                selectedColor: const Color(0xFF0EA5E9),
                                backgroundColor: isDark
                                    ? const Color(0xFF0B1220)
                                    : colorScheme.surfaceContainerHighest,
                                onSelected: (_) {
                                  if (_selectedBankCode == 'DEMO') return;
                                  setState(() {
                                    _selectedBankCode = 'DEMO';
                                    _lookupResult = null;
                                    _lookupError = null;
                                    _lastLookedUpAccountNo = null;
                                  });
                                },
                              ),
                              const SizedBox(width: 8),
                              ChoiceChip(
                                label: Text(
                                  isKm ? 'My Bank (MYBANK)' : 'My Bank (MYBANK)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: _selectedBankCode == 'MYBANK'
                                        ? Colors.white
                                        : (isDark
                                            ? Colors.white70
                                            : colorScheme.onSurface),
                                  ),
                                ),
                                selected: _selectedBankCode == 'MYBANK',
                                selectedColor: const Color(0xFF0EA5E9),
                                backgroundColor: isDark
                                    ? const Color(0xFF0B1220)
                                    : colorScheme.surfaceContainerHighest,
                                onSelected: (_) {
                                  if (_selectedBankCode == 'MYBANK') return;
                                  setState(() {
                                    _selectedBankCode = 'MYBANK';
                                    _lookupResult = null;
                                    _lookupError = null;
                                    _lastLookedUpAccountNo = null;
                                  });
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          // Recipient account field + verify button
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: _accountController,
                                  onChanged: _onAccountTextChanged,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                    LengthLimitingTextInputFormatter(9),
                                  ],
                                  decoration: InputDecoration(
                                    labelText: l10n.toAccountLabel,
                                    hintText: l10n.toAccountHint,
                                    prefixIcon: Icon(
                                      Icons.account_balance_outlined,
                                      color: isDark ? Colors.white70 : null,
                                    ),
                                  ),
                                  validator: (value) {
                                    final clean =
                                        (value ?? '').replaceAll(RegExp(r'\s+'), '');
                                    if (clean.length != 9) {
                                      return l10n.validationAccountNo;
                                    }
                                    return null;
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                height: 54,
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 54),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    backgroundColor: isDark
                                        ? const Color(0xFF0EA5E9)
                                            .withValues(alpha: 0.2)
                                        : colorScheme.secondaryContainer,
                                    foregroundColor: isDark
                                        ? const Color(0xFF38BDF8)
                                        : colorScheme.onSecondaryContainer,
                                    side: BorderSide(
                                      color: isDark
                                          ? const Color(0xFF38BDF8)
                                              .withValues(alpha: 0.45)
                                          : Colors.transparent,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  onPressed:
                                      _isLookingUp ? null : () => _performLookup(),
                                  child: _isLookingUp
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : Text(
                                          l10n.lookupRecipientButton,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ),
                          if (_lookupError != null || _lookupResult != null) ...[
                            const SizedBox(height: 12),
                            if (_lookupError != null)
                              _FeedbackCard(
                                icon: Icons.error_outline,
                                backgroundColor: colorScheme.errorContainer,
                                foregroundColor: colorScheme.onErrorContainer,
                                title: _lookupError!,
                              )
                            else if (_lookupResult != null && compatError != null)
                              _FeedbackCard(
                                icon: Icons.warning_amber_rounded,
                                backgroundColor: colorScheme.errorContainer,
                                foregroundColor: colorScheme.onErrorContainer,
                                title: compatError,
                                subtitle:
                                    '${_lookupResult!.ownerName} • ${_lookupResult!.formattedAccountNo}',
                              )
                            else if (_lookupResult != null)
                              _FeedbackCard(
                                icon: Icons.verified_user_outlined,
                                backgroundColor: isDark
                                    ? const Color(0xFF064E3B)
                                        .withValues(alpha: 0.45)
                                    : colorScheme.primaryContainer,
                                foregroundColor: isDark
                                    ? const Color(0xFF34D399)
                                    : colorScheme.onPrimaryContainer,
                                title: _lookupResult!.ownerName,
                                subtitle:
                                    '${l10n.recipientVerifiedLabel} • ${_lookupResult!.formattedAccountNo} (${_lookupResult!.currency.code})',
                              ),
                          ],
                        ],
                      ),
                    ),

                    // Section 3: Amount & Note Card
                    _buildSectionCard(
                      context: context,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.payments_outlined,
                                size: 18,
                                color: isDark ? Colors.white70 : colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                l10n.amountLabel,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          // Amount input
                          TextFormField(
                            controller: _amountController,
                            onChanged: (_) => setState(() {}),
                            keyboardType:
                                const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'^\d*\.?\d{0,2}'),
                              ),
                            ],
                            decoration: InputDecoration(
                              labelText: l10n.amountLabel,
                              prefixText: '${selectedAccount.currency.symbol} ',
                              prefixIcon: Icon(
                                Icons.attach_money_rounded,
                                color: isDark ? Colors.white70 : null,
                              ),
                            ),
                            validator: (value) {
                              final raw = (value ?? '').trim();
                              if (raw.isEmpty) return l10n.validationInvalidAmount;
                              try {
                                final parsed = Money.parse(
                                  raw,
                                  selectedAccount.currency,
                                );
                                if (parsed.minorUnits <= BigInt.zero) {
                                  return l10n.validationInvalidAmount;
                                }
                                return null;
                              } on FormatException {
                                return l10n.validationInvalidAmount;
                              }
                            },
                          ),
                          const SizedBox(height: 8),
                          // Available balance reminder & quick amount presets
                          Row(
                            children: [
                              Text(
                                isKm
                                    ? 'សមតុល្យដែលអាចផ្ទេរបាន: '
                                    : 'Available to transfer: ',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: isDark
                                      ? Colors.white60
                                      : colorScheme.onSurfaceVariant,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                selectedAccount.effectiveAvailableBalance.format(locale: locale),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: isDark ? Colors.white : colorScheme.primary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (selectedAccount.currency == CurrencyCode.usd) ...[
                                _buildQuickAmountChip('10', '\$10'),
                                _buildQuickAmountChip('20', '\$20'),
                                _buildQuickAmountChip('50', '\$50'),
                                _buildQuickAmountChip('100', '\$100'),
                              ] else ...[
                                _buildQuickAmountChip('20000', '20,000 ៛'),
                                _buildQuickAmountChip('40000', '40,000 ៛'),
                                _buildQuickAmountChip('100000', '100,000 ៛'),
                                _buildQuickAmountChip('200000', '200,000 ៛'),
                              ],
                              _buildQuickAmountChip(
                                selectedAccount.effectiveAvailableBalance
                                    .toDecimalString(),
                                isKm ? 'ទាំងអស់' : 'All',
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          // Optional note
                          TextFormField(
                            controller: _noteController,
                            maxLength: 100,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: InputDecoration(
                              labelText: l10n.noteLabel,
                              hintText: l10n.noteHint,
                              prefixIcon: Icon(
                                Icons.notes_outlined,
                                color: isDark ? Colors.white70 : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (!canProceed && !_isLookingUp && _lookupError == null && compatError == null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          isKm
                              ? 'សូមបញ្ចូលលេខគណនីអ្នកទទួល ៩ ខ្ទង់ (រូបិយប័ណ្ណ ${selectedAccount.currency.code}) ហើយចុច «ផ្ទៀងផ្ទាត់» ជាមុនសិន។'
                              : 'Enter a valid 9-digit ${selectedAccount.currency.code} recipient account number and verify it first.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isDark ? Colors.white60 : colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),

                    FilledButton(
                      onPressed: canProceed
                          ? () => _onReviewPressed(selectedAccount)
                          : null,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        backgroundColor:
                            isDark ? const Color(0xFF0EA5E9) : null,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor:
                            isDark ? const Color(0xFF1E293B) : null,
                        disabledForegroundColor:
                            isDark ? const Color(0xFF64748B) : null,
                      ),
                      child: Text(
                        l10n.reviewTransferButton,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _FeedbackCard extends StatelessWidget {
  const _FeedbackCard({
    required this.icon,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.title,
    this.subtitle,
  });

  final IconData icon;
  final Color backgroundColor;
  final Color foregroundColor;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isVerified = icon == Icons.verified_user_outlined;

    final cardBg = isDark
        ? (isVerified
            ? const Color(0xFF0E271F)
            : const Color(0xFF26151A))
        : backgroundColor;
    final borderCol = isDark
        ? (isVerified
            ? const Color(0xFF34D399).withValues(alpha: 0.3)
            : const Color(0xFFF87171).withValues(alpha: 0.25))
        : Colors.transparent;
    final iconCol = isDark
        ? (isVerified ? const Color(0xFF34D399) : const Color(0xFFF87171))
        : foregroundColor;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderCol, width: 1.1),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark
                  ? iconCol.withValues(alpha: 0.15)
                  : foregroundColor.withValues(alpha: 0.12),
            ),
            child: Icon(
              icon,
              color: iconCol,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: isDark ? Colors.white : foregroundColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.75)
                          : foregroundColor.withValues(alpha: 0.8),
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AddContactDialog extends ConsumerStatefulWidget {
  const _AddContactDialog({required this.initialAccountNo});

  final String initialAccountNo;

  @override
  ConsumerState<_AddContactDialog> createState() => _AddContactDialogState();
}

class _AddContactDialogState extends ConsumerState<_AddContactDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _accountController;
  bool _saving = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _accountController = TextEditingController(text: widget.initialAccountNo);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _accountController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _saving = true;
      _errorMsg = null;
    });
    try {
      await ref.read(contactsProvider.notifier).addContact(
            contactName: _nameController.text,
            accountNo: _accountController.text,
          );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on TransferFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorMsg = failure.localizedMessage(l10n);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorMsg = l10n.transferErrorUnknown;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.addContactTitle),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: l10n.contactNameLabel,
                prefixIcon: const Icon(Icons.person_outline),
              ),
              textCapitalization: TextCapitalization.words,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? l10n.validationRequired : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _accountController,
              decoration: InputDecoration(
                labelText: l10n.toAccountLabel,
                hintText: l10n.toAccountHint,
                prefixIcon: const Icon(Icons.tag),
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(9),
              ],
              validator: (v) => (v == null || v.trim().length != 9)
                  ? l10n.validationAccountNo
                  : null,
            ),
            if (_errorMsg != null) ...[
              const SizedBox(height: 12),
              Text(
                _errorMsg!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 13,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: Text(l10n.cancelButton),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(l10n.saveButton),
        ),
      ],
    );
  }
}

