import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/history/domain/transaction_filter.dart';
import 'package:demo_bank_app/features/history/presentation/history_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class TransactionFilterSheet extends ConsumerStatefulWidget {
  const TransactionFilterSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const TransactionFilterSheet(),
    );
  }

  @override
  ConsumerState<TransactionFilterSheet> createState() =>
      _TransactionFilterSheetState();
}

class _TransactionFilterSheetState
    extends ConsumerState<TransactionFilterSheet> {
  late DateFilterPreset _preset;
  DateTime? _customStartDate;
  DateTime? _customEndDate;
  String? _selectedAccountId;
  TransactionType? _selectedType;
  TransactionStatus? _selectedStatus;
  CurrencyCode? _selectedCurrency;
  late TextEditingController _minAmountController;
  late TextEditingController _maxAmountController;

  @override
  void initState() {
    super.initState();
    final filter = ref.read(historyFilterProvider);
    _preset = filter.preset;
    _customStartDate = filter.customStartDate;
    _customEndDate = filter.customEndDate;
    _selectedAccountId = filter.accountId;
    _selectedType = filter.type;
    _selectedStatus = filter.status;
    _selectedCurrency = filter.currency;

    _minAmountController = TextEditingController(
      text: filter.minAmountMinor != null
          ? (filter.minAmountMinor!.toDouble() / 100.0).toStringAsFixed(2)
          : '',
    );
    _maxAmountController = TextEditingController(
      text: filter.maxAmountMinor != null
          ? (filter.maxAmountMinor!.toDouble() / 100.0).toStringAsFixed(2)
          : '',
    );
  }

  @override
  void dispose() {
    _minAmountController.dispose();
    _maxAmountController.dispose();
    super.dispose();
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final initialStart = _customStartDate ?? now.subtract(const Duration(days: 7));
    final initialEnd = _customEndDate ?? now;

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2),
      initialDateRange: DateTimeRange(start: initialStart, end: initialEnd),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Colors.white,
              onPrimary: Colors.black,
              surface: Color(0xFF161618),
              onSurface: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _preset = DateFilterPreset.custom;
        _customStartDate = picked.start;
        _customEndDate = DateTime(
          picked.end.year,
          picked.end.month,
          picked.end.day,
          23,
          59,
          59,
          999,
        );
      });
    }
  }

  void _apply() {
    BigInt? minMinor;
    BigInt? maxMinor;

    final minText = _minAmountController.text.trim();
    if (minText.isNotEmpty) {
      final val = double.tryParse(minText);
      if (val != null && val >= 0) {
        minMinor = BigInt.from((val * 100).round());
      }
    }

    final maxText = _maxAmountController.text.trim();
    if (maxText.isNotEmpty) {
      final val = double.tryParse(maxText);
      if (val != null && val >= 0) {
        maxMinor = BigInt.from((val * 100).round());
      }
    }

    ref.read(historyFilterProvider.notifier).update((_) {
      return TransactionFilter(
        preset: _preset,
        customStartDate: _customStartDate,
        customEndDate: _customEndDate,
        accountId: _selectedAccountId,
        type: _selectedType,
        status: _selectedStatus,
        currency: _selectedCurrency,
        minAmountMinor: minMinor,
        maxAmountMinor: maxMinor,
      );
    });

    Navigator.of(context).pop();
  }

  void _reset() {
    setState(() {
      _preset = DateFilterPreset.all;
      _customStartDate = null;
      _customEndDate = null;
      _selectedAccountId = null;
      _selectedType = null;
      _selectedStatus = null;
      _selectedCurrency = null;
      _minAmountController.clear();
      _maxAmountController.clear();
    });
    ref.read(historyFilterProvider.notifier).reset();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final accounts = ref.watch(accountsProvider).asData?.value ?? <BankAccount>[];
    final media = MediaQuery.of(context);
    final availableHeight = (media.size.height - media.viewInsets.bottom - 64)
        .clamp(240.0, media.size.height * 0.85);

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: GlassContainer(
        borderRadius: 28,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: availableHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Header Row
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.filterBottomSheetTitle,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _reset,
                    child: Text(
                      l10n.resetFiltersButton,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(color: Colors.white12, height: 24),

              // Filter Options Scrollable
              Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. Date Range Section
                    _SectionHeader(title: l10n.filterDateRangeLabel),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _ChoicePill(
                          label: l10n.filterAll,
                          isSelected: _preset == DateFilterPreset.all,
                          onSelected: () => setState(() {
                            _preset = DateFilterPreset.all;
                            _customStartDate = null;
                            _customEndDate = null;
                          }),
                        ),
                        _ChoicePill(
                          label: l10n.filterToday,
                          isSelected: _preset == DateFilterPreset.today,
                          onSelected: () => setState(() {
                            _preset = DateFilterPreset.today;
                          }),
                        ),
                        _ChoicePill(
                          label: l10n.filterThisWeek,
                          isSelected: _preset == DateFilterPreset.thisWeek,
                          onSelected: () => setState(() {
                            _preset = DateFilterPreset.thisWeek;
                          }),
                        ),
                        _ChoicePill(
                          label: l10n.filterThisMonth,
                          isSelected: _preset == DateFilterPreset.thisMonth,
                          onSelected: () => setState(() {
                            _preset = DateFilterPreset.thisMonth;
                          }),
                        ),
                        _ChoicePill(
                          label: _customStartDate != null && _customEndDate != null
                              ? '${DateFormat('dd/MM').format(_customStartDate!)} - ${DateFormat('dd/MM').format(_customEndDate!)}'
                              : l10n.filterCustomRange,
                          isSelected: _preset == DateFilterPreset.custom,
                          onSelected: _pickCustomRange,
                          icon: Icons.calendar_today_rounded,
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // 2. Account Filter
                    if (accounts.isNotEmpty) ...[
                      _SectionHeader(title: l10n.filterAccountLabel),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _ChoicePill(
                            label: l10n.filterAll,
                            isSelected: _selectedAccountId == null,
                            onSelected: () => setState(() => _selectedAccountId = null),
                          ),
                          ...accounts.map(
                            (acc) => _ChoicePill(
                              label: '${acc.nickname ?? acc.maskedAccountNo} (${acc.currency.code})',
                              isSelected: _selectedAccountId == acc.id,
                              onSelected: () => setState(() => _selectedAccountId = acc.id),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                    ],

                    // 3. Status Filter
                    _SectionHeader(title: l10n.filterStatusLabel),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _ChoicePill(
                          label: l10n.filterAll,
                          isSelected: _selectedStatus == null,
                          onSelected: () => setState(() => _selectedStatus = null),
                        ),
                        _ChoicePill(
                          label: l10n.statusSuccess,
                          isSelected: _selectedStatus == TransactionStatus.success,
                          onSelected: () => setState(() => _selectedStatus = TransactionStatus.success),
                        ),
                        _ChoicePill(
                          label: l10n.statusPending,
                          isSelected: _selectedStatus == TransactionStatus.pending,
                          onSelected: () => setState(() => _selectedStatus = TransactionStatus.pending),
                        ),
                        _ChoicePill(
                          label: l10n.statusFailed,
                          isSelected: _selectedStatus == TransactionStatus.failed,
                          onSelected: () => setState(() => _selectedStatus = TransactionStatus.failed),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // 4. Transaction Type Filter
                    _SectionHeader(title: l10n.filterTypeLabel),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _ChoicePill(
                          label: l10n.filterAll,
                          isSelected: _selectedType == null,
                          onSelected: () => setState(() => _selectedType = null),
                        ),
                        _ChoicePill(
                          label: l10n.typeDeposit,
                          isSelected: _selectedType == TransactionType.deposit,
                          onSelected: () => setState(() => _selectedType = TransactionType.deposit),
                        ),
                        _ChoicePill(
                          label: l10n.typeTransfer,
                          isSelected: _selectedType == TransactionType.transfer ||
                              _selectedType == TransactionType.transferOut,
                          onSelected: () => setState(() => _selectedType = TransactionType.transfer),
                        ),
                        _ChoicePill(
                          label: l10n.typeQrPayment,
                          isSelected: _selectedType == TransactionType.qrPayment,
                          onSelected: () => setState(() => _selectedType = TransactionType.qrPayment),
                        ),
                        _ChoicePill(
                          label: l10n.typeWithdraw,
                          isSelected: _selectedType == TransactionType.withdraw,
                          onSelected: () => setState(() => _selectedType = TransactionType.withdraw),
                        ),
                        _ChoicePill(
                          label: l10n.typeFee,
                          isSelected: _selectedType == TransactionType.fee,
                          onSelected: () => setState(() => _selectedType = TransactionType.fee),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // 5. Amount Range
                    _SectionHeader(title: l10n.filterAmountRangeLabel),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _minAmountController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            style: const TextStyle(color: Colors.white),
                            decoration: InputDecoration(
                              hintText: l10n.minAmountLabel,
                              hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.35)),
                              filled: true,
                              fillColor: Colors.white.withValues(alpha: 0.06),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: const BorderSide(color: Colors.white, width: 1.5),
                              ),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Text('-', style: TextStyle(color: Colors.white54, fontSize: 20)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _maxAmountController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            style: const TextStyle(color: Colors.white),
                            decoration: InputDecoration(
                              hintText: l10n.maxAmountLabel,
                              hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.35)),
                              filled: true,
                              fillColor: Colors.white.withValues(alpha: 0.06),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: const BorderSide(color: Colors.white, width: 1.5),
                              ),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),

            // Apply Button - White Stadium Pill
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _apply,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(vertical: 16),
                elevation: 0,
              ),
              child: Text(
                l10n.applyFiltersButton,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: Colors.black,
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: Colors.white.withValues(alpha: 0.6),
        letterSpacing: 0.5,
      ),
    );
  }
}

class _ChoicePill extends StatelessWidget {
  const _ChoicePill({
    required this.label,
    required this.isSelected,
    required this.onSelected,
    this.icon,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onSelected;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onSelected,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.white
              : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? Colors.white
                : Colors.white.withValues(alpha: 0.12),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 14,
                color: isSelected ? Colors.black : Colors.white70,
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? Colors.black : Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
