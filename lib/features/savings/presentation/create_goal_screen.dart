import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/savings/domain/savings_account_summary.dart';
import 'package:demo_bank_app/features/savings/domain/savings_failure.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_goals_providers.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_providers.dart';
import 'package:demo_bank_app/features/savings/presentation/widgets/goal_visuals.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

class CreateGoalScreen extends ConsumerStatefulWidget {
  const CreateGoalScreen({super.key, this.preselectedAccountId});

  final String? preselectedAccountId;

  @override
  ConsumerState<CreateGoalScreen> createState() => _CreateGoalScreenState();
}

class _CreateGoalScreenState extends ConsumerState<CreateGoalScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _targetCtrl = TextEditingController();

  String? _selectedAccountId;
  String _selectedIcon = 'savings';
  String _selectedColorHex = '#10B981';
  DateTime? _deadline;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _selectedAccountId = widget.preselectedAccountId;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _targetCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadline ?? today.add(const Duration(days: 180)),
      firstDate: today,
      lastDate: DateTime(today.year + 30, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() => _deadline = picked);
    }
  }

  Future<void> _submit(SavingsAccountSummary accountSummary) async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';
    final currency = accountSummary.account.currency;

    final target = Money.tryParse(_targetCtrl.text.trim(), currency);
    if (target == null || target.minorUnits <= BigInt.zero) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isKm
                ? 'សូមបញ្ចូលទឹកប្រាក់គោលដៅធំជាង 0។'
                : 'Please enter a target amount greater than 0.',
          ),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final created = await ref.read(savingsGoalsRepositoryProvider).createGoal(
            accountId: accountSummary.account.id,
            name: _nameCtrl.text.trim(),
            target: target,
            deadline: _deadline,
            icon: _selectedIcon,
            colorHex: _selectedColorHex,
          );

      await ref.read(savingsGoalsProvider.notifier).refresh();
      if (!mounted) return;

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF10B981),
            content: Text(
              isKm
                  ? 'បង្កើតគោលដៅ "${created.name}" ជោគជ័យ!'
                  : 'Goal "${created.name}" created!',
            ),
          ),
        );

      context.pushReplacement(AppRoutes.savingsGoalDetailPath(created.id));
    } on SavingsFailure catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(e.localizedMessage(isKm: isKm))),
        );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';

    final savingsAsync = ref.watch(savingsAccountsProvider);
    final earmarkedMap = ref.watch(earmarkedByAccountProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(isKm ? 'បង្កើតគោលដៅសន្សំ' : 'Create Savings Goal'),
      ),
      body: SafeArea(
        child: savingsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) {
            final isOffline =
                err is SavingsFailure && err.code == SavingsFailureCode.network;
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isOffline
                          ? Icons.wifi_off_rounded
                          : Icons.error_outline_rounded,
                      size: 48,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      err is SavingsFailure
                          ? err.localizedMessage(isKm: isKm)
                          : (isKm
                              ? 'មិនអាចផ្ទុកគណនីសន្សំបានទេ។'
                              : 'Could not load savings accounts.'),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.tonal(
                      onPressed: () => ref
                          .read(savingsAccountsProvider.notifier)
                          .refresh(showLoading: true),
                      child: Text(isKm ? 'ព្យាយាមម្តងទៀត' : 'Retry'),
                    ),
                  ],
                ),
              ),
            );
          },
          data: (accounts) {
            final activeAccounts = accounts
                .where((a) => a.account.status == AccountStatus.active)
                .toList();

            if (activeAccounts.isEmpty) {
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.savings_outlined,
                      size: 64,
                      color: isDark ? Colors.white38 : Colors.black38,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      isKm
                          ? 'ត្រូវការគណនីសន្សំជាមុនសិន'
                          : 'Savings Account Required',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isKm
                          ? 'គោលដៅសន្សំត្រូវបានភ្ជាប់ជាមួយគណនីសន្សំរបស់អ្នក។ សូមបើកគណនីសន្សំមួយជាមុនសិន។'
                          : 'Goals are virtual buckets held inside a savings account. Open a savings account first to get started.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: () => context.push(AppRoutes.openSavings),
                      style: FilledButton.styleFrom(
                        backgroundColor:
                            isDark ? Colors.white : theme.colorScheme.primary,
                        foregroundColor: isDark ? Colors.black : Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 14,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      icon: const Icon(Icons.add_rounded),
                      label: Text(
                        isKm ? 'បើកគណនីសន្សំ' : 'Open Savings Account',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              );
            }

            final selectedSummary = activeAccounts.firstWhere(
              (a) => a.account.id == _selectedAccountId,
              orElse: () => activeAccounts.first,
            );
            final currency = selectedSummary.account.currency;
            final accent = GoalVisuals.colorFromHex(_selectedColorHex);

            return Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                children: [
                  // Preview Header
                  GlassContainer(
                    borderRadius: 20,
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        GoalProgressRing(
                          progress: 0.35,
                          color: accent,
                          size: 52,
                          strokeWidth: 4.5,
                          child: Icon(
                            GoalVisuals.iconForKey(_selectedIcon),
                            size: 22,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _nameCtrl.text.trim().isEmpty
                                    ? (isKm ? 'ឈ្មោះគោលដៅរបស់អ្នក' : 'Your Goal Name')
                                    : _nameCtrl.text.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${selectedSummary.account.nickname ?? selectedSummary.product.localizedName(isKm: isKm)} • ${currency.code}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark ? Colors.white60 : Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Goal Name
                  Text(
                    isKm ? 'ឈ្មោះគោលដៅ' : 'Goal Name',
                    style: theme.textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _nameCtrl,
                    maxLength: 60,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: isKm
                          ? 'ឧ. មូលនិធិបន្ទាន់, ដំណើរកម្សាន្ត...'
                          : 'e.g. Emergency Fund, Japan Trip...',
                      prefixIcon: const Icon(Icons.flag_outlined),
                      counterText: '',
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return isKm
                            ? 'សូមបញ្ចូលឈ្មោះគោលដៅ'
                            : 'Please enter a goal name';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // Linked Savings Account
                  Text(
                    isKm ? 'គណនីសន្សំភ្ជាប់' : 'Linked Savings Account',
                    style: theme.textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  ...activeAccounts.map((item) {
                    final isSelected = item.account.id == selectedSummary.account.id;
                    final earmarkedMinor =
                        earmarkedMap[item.account.id] ?? BigInt.zero;
                    final unallocatedMinor =
                        item.account.balance.minorUnits > earmarkedMinor
                            ? item.account.balance.minorUnits - earmarkedMinor
                            : BigInt.zero;
                    final unallocated = Money.fromMinorUnits(
                      unallocatedMinor,
                      item.account.currency,
                    );

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InkWell(
                        onTap: () =>
                            setState(() => _selectedAccountId = item.account.id),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            color: isSelected
                                ? (isDark
                                    ? Colors.white.withValues(alpha: 0.1)
                                    : Colors.black.withValues(alpha: 0.06))
                                : (isDark
                                    ? Colors.white.withValues(alpha: 0.04)
                                    : Colors.black.withValues(alpha: 0.02)),
                            border: Border.all(
                              color: isSelected
                                  ? (isDark ? Colors.white : Colors.black)
                                  : (isDark ? Colors.white12 : Colors.black12),
                              width: isSelected ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isSelected
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_off,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.account.nickname?.isNotEmpty == true
                                          ? item.account.nickname!
                                          : item.product
                                              .localizedName(isKm: isKm),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      isKm
                                          ? 'សមតុល្យ៖ ${item.account.balance.formatBanking(locale: locale)} • ទំនេរ៖ ${unallocated.formatBanking(locale: locale)}'
                                          : 'Balance: ${item.account.balance.formatBanking(locale: locale)} • Unallocated: ${unallocated.formatBanking(locale: locale)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: isDark
                                            ? Colors.white60
                                            : Colors.black54,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 12),

                  // Target Amount
                  Text(
                    isKm
                        ? 'ទឹកប្រាក់គោលដៅ (${currency.code})'
                        : 'Target Amount (${currency.code})',
                    style: theme.textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _targetCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    decoration: InputDecoration(
                      hintText: currency == CurrencyCode.usd ? '500.00' : '2000000',
                      prefixIcon: const Icon(Icons.track_changes_rounded),
                      suffixText: currency.code,
                    ),
                    validator: (v) {
                      final parsed = Money.tryParse((v ?? '').trim(), currency);
                      if (parsed == null || parsed.minorUnits <= BigInt.zero) {
                        return isKm
                            ? 'សូមបញ្ចូលទឹកប្រាក់ត្រឹមត្រូវ'
                            : 'Enter a valid target amount';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: (currency == CurrencyCode.usd
                            ? const ['100', '250', '500', '1000', '2500', '5000']
                            : const ['500000', '1000000', '2000000', '5000000', '10000000'])
                        .map((val) {
                      final label = currency == CurrencyCode.usd
                          ? '\$$val'
                          : '${int.parse(val) ~/ 1000000 > 0 ? '${int.parse(val) ~/ 1000000}M' : '${int.parse(val) ~/ 1000}k'} ៛';
                      final isSelected = _targetCtrl.text.trim() == val;
                      return ChoiceChip(
                        label: Text(
                          label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isSelected
                                ? (isDark ? Colors.black : Colors.white)
                                : null,
                          ),
                        ),
                        selected: isSelected,
                        onSelected: (_) {
                          setState(() {
                            _targetCtrl.text = val;
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),

                  // Optional Deadline
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isKm
                            ? 'កាលបរិច្ឆេទគោលដៅ (ជាជម្រើស)'
                            : 'Target Deadline (Optional)',
                        style: theme.textTheme.labelLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      if (_deadline != null)
                        TextButton(
                          onPressed: () => setState(() => _deadline = null),
                          child: Text(isKm ? 'លុបចេញ' : 'Clear'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: _pickDeadline,
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isDark ? Colors.white24 : Colors.black26,
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.calendar_today_outlined, size: 18),
                          const SizedBox(width: 10),
                          Text(
                            _deadline == null
                                ? (isKm
                                    ? 'ជ្រើសរើសថ្ងៃគោលដៅ (មិនបាច់ក៏បាន)'
                                    : 'Choose deadline date (optional)')
                                : DateFormat.yMMMd(locale).format(_deadline!),
                            style: TextStyle(
                              fontWeight: _deadline != null
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: _deadline != null
                                  ? null
                                  : (isDark ? Colors.white54 : Colors.black54),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      _DeadlineQuickChip(
                        label: isKm ? '៣ ខែ' : '3 Months',
                        onTap: () {
                          final now = DateTime.now();
                          setState(
                            () => _deadline = DateTime(now.year, now.month + 3, now.day),
                          );
                        },
                      ),
                      _DeadlineQuickChip(
                        label: isKm ? '៦ ខែ' : '6 Months',
                        onTap: () {
                          final now = DateTime.now();
                          setState(
                            () => _deadline = DateTime(now.year, now.month + 6, now.day),
                          );
                        },
                      ),
                      _DeadlineQuickChip(
                        label: isKm ? '១ ឆ្នាំ' : '1 Year',
                        onTap: () {
                          final now = DateTime.now();
                          setState(
                            () => _deadline = DateTime(now.year + 1, now.month, now.day),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Icon Picker
                  Text(
                    isKm ? 'រូបតំណាង' : 'Icon',
                    style: theme.textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: GoalVisuals.iconOptions.map((opt) {
                      final selected = _selectedIcon == opt.key;
                      return InkWell(
                        onTap: () => setState(() => _selectedIcon = opt.key),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            color: selected
                                ? accent.withValues(alpha: 0.2)
                                : (isDark
                                    ? Colors.white.withValues(alpha: 0.05)
                                    : Colors.black.withValues(alpha: 0.04)),
                            border: Border.all(
                              color: selected
                                  ? accent
                                  : (isDark ? Colors.white12 : Colors.black12),
                              width: selected ? 1.6 : 1,
                            ),
                          ),
                          child: Icon(
                            opt.icon,
                            size: 22,
                            color: selected
                                ? accent
                                : (isDark ? Colors.white70 : Colors.black87),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),

                  // Color Picker
                  Text(
                    isKm ? 'ពណ៌សម្គាល់' : 'Accent Color',
                    style: theme.textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: GoalVisuals.colorHexOptions.map((hex) {
                      final color = GoalVisuals.colorFromHex(hex);
                      final selected = _selectedColorHex == hex;
                      return InkWell(
                        onTap: () => setState(() => _selectedColorHex = hex),
                        customBorder: const CircleBorder(),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected
                                  ? (isDark ? Colors.white : Colors.black)
                                  : Colors.transparent,
                              width: 2.5,
                            ),
                          ),
                          child: selected
                              ? Icon(
                                  Icons.check_rounded,
                                  size: 18,
                                  color: color.computeLuminance() > 0.5
                                      ? Colors.black
                                      : Colors.white,
                                )
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 26),

                  FilledButton(
                    onPressed:
                        _submitting ? null : () => _submit(selectedSummary),
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          isDark ? Colors.white : theme.colorScheme.primary,
                      foregroundColor: isDark ? Colors.black : Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: const StadiumBorder(),
                    ),
                    child: _submitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            isKm ? 'បង្កើតគោលដៅសន្សំ' : 'Create Goal',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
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

class _DeadlineQuickChip extends StatelessWidget {
  const _DeadlineQuickChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      onPressed: onTap,
    );
  }
}
