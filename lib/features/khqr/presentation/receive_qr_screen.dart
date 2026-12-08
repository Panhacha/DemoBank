import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/khqr/domain/khqr_codec.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/presentation/notifications_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

class ReceiveQrScreen extends ConsumerStatefulWidget {
  const ReceiveQrScreen({super.key, this.onShare});

  final Future<void> Function(String payload)? onShare;

  @override
  ConsumerState<ReceiveQrScreen> createState() => _ReceiveQrScreenState();
}

class _ReceiveQrScreenState extends ConsumerState<ReceiveQrScreen> {
  final _amountController = TextEditingController();
  String? _selectedAccountId;
  String? _amountError;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  BankAccount? _resolveAccount(List<BankAccount> accounts) {
    if (accounts.isEmpty) return null;
    if (_selectedAccountId != null) {
      for (final a in accounts) {
        if (a.id == _selectedAccountId) return a;
      }
    }
    final selected = ref.read(selectedAccountProvider);
    if (selected != null) {
      for (final a in accounts) {
        if (a.id == selected.id) return a;
      }
    }
    return accounts.first;
  }

  Money? _parseOptionalAmount(CurrencyCode currency, AppLocalizations l10n) {
    final raw = _amountController.text.trim();
    if (raw.isEmpty) {
      return null;
    }
    try {
      final parsed = Money.parse(raw, currency);
      if (parsed.minorUnits <= BigInt.zero) {
        return null;
      }
      return parsed;
    } on FormatException {
      return null;
    }
  }

