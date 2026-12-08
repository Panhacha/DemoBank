import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/notifications/domain/alert_rule.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_failure.dart';
import 'package:demo_bank_app/features/notifications/domain/transaction_alert_rules.dart';
import 'package:demo_bank_app/features/notifications/presentation/alert_rules_providers.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Low Balance & Large Transaction Alert Rules configuration screen (Module 7 Phase 4).
class AlertRulesScreen extends ConsumerWidget {
  const AlertRulesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final localeCode = ref.watch(localeProvider).languageCode;
    final isKm = localeCode == 'km';

    final accountsAsync = ref.watch(accountsProvider);
    final rulesAsync = ref.watch(alertRulesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isKm ? 'ការកំណត់ការជូនដំណឹងសមតុល្យ' : 'Balance & Spend Alerts',
        ),
      ),
      body: rulesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) {
          final failure = err is NotificationFailure
              ? err
              : const NotificationFailure(NotificationFailureCode.unknown);
          final isOffline = failure.code == NotificationFailureCode.network;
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
                    size: 52,
                    color: isOffline
                        ? const Color(0xFFF59E0B)
                        : const Color(0xFFEF4444),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isOffline
                        ? (isKm ? 'គ្មានការភ្ជាប់អ៊ីនធឺណិត' : 'You are offline')
                        : (isKm ? 'មានបញ្ហាក្នុងការផ្ទុក' : 'Could not load rules'),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    failure.localizedMessage(isKm: isKm),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () =>
                        ref.read(alertRulesProvider.notifier).refresh(),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(isKm ? 'ព្យាយាមម្តងទៀត' : 'Try again'),
                  ),
                ],
              ),
            ),
          );
        },
        data: (rules) {
          final accounts = accountsAsync.asData?.value ?? const <BankAccount>[];

          return RefreshIndicator(
            onRefresh: () => ref.read(alertRulesProvider.notifier).refresh(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Text(
                  isKm
                      ? 'ការជូនដំណឹងសមតុល្យទាបតាមគណនី'
                      : 'Low Balance Alerts (Per Account)',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isKm
                      ? 'ជូនដំណឹងតែ 1 ដងពេលសមតុល្យធ្លាក់ក្រោមកម្រិត ហើយត្រៀមម្តងទៀតតែពេលបញ្ចូលប្រាក់លើសកម្រិតបម្រុងវិញ។'
                      : 'Fires once when balance crosses below your threshold, and re-arms only after recovering above the hysteresis buffer.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 12),

                if (accounts.isEmpty)
                  GlassContainer(
                    borderRadius: 18,
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      isKm
                          ? 'មិនទាន់មានគណនីសម្រាប់កំណត់ការជូនដំណឹងទេ។'
                          : 'No accounts available to configure alerts yet.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                  )
                else
                  for (final account in accounts) ...[
                    _LowBalanceAccountCard(
                      account: account,
                      existingRule: rules
                          .where(
                            (r) =>
                                r.type == AlertRuleType.lowBalance &&
                                r.accountId == account.id,
                          )
                          .firstOrNull,
                      isKm: isKm,
                    ),
                    const SizedBox(height: 12),
                  ],

                const SizedBox(height: 14),
                Text(
                  isKm
                      ? 'ការជូនដំណឹងប្រតិបត្តិការធំ (ជម្រើសបន្ថែម)'
                      : 'Large Transaction Alerts (Optional)',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isKm
                      ? 'ជូនដំណឹងភ្លាមៗរាល់ពេលមានប្រតិបត្តិការចេញលើសកម្រិតដែលបានកំណត់។'
                      : 'Get notified immediately whenever a single outgoing transaction exceeds your limit.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 12),

                for (final curr in const [CurrencyCode.usd, CurrencyCode.khr]) ...[
                  _LargeTxRuleCard(
                    currency: curr,
                    existingRule: rules
                        .where(
                          (r) =>
                              r.type == AlertRuleType.largeTransaction &&
                              r.accountId == null &&
                              r.currency == curr,
                        )
                        .firstOrNull,
                    isKm: isKm,
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _LowBalanceAccountCard extends ConsumerStatefulWidget {
  const _LowBalanceAccountCard({
    required this.account,
    required this.existingRule,
    required this.isKm,
  });

  final BankAccount account;
  final AlertRule? existingRule;
  final bool isKm;

  @override
  ConsumerState<_LowBalanceAccountCard> createState() =>
      _LowBalanceAccountCardState();
}

class _LowBalanceAccountCardState
    extends ConsumerState<_LowBalanceAccountCard> {
  late bool _enabled;
  late BigInt _thresholdMinor;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _syncFromWidget();
  }

  @override
  void didUpdateWidget(covariant _LowBalanceAccountCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.existingRule?.id != widget.existingRule?.id ||
        oldWidget.existingRule?.updatedAt != widget.existingRule?.updatedAt) {
      _syncFromWidget();
    }
  }

  void _syncFromWidget() {
    final r = widget.existingRule;
    _enabled = r?.isActive ?? false;
    _thresholdMinor = r?.thresholdMinor ??
        LowBalanceEvaluator.defaultLowBalanceThreshold(widget.account.currency);
  }

  double get _sliderMin =>
      widget.account.currency == CurrencyCode.usd ? 5.0 : 20000.0;

  double get _sliderMax =>
      widget.account.currency == CurrencyCode.usd ? 500.0 : 2000000.0;

  int get _sliderDivisions =>
      widget.account.currency == CurrencyCode.usd ? 99 : 99;

  double _minorToMajor(BigInt minor) =>
      (minor ~/ BigInt.from(100)).toDouble().clamp(_sliderMin, _sliderMax);

  BigInt _majorToMinor(double major) {
    final step = widget.account.currency == CurrencyCode.usd ? 5 : 20000;
    final snapped = ((major / step).round() * step).clamp(
      _sliderMin.toInt(),
      _sliderMax.toInt(),
    );
    return BigInt.from(snapped) * BigInt.from(100);
  }

  String _accountLast4() {
    final digits = widget.account.accountNo.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 4) return digits.substring(digits.length - 4);
    return digits.padLeft(4, '0');
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(alertRulesProvider.notifier).saveRule(
            type: AlertRuleType.lowBalance,
            accountId: widget.account.id,
            thresholdMinor: _thresholdMinor,
            currency: widget.account.currency,
            isActive: _enabled,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              widget.isKm
                  ? 'បានរក្សាទុកការកំណត់សមតុល្យទាប!'
                  : 'Low balance alert saved!',
            ),
          ),
        );
    } on NotificationFailure catch (f) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: const Color(0xFFB91C1C),
            content: Text(f.localizedMessage(isKm: widget.isKm)),
          ),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final curr = widget.account.currency;
    final presets = LowBalanceEvaluator.lowBalancePresets(curr);
    final last4 = _accountLast4();
    final hysteresis =
        LowBalanceEvaluator.defaultHysteresisMinor(_thresholdMinor, curr);
    final rearmFormatted = TransactionAlertRules.formatMinorAmount(
      _thresholdMinor + hysteresis,
      curr.code,
    );
    final thresholdFormatted =
        TransactionAlertRules.formatMinorAmount(_thresholdMinor, curr.code);

    return GlassContainer(
      borderRadius: 20,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.account.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${curr.code} • •••• $last4',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                key: ValueKey('low-bal-switch-${widget.account.id}'),
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.isKm ? 'កម្រិតជូនដំណឹង' : 'Alert threshold',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                ),
              ),
              Text(
                thresholdFormatted,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          Slider(
            value: _minorToMajor(_thresholdMinor),
            min: _sliderMin,
            max: _sliderMax,
            divisions: _sliderDivisions,
            onChanged: (val) =>
                setState(() => _thresholdMinor = _majorToMinor(val)),
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final preset in presets)
                ChoiceChip(
                  label: Text(
                    TransactionAlertRules.formatMinorAmount(preset, curr.code),
                  ),
                  selected: _thresholdMinor == preset,
                  visualDensity: VisualDensity.compact,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _thresholdMinor = preset),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.black.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.isKm ? 'ឧទាហរណ៍សារជូនដំណឹង' : 'Notification preview',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFFF59E0B),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  LowBalanceEvaluator.previewLowBalanceText(
                    accountLast4: last4,
                    thresholdMinor: _thresholdMinor,
                    currency: curr,
                    isKm: widget.isKm,
                  ),
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 6),
                Text(
                  widget.isKm
                      ? 'ត្រៀមជូនដំណឹងម្តងទៀតពេលសមតុល្យឡើង ≥ $rearmFormatted'
                      : 'Re-arms once balance rises ≥ $rearmFormatted',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isDark ? Colors.white54 : Colors.black45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              key: ValueKey('low-bal-save-${widget.account.id}'),
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(widget.isKm ? 'រក្សាទុក' : 'Save rule'),
            ),
          ),
        ],
      ),
    );
  }
}

