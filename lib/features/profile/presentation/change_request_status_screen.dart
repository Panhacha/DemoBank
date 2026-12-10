import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:demo_bank_app/core/widgets/async_state_view.dart';
import 'package:demo_bank_app/features/profile/domain/profile_change_request.dart';
import 'package:demo_bank_app/features/profile/presentation/profile_providers.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';

class ChangeRequestStatusScreen extends ConsumerWidget {
  const ChangeRequestStatusScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isKhmer = ref.watch(localeProvider).languageCode == 'km';
    final requestsAsync = ref.watch(profileChangeRequestsProvider);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? Colors.transparent : const Color(0xFF090D16),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          isKhmer ? 'សំណើកែប្រែទិន្នន័យ' : 'Change Requests',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF2563EB),
        foregroundColor: Colors.white,
        onPressed: () => context.push('/profile/request-identity-change'),
        icon: const Icon(Icons.add),
        label: Text(isKhmer ? 'ស្នើសុំថ្មី' : 'New Request'),
      ),
      body: AsyncStateView<List<ProfileChangeRequest>>(
        isLoading: requestsAsync.isLoading,
        error: requestsAsync.error,
        data: requestsAsync.asData?.value,
        onRetry: () => ref.invalidate(profileChangeRequestsProvider),
        builder: (context, requests) {
          if (requests.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.assignment_turned_in_outlined, size: 54, color: Colors.white24),
                  const SizedBox(height: 12),
                  Text(
                    isKhmer ? 'គ្មានសំណើកែប្រែទិន្នន័យទេ' : 'No change requests yet',
                    style: const TextStyle(color: Colors.white54, fontSize: 15),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: requests.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (ctx, index) {
              final req = requests[index];
              return _buildRequestCard(context, ref, req, isKhmer);
            },
          );
        },
      ),
    );
  }

  Widget _buildRequestCard(
    BuildContext context,
    WidgetRef ref,
    ProfileChangeRequest req,
    bool isKhmer,
  ) {
    Color statusColor;
    switch (req.status) {
      case ChangeRequestStatus.approved:
        statusColor = const Color(0xFF10B981);
        break;
      case ChangeRequestStatus.rejected:
        statusColor = const Color(0xFFEF4444);
        break;
      case ChangeRequestStatus.pendingReview:
      case ChangeRequestStatus.pendingVerification:
        statusColor = const Color(0xFF38BDF8);
        break;
      case ChangeRequestStatus.cancelled:
        statusColor = Colors.white38;
        break;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF131D31),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                req.fieldGroupLabel(isKhmer),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: statusColor.withOpacity(0.4)),
                ),
                child: Text(
                  req.status.label(isKhmer),
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          if (req.reason != null && req.reason!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '${isKhmer ? "មូលហេតុ" : "Reason"}: ${req.reason}',
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ],
          if (req.rejectionReason != null && req.rejectionReason!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withOpacity(0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${isKhmer ? "មូលហេតុនៃការបដិសេធ" : "Rejection Reason"}: ${req.rejectionReason}',
                style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${req.createdAt.year}-${req.createdAt.month.toString().padLeft(2, '0')}-${req.createdAt.day.toString().padLeft(2, '0')}',
                style: const TextStyle(color: Colors.white38, fontSize: 12),
              ),
              if (req.status == ChangeRequestStatus.pendingReview ||
                  req.status == ChangeRequestStatus.pendingVerification)
                TextButton(
                  onPressed: () async {
                    final repo = ref.read(profileRepositoryProvider);
                    await repo.cancelChangeRequest(req.id);
                    ref.invalidate(profileChangeRequestsProvider);
                  },
                  child: Text(
                    isKhmer ? 'បោះបង់សំណើ' : 'Cancel Request',
                    style: const TextStyle(color: Color(0xFFF87171), fontSize: 12),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
