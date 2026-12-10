import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/transfer/domain/recipient_lookup.dart';
import 'package:demo_bank_app/features/transfer/domain/saved_contact.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_failure.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_receipt.dart';
import 'package:demo_bank_app/features/transfer/presentation/transfer_providers.dart';
import 'package:demo_bank_app/features/transfer/presentation/widgets/split_transfer_keypad.dart';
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
  bool _isLookingUp = false;
  bool _hideBalance = false;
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
      final result = await repo.lookupAccount(clean);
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
    final isSelected = _amountController.text.trim() == amountVal;

    return ActionChip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
      label: Text(label),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
        color: isSelected ? Colors.white : const Color(0xFF1F2937),
      ),
      backgroundColor:
          isSelected ? const Color(0xFF1E1B2E) : const Color(0xFFF3F2EF),
      side: BorderSide(
        color: isSelected ? const Color(0xFF1E1B2E) : const Color(0xFFE5E7EB),
      ),
      shape: const StadiumBorder(),
      onPressed: () {
        _amountController.value = TextEditingValue(
          text: amountVal,
          selection: TextSelection.collapsed(offset: amountVal.length),
        );
        _formKey.currentState?.validate();
        setState(() {});
      },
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
      backgroundColor: isDark ? Colors.transparent : const Color(0xFF150F24),
      body: Container(
        decoration: isDark
            ? null
            : const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF140E24),
                    Color(0xFF23173D),
                    Color(0xFF150F24),
                  ],
                ),
              ),
        child: SafeArea(
          bottom: false,
          child: accountsAsync.when(
            loading: () => const Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),
            error: (_, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.accountsLoadError,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white),
                    ),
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
                    child: Text(
                      l10n.noAccountsEmpty,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white),
                    ),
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
              final initials = formatRecipientInitials(_lookupResult?.ownerName);
              final isUsdSource = selectedAccount.currency == CurrencyCode.usd;

              return Form(
                key: _formKey,
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: IntrinsicHeight(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // ─── TOP DARK CLEAN FROM & TO CARDS ───
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 8, 16, 14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Top Header Bar
                                  Row(
                                    children: [
                                      InkWell(
                                        borderRadius: BorderRadius.circular(18),
                                        onTap: () {
                                          if (context.canPop()) {
                                            context.pop();
                                          } else {
                                            context.go(AppRoutes.home);
                                          }
                                        },
                                        child: Container(
                                          width: 34,
                                          height: 34,
                                          decoration: BoxDecoration(
                                            color: Colors.white
                                                .withValues(alpha: 0.12),
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(
                                            Icons.chevron_left_rounded,
                                            color: Colors.white,
                                            size: 22,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          l10n.transferTitle,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 18,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Image.asset(
                                          'assets/images/bank_logo.png',
                                          width: 28,
                                          height: 28,
                                          errorBuilder: (_, _, _) =>
                                              const SizedBox(
                                            width: 28,
                                            height: 28,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),

                                  // Card 1: Source Wallet ("From Account")
                                  InkWell(
                                    borderRadius: BorderRadius.circular(16),
                                    onTap: () => showSplitSourceAccountPicker(
                                      context: context,
                                      accounts: accounts,
                                      selectedAccount: selectedAccount,
                                      locale: locale,
                                      isKm: isKm,
                                      onSelected: (account) => setState(() {
                                        _selectedFromAccountId = account.id;
                                      }),
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white
                                            .withValues(alpha: 0.08),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: Colors.white
                                              .withValues(alpha: 0.14),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: (isUsdSource
                                                      ? const Color(0xFF38BDF8)
                                                      : const Color(0xFF34D399))
                                                  .withValues(alpha: 0.18),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              selectedAccount.currency.code,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                                color: isUsdSource
                                                    ? const Color(0xFF38BDF8)
                                                    : const Color(0xFF34D399),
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
                                                  l10n.fromAccountLabel,
                                                  style: const TextStyle(
                                                    color: Colors.white60,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                                Row(
                                                  children: [
                                                    Text(
                                                      selectedAccount
                                                          .formattedAccountNo,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 13.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                    if (accounts.length > 1)
                                                      const Icon(
                                                        Icons
                                                            .arrow_drop_down_rounded,
                                                        color:
                                                            Color(0xFFD99B26),
                                                        size: 18,
                                                      ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                          Text(
                                            _hideBalance
                                                ? '••••••'
                                                : selectedAccount
                                                    .effectiveAvailableBalance
                                                    .format(locale: locale),
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          GestureDetector(
                                            onTap: () => setState(() {
                                              _hideBalance = !_hideBalance;
                                            }),
                                            child: Padding(
                                              padding: const EdgeInsets.all(4),
                                              child: Icon(
                                                _hideBalance
                                                    ? Icons
                                                        .visibility_off_outlined
                                                    : Icons.visibility_outlined,
                                                color: Colors.white70,
                                                size: 17,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),

                                  // Card 2: Recipient ("To Account") & Contacts
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.black.withValues(alpha: 0.28),
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: Colors.white
                                            .withValues(alpha: 0.14),
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (_lookupResult != null &&
                                            compatError == null) ...[
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 8,
                                            ),
                                            margin: const EdgeInsets.only(
                                              bottom: 10,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF064E3B)
                                                  .withValues(alpha: 0.65),
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              border: Border.all(
                                                color: const Color(0xFF34D399)
                                                    .withValues(alpha: 0.35),
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                Container(
                                                  width: 36,
                                                  height: 36,
                                                  decoration:
                                                      const BoxDecoration(
                                                    color: Color(0xFF722F56),
                                                    shape: BoxShape.circle,
                                                  ),
                                                  alignment: Alignment.center,
                                                  child: Text(
                                                    initials,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 13.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        _lookupResult!
                                                            .ownerName,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 14,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                      Text(
                                                        '${l10n.recipientVerifiedLabel} • ${_lookupResult!.formattedAccountNo} (${_lookupResult!.currency.code})',
                                                        style: const TextStyle(
                                                          color:
                                                              Color(0xFF34D399),
                                                          fontSize: 11.5,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                IconButton(
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                  padding: EdgeInsets.zero,
                                                  constraints:
                                                      const BoxConstraints(
                                                    minWidth: 28,
                                                    minHeight: 28,
                                                  ),
                                                  onPressed: () {
                                                    _accountController.clear();
                                                    setState(() {
                                                      _lookupResult = null;
                                                      _lookupError = null;
                                                      _lastLookedUpAccountNo =
                                                          null;
                                                    });
                                                  },
                                                  icon: const Icon(
                                                    Icons.close_rounded,
                                                    color: Colors.white70,
                                                    size: 18,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],

                                        // TextFormField #0: Recipient Account + Verify Button
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                              child: TextFormField(
                                                controller: _accountController,
                                                onChanged:
                                                    _onAccountTextChanged,
                                                keyboardType:
                                                    TextInputType.number,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 14.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                                inputFormatters: [
                                                  FilteringTextInputFormatter
                                                      .digitsOnly,
                                                  LengthLimitingTextInputFormatter(
                                                    9,
                                                  ),
                                                ],
                                                decoration: InputDecoration(
                                                  isDense: true,
                                                  contentPadding:
                                                      const EdgeInsets
                                                          .symmetric(
                                                    horizontal: 12,
                                                    vertical: 11,
                                                  ),
                                                  labelText:
                                                      l10n.toAccountLabel,
                                                  hintText: l10n.toAccountHint,
                                                  labelStyle: const TextStyle(
                                                    color: Colors.white70,
                                                    fontSize: 13,
                                                  ),
                                                  hintStyle: const TextStyle(
                                                    color: Colors.white38,
                                                    fontSize: 13,
                                                  ),
                                                  filled: true,
                                                  fillColor: Colors.white
                                                      .withValues(alpha: 0.08),
                                                  prefixIcon: const Icon(
                                                    Icons
                                                        .account_balance_outlined,
                                                    color: Colors.white70,
                                                    size: 18,
                                                  ),
                                                  enabledBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      12,
                                                    ),
                                                    borderSide: BorderSide(
                                                      color: Colors.white
                                                          .withValues(
                                                        alpha: 0.18,
                                                      ),
                                                    ),
                                                  ),
                                                  focusedBorder:
                                                      OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      12,
                                                    ),
                                                    borderSide:
                                                        const BorderSide(
                                                      color: Color(0xFF38BDF8),
                                                    ),
                                                  ),
                                                ),
                                                validator: (value) {
                                                  final clean = (value ?? '')
                                                      .replaceAll(
                                                    RegExp(r'\s+'),
                                                    '',
                                                  );
                                                  if (clean.length != 9) {
                                                    return l10n
                                                        .validationAccountNo;
                                                  }
                                                  return null;
                                                },
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            SizedBox(
                                              height: 45,
                                              child: FilledButton(
                                                style: FilledButton.styleFrom(
                                                  minimumSize:
                                                      const Size(0, 45),
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 14,
                                                  ),
                                                  backgroundColor:
                                                      const Color(0xFF0EA5E9),
                                                  foregroundColor: Colors.white,
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      12,
                                                    ),
                                                  ),
                                                ),
                                                onPressed: _isLookingUp
                                                    ? null
                                                    : () => _performLookup(),
                                                child: _isLookingUp
                                                    ? const SizedBox(
                                                        width: 16,
                                                        height: 16,
                                                        child:
                                                            CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                          color: Colors.white,
                                                        ),
                                                      )
                                                    : Text(
                                                        l10n.lookupRecipientButton,
                                                        style: const TextStyle(
                                                          fontSize: 13,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                              ),
                                            ),
                                          ],
                                        ),

                                        // Contacts Row + Inline "+ Add Contact" Pill
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: contactsAsync.when(
                                                loading: () =>
                                                    const LinearProgressIndicator(),
                                                error: (_, _) => TextButton(
                                                  style: TextButton.styleFrom(
                                                    minimumSize: Size.zero,
                                                    padding: EdgeInsets.zero,
                                                    tapTargetSize:
                                                        MaterialTapTargetSize
                                                            .shrinkWrap,
                                                  ),
                                                  onPressed: () => ref
                                                      .read(
                                                        contactsProvider
                                                            .notifier,
                                                      )
                                                      .refresh(),
                                                  child: Text(
                                                    l10n.lookupRecipientButton,
                                                  ),
                                                ),
                                                data: (contacts) {
                                                  if (contacts.isEmpty) {
                                                    return Text(
                                                      l10n.savedContactsEmpty,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        color: Colors.white60,
                                                        fontSize: 11.5,
                                                      ),
                                                    );
                                                  }
                                                  return SingleChildScrollView(
                                                    scrollDirection:
                                                        Axis.horizontal,
                                                    child: Row(
                                                      children:
                                                          contacts.map((
                                                        contact,
                                                      ) {
                                                        return Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .only(
                                                            right: 6,
                                                          ),
                                                          child: InputChip(
                                                            visualDensity:
                                                                VisualDensity
                                                                    .compact,
                                                            materialTapTargetSize:
                                                                MaterialTapTargetSize
                                                                    .shrinkWrap,
                                                            avatar: const Icon(
                                                              Icons
                                                                  .person_outline,
                                                              size: 14,
                                                              color:
                                                                  Colors.white,
                                                            ),
                                                            backgroundColor: Colors
                                                                .white
                                                                .withValues(
                                                              alpha: 0.12,
                                                            ),
                                                            labelStyle:
                                                                const TextStyle(
                                                              color:
                                                                  Colors.white,
                                                              fontSize: 11.5,
                                                            ),
                                                            deleteIconColor:
                                                                Colors.white70,
                                                            label: Text(
                                                              '${contact.contactName} (${contact.formattedAccountNo})',
                                                            ),
                                                            onPressed: () =>
                                                                _selectContact(
                                                              contact,
                                                            ),
                                                            deleteButtonTooltipMessage:
                                                                l10n.deleteContactTooltip,
                                                            onDeleted: () => ref
                                                                .read(
                                                                  contactsProvider
                                                                      .notifier,
                                                                )
                                                                .deleteContact(
                                                                  contact.id,
                                                                ),
                                                          ),
                                                        );
                                                      }).toList(),
                                                    ),
                                                  );
                                                },
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            InkWell(
                                              onTap: _openAddContactDialog,
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 5,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: Colors.white
                                                      .withValues(alpha: 0.12),
                                                  borderRadius:
                                                      BorderRadius.circular(16),
                                                  border: Border.all(
                                                    color: Colors.white
                                                        .withValues(alpha: 0.2),
                                                  ),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    const Icon(
                                                      Icons
                                                          .person_add_alt_1_rounded,
                                                      size: 13,
                                                      color: Color(0xFF38BDF8),
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      l10n.addContactTitle,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 11.5,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),

                                        // Quick-select user's other active accounts of same currency
                                        Builder(
                                          builder: (context) {
                                            final ownOtherSameCurrency = accounts
                                                .where(
                                                  (a) =>
                                                      a.id !=
                                                          selectedAccount.id &&
                                                      a.status ==
                                                          AccountStatus
                                                              .active &&
                                                      a.currency ==
                                                          selectedAccount
                                                              .currency,
                                                )
                                                .toList();
                                            if (ownOtherSameCurrency.isEmpty) {
                                              return const SizedBox.shrink();
                                            }
                                            return Padding(
                                              padding: const EdgeInsets.only(
                                                top: 6,
                                              ),
                                              child: SingleChildScrollView(
                                                scrollDirection:
                                                    Axis.horizontal,
                                                child: Row(
                                                  children: ownOtherSameCurrency
                                                      .map((acc) {
                                                    final labelName = acc
                                                                .nickname
                                                                ?.isNotEmpty ==
                                                            true
                                                        ? acc.nickname!
                                                        : acc
                                                            .formattedAccountNo;
                                                    return Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                        right: 6,
                                                      ),
                                                      child: ActionChip(
                                                        visualDensity:
                                                            VisualDensity
                                                                .compact,
                                                        materialTapTargetSize:
                                                            MaterialTapTargetSize
                                                                .shrinkWrap,
                                                        backgroundColor: Colors
                                                            .white
                                                            .withValues(
                                                          alpha: 0.08,
                                                        ),
                                                        labelStyle:
                                                            const TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 11.5,
                                                        ),
                                                        avatar: const Icon(
                                                          Icons
                                                              .account_balance_wallet_outlined,
                                                          size: 14,
                                                          color: Colors.white70,
                                                        ),
                                                        label: Text(
                                                          '$labelName (${acc.formattedAccountNo})',
                                                        ),
                                                        onPressed: () {
                                                          _accountController
                                                                  .text =
                                                              acc.accountNo;
                                                          _performLookup(
                                                            acc.accountNo,
                                                          );
                                                        },
                                                      ),
                                                    );
                                                  }).toList(),
                                                ),
                                              ),
                                            );
                                          },
                                        ),

                                        if (_lookupError != null ||
                                            (_lookupResult != null &&
                                                compatError != null)) ...[
                                          const SizedBox(height: 8),
                                          if (_lookupError != null)
                                            _FeedbackCard(
                                              icon: Icons.error_outline,
                                              backgroundColor:
                                                  colorScheme.errorContainer,
                                              foregroundColor:
                                                  colorScheme.onErrorContainer,
                                              title: _lookupError!,
                                            )
                                          else if (_lookupResult != null &&
                                              compatError != null)
                                            _FeedbackCard(
                                              icon: Icons.warning_amber_rounded,
                                              backgroundColor:
                                                  colorScheme.errorContainer,
                                              foregroundColor:
                                                  colorScheme.onErrorContainer,
                                              title: compatError,
                                              subtitle:
                                                  '${_lookupResult!.ownerName} • ${_lookupResult!.formattedAccountNo}',
                                            ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),

                      // ─── BOTTOM PURE WHITE KEYPAD SHEET ───
                      Expanded(
                        child: Container(
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(28),
                            ),
                          ),
                          padding: EdgeInsets.fromLTRB(
                            16,
                            10,
                            16,
                            MediaQuery.paddingOf(context).bottom + 14,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(
                                child: Container(
                                  width: 36,
                                  height: 4,
                                  margin: const EdgeInsets.only(bottom: 12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE5E7EB),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                              // Clean Amount Pill Capsule
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF6F5F2),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: const Color(0xFFD1D5DB),
                                    width: 1.0,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const SizedBox(width: 28),
                                    Expanded(
                                      // TextFormField #1: Amount
                                      child: TextFormField(
                                        controller: _amountController,
                                        onChanged: (_) => setState(() {}),
                                        keyboardType: TextInputType.none,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Color(0xFF111827),
                                          fontSize: 23,
                                          fontWeight: FontWeight.w800,
                                        ),
                                        inputFormatters: [
                                          FilteringTextInputFormatter.allow(
                                            RegExp(r'^\d*\.?\d{0,2}'),
                                          ),
                                        ],
                                        decoration: InputDecoration(
                                          isDense: true,
                                          hintText:
                                              '0 ${selectedAccount.currency.symbol}',
                                          hintStyle: const TextStyle(
                                            color: Color(0xFF9CA3AF),
                                            fontSize: 23,
                                            fontWeight: FontWeight.w700,
                                          ),
                                          suffixText: _amountController
                                                  .text.isEmpty
                                              ? null
                                              : ' ${selectedAccount.currency.symbol}',
                                          suffixStyle: const TextStyle(
                                            color: Color(0xFF111827),
                                            fontSize: 20,
                                            fontWeight: FontWeight.w800,
                                          ),
                                          filled: false,
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          errorBorder: InputBorder.none,
                                          focusedErrorBorder: InputBorder.none,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                            vertical: 8,
                                          ),
                                        ),
                                        validator: (value) {
                                          final raw = (value ?? '').trim();
                                          if (raw.isEmpty) {
                                            return l10n.validationInvalidAmount;
                                          }
                                          try {
                                            final parsed = Money.parse(
                                              raw,
                                              selectedAccount.currency,
                                            );
                                            if (parsed.minorUnits <=
                                                BigInt.zero) {
                                              return l10n
                                                  .validationInvalidAmount;
                                            }
                                            return null;
                                          } on FormatException {
                                            return l10n.validationInvalidAmount;
                                          }
                                        },
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFE5E7EB),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        selectedAccount.currency.code,
                                        style: const TextStyle(
                                          color: Color(0xFF374151),
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: 8),

                            // Compact single-row quick presets
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  if (selectedAccount.currency ==
                                      CurrencyCode.usd) ...[
                                    _buildQuickAmountChip('10', '\$10'),
                                    const SizedBox(width: 6),
                                    _buildQuickAmountChip('20', '\$20'),
                                    const SizedBox(width: 6),
                                    _buildQuickAmountChip('50', '\$50'),
                                    const SizedBox(width: 6),
                                    _buildQuickAmountChip('100', '\$100'),
                                    const SizedBox(width: 6),
                                  ] else ...[
                                    _buildQuickAmountChip('20000', '20,000 ៛'),
                                    const SizedBox(width: 6),
                                    _buildQuickAmountChip('40000', '40,000 ៛'),
                                    const SizedBox(width: 6),
                                    _buildQuickAmountChip(
                                      '100000',
                                      '100,000 ៛',
                                    ),
                                    const SizedBox(width: 6),
                                    _buildQuickAmountChip(
                                      '200000',
                                      '200,000 ៛',
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  _buildQuickAmountChip(
                                    selectedAccount.effectiveAvailableBalance
                                        .toDecimalString(),
                                    isKm ? 'ទាំងអស់' : 'All',
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),

                            // TextFormField #2: Compact Optional Note Pill
                            TextFormField(
                              controller: _noteController,
                              maxLength: 100,
                              textCapitalization: TextCapitalization.sentences,
                              style: const TextStyle(
                                color: Color(0xFF111827),
                                fontSize: 13.5,
                              ),
                              decoration: InputDecoration(
                                labelText: l10n.noteLabel,
                                hintText: l10n.noteHint,
                                counterText: '',
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                labelStyle: const TextStyle(
                                  color: Color(0xFF6B7280),
                                  fontSize: 13,
                                ),
                                hintStyle: const TextStyle(
                                  color: Color(0xFF9CA3AF),
                                  fontSize: 13,
                                ),
                                filled: true,
                                fillColor: const Color(0xFFF5F4F1),
                                prefixIcon: const Icon(
                                  Icons.notes_outlined,
                                  color: Color(0xFF6B7280),
                                  size: 18,
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: const BorderSide(
                                    color: Color(0xFFE5E7EB),
                                  ),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: const BorderSide(
                                    color: Color(0xFF1E1B2E),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),

                            // Compact 4x3 Numeric Keypad
                            SplitNumericKeypad(
                              currency: selectedAccount.currency,
                              onKeyPressed: (key) {
                                applySplitKeypadInput(
                                  controller: _amountController,
                                  key: key,
                                  currency: selectedAccount.currency,
                                );
                                setState(() {});
                              },
                            ),
                            const Spacer(),
                            const SizedBox(height: 12),

                            // Deep Slate Stadium CTA pinned at bottom
                            FilledButton(
                              onPressed: canProceed
                                  ? () => _onReviewPressed(selectedAccount)
                                  : null,
                              style: FilledButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 16),
                                shape: const StadiumBorder(),
                                backgroundColor: const Color(0xFF1E1B2E),
                                foregroundColor: Colors.white,
                                disabledBackgroundColor:
                                    const Color(0xFFD6D3CD),
                                disabledForegroundColor:
                                    const Color(0xFF78716C),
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
                      ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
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

