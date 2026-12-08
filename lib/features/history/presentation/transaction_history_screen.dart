import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/history/domain/transaction_filter.dart';
import 'package:demo_bank_app/features/history/presentation/history_providers.dart';
import 'package:demo_bank_app/features/history/presentation/transaction_detail_screen.dart';
import 'package:demo_bank_app/features/history/presentation/widgets/mock_transaction_action_sheet.dart';
import 'package:demo_bank_app/features/history/presentation/widgets/transaction_filter_sheet.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class TransactionHistoryScreen extends ConsumerStatefulWidget {
  const TransactionHistoryScreen({super.key});

  @override
  ConsumerState<TransactionHistoryScreen> createState() =>
      _TransactionHistoryScreenState();
}

class _TransactionHistoryScreenState
    extends ConsumerState<TransactionHistoryScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      ref.read(historyControllerProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final localeCode = ref.watch(localeProvider).languageCode;
    final selectedAccount = ref.watch(selectedAccountProvider);
    final filter = ref.watch(historyFilterProvider);
    final historyAsync = ref.watch(historyControllerProvider);
    final groups = ref.watch(historyGroupsProvider);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          l10n.historyTitle,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          // Demo Simulation Action Button (White Pill)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: FilledButton.icon(
              onPressed: () => MockTransactionActionSheet.show(context),
              icon: const Icon(Icons.add_rounded, size: 16, color: Colors.black),
              label: Text(
                l10n.mockActionsTitle,
                style: const TextStyle(
                  color: Colors.black,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                elevation: 0,
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Filter Button with Badge
          IconButton(
            icon: Badge(
              isLabelVisible: filter.activeFilterCount > 0,
              label: Text('${filter.activeFilterCount}'),
              backgroundColor: Colors.white,
              textColor: Colors.black,
              child: const Icon(Icons.tune_rounded, color: Colors.white),
            ),
            tooltip: l10n.filterBottomSheetTitle,
            onPressed: () => TransactionFilterSheet.show(context),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Search Input Field
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: l10n.searchTransactionsHint,
                  hintStyle: TextStyle(
                    color: Colors.white.withValues(alpha: 0.35),
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: Colors.white70,
                  ),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(
                            Icons.clear_rounded,
                            color: Colors.white70,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            ref
                                .read(historyFilterProvider.notifier)
                                .update((c) => c.copyWith(clearSearch: true));
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.08),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: BorderSide(
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: BorderSide(
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: const BorderSide(color: Colors.white, width: 1.5),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                ),
                onChanged: (val) {
                  setState(() {});
                  ref
                      .read(historyFilterProvider.notifier)
                      .update((c) => c.copyWith(searchQuery: val));
                },
              ),
            ),

            // Horizontal Filter Quick Presets
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  _PresetChip(
                    label: l10n.filterAll,
                    isSelected: filter.preset == DateFilterPreset.all &&
                        filter.customStartDate == null,
                    onTap: () => ref
                        .read(historyFilterProvider.notifier)
                        .update((c) => c.copyWith(
                              preset: DateFilterPreset.all,
                              clearDateRange: true,
                            )),
                  ),
                  const SizedBox(width: 8),
                  _PresetChip(
                    label: l10n.filterToday,
                    isSelected: filter.preset == DateFilterPreset.today,
                    onTap: () => ref
                        .read(historyFilterProvider.notifier)
                        .update((c) => c.copyWith(preset: DateFilterPreset.today)),
                  ),
                  const SizedBox(width: 8),
                  _PresetChip(
                    label: l10n.filterThisWeek,
                    isSelected: filter.preset == DateFilterPreset.thisWeek,
                    onTap: () => ref
                        .read(historyFilterProvider.notifier)
                        .update(
                            (c) => c.copyWith(preset: DateFilterPreset.thisWeek)),
                  ),
                  const SizedBox(width: 8),
                  _PresetChip(
                    label: l10n.filterThisMonth,
                    isSelected: filter.preset == DateFilterPreset.thisMonth,
                    onTap: () => ref
                        .read(historyFilterProvider.notifier)
                        .update(
                            (c) => c.copyWith(preset: DateFilterPreset.thisMonth)),
                  ),
                  if (filter.activeFilterCount > 0) ...[
                    const SizedBox(width: 8),
                    ActionChip(
                      label: Text(
                        l10n.clearFiltersButton,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                      backgroundColor: Colors.white.withValues(alpha: 0.1),
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.15),
                      ),
                      onPressed: () {
                        _searchController.clear();
                        ref.read(historyFilterProvider.notifier).reset();
                      },
                    ),
                  ],
                ],
              ),
            ),
            const Divider(color: Colors.white12, height: 16),

            // Date Grouped Transactions List
            Expanded(
              child: historyAsync.when(
                loading: () => const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
                error: (err, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          size: 44,
                          color: Color(0xFFEF4444),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          err.toString(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () => ref
                              .read(historyControllerProvider.notifier)
                              .refresh(),
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black,
                            shape: const StadiumBorder(),
                          ),
                          child: Text(l10n.retryButton),
                        ),
                      ],
                    ),
                  ),
                ),
                data: (state) {
                  if (state.transactions.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.receipt_long_outlined,
                              size: 56,
                              color: Colors.white.withValues(alpha: 0.3),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              l10n.noMatchingTransactions,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.7),
                                fontSize: 15,
                              ),
                            ),
                            if (!filter.isDefault) ...[
                              const SizedBox(height: 16),
                              OutlinedButton(
                                onPressed: () {
                                  _searchController.clear();
                                  ref
                                      .read(historyFilterProvider.notifier)
                                      .reset();
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: const BorderSide(color: Colors.white24),
                                  shape: const StadiumBorder(),
                                ),
                                child: Text(l10n.clearFiltersButton),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }

                  return RefreshIndicator(
                    color: Colors.black,
                    backgroundColor: Colors.white,
                    onRefresh: () =>
                        ref.read(historyControllerProvider.notifier).refresh(),
                    child: ListView.builder(
                      controller: _scrollController,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                      itemCount: groups.length + (state.isLoadingMore ? 1 : 0),
                      itemBuilder: (context, groupIndex) {
                        if (groupIndex == groups.length) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            ),
                          );
                        }

                        final group = groups[groupIndex];
                        final headerTitle = group.isToday
                            ? l10n.groupToday
                            : (group.isYesterday
                                ? l10n.groupYesterday
                                : DateFormat.yMMMMd(localeCode)
                                    .format(group.date));

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Date Section Header Pill
                            Padding(
                              padding: const EdgeInsets.only(
                                top: 16,
                                bottom: 8,
                                left: 4,
                              ),
                              child: Text(
                                headerTitle,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white.withValues(alpha: 0.5),
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),

                            // Grouped Transaction Cards
                            GlassContainer(
                              borderRadius: 20,
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Column(
                                children: [
                                  for (var i = 0;
                                      i < group.transactions.length;
                                      i++) ...[
                                    if (i > 0)
                                      const Divider(
                                        color: Colors.white12,
                                        height: 1,
                                      ),
                                    _TransactionRowItem(
                                      transaction: group.transactions[i],
                                      activeAccountId: selectedAccount?.id,
                                      localeCode: localeCode,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TransactionRowItem extends StatelessWidget {
  const _TransactionRowItem({
    required this.transaction,
    required this.activeAccountId,
    required this.localeCode,
  });

  final BankTransaction transaction;
  final String? activeAccountId;
  final String localeCode;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isIncoming = transaction.isIncomingFor(activeAccountId);
    final formattedAmount = transaction.amount.formatBanking();
    final displayAmount = isIncoming ? '+$formattedAmount' : '-$formattedAmount';
    final amountColor =
        isIncoming ? const Color(0xFF34D399) : Colors.white;

    final formattedTime =
        DateFormat.jm(localeCode).format(transaction.createdAt.toLocal());

    final isPending = transaction.status == TransactionStatus.pending;
    final isFailed = transaction.status == TransactionStatus.failed;

    final statusChipColor = isPending
        ? const Color(0xFF60A5FA)
        : (isFailed ? const Color(0xFFEF4444) : const Color(0xFF34D399));

    final icon = switch (transaction.type) {
      TransactionType.deposit => Icons.south_west_rounded,
      TransactionType.transferIn => Icons.south_west_rounded,
      TransactionType.transferOut => Icons.north_east_rounded,
      TransactionType.transfer => isIncoming
          ? Icons.south_west_rounded
          : Icons.north_east_rounded,
      TransactionType.qrPayment => Icons.qr_code_rounded,
      TransactionType.payment => Icons.payment_rounded,
      TransactionType.fee => Icons.receipt_rounded,
      TransactionType.withdraw => Icons.arrow_outward_rounded,
      TransactionType.interest => Icons.percent_rounded,
    };

    return InkWell(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => TransactionDetailScreen(
              transaction: transaction,
              currentAccountId: activeAccountId,
            ),
          ),
        );
      },
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            // Icon Avatar
            CircleAvatar(
              radius: 20,
              backgroundColor: isIncoming
                  ? const Color(0xFF34D399).withValues(alpha: 0.16)
                  : Colors.white.withValues(alpha: 0.1),
              child: Icon(
                icon,
                size: 20,
                color: isIncoming ? const Color(0xFF34D399) : Colors.white,
              ),
            ),
            const SizedBox(width: 14),

            // Title and Subtitle
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    transaction.effectiveCounterparty,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          (transaction.note != null &&
                                  transaction.note!.trim().isNotEmpty)
                              ? transaction.note!.trim()
                              : formattedTime,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: 0.5),
                          ),
                        ),
                      ),
                      if (transaction.status != TransactionStatus.success) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: statusChipColor.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            isPending ? l10n.statusPending : l10n.statusFailed,
                            style: TextStyle(
                              color: statusChipColor,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),

            // Trailing Amount
            Text(
              displayAmount,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: amountColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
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
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? Colors.black : Colors.white.withValues(alpha: 0.85),
          ),
        ),
      ),
    );
  }
}
