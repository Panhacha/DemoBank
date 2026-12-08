import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/international_transfer_models.dart';
import 'international_transfer_providers.dart';

class InternationalTransferDetailScreen extends ConsumerStatefulWidget {
  final String transferId;
  final InternationalTransfer? initialTransfer;

  const InternationalTransferDetailScreen({
    super.key,
    required this.transferId,
    this.initialTransfer,
  });

  @override
  ConsumerState<InternationalTransferDetailScreen> createState() =>
      _InternationalTransferDetailScreenState();
}

class _InternationalTransferDetailScreenState
    extends ConsumerState<InternationalTransferDetailScreen> {
  bool _isAdvancing = false;
  bool _isCancelling = false;

  Future<void> _handleAdvanceStatus() async {
    setState(() => _isAdvancing = true);
    try {
      await ref
          .read(internationalTransfersProvider.notifier)
          .advanceTransfer(widget.transferId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Status advanced successfully')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to advance: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isAdvancing = false);
    }
  }

  Future<void> _handleCancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('លុបចោលការផ្ទេរប្រាក់?'),
        content: const Text(
          'តើអ្នកពិតជាចង់លុបចោលការផ្ទេរប្រាក់នេះមែនទេ? ចំនួនទឹកប្រាក់ និងថ្លៃសេវានឹងត្រូវបង្វិលសងចូលគណនីដើមរបស់អ្នកវិញភ្លាមៗ។',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('ទេ (No)')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('លុបចោល (Cancel Wire)'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isCancelling = true);
    try {
      await ref
          .read(internationalTransfersProvider.notifier)
          .cancelTransfer(widget.transferId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Transfer cancelled and refunded.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to cancel: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isCancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final transfersAsync = ref.watch(internationalTransfersProvider);

    final tx = transfersAsync.maybeWhen(
      data: (list) {
        final found = list.where((t) => t.id == widget.transferId).firstOrNull;
        return found ?? widget.initialTransfer;
      },
      orElse: () => widget.initialTransfer,
    );

    if (tx == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Transfer Details')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('ស្ថានភាពផ្ទេរប្រាក់ (SWIFT Tracker)'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(internationalTransfersProvider),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Status Header Banner
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: tx.status.color.withAlpha(25),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: tx.status.color.withAlpha(120)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: tx.status.color,
                    child: const Icon(Icons.flight_takeoff, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tx.status.labelKm,
                          style: TextStyle(
                            color: tx.status.color,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          tx.status.labelEn,
                          style: TextStyle(color: tx.status.color.withAlpha(200), fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // SWIFT Reference / UETR Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.cardColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.withAlpha(40)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'លេខយោង SWIFT UETR (Tracking Reference)',
                          style: TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tx.swiftReference,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy, size: 20),
                    tooltip: 'ចម្លងលេខយោង',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: tx.swiftReference));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('SWIFT reference copied to clipboard')),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Live Timeline Progression
            Text(
              'ដំណើរការផ្ទេរប្រាក់ (Transfer Timeline)',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            _buildTimeline(theme, tx),
            const SizedBox(height: 20),

            // Detailed Transfer Info
            Text(
              'ព័ត៌មានលម្អិត (Wire Details)',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.cardColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.withAlpha(40)),
              ),
              child: Column(
                children: [
                  _buildDetailRow('អ្នកទទួល (Beneficiary)', tx.beneficiaryName ?? 'N/A'),
                  _buildDetailRow('ធនាគារ (Bank)', '${tx.beneficiaryBank ?? "N/A"} (${tx.beneficiaryCountry ?? ""})'),
                  _buildDetailRow('SWIFT / BIC', tx.swiftBic ?? 'N/A'),
                  _buildDetailRow('លេខកុង / IBAN', tx.ibanOrAccount ?? 'N/A'),
                  const Divider(height: 16),
                  _buildDetailRow('ទឹកប្រាក់ផ្ញើ', '${tx.sendAmountMinor / 100} ${tx.sendCurrency}'),
                  _buildDetailRow('ទឹកប្រាក់ទទួល', '${tx.receiveAmountMinor / 100} ${tx.receiveCurrency}', isGreen: true),
                  _buildDetailRow('ថ្លៃសេវាធនាគារ', '${tx.feeMinor / 100} ${tx.sendCurrency}'),
                  _buildDetailRow('ប្រភេទថ្លៃសេវា', tx.chargeType.code),
                  _buildDetailRow('គោលបំណង', tx.purposeCode.labelKm),
                  _buildDetailRow('ប្រភពប្រាក់', tx.sourceOfFunds.labelKm),
                  if (tx.failureReason != null)
                    _buildDetailRow('មូលហេតុបរាជ័យ/លុបចោល', tx.failureReason!, isRed: true),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Demo Action: Advance Status Button
            if (tx.status == InternationalTransferStatus.submitted ||
                tx.status == InternationalTransferStatus.screening ||
                tx.status == InternationalTransferStatus.inTransit) ...[
              ElevatedButton.icon(
                icon: const Icon(Icons.fast_forward),
                label: _isAdvancing
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(
                        tx.status == InternationalTransferStatus.inTransit
                            ? 'បញ្ចប់ការផ្ទេរជោគជ័យ (Mark as Completed / Demo)'
                            : 'បញ្ជូនទៅបណ្តាញ SWIFT (Advance to In Transit / Demo)',
                      ),
                onPressed: _isAdvancing ? null : _handleAdvanceStatus,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Cancel Button (if cancellable)
            if (tx.canCancel) ...[
              OutlinedButton.icon(
                icon: const Icon(Icons.cancel_outlined, color: Colors.red),
                label: _isCancelling
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('លុបចោលការផ្ទេរ (Cancel Transfer & Refund)', style: TextStyle(color: Colors.red)),
                onPressed: _isCancelling ? null : _handleCancel,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.red),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTimeline(ThemeData theme, InternationalTransfer tx) {
    final stages = [
      {'code': 'submitted', 'titleKm': 'បានដាក់ស្នើ', 'titleEn': 'Request Submitted'},
      {'code': 'screening', 'titleKm': 'ត្រួតពិនិត្យបទបញ្ញត្តិ', 'titleEn': 'Sanctions Screening'},
      {'code': 'in_transit', 'titleKm': 'កំពុងបញ្ជូនតាម SWIFT', 'titleEn': 'Dispatched & In Transit'},
      {'code': 'completed', 'titleKm': 'បានចូលគណនីជោគជ័យ', 'titleEn': 'Funds Credited'},
    ];

    int currentIdx = 0;
    if (tx.status == InternationalTransferStatus.screening) currentIdx = 1;
    if (tx.status == InternationalTransferStatus.inTransit) currentIdx = 2;
    if (tx.status == InternationalTransferStatus.completed) currentIdx = 3;
    if (tx.status == InternationalTransferStatus.cancelled || tx.status == InternationalTransferStatus.failed) {
      currentIdx = -1;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.withAlpha(40)),
      ),
      child: Column(
        children: stages.asMap().entries.map((entry) {
          final idx = entry.key;
          final stage = entry.value;
          final isPastOrCurrent = currentIdx >= idx;
          final isCurrent = currentIdx == idx;

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: isPastOrCurrent ? Colors.green : Colors.grey.withAlpha(80),
                    child: Icon(
                      isPastOrCurrent ? Icons.check : Icons.circle,
                      size: 14,
                      color: Colors.white,
                    ),
                  ),
                  if (idx < stages.length - 1)
                    Container(
                      width: 2,
                      height: 36,
                      color: (currentIdx > idx) ? Colors.green : Colors.grey.withAlpha(80),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        stage['titleKm']!,
                        style: TextStyle(
                          fontWeight: isCurrent ? FontWeight.bold : FontWeight.w500,
                          color: isPastOrCurrent ? null : Colors.grey,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        stage['titleEn']!,
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey[500],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {bool isGreen = false, bool isRed = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isGreen ? Colors.green : (isRed ? Colors.red : null),
            ),
          ),
        ],
      ),
    );
  }
}

