import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/savings/domain/auto_save_calculator.dart';
import 'package:demo_bank_app/features/savings/domain/auto_save_rule.dart';
import 'package:demo_bank_app/features/savings/domain/savings_failure.dart';
import 'package:demo_bank_app/features/savings/domain/savings_goal.dart';
import 'package:demo_bank_app/features/savings/presentation/auto_save_providers.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_goals_providers.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_failure.dart';
import 'package:demo_bank_app/features/transfer/presentation/widgets/pin_confirm_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

class UpsertAutoSaveRuleScreen extends ConsumerStatefulWidget {
  const UpsertAutoSaveRuleScreen({super.key, this.existingRule});

  final AutoSaveRule? existingRule;

  @override
  ConsumerState<UpsertAutoSaveRuleScreen> createState() =>
      _UpsertAutoSaveRuleScreenState();
}

class _UpsertAutoSaveRuleScreenState
    extends ConsumerState<UpsertAutoSaveRuleScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _percentCtrl = TextEditingController();
  final _capCtrl = TextEditingController();
  final _floorCtrl = TextEditingController();

  String? _selectedGoalId;
  String? _selectedFromAccountId;
  AutoSaveType _type = AutoSaveType.fixed;
  AutoSaveFrequency _frequency = AutoSaveFrequency.monthly;
  DateTime _startDate = DateTime.now().add(const Duration(days: 1));
  BigInt? _selectedRoundUpStepMinor;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingRule;
    if (existing != null) {
      _selectedGoalId = existing.goalId;
      _selectedFromAccountId = existing.fromAccountId;
      _type = existing.type;
      _frequency = existing.frequency;
      if (existing.nextRunAt != null) {
        _startDate = existing.nextRunAt!.toLocal();
      }
      if (existing.type == AutoSaveType.fixed) {
        _amountCtrl.text = existing.amount.toDecimalString();
      } else if (existing.type == AutoSaveType.roundUp) {
        _selectedRoundUpStepMinor = existing.amount.minorUnits;
      } else if (existing.type == AutoSaveType.percentOfIncome) {
        _percentCtrl.text = (existing.percentBp / 100.0)
            .toStringAsFixed(existing.percentBp % 100 == 0 ? 0 : 2);
      }
      if (existing.maxPerRun != null) {
        _capCtrl.text = existing.maxPerRun!.toDecimalString();
      }
      if (existing.minSourceBalance.minorUnits > BigInt.zero) {
        _floorCtrl.text = existing.minSourceBalance.toDecimalString();
      }
    } else {
      _percentCtrl.text = '10';
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _percentCtrl.dispose();
    _capCtrl.dispose();
    _floorCtrl.dispose();
    super.dispose();
  }

  List<BigInt> _roundUpStepsFor(CurrencyCode currency) {
    if (currency == CurrencyCode.usd) {
      return [BigInt.from(100), BigInt.from(500), BigInt.from(1000)];
    }
    // 1,000 KHR, 5,000 KHR, 10,000 KHR (minor units = *100)
    return [BigInt.from(100000), BigInt.from(500000), BigInt.from(1000000)];
  }

  Future<void> _pickStartDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate.isBefore(today) ? today : _startDate,
      firstDate: today,
      lastDate: DateTime(today.year + 5, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() => _startDate = picked);
    }
  }

  Never _rethrowAsTransferPinFailure(SavingsFailure error, bool isKm) {
    final mapped = switch (error.code) {
      SavingsFailureCode.invalidPin => TransferFailureCode.invalidPin,
      SavingsFailureCode.pinLocked => TransferFailureCode.pinLocked,
      SavingsFailureCode.pinNotSet => TransferFailureCode.pinNotSet,
      SavingsFailureCode.network => TransferFailureCode.network,
      _ => TransferFailureCode.unknown,
    };
    throw TransferFailure(mapped, details: error.localizedMessage(isKm: isKm));
  }

  Future<void> _submit(
    SavingsGoal goal,
    BankAccount sourceAccount,
  ) async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';
    final currency = goal.currency;

    Money amount = Money.fromMinorUnits(BigInt.zero, currency);
    int percentBp = 0;

    if (_type == AutoSaveType.fixed) {
      final parsed = Money.tryParse(_amountCtrl.text.trim(), currency);
      if (parsed == null || parsed.minorUnits <= BigInt.zero) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isKm ? 'សូមបញ្ចូលទឹកប្រាក់ត្រឹមត្រូវ។' : 'Enter a valid amount.',
            ),
          ),
        );
        return;
      }
      amount = parsed;
    } else if (_type == AutoSaveType.percentOfIncome) {
      final pct = double.tryParse(_percentCtrl.text.trim());
      if (pct == null || pct <= 0 || pct > 100) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isKm
                  ? 'ភាគរយត្រូវតែនៅចន្លោះ 1% ដល់ 100%។'
                  : 'Percent must be between 1% and 100%.',
            ),
          ),
        );
        return;
      }
      percentBp = (pct * 100).round().clamp(1, 10000);
    } else {
      final steps = _roundUpStepsFor(currency);
      final step = _selectedRoundUpStepMinor != null &&
              steps.contains(_selectedRoundUpStepMinor)
          ? _selectedRoundUpStepMinor!
          : steps.first;
      amount = Money.fromMinorUnits(step, currency);
    }

    Money? maxPerRun;
    if (_capCtrl.text.trim().isNotEmpty) {
      final parsedCap = Money.tryParse(_capCtrl.text.trim(), currency);
      if (parsedCap == null || parsedCap.minorUnits <= BigInt.zero) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isKm ? 'ដែនកំណត់អតិបរមាមិនត្រឹមត្រូវទេ។' : 'Invalid cap amount.',
            ),
          ),
        );
        return;
      }
      maxPerRun = parsedCap;
    }

    Money minSourceBalance = Money.fromMinorUnits(BigInt.zero, currency);
    if (_floorCtrl.text.trim().isNotEmpty) {
      final parsedFloor = Money.tryParse(_floorCtrl.text.trim(), currency);
      if (parsedFloor == null || parsedFloor.minorUnits < BigInt.zero) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isKm
                  ? 'សមតុល្យសុវត្ថិភាពមិនត្រឹមត្រូវទេ។'
                  : 'Invalid minimum balance floor.',
            ),
          ),
        );
        return;
      }
      minSourceBalance = parsedFloor;
    }

    final needsPin = AutoSaveCalculator.requiresPinForRule(
      type: _type,
      currency: currency,
      amountMinor: amount.minorUnits,
      percentBp: percentBp,
      maxPerRunMinor: maxPerRun?.minorUnits,
    );

    if (needsPin) {
      final amountDisplay = switch (_type) {
        AutoSaveType.fixed => amount.formatBanking(locale: locale),
        AutoSaveType.percentOfIncome =>
          '${(percentBp / 100).toStringAsFixed(0)}%${maxPerRun != null ? ' (max ${maxPerRun.formatBanking(locale: locale)})' : ''}',
        AutoSaveType.roundUp =>
          (maxPerRun ?? amount).formatBanking(locale: locale),
      };

      final pinRes = await PinConfirmSheet.show(
        context,
        formattedAmount: amountDisplay,
        onAuthorizePin: (pin) async {
          try {
            final saved = await ref.read(autoSaveRepositoryProvider).upsertRule(
                  ruleId: widget.existingRule?.id,
                  goalId: goal.id,
                  fromAccountId: sourceAccount.id,
                  type: _type,
                  amount: amount,
                  percentBp: percentBp,
                  frequency: _frequency,
                  nextRunAt: _type == AutoSaveType.roundUp ? null : _startDate,
                  maxPerRun: maxPerRun,
                  minSourceBalance: minSourceBalance,
                  pin: pin,
                );
            return saved.id;
          } on SavingsFailure catch (e) {
            _rethrowAsTransferPinFailure(e, isKm);
          }
        },
      );

      if (!mounted) return;
      if (pinRes is PinConfirmAuthorized) {
        await ref.read(autoSaveRulesProvider.notifier).refresh();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF10B981),
            content: Text(
              isKm ? 'រក្សាទុកក្បួនសន្សំស្វ័យប្រវត្តិជោគជ័យ!' : 'Auto-save rule saved!',
            ),
          ),
        );
        if (context.canPop()) context.pop();
      } else if (pinRes is PinConfirmFailed) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              pinRes.failure.details ??
                  (isKm ? 'រក្សាទុកមិនជោគជ័យ។' : 'Failed to save rule.'),
            ),
          ),
        );
      }
      return;
    }

    setState(() => _submitting = true);
    try {
      await ref.read(autoSaveRepositoryProvider).upsertRule(
            ruleId: widget.existingRule?.id,
            goalId: goal.id,
            fromAccountId: sourceAccount.id,
            type: _type,
            amount: amount,
            percentBp: percentBp,
            frequency: _frequency,
            nextRunAt: _type == AutoSaveType.roundUp ? null : _startDate,
            maxPerRun: maxPerRun,
            minSourceBalance: minSourceBalance,
          );
      await ref.read(autoSaveRulesProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF10B981),
          content: Text(
            isKm ? 'រក្សាទុកក្បួនសន្សំស្វ័យប្រវត្តិជោគជ័យ!' : 'Auto-save rule saved!',
          ),
        ),
      );
      context.pop();
    } on SavingsFailure catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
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
    final isEditing = widget.existingRule != null;

    final goalsAsync = ref.watch(savingsGoalsProvider);
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEditing
              ? (isKm ? 'កែប្រែក្បួនសន្សំស្វ័យប្រវត្តិ' : 'Edit Auto-Save Rule')
              : (isKm ? 'បង្កើតក្បួនសន្សំស្វ័យប្រវត្តិ' : 'New Auto-Save Rule'),
        ),
      ),
      body: SafeArea(
        child: goalsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                err is SavingsFailure
                    ? err.localizedMessage(isKm: isKm)
                    : (isKm
                        ? 'មិនអាចផ្ទុកគោលដៅសន្សំបានទេ។'
                        : 'Could not load savings goals.'),
                textAlign: TextAlign.center,
              ),
            ),
          ),
          data: (allGoals) {
            final eligibleGoals = allGoals
                .where(
                  (g) =>
                      g.status == SavingsGoalStatus.active ||
                      g.status == SavingsGoalStatus.paused,
                )
                .toList();

            if (eligibleGoals.isEmpty) {
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.flag_outlined,
                      size: 64,
                      color: isDark ? Colors.white38 : Colors.black38,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      isKm
                          ? 'ត្រូវការគោលដៅសន្សំជាមុនសិន'
                          : 'Create a Savings Goal First',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isKm
                          ? 'ក្បួនសន្សំស្វ័យប្រវត្តិផ្ទេរប្រាក់ចូលទៅគោលដៅសន្សំរបស់អ្នក។ សូមបង្កើតគោលដៅមួយជាមុនសិន។'
                          : 'Auto-save rules fund one of your savings goals. Create an active goal first.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: () =>
                          context.push(AppRoutes.createSavingsGoal),
                      icon: const Icon(Icons.add_rounded),
                      label: Text(isKm ? 'បង្កើតគោលដៅ' : 'Create Goal'),
                    ),
                  ],
                ),
              );
            }

            final selectedGoal = eligibleGoals.firstWhere(
              (g) => g.id == _selectedGoalId,
              orElse: () => eligibleGoals.first,
            );
            final currency = selectedGoal.currency;
            final matchingAccounts = accounts
                .where(
                  (a) =>
                      a.status == AccountStatus.active &&
                      a.currency == currency,
                )
                .toList();

            if (matchingAccounts.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    isKm
                        ? 'មិនមានគណនី ${currency.code} សកម្មសម្រាប់កាត់ប្រាក់ទេ។'
                        : 'No active ${currency.code} account available as source.',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }

            final selectedSource = matchingAccounts.firstWhere(
              (a) => a.id == _selectedFromAccountId,
              orElse: () => matchingAccounts.firstWhere(
                (a) => a.id != selectedGoal.accountId,
                orElse: () => matchingAccounts.first,
              ),
            );

            final roundUpSteps = _roundUpStepsFor(currency);
            final activeStep = _selectedRoundUpStepMinor != null &&
                    roundUpSteps.contains(_selectedRoundUpStepMinor)
                ? _selectedRoundUpStepMinor!
                : roundUpSteps.first;

            // Live round-up preview example (integer math)
            final sampleSpend = currency == CurrencyCode.usd
                ? BigInt.from(260) // $2.60
                : BigInt.from(230000); // 2,300 KHR
            final sampleSaved = AutoSaveCalculator.computeRoundUpMinor(
              spendMinor: sampleSpend,
              stepMinor: activeStep,
            );

            // Live PIN requirement hint
            final currentAmtMinor = _type == AutoSaveType.fixed
                ? (Money.tryParse(_amountCtrl.text.trim(), currency)
                        ?.minorUnits ??
                    BigInt.zero)
                : (_type == AutoSaveType.roundUp ? activeStep : BigInt.zero);
            final currentPctBp = _type == AutoSaveType.percentOfIncome
                ? (((double.tryParse(_percentCtrl.text.trim()) ?? 0) * 100)
                    .round())
                : 0;
            final currentCapMinor =
                Money.tryParse(_capCtrl.text.trim(), currency)?.minorUnits;
            final willRequirePin = AutoSaveCalculator.requiresPinForRule(
              type: _type,
              currency: currency,
              amountMinor: currentAmtMinor,
              percentBp: currentPctBp,
              maxPerRunMinor: currentCapMinor,
            );

            return Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                children: [
                  // 1. Rule Type selector
                  Text(
                    isKm ? 'ប្រភេទសន្សំស្វ័យប្រវត្តិ' : 'Auto-Save Type',
                    style: theme.textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: AutoSaveType.values.map((t) {
                      final selected = _type == t;
                      return ChoiceChip(
                        label: Text(t.localizedLabel(isKm: isKm)),
                        selected: selected,
                        onSelected: (_) => setState(() => _type = t),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),

                  // 2. Target Goal Picker
                  Text(
                    isKm ? 'គោលដៅសន្សំ' : 'Target Goal',
                    style: theme.textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: selectedGoal.id,
                    isExpanded: true,
                    items: eligibleGoals
                        .map(
                          (g) => DropdownMenuItem(
                            value: g.id,
                            child: Text(
                              '${g.name} (${g.currency.code})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() {
                      _selectedGoalId = v;
                      _selectedFromAccountId = null;
                      _selectedRoundUpStepMinor = null;
                    }),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.flag_outlined),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 3. Source Account Picker
                  Text(
                    _type == AutoSaveType.roundUp
                        ? (isKm
                            ? 'គណនីចំណាយសម្រាប់ Round-Up'
                            : 'Spending Account to Round Up')
                        : (isKm ? 'គណនីប្រភព' : 'Source Account'),
                    style: theme.textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: selectedSource.id,
                    isExpanded: true,
                    items: matchingAccounts
                        .map(
                          (a) => DropdownMenuItem(
                            value: a.id,
                            child: Text(
                              '${a.displayName} • ${a.balance.formatBanking(locale: locale)}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) =>
                        setState(() => _selectedFromAccountId = v),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 4. Dynamic Type Configuration
                  if (_type == AutoSaveType.fixed) ...[
                    Text(
                      isKm
                          ? 'ទឹកប្រាក់សន្សំរៀងរាល់ដង (${currency.code})'
                          : 'Fixed Amount per Run (${currency.code})',
                      style: theme.textTheme.labelLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _amountCtrl,
                      onChanged: (_) => setState(() {}),
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      decoration: InputDecoration(
                        hintText: currency == CurrencyCode.usd ? '25.00' : '50000',
                        suffixText: currency.code,
                      ),
                      validator: (v) {
                        final m = Money.tryParse((v ?? '').trim(), currency);
                        if (m == null || m.minorUnits <= BigInt.zero) {
                          return isKm
                              ? 'សូមបញ្ចូលទឹកប្រាក់ត្រឹមត្រូវ'
                              : 'Enter a valid amount';
                        }
                        return null;
                      },
                    ),
                  ] else if (_type == AutoSaveType.percentOfIncome) ...[
                    Text(
                      isKm ? 'ភាគរយនៃចំណូល (%)' : 'Percentage of Income (%)',
                      style: theme.textTheme.labelLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _percentCtrl,
                      onChanged: (_) => setState(() {}),
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      decoration: const InputDecoration(
                        hintText: '10',
                        suffixText: '%',
                      ),
                      validator: (v) {
                        final p = double.tryParse((v ?? '').trim());
                        if (p == null || p <= 0 || p > 100) {
                          return isKm
                              ? 'ភាគរយត្រូវតែ 1% - 100%'
                              : 'Enter 1% - 100%';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: ['5', '10', '15', '20', '30']
                          .map(
                            (p) => ActionChip(
                              label: Text('$p%'),
                              onPressed: () {
                                _percentCtrl.text = p;
                                setState(() {});
                              },
                            ),
                          )
                          .toList(),
                    ),
                  ] else ...[
                    // Round-Up Setup
                    Text(
                      isKm ? 'កម្រិតបង្គត់ Round-Up' : 'Rounding Step',
                      style: theme.textTheme.labelLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: roundUpSteps.map((step) {
                        final money = Money.fromMinorUnits(step, currency);
                        return ChoiceChip(
                          label: Text(money.formatBanking(locale: locale)),
                          selected: activeStep == step,
                          onSelected: (_) =>
                              setState(() => _selectedRoundUpStepMinor = step),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    GlassContainer(
                      borderRadius: 14,
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.auto_awesome_outlined,
                            size: 18,
                            color: Color(0xFF10B981),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              isKm
                                  ? 'ឧទាហរណ៍៖ ចំណាយ ${Money.fromMinorUnits(sampleSpend, currency).formatBanking(locale: locale)} → សន្សំស្វ័យប្រវត្តិ +${Money.fromMinorUnits(sampleSaved, currency).formatBanking(locale: locale)}'
                                  : 'Example: Spend ${Money.fromMinorUnits(sampleSpend, currency).formatBanking(locale: locale)} → Auto-saves +${Money.fromMinorUnits(sampleSaved, currency).formatBanking(locale: locale)}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // 5. Frequency & Start Date (for fixed & percent_of_income)
                  if (_type != AutoSaveType.roundUp) ...[
                    const SizedBox(height: 16),
                    Text(
                      isKm ? 'ភាពញឹកញាប់' : 'Frequency',
                      style: theme.textTheme.labelLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: AutoSaveFrequency.values.map((f) {
                        return ChoiceChip(
                          label: Text(f.localizedLabel(isKm: isKm)),
                          selected: _frequency == f,
                          onSelected: (_) => setState(() => _frequency = f),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      isKm ? 'កាលបរិច្ឆេទចាប់ផ្តើម' : 'Start Date',
                      style: theme.textTheme.labelLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: _pickStartDate,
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
                              DateFormat.yMMMd(locale).format(_startDate),
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],

                  // 6. Cap (Per-run cap or Daily cap for round-up)
                  const SizedBox(height: 16),
                  Text(
                    _type == AutoSaveType.roundUp
                        ? (isKm
                            ? 'ដែនកំណត់អតិបរមាប្រចាំថ្ងៃ (Daily Cap - ${currency.code})'
                            : 'Daily Round-Up Cap (${currency.code}, Optional)')
                        : (isKm
                            ? 'ដែនកំណត់អតិបរមាក្នុងមួយដង (ជាជម្រើស - ${currency.code})'
                            : 'Per-Run Cap (${currency.code}, Optional)'),
                    style: theme.textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _capCtrl,
                    onChanged: (_) => setState(() {}),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    decoration: InputDecoration(
                      hintText: currency == CurrencyCode.usd ? '20.00' : '40000',
                      suffixText: currency.code,
                    ),
                  ),

                  // 7. Safety Floor ("Don't run if balance below X")
                  const SizedBox(height: 16),
                  Text(
                    isKm
                        ? 'សមតុល្យសុវត្ថិភាព៖ កុំដំណើរការបើសមតុល្យក្រោម (${currency.code})'
                        : "Safety Guard: Don't run if balance below (${currency.code})",
                    style: theme.textTheme.labelLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _floorCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    decoration: InputDecoration(
                      hintText: currency == CurrencyCode.usd ? '50.00' : '100000',
                      prefixIcon: const Icon(Icons.shield_outlined),
                      suffixText: currency.code,
                    ),
                  ),

                  if (willRequirePin) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: const Color(0xFF3B82F6).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: const Color(0xFF3B82F6).withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.lock_outline_rounded,
                            size: 18,
                            color: Color(0xFF3B82F6),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              isKm
                                  ? 'ទឹកប្រាក់ ឬភាគរយលើសកម្រិតសុវត្ថិភាព — នឹងស្នើសុំបញ្ជាក់ PIN មុនរក្សាទុក។'
                                  : 'Amount or percentage exceeds the security threshold — PIN confirmation will be required.',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF3B82F6),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _submitting
                        ? null
                        : () => _submit(selectedGoal, selectedSource),
                    child: _submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            willRequirePin
                                ? (isKm
                                    ? 'បញ្ជាក់ដោយ PIN និងរក្សាទុក'
                                    : 'Confirm with PIN & Save')
                                : (isKm ? 'រក្សាទុកក្បួនសន្សំ' : 'Save Rule'),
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