class _LargeTxRuleCard extends ConsumerStatefulWidget {
  const _LargeTxRuleCard({
    required this.currency,
    required this.existingRule,
    required this.isKm,
  });

  final CurrencyCode currency;
  final AlertRule? existingRule;
  final bool isKm;

  @override
  ConsumerState<_LargeTxRuleCard> createState() => _LargeTxRuleCardState();
}

class _LargeTxRuleCardState extends ConsumerState<_LargeTxRuleCard> {
  late bool _enabled;
  late BigInt _thresholdMinor;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _syncFromWidget();
  }

  @override
  void didUpdateWidget(covariant _LargeTxRuleCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.existingRule?.id != widget.existingRule?.id ||
        oldWidget.existingRule?.updatedAt != widget.existingRule?.updatedAt) {
      _syncFromWidget();
    }
  }

  void _syncFromWidget() {
    final r = widget.existingRule;
    _enabled = r?.isActive ?? false;
    _thresholdMinor = r?.thresholdMinor ??
        LowBalanceEvaluator.defaultLargeTxThreshold(widget.currency);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(alertRulesProvider.notifier).saveRule(
            type: AlertRuleType.largeTransaction,
            accountId: null,
            thresholdMinor: _thresholdMinor,
            currency: widget.currency,
            isActive: _enabled,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              widget.isKm
                  ? 'បានរក្សាទុកការកំណត់ប្រតិបត្តិការធំ!'
                  : 'Large transaction alert saved!',
            ),
          ),
        );
    } on NotificationFailure catch (f) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: const Color(0xFFB91C1C),
            content: Text(f.localizedMessage(isKm: widget.isKm)),
          ),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final curr = widget.currency;
    final presets = LowBalanceEvaluator.largeTxPresets(curr);
    final formatted =
        TransactionAlertRules.formatMinorAmount(_thresholdMinor, curr.code);

    return GlassContainer(
      borderRadius: 20,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.isKm
                      ? 'ប្រតិបត្តិការធំ (${curr.code})'
                      : 'Large Transaction (${curr.code})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Switch(
                key: ValueKey('large-tx-switch-${curr.code}'),
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            LowBalanceEvaluator.previewLargeTxText(
              thresholdMinor: _thresholdMinor,
              currency: curr,
              isKm: widget.isKm,
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: isDark ? Colors.white70 : Colors.black54,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final preset in presets)
                ChoiceChip(
                  label: Text(
                    TransactionAlertRules.formatMinorAmount(preset, curr.code),
                  ),
                  selected: _thresholdMinor == preset,
                  visualDensity: VisualDensity.compact,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _thresholdMinor = preset),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  formatted,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              FilledButton(
                key: ValueKey('large-tx-save-${curr.code}'),
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(widget.isKm ? 'រក្សាទុក' : 'Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