  void _onAmountChanged(String raw, CurrencyCode currency) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      setState(() => _amountError = null);
      return;
    }
    try {
      final parsed = Money.parse(trimmed, currency);
      setState(() {
        _amountError = parsed.minorUnits <= BigInt.zero
            ? AppLocalizations.of(context).validationInvalidAmount
            : null;
      });
    } on FormatException {
      setState(() {
        _amountError = AppLocalizations.of(context).validationInvalidAmount;
      });
    }
  }

  Widget _buildQuickPresetChip(String val, String label, CurrencyCode currency) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isSelected = _amountController.text.trim() == val;

    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ActionChip(
        label: Text(label),
        labelStyle: TextStyle(
          fontSize: 11.5,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          color: isSelected
              ? (isDark ? Colors.black : Colors.white)
              : (isDark ? Colors.white : theme.colorScheme.onSurface),
        ),
        backgroundColor: isSelected
            ? (isDark ? Colors.white : theme.colorScheme.primary)
            : (isDark
                ? const Color(0xFF1E212B)
                : theme.colorScheme.surfaceContainerHighest),
        side: BorderSide(
          color: isSelected
              ? Colors.transparent
              : (isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : Colors.transparent),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onPressed: () {
          _amountController.text = val;
          _onAmountChanged(val, currency);
        },
      ),
    );
  }

  Future<void> _copyPayload(BuildContext context, String payload) async {
    final l10n = AppLocalizations.of(context);
    await Clipboard.setData(ClipboardData(text: payload));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.payloadCopiedNotice)));
  }

  Future<void> _sharePayload(String payload) async {
    if (widget.onShare != null) {
      await widget.onShare!(payload);
      return;
    }
    await SharePlus.instance.share(ShareParams(text: payload));
  }

  Future<void> _simulateReceivePayment(
    BuildContext context,
    BankAccount account,
    Money? requestedAmount,
  ) async {
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    final amountToReceive = requestedAmount ??
        (account.currency == CurrencyCode.usd
            ? Money.fromMinorUnits(BigInt.from(1000), CurrencyCode.usd)
            : Money.fromMinorUnits(BigInt.from(4000000), CurrencyCode.khr));

    try {
      final depositTx = await ref.read(transactionRepositoryProvider).mockDeposit(
            accountId: account.id,
            amount: amountToReceive,
            note: isKm ? 'ទទួលបានប្រាក់តាម KHQR' : 'Received via KHQR',
          );

      final notif = NotificationItem(
        id: 'notif-${depositTx.id}',
        title: isKm ? 'ទទួលបានប្រាក់តាម KHQR' : 'Received via KHQR',
        body: isKm
            ? 'គណនីរបស់អ្នក (${account.formattedAccountNo}) ទទួលបានប្រាក់ ${amountToReceive.formatBanking(locale: 'km')} តាម KHQR ជោគជ័យ។'
            : 'Your account (${account.formattedAccountNo}) received ${amountToReceive.formatBanking(locale: 'en')} via KHQR.',
        timestamp: DateTime.now(),
        isRead: false,
      );
      ref.read(notificationsProvider.notifier).addNotification(notif);

      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isKm
                ? 'បានទទួលប្រាក់ ${amountToReceive.format(locale: 'km')} តាម KHQR ជោគជ័យ!'
                : 'Received ${amountToReceive.format(locale: 'en')} via KHQR successfully!',
          ),
          backgroundColor: const Color(0xFF10B981),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final accountsAsync = ref.watch(accountsProvider);
    final profileName =
        ref.watch(authControllerProvider).asData?.value.profile?.fullName ??
            'Demo Bank User';

    return Scaffold(
      appBar: AppBar(title: Text(l10n.receiveQrTitle)),
      body: SafeArea(
        child: accountsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(l10n.accountsLoadError, textAlign: TextAlign.center),
            ),
          ),
          data: (accounts) {
            final account = _resolveAccount(accounts);
            if (account == null) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(l10n.noAccountsEmpty, textAlign: TextAlign.center),
                ),
              );
            }

            final optionalAmount =
                _parseOptionalAmount(account.currency, l10n);
            final payload = KhqrCodec.encode(
              accountNo: account.accountNo,
              currency: account.currency,
              merchantName: profileName,
              amount: optionalAmount,
            );
            final isDynamic = optionalAmount != null;

            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Compact horizontal currency/account switcher
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(4),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF14171E)
                          : colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.1)
                            : colorScheme.outlineVariant,
                        width: 1,
                      ),
                    ),
                    child: Row(
                      children: accounts.map((item) {
                        final isSelected = item.id == account.id;
                        return Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              setState(() {
                                _selectedAccountId = item.id;
                                _amountError = null;
                              });
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? (isDark
                                        ? Colors.white
                                        : colorScheme.primary)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.center,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (isSelected) ...[
                                        Icon(
                                          Icons.check_rounded,
                                          size: 13,
                                          color: isDark
                                              ? Colors.black
                                              : Colors.white,
                                        ),
                                        const SizedBox(width: 3),
                                      ],
                                      Text(
                                        '${item.currency.code} • ${item.formattedAccountNo}',
                                        maxLines: 1,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: isSelected
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: isSelected
                                              ? (isDark
                                                  ? Colors.black
                                                  : Colors.white)
                                              : (isDark
                                                  ? Colors.white70
                                                  : colorScheme
                                                      .onSurfaceVariant),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // KHQR Standee Card
                  Card(
                    color: isDark ? const Color(0xFF14171E) : Colors.white,
                    elevation: isDark ? 0 : 2,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                      side: BorderSide(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.12)
                            : colorScheme.outlineVariant,
                        width: 1.2,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 12,
                          ),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xFFE11D48), Color(0xFFBE123C)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: Row(
                            children: [
                              const Text(
                                'KHQR',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 19,
                                  letterSpacing: 1.4,
                                ),
                              ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.25),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  account.currency.code,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 14,
                          ),
                          child: Column(
                            children: [
                              Text(
                                profileName,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? Colors.white : null,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 3),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    account.formattedAccountNo,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: isDark
                                          ? Colors.white70
                                          : colorScheme.onSurfaceVariant,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  InkWell(
                                    onTap: () {
                                      Clipboard.setData(ClipboardData(
                                          text: account.accountNo));
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(locale == 'km'
                                              ? 'បានចម្លងលេខគណនី'
                                              : 'Account number copied'),
                                          duration:
                                              const Duration(seconds: 2),
                                        ),
                                      );
                                    },
                                    child: Icon(
                                      Icons.copy_rounded,
                                      size: 14,
                                      color: isDark
                                          ? Colors.white70
                                          : colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              if (optionalAmount != null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  optionalAmount.format(locale: locale),
                                  style:
                                      theme.textTheme.headlineSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: isDark
                                        ? Colors.white
                                        : colorScheme.primary,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(18),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.2),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: QrImageView(
                                  data: payload,
                                  version: QrVersions.auto,
                                  size: 180,
                                  backgroundColor: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : colorScheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  isDynamic
                                      ? l10n.dynamicQrBadge
                                      : l10n.staticQrBadge,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? Colors.white70
                                        : colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Compact optional requested amount
                  TextField(
                    controller: _amountController,
                    onChanged: (v) => _onAmountChanged(v, account.currency),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d{0,2}'),
                      ),
                    ],
                    style: const TextStyle(fontSize: 14),
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      filled: true,
                      fillColor: isDark ? const Color(0xFF14171E) : null,
                      labelText: l10n.optionalAmountLabel,
                      prefixText: '${account.currency.symbol} ',
                      prefixIcon: Icon(
                        Icons.payments_outlined,
                        size: 18,
                        color: isDark ? Colors.white : null,
                      ),
                      errorText: _amountError,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.12)
                              : colorScheme.outlineVariant,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.12)
                              : colorScheme.outlineVariant,
                        ),
                      ),
                      suffixIcon: _amountController.text.isEmpty
                          ? null
                          : IconButton(
                              iconSize: 18,
                              onPressed: () {
                                _amountController.clear();
                                setState(() => _amountError = null);
                              },
                              icon: Icon(
                                Icons.clear,
                                color: isDark ? Colors.white : null,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Quick amount preset chips for vendors & merchants
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        if (account.currency == CurrencyCode.usd) ...[
                          _buildQuickPresetChip('5', '\$5', account.currency),
                          _buildQuickPresetChip('10', '\$10', account.currency),
                          _buildQuickPresetChip('20', '\$20', account.currency),
                          _buildQuickPresetChip('50', '\$50', account.currency),
                        ] else ...[
                          _buildQuickPresetChip('10000', '10,000 ៛', account.currency),
                          _buildQuickPresetChip('20000', '20,000 ៛', account.currency),
                          _buildQuickPresetChip('50000', '50,000 ៛', account.currency),
                          _buildQuickPresetChip('100000', '100,000 ៛', account.currency),
                        ],
                        if (_amountController.text.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ActionChip(
                              label: Text(locale == 'km' ? 'លុបចេញ' : 'Clear'),
                              labelStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                              onPressed: () {
                                _amountController.clear();
                                _onAmountChanged('', account.currency);
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Balanced 2-button action row
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: isDark ? Colors.white : null,
                            side: BorderSide(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.2)
                                  : colorScheme.outlineVariant,
                            ),
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: () => _copyPayload(context, payload),
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: Text(
                            l10n.copyPayloadButton,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: isDark ? Colors.white : null,
                            side: BorderSide(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.2)
                                  : colorScheme.outlineVariant,
                            ),
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: () => _sharePayload(payload),
                          icon: const Icon(Icons.share_rounded, size: 16),
                          label: Text(
                            l10n.sharePayloadButton,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Primary simulation pill
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          isDark ? Colors.white : colorScheme.primary,
                      foregroundColor:
                          isDark ? Colors.black : Colors.white,
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    onPressed: () => _simulateReceivePayment(
                      context,
                      account,
                      optionalAmount,
                    ),
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: Text(
                      locale == 'km'
                          ? 'សាកល្បងទទួលប្រាក់'
                          : 'Test Receive Payment',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),

                  // Compact disclaimer
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 4),
                    child: Text(
                      l10n.demoDisclaimerBody,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10,
                        color: isDark
                            ? Colors.white24
                            : colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.4),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

