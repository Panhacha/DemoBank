import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/features/accounts/presentation/widgets/account_action_pin_sheet.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/cards/data/cards_repository.dart';
import 'package:demo_bank_app/features/dashboard/domain/account_failure.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class CardsScreen extends ConsumerStatefulWidget {
  const CardsScreen({super.key});

  @override
  ConsumerState<CardsScreen> createState() => _CardsScreenState();
}

class _CardsScreenState extends ConsumerState<CardsScreen> {
  List<BankCardModel> _cards = const [];
  int _selectedIndex = 0;
  bool _loading = true;
  bool _saving = false;
  bool _showDetails = false;
  double? _sliderDraftLimit;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCards());
  }

  Future<void> _loadCards() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      final list = await ref.read(cardsRepositoryProvider).fetchMyCards();
      if (!mounted) return;
      setState(() {
        _cards = list;
        if (_selectedIndex >= list.length) {
          _selectedIndex = 0;
        }
        _sliderDraftLimit = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  BankCardModel? get _activeCard =>
      _cards.isNotEmpty && _selectedIndex < _cards.length ? _cards[_selectedIndex] : null;

  Future<bool> _confirmPinAction({
    required String title,
    required String message,
  }) async {
    final result = await AccountActionPinSheet.show(
      context,
      title: title,
      message: message,
      onConfirmPin: (pin) async {
        final ok =
            await ref.read(authControllerProvider.notifier).verifyPin(pin);
        if (!ok) {
          throw const AccountFailure(AccountFailureCode.wrongPin);
        }
      },
    );
    return result == true;
  }

  Future<void> _toggleShowDetails() async {
    if (_showDetails) {
      setState(() => _showDetails = false);
      return;
    }

    final l10n = AppLocalizations.of(context);
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    final success = await _confirmPinAction(
      title: l10n.showCardDetails,
      message: isKm
          ? 'សូមបញ្ចូលលេខកូដ PIN ៦ ខ្ទង់ ដើម្បីមើលលេខកាត និង CVV'
          : 'Enter your 6-digit PIN to view sensitive card details',
    );

    if (success && mounted) {
      setState(() => _showDetails = true);
    }
  }

  Future<void> _showAddCardDialog() async {
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    String brand = 'VISA';
    String cardType = 'virtual';
    final labelCtrl = TextEditingController(
      text: isKm ? 'កាតនិម្មិត Demo Bank' : 'My Virtual Visa',
    );
    final last4Ctrl = TextEditingController();

    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(isKm ? 'បញ្ចូល ឬ បង្កើតកាតថ្មី' : 'Add / Issue Card'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: brand,
                  decoration: InputDecoration(
                    labelText: isKm ? 'ប្រភេទបណ្តាញកាត' : 'Card Brand',
                  ),
                  items: const [
                    DropdownMenuItem(value: 'VISA', child: Text('VISA')),
                    DropdownMenuItem(
                        value: 'MASTERCARD', child: Text('MASTERCARD')),
                    DropdownMenuItem(value: 'CSS', child: Text('CSS')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => brand = v);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: cardType,
                  decoration: InputDecoration(
                    labelText: isKm ? 'ប្រភេទកាត' : 'Card Type',
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'virtual',
                      child: Text(isKm ? 'កាតនិម្មិត (Virtual)' : 'Virtual Card'),
                    ),
                    DropdownMenuItem(
                      value: 'physical',
                      child: Text(isKm ? 'កាតរូបវន្ត (Physical)' : 'Physical Card'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => cardType = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: labelCtrl,
                  decoration: InputDecoration(
                    labelText: isKm ? 'ឈ្មោះសម្គាល់កាត' : 'Card Label',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: last4Ctrl,
                  maxLength: 4,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: isKm
                        ? 'លេខ ៤ ខ្ទង់ចុងក្រោយ (ទុកទទេបើបង្កើតស្វ័យប្រវត្តិ)'
                        : 'Last 4 Digits (optional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(isKm ? 'បោះបង់' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(isKm ? 'បន្តផ្ទៀងផ្ទាត់ PIN' : 'Confirm with PIN'),
            ),
          ],
        ),
      ),
    );

    final label = labelCtrl.text.trim();
    final last4 = last4Ctrl.text.trim();
    labelCtrl.dispose();
    last4Ctrl.dispose();

    if (submitted != true || !mounted) return;

    final confirmed = await _confirmPinAction(
      title: isKm ? 'បញ្ជាក់ការបញ្ចូលកាត' : 'Confirm Adding Card',
      message: isKm
          ? 'សូមបញ្ចូលលេខកូដ PIN ៦ ខ្ទង់ ដើម្បីបញ្ជាក់ការបញ្ចូលកាត $brand'
          : 'Enter your 6-digit PIN to authorize adding $brand card',
    );
    if (!confirmed || !mounted) return;

    setState(() => _saving = true);
    try {
      await ref.read(cardsRepositoryProvider).issueCard(
            cardBrand: brand,
            cardLabel: label.isEmpty ? '$brand Card' : label,
            cardType: cardType,
            last4: last4.isEmpty ? null : last4,
          );
      await _loadCards();
      if (mounted) {
        setState(() => _selectedIndex = 0);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isKm
                  ? 'បានបញ្ចូលកាត $brand ដោយជោគជ័យ!'
                  : '$brand card added successfully!',
            ),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not add card: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _updateCard({
    bool? freeze,
    bool? onlineEnabled,
    bool? internationalEnabled,
    double? spendingLimitUsd,
  }) async {
    final card = _activeCard;
    if (card == null) return;

    final isKm = Localizations.localeOf(context).languageCode == 'km';
    final confirmed = await _confirmPinAction(
      title: isKm ? 'ផ្ទៀងផ្ទាត់ការកែប្រែកាត' : 'Authorize Card Update',
      message: isKm
          ? 'សូមបញ្ចូលលេខកូដ PIN ៦ ខ្ទង់ ដើម្បីបញ្ជាក់ការផ្លាស់ប្តូរសុវត្ថិភាពកាត'
          : 'Enter your 6-digit PIN to update card controls or limits',
    );
    if (!confirmed) {
      if (mounted) {
        setState(() => _sliderDraftLimit = null);
      }
      return;
    }

    setState(() => _saving = true);
    try {
      await ref.read(cardsRepositoryProvider).updatePreferences(
            cardId: card.id,
            freeze: freeze,
            onlineEnabled: onlineEnabled,
            internationalEnabled: internationalEnabled,
            spendingLimitUsd: spendingLimitUsd,
          );
      await _loadCards();
      if (mounted && freeze != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(freeze ? 'Card has been frozen' : 'Card is now active'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().contains('ADMIN')
                ? 'This card is locked/blocked by Bank Admin. Contact Support.'
                : 'Could not update card settings: $e',
          ),
        ),
      );
      await _loadCards();
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  String _panPrefix(String brand) {
    return switch (brand) {
      'VISA' => '4532  8910  4421',
      'CSS' => '6221  3018  7740',
      _ => '5412  7512  3412',
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final card = _activeCard;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.cardsManagementTitle),
        actions: [
          IconButton(
            tooltip: Localizations.localeOf(context).languageCode == 'km'
                ? 'បញ្ចូលកាតថ្មី'
                : 'Add Card',
            onPressed: _saving ? null : _showAddCardDialog,
            icon: const Icon(Icons.add_card_rounded),
          ),
          IconButton(
            onPressed: _loading ? null : _loadCards,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading && card == null
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _loadCards,
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  children: [
                    if (_errorMessage != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEF4444).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: const Color(0xFFEF4444).withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12),
                        ),
                      ),

                    if (_cards.length > 1) ...[
                      SizedBox(
                        height: 40,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _cards.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, idx) {
                            final item = _cards[idx];
                            final selected = idx == _selectedIndex;
                            return ChoiceChip(
                              selected: selected,
                              label: Text('${item.cardBrand} •••• ${item.cardLast4}'),
                              onSelected: (_) {
                                setState(() {
                                  _selectedIndex = idx;
                                  _showDetails = false;
                                  _sliderDraftLimit = null;
                                });
                              },
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    if (card != null) ...[
                      if (card.isRestrictedByAdmin)
                        Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: const Color(0xFFEF4444).withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.gpp_bad_outlined, color: Color(0xFFF87171)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      card.isBlocked
                                          ? 'Card Blocked by Bank Admin'
                                          : 'Card Frozen by Bank Admin',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                    if (card.frozenReason != null &&
                                        card.frozenReason!.trim().isNotEmpty)
                                      Text(
                                        card.frozenReason!,
                                        style: const TextStyle(
                                          color: Color(0xFFFCA5A5),
                                          fontSize: 12,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              TextButton(
                                onPressed: () => context.push(AppRoutes.support),
                                child: const Text('Support'),
                              ),
                            ],
                          ),
                        ),

                      // Card Hero
                      GlassContainer(
                        borderRadius: 24,
                        hasSheen: true,
                        padding: const EdgeInsets.all(24),
                        color: isDark
                            ? const Color(0xFF141721).withValues(alpha: 0.95)
                            : theme.colorScheme.surface,
                        borderColor: card.status != 'active'
                            ? const Color(0xFFEF4444).withValues(alpha: 0.45)
                            : Colors.white.withValues(alpha: 0.15),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: card.status == 'active'
                                            ? const Color(0xFF10B981).withValues(alpha: 0.2)
                                            : const Color(0xFFEF4444).withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        card.status.toUpperCase(),
                                        style: TextStyle(
                                          color: card.status == 'active'
                                              ? const Color(0xFF10B981)
                                              : const Color(0xFFEF4444),
                                          fontWeight: FontWeight.w700,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      card.cardLabel,
                                      style: theme.textTheme.labelMedium?.copyWith(
                                        color: isDark ? Colors.white70 : Colors.black54,
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  card.cardBrand,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.2,
                                    color: const Color(0xFF38BDF8),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 28),

                            // Chip & Contactless
                            Row(
                              children: [
                                Container(
                                  width: 38,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF334155)
                                        : const Color(0xFFCBD5E1),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.35)
                                          : Colors.black.withValues(alpha: 0.2),
                                      width: 0.8,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Icon(
                                  Icons.contactless_rounded,
                                  color: isDark ? Colors.white54 : Colors.black45,
                                  size: 24,
                                ),
                                const Spacer(),
                                Text(
                                  card.cardType.toUpperCase(),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: isDark ? Colors.white54 : Colors.black45,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 26),

                            // Card Number
                            Text(
                              _showDetails
                                  ? '${_panPrefix(card.cardBrand)}  ${card.cardLast4}'
                                  : '••••  ••••  ••••  ${card.cardLast4}',
                              style: TextStyle(
                                fontFamily: 'Courier',
                                fontSize: 21,
                                letterSpacing: 2.2,
                                fontWeight: FontWeight.w700,
                                color: isDark ? Colors.white : Colors.black,
                              ),
                            ),
                            const SizedBox(height: 20),

                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'CARD HOLDER',
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        fontSize: 9,
                                        color: isDark ? Colors.white38 : Colors.black38,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      card.holderName.toUpperCase(),
                                      style: theme.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 1,
                                      ),
                                    ),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'EXPIRES',
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        fontSize: 9,
                                        color: isDark ? Colors.white38 : Colors.black38,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${card.expiryMonth.toString().padLeft(2, '0')}/${(card.expiryYear % 100).toString().padLeft(2, '0')}',
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'CVV',
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        fontSize: 9,
                                        color: isDark ? Colors.white38 : Colors.black38,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _showDetails ? '789' : '•••',
                                      style: theme.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: isDark ? Colors.white : Colors.black87,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      Center(
                        child: TextButton.icon(
                          onPressed: _toggleShowDetails,
                          icon: Icon(
                            _showDetails
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            size: 18,
                          ),
                          label: Text(
                            _showDetails ? l10n.hideCardDetails : l10n.showCardDetails,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      Text(
                        'Security Controls',
                        style:
                            theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 12),

                      GlassContainer(
                        borderRadius: 20,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        child: Column(
                          children: [
                            SwitchListTile(
                              title: Text(
                                l10n.cardFreezeToggle,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                card.isRestrictedByAdmin
                                    ? 'Locked by Bank Administrator'
                                    : 'Temporarily block all card transactions',
                              ),
                              secondary: const Icon(Icons.ac_unit_rounded, size: 20),
                              value: card.status != 'active',
                              onChanged: (_saving || card.isRestrictedByAdmin)
                                  ? null
                                  : (val) => _updateCard(freeze: val),
                            ),
                            const Divider(height: 1),
                            SwitchListTile(
                              title: Text(
                                l10n.cardOnlineShoppingToggle,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: const Text('Enable for online payments & web checkouts'),
                              secondary: const Icon(Icons.shopping_bag_outlined, size: 20),
                              value: card.onlinePaymentsEnabled,
                              onChanged: (_saving || card.isBlocked)
                                  ? null
                                  : (val) => _updateCard(onlineEnabled: val),
                            ),
                            const Divider(height: 1),
                            SwitchListTile(
                              title: Text(
                                l10n.cardContactlessToggle,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: const Text('International & tap-to-pay usage'),
                              secondary: const Icon(Icons.public_rounded, size: 20),
                              value: card.internationalEnabled,
                              onChanged: (_saving || card.isBlocked)
                                  ? null
                                  : (val) => _updateCard(internationalEnabled: val),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      Text(
                        l10n.cardDailyLimit,
                        style:
                            theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 12),

                      GlassContainer(
                        borderRadius: 20,
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Max Per Day',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: isDark ? Colors.white54 : Colors.black54,
                                  ),
                                ),
                                Text(
                                  '\$ ${(_sliderDraftLimit ?? card.spendingLimitUsd).clamp(100, 10000).toStringAsFixed(0)}',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: isDark ? Colors.white : Colors.black87,
                                  ),
                                ),
                              ],
                            ),
                            Slider(
                              value: (_sliderDraftLimit ?? card.spendingLimitUsd)
                                  .clamp(100, 10000)
                                  .toDouble(),
                              min: 100,
                              max: 10000,
                              divisions: 99,
                              activeColor:
                                  isDark ? const Color(0xFF38BDF8) : theme.colorScheme.primary,
                              inactiveColor: isDark ? Colors.white24 : Colors.black12,
                              onChanged: (_saving || card.isBlocked)
                                  ? null
                                  : (val) => setState(() => _sliderDraftLimit = val),
                              onChangeEnd: (_saving || card.isBlocked)
                                  ? null
                                  : (val) => _updateCard(spendingLimitUsd: val.roundToDouble()),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _showAddCardDialog,
                        icon: const Icon(Icons.add_card_rounded),
                        label: Text(
                          Localizations.localeOf(context).languageCode == 'km'
                              ? 'បញ្ចូល ឬ បន្ថែមកាតថ្មី (ផ្ទៀងផ្ទាត់ PIN)'
                              : 'Add / Issue New Card (PIN Required)',
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 48),
                      Icon(
                        Icons.credit_card_off_rounded,
                        size: 56,
                        color: isDark ? Colors.white38 : Colors.black38,
                      ),
                      const SizedBox(height: 12),
                      Center(
                        child: Text(
                          Localizations.localeOf(context).languageCode == 'km'
                              ? 'មិនទាន់មានកាតនៅឡើយទេ'
                              : 'No cards added yet',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: FilledButton.icon(
                          onPressed: _saving ? null : _showAddCardDialog,
                          icon: const Icon(Icons.add_card_rounded),
                          label: Text(
                            Localizations.localeOf(context).languageCode == 'km'
                                ? 'បញ្ចូលកាតថ្មី'
                                : 'Add New Card',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}
