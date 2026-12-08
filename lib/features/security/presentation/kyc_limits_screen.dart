// lib/features/security/presentation/kyc_limits_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/glass_container.dart';
import '../domain/kyc_models.dart';
import 'kyc_providers.dart';
import 'widgets/secure_screen_guard.dart';

class KycLimitsScreen extends ConsumerWidget {
  const KycLimitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final limitsAsync = ref.watch(kycLimitsProvider);
    final profileAsync = ref.watch(kycProfileProvider);

    return SecureScreenGuard(
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: const Text('កម្រិតគណនី និងដែនកំណត់ / KYC Limits'),
          backgroundColor: Colors.transparent,
          elevation: 0,
          actions: [
            IconButton(
              icon: const Icon(Icons.admin_panel_settings_outlined, color: AppColors.primary),
              tooltip: 'Admin Review (Demo)',
              onPressed: () => context.push('/security/kyc/admin'),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(kycLimitsProvider);
            ref.invalidate(kycProfileProvider);
          },
          child: limitsAsync.when(
            loading: () => const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
            error: (err, stack) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.wifi_off_rounded, size: 64, color: AppColors.error),
                    const SizedBox(height: 16),
                    Text(
                      'មិនអាចទាញយកទិន្នន័យបានទេ / Failed to load limits',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(color: AppColors.textPrimary),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: () => ref.invalidate(kycLimitsProvider),
                      icon: const Icon(Icons.refresh),
                      label: const Text('ព្យាយាមម្តងទៀត / Retry'),
                    ),
                  ],
                ),
              ),
            ),
            data: (limits) {
              return ListView(
                padding: const EdgeInsets.all(16.0),
                children: [
                  _buildCurrentStatusCard(context, limits, profileAsync.asData?.value),
                  const SizedBox(height: 16),
                  _buildDailyUsageCard(context, limits),
                  const SizedBox(height: 16),
                  _buildLimitsDetailCard(context, limits),
                  const SizedBox(height: 24),
                  _buildUpgradeActionSection(context, limits),
                  const SizedBox(height: 24),
                  _buildTiersComparisonTable(context, limits),
                  const SizedBox(height: 32),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentStatusCard(BuildContext context, KycLimits limits, KycProfile? profile) {
    Color badgeColor;
    IconData badgeIcon;
    switch (limits.status) {
      case KycStatus.verified:
        badgeColor = AppColors.success;
        badgeIcon = Icons.verified_user_rounded;
        break;
      case KycStatus.pendingReview:
        badgeColor = AppColors.warning;
        badgeIcon = Icons.hourglass_top_rounded;
        break;
      case KycStatus.rejected:
        badgeColor = AppColors.error;
        badgeIcon = Icons.error_outline_rounded;
        break;
      default:
        badgeColor = AppColors.textSecondary;
        badgeIcon = Icons.shield_outlined;
    }

    return GlassContainer(
      child: Padding(
        padding: const EdgeInsets.all(18.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(badgeIcon, color: badgeColor, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        limits.level.labelKm,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                      ),
                      Text(
                        limits.level.labelEn,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.textSecondary,
                            ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: badgeColor.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    limits.status.labelKm,
                    style: TextStyle(
                      color: badgeColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (profile?.rejectionReason != null && limits.status == KycStatus.rejected) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, color: AppColors.error, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'មូលហេតុ៖ ${profile!.rejectionReason}',
                        style: const TextStyle(color: AppColors.error, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDailyUsageCard(BuildContext context, KycLimits limits) {
    return GlassContainer(
      child: Padding(
        padding: const EdgeInsets.all(18.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'ការចំណាយថ្ងៃនេះ (USD)',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                ),
                Text(
                  '${(limits.usdUsagePercent * 100).toStringAsFixed(0)}%',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: limits.usdUsagePercent,
                minHeight: 8,
                backgroundColor: Colors.white10,
                color: limits.usdUsagePercent > 0.85 ? AppColors.error : AppColors.primary,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'បានប្រើ៖ ${limits.spentTodayUsd.formatBanking()}',
                  style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
                ),
                Text(
                  'នៅសល់៖ ${limits.remainingTodayUsd.formatBanking()}',
                  style: const TextStyle(color: AppColors.success, fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLimitsDetailCard(BuildContext context, KycLimits limits) {
    return GlassContainer(
      child: Padding(
        padding: const EdgeInsets.all(18.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ដែនកំណត់បច្ចុប្បន្ន / Current Limits',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
            ),
            const Divider(color: Colors.white12, height: 24),
            _buildLimitRow('ផ្ទេរប្រាក់ក្នុងមួយដង (USD)', limits.perTxLimitUsd.formatBanking()),
            _buildLimitRow('ផ្ទេរប្រាក់ប្រចាំថ្ងៃ (USD)', limits.dailyLimitUsd.formatBanking()),
            _buildLimitRow('ផ្ទេរប្រាក់ក្នុងមួយដង (KHR)', limits.perTxLimitKhr.formatBanking()),
            _buildLimitRow('ផ្ទេរប្រាក់ប្រចាំថ្ងៃ (KHR)', limits.dailyLimitKhr.formatBanking()),
            const Divider(color: Colors.white12, height: 24),
            _buildFeatureRow('កាតនិម្មិត (Virtual Card)', limits.allowVirtualCard),
            _buildFeatureRow('កាតរូបវន្ត (Physical Card)', limits.allowPhysicalCard),
            _buildFeatureRow('ផ្ទេរប្រាក់អន្តរជាតិ (International)', limits.allowInternational),
          ],
        ),
      ),
    );
  }

  Widget _buildLimitRow(String title, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(title, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13))),
          const SizedBox(width: 8),
          Flexible(child: Text(value, style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13), textAlign: TextAlign.right)),
        ],
      ),
    );
  }

  Widget _buildFeatureRow(String feature, bool allowed) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(feature, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          Row(
            children: [
              Icon(
                allowed ? Icons.check_circle_rounded : Icons.cancel_rounded,
                size: 16,
                color: allowed ? AppColors.success : AppColors.textSecondary,
              ),
              const SizedBox(width: 4),
              Text(
                allowed ? 'អនុញ្ញាត' : 'មិនទាន់អនុញ្ញាត',
                style: TextStyle(
                  color: allowed ? AppColors.success : AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUpgradeActionSection(BuildContext context, KycLimits limits) {
    if (limits.level == KycLevel.full && limits.status == KycStatus.verified) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.success.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
        ),
        child: const Row(
          children: [
            Icon(Icons.workspace_premium_rounded, color: AppColors.success, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'អ្នកទទួលបានកម្រិតខ្ពស់បំផុត (Level 2 Full) រួចរាល់ហើយ!\nYou have reached the highest KYC tier.',
                style: TextStyle(color: AppColors.success, fontSize: 13),
              ),
            ),
          ],
        ),
      );
    }

    final targetLevel = limits.level == KycLevel.none ? KycLevel.basic : KycLevel.full;

    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        padding: const EdgeInsets.symmetric(vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: () => context.push('/security/kyc/wizard'),
      icon: const Icon(Icons.arrow_upward_rounded, color: Colors.black),
      label: Text(
        'ដំឡើងទៅកាន់ ${targetLevel.labelKm} / Upgrade Verification',
        style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 14),
      ),
    );
  }

  Widget _buildTiersComparisonTable(BuildContext context, KycLimits limits) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ប្រៀបធៀបកម្រិត KYC / Tier Comparison',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
        ),
        const SizedBox(height: 12),
        _buildTierSummaryCard(
          level: 'Level 0: មិនទាន់ផ្ទៀងផ្ទាត់ (Unverified)',
          limitsText: 'Max \$100/ថ្ងៃ, \$50/ដង',
          reqs: 'ចុះឈ្មោះដោយលេខទូរស័ព្ទ / Email',
          features: 'គ្មានកាតនិម្មិត/រូបវន្ត គ្មានផ្ទេរអន្តរជាតិ',
          isActive: limits.level == KycLevel.none,
        ),
        const SizedBox(height: 10),
        _buildTierSummaryCard(
          level: 'Level 1: មូលដ្ឋាន (Basic)',
          limitsText: 'Max \$2,000/ថ្ងៃ, \$1,000/ដង',
          reqs: 'អត្តសញ្ញាណប័ណ្ណសញ្ជាតិខ្មែរ + Selfie',
          features: 'បើកកាតនិម្មិត (Virtual Card) បាន',
          isActive: limits.level == KycLevel.basic && limits.status == KycStatus.verified,
        ),
        const SizedBox(height: 10),
        _buildTierSummaryCard(
          level: 'Level 2: កម្រិតខ្ពស់ (Full)',
          limitsText: 'Max \$10,000/ថ្ងៃ, \$5,000/ដង',
          reqs: 'Level 1 + លិខិតបញ្ជាក់អាសយដ្ឋាន + ប្រភពចំណូល',
          features: 'កាតរូបវន្ត (Physical Card) + ផ្ទេរអន្តរជាតិ',
          isActive: limits.level == KycLevel.full && limits.status == KycStatus.verified,
        ),
      ],
    );
  }

  Widget _buildTierSummaryCard({
    required String level,
    required String limitsText,
    required String reqs,
    required String features,
    required bool isActive,
  }) {
    return GlassContainer(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: isActive ? Border.all(color: AppColors.primary, width: 1.5) : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    level,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isActive ? AppColors.primary : AppColors.textPrimary,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (isActive)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text('បច្ចុប្បន្ន', style: TextStyle(color: AppColors.primary, fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(limitsText, style: const TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('ឯកសារ៖ $reqs', style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
            Text('មុខងារ៖ $features', style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}
