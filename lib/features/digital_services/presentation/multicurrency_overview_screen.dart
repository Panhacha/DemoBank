import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/theme/app_colors.dart';
import 'package:demo_bank_app/features/digital_services/domain/currency_models.dart';
import 'package:demo_bank_app/features/digital_services/presentation/multicurrency_providers.dart';
import 'package:demo_bank_app/features/digital_services/presentation/widgets/open_currency_account_sheet.dart';
import 'package:demo_bank_app/features/digital_services/presentation/widgets/rate_history_bottom_sheet.dart';

class MultiCurrencyOverviewScreen extends ConsumerWidget {
  const MultiCurrencyOverviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overviewAsync = ref.watch(multiCurrencyOverviewProvider);
    final baseDisplay = ref.watch(baseDisplayCurrencyProvider);
    final ratesAsync = ref.watch(fxRatesProvider('USD'));
    final activeFilter = ref.watch(currencyFilterProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ពហុរូបិយប័ណ្ណ',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              'Multi-Currency Portfolio',
              style: TextStyle(fontSize: 12, color: Colors.white60),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'ផ្ទុកឡើងវិញ',
            onPressed: () {
              ref.invalidate(multiCurrencyOverviewProvider);
              ref.invalidate(fxRatesProvider('USD'));
            },
          ),
        ],
      ),
      body: overviewAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 48, color: AppColors.error),
                const SizedBox(height: 16),
                Text(
                  'មិនអាចទាញយកទិន្នន័យគណនីបានទេ:\n$err',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => ref.invalidate(multiCurrencyOverviewProvider),
                  child: const Text('ព្យាយាមម្តងទៀត (Retry)'),
                ),
              ],
            ),
          ),
        ),
        data: (overview) {
          final filteredGroups = activeFilter == null
              ? overview.groups
              : overview.groups.where((g) => g.currency == activeFilter).toList();

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(multiCurrencyOverviewProvider);
              ref.invalidate(fxRatesProvider('USD'));
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                // 1. Estimated Portfolio Balance Card
                _buildPortfolioCard(context, ref, overview, baseDisplay),
                const SizedBox(height: 16),

                // 2. Action Buttons (Open Currency Account & FX shortcut)
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        key: const Key('btn_open_currency_account'),
                        onPressed: () => OpenCurrencyAccountSheet.show(context),
                        icon: const Icon(Icons.add_circle_outline, size: 18),
                        label: const Text('បើកគណនីថ្មី'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('btn_fx_exchange_shortcut'),
                        onPressed: () => context.push(AppRoutes.currencyExchange),
                        icon: const Icon(Icons.swap_horiz, size: 18),
                        label: const Text('ប្តូរប្រាក់ (FX)'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white24),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const Key('btn_intl_transfer_shortcut'),
                    onPressed: () => context.push(AppRoutes.internationalTransfer),
                    icon: const Icon(Icons.flight_takeoff, size: 18),
                    label: const Text('ផ្ទេរប្រាក់ទៅក្រៅប្រទេស (SWIFT Wire)'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: const BorderSide(color: AppColors.primary),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // 3. Currency Filter Chips
                _buildCurrencyFilterBar(ref, overview, activeFilter),
                const SizedBox(height: 16),

                // 4. Accounts Grouped By Currency
                if (filteredGroups.isEmpty)
                  _buildEmptyAccountsView(activeFilter)
                else
                  ...filteredGroups.map((g) => _buildCurrencyGroupCard(context, g)),

                const SizedBox(height: 24),

                // 5. Live Exchange Rates Ticker
                _buildFxRatesSection(context, ratesAsync),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildPortfolioCard(
    BuildContext context,
    WidgetRef ref,
    MultiCurrencyOverview overview,
    String baseDisplay,
  ) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.25),
            AppColors.surface,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'សមតុល្យប៉ាន់ស្មានសរុប',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white70,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Base Currency Toggle (USD <-> KHR)
              Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _baseToggleChip(
                      label: 'USD',
                      isSelected: baseDisplay == 'USD',
                      onTap: () => ref
                          .read(baseDisplayCurrencyProvider.notifier)
                          .setCurrency('USD'),
                    ),
                    _baseToggleChip(
                      label: 'KHR',
                      isSelected: baseDisplay == 'KHR',
                      onTap: () => ref
                          .read(baseDisplayCurrencyProvider.notifier)
                          .setCurrency('KHR'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            overview.formattedApproxTotal,
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.bold,
              color: Colors.white,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 12),

          // Mandatory Disclaimer Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline, size: 14, color: AppColors.warning),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    overview.estimateDisclaimerKm,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.warning,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _baseToggleChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: isSelected ? Colors.black : Colors.white70,
          ),
        ),
      ),
    );
  }

  Widget _buildCurrencyFilterBar(
    WidgetRef ref,
    MultiCurrencyOverview overview,
    String? activeFilter,
  ) {
    final currencies = ['All', ...overview.groups.map((g) => g.currency)];

    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: currencies.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, idx) {
          final curr = currencies[idx];
          final isSelected =
              (curr == 'All' && activeFilter == null) || (curr == activeFilter);

          return ChoiceChip(
            selected: isSelected,
            label: Text(
              curr == 'All' ? 'ទាំងអស់ (All)' : curr,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? Colors.black : Colors.white70,
              ),
            ),
            selectedColor: AppColors.primary,
            backgroundColor: AppColors.surface,
            onSelected: (val) {
              ref.read(currencyFilterProvider.notifier).setFilter(
                    curr == 'All' ? null : curr,
                  );
            },
          );
        },
      ),
    );
  }

  Widget _buildCurrencyGroupCard(BuildContext context, CurrencyAccountGroup group) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Group Header
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Text(
                  group.flagEmoji ?? '💱',
                  style: const TextStyle(fontSize: 24),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${group.nameKm} (${group.currency})',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        '${group.accounts.length} គណនី (${group.nameEn})',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white54,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  group.formattedTotalBalance,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Colors.white10),

          // Individual Accounts in this Group
          ...group.accounts.map((acc) => _buildAccountTile(context, acc)),
        ],
      ),
    );
  }

  Widget _buildAccountTile(BuildContext context, MultiCurrencyAccountItem acc) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              acc.type == 'primary'
                  ? Icons.star_border
                  : Icons.account_balance_wallet_outlined,
              size: 20,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  acc.maskedAccountNo,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  acc.type == 'primary' ? 'គណនីចម្បង (Primary)' : 'គណនីសន្សំ (Savings)',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Colors.white54,
                  ),
                ),
              ],
            ),
          ),
          Text(
            acc.formattedBalance,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyAccountsView(String? activeFilter) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          const Icon(Icons.account_balance_outlined,
              size: 40, color: Colors.white38),
          const SizedBox(height: 12),
          Text(
            activeFilter == null
                ? 'មិនទាន់មានគណនីនៅឡើយទេ'
                : 'គ្មានគណនីជារូបិយប័ណ្ណ $activeFilter នៅឡើយទេ',
            style: const TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _buildFxRatesSection(
    BuildContext context,
    AsyncValue<List<FxRate>> ratesAsync,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'អត្រាប្តូរប្រាក់ទីផ្សារ (FX Rates)',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
            SizedBox(width: 8),
            Text(
              'ចុចមើលនិន្នាការ 30 ថ្ងៃ',
              style: TextStyle(fontSize: 11, color: Colors.white54),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ratesAsync.when(
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(),
            ),
          ),
          error: (err, _) => Text(
            'មិនអាចទាញអត្រាប្តូរប្រាក់: $err',
            style: const TextStyle(color: AppColors.error),
          ),
          data: (rates) {
            return Column(
              children: rates.map((rate) {
                return Card(
                  color: AppColors.surface,
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: Colors.white10),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => RateHistoryBottomSheet.show(context, rate),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Text(rate.flagEmoji ?? '💱',
                              style: const TextStyle(fontSize: 22)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${rate.baseCurrency}/${rate.quoteCurrency}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                                Text(
                                  rate.nameKm,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.white54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'ទិញ: ${rate.formatRate(rate.buyRate)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.success,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                'លក់: ${rate.formatRate(rate.sellRate)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.warning,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.chevron_right,
                              size: 18, color: Colors.white38),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}
