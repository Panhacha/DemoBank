// lib/features/security/presentation/kyc_admin_review_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/glass_container.dart';
import '../../auth/presentation/auth_providers.dart';
import 'kyc_providers.dart';
import 'widgets/secure_screen_guard.dart';

class KycAdminReviewScreen extends ConsumerStatefulWidget {
  const KycAdminReviewScreen({super.key});

  @override
  ConsumerState<KycAdminReviewScreen> createState() => _KycAdminReviewScreenState();
}

class _KycAdminReviewScreenState extends ConsumerState<KycAdminReviewScreen> {
  bool _isProcessing = false;
  String? _statusMessage;

  Future<void> _handleReview({
    required String userId,
    required String decision,
    int approvedLevel = 1,
    String? reason,
  }) async {
    setState(() {
      _isProcessing = true;
      _statusMessage = null;
    });

    try {
      final repo = ref.read(kycRepositoryProvider);
      await repo.reviewKyc(
        targetUserId: userId,
        decision: decision,
        approvedLevel: approvedLevel,
        reason: reason,
      );

      ref.invalidate(kycLimitsProvider);
      ref.invalidate(kycProfileProvider);

      if (mounted) {
        setState(() {
          _isProcessing = false;
          _statusMessage = decision == 'approve'
              ? 'បានអនុម័តកម្រិត $approvedLevel ដោយជោគជ័យ! / Approved Level $approvedLevel'
              : 'បានបដិសេធសំណើដោយជោគជ័យ / Submission Rejected';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_statusMessage!),
            backgroundColor: decision == 'approve' ? AppColors.success : AppColors.error,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _statusMessage = 'កំហុស៖ ${e.toString()}';
        });
      }
    }
  }

  void _showRejectDialog(String userId) {
    final reasonCtrl = TextEditingController(text: 'រូបថតមិនច្បាស់ ឬព័ត៌មានមិនត្រូវគ្នា / Unclear document photo');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('បដិសេធសំណើ KYC / Reject KYC', style: TextStyle(color: AppColors.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('បញ្ជាក់មូលហេតុនៃការបដិសេធ៖', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
            const SizedBox(height: 8),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
              decoration: const InputDecoration(
                filled: true,
                fillColor: Colors.black26,
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => ctx.pop(),
            child: const Text('បោះបង់ / Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () {
              ctx.pop();
              _handleReview(userId: userId, decision: 'reject', reason: reasonCtrl.text);
            },
            child: const Text('បដិសេធ / Reject', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(kycProfileProvider);
    final userProfile = ref.watch(authControllerProvider).asData?.value.profile;
    final currentUserId = userProfile?.id ?? 'demo-user-id';

    return SecureScreenGuard(
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: const Text('ផ្ទាំងត្រួតពិនិត្យ KYC (Admin Demo)'),
          backgroundColor: Colors.transparent,
          elevation: 0,
        ),
        body: ListView(
          padding: const EdgeInsets.all(16.0),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, color: AppColors.warning, size: 22),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'នេះជាផ្ទាំងសាកល្បង (Admin Simulation) សម្រាប់ Review និង Approve/Reject KYC ដើម្បីសាកល្បងការផ្លាស់ប្តូរដែនកំណត់ (Limits) ជាក់ស្តែង។',
                      style: TextStyle(color: AppColors.textPrimary, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            profileAsync.when(
              loading: () => const Center(child: CircularProgressIndicator(color: AppColors.primary)),
              error: (err, _) => Center(child: Text('កំហុស៖ $err', style: const TextStyle(color: AppColors.error))),
              data: (profile) {
                if (profile == null) {
                  return GlassContainer(
                    child: Padding(
                      padding: const EdgeInsets.all(20.0),
                      child: Column(
                        children: [
                          const Icon(Icons.inbox_outlined, size: 48, color: AppColors.textSecondary),
                          const SizedBox(height: 12),
                          const Text(
                            'មិនទាន់មានសំណើ KYC នៅឡើយទេ / No KYC Submitted',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                            onPressed: () => context.push('/security/kyc/wizard'),
                            icon: const Icon(Icons.add, color: Colors.black),
                            label: const Text('បង្កើតសំណើថ្មី / Start KYC Wizard', style: TextStyle(color: Colors.black)),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GlassContainer(
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'ព័ត៌មានសំណើ KYC',
                                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.textPrimary,
                                      ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    profile.status.labelKm,
                                    style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold, fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                            const Divider(color: Colors.white12, height: 20),
                            _buildInfoRow('ឈ្មោះជាភាសាខ្មែរ', profile.fullNameKm ?? 'ចាន់ សុខា'),
                            _buildInfoRow('ឈ្មោះជាអក្សរឡាតាំង', profile.fullNameEn ?? 'CHAN SOKHA'),
                            _buildInfoRow('ប្រភេទឯកសារ', profile.documentType.labelKm),
                            _buildInfoRow('លេខអត្តសញ្ញាណ', profile.idNumber ?? '010123456'),
                            _buildInfoRow('សញ្ជាតិ', profile.nationality),
                            _buildInfoRow('អាសយដ្ឋាន', profile.address ?? 'Phnom Penh'),
                            if (profile.occupation != null) _buildInfoRow('មុខរបរ', profile.occupation!),
                            if (profile.sourceOfFunds != null) _buildInfoRow('ប្រភពចំណូល', profile.sourceOfFunds!),
                            const Divider(color: Colors.white12, height: 20),
                            _buildInfoRow('ពិន្ទុភាពរស់រវើក (Liveness)', '${(profile.livenessScore * 100).toStringAsFixed(0)}%'),
                            _buildInfoRow('ទណ្ឌកម្ម Watchlist/PEP', profile.pepScreeningFlag ? 'Flagged (High Risk)' : 'Clean (Low Risk)'),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (_isProcessing)
                      const Center(child: CircularProgressIndicator(color: AppColors.primary))
                    else
                      Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.success,
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                  ),
                                  onPressed: () => _handleReview(
                                    userId: currentUserId,
                                    decision: 'approve',
                                    approvedLevel: 1,
                                  ),
                                  icon: const Icon(Icons.check, color: Colors.white),
                                  label: const Text('អនុម័ត Level 1', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                  ),
                                  onPressed: () => _handleReview(
                                    userId: currentUserId,
                                    decision: 'approve',
                                    approvedLevel: 2,
                                  ),
                                  icon: const Icon(Icons.verified, color: Colors.black),
                                  label: const Text('អនុម័ត Level 2', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.error,
                                side: const BorderSide(color: AppColors.error),
                                padding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              onPressed: () => _showRejectDialog(currentUserId),
                              icon: const Icon(Icons.close),
                              label: const Text('បដិសេធសំណើ / Reject Submission', style: TextStyle(fontWeight: FontWeight.bold)),
                            ),
                          ),
                        ],
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13))),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}
