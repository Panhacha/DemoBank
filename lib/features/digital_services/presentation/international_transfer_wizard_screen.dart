import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../domain/international_transfer_models.dart';
import 'international_transfer_providers.dart';
import 'multicurrency_providers.dart';
import 'widgets/add_edit_beneficiary_sheet.dart';
import 'widgets/international_quote_confirm_sheet.dart';

class InternationalTransferWizardScreen extends ConsumerStatefulWidget {
  final String? initialBeneficiaryId;

  const InternationalTransferWizardScreen({super.key, this.initialBeneficiaryId});

  @override
  ConsumerState<InternationalTransferWizardScreen> createState() =>
      _InternationalTransferWizardScreenState();
}

class _InternationalTransferWizardScreenState
    extends ConsumerState<InternationalTransferWizardScreen> {
  final _amountController = TextEditingController();
  final _purposeTextController = TextEditingController();

  String? _selectedAccountId;
  InternationalBeneficiary? _selectedBeneficiary;
  SwiftChargeType _chargeType = SwiftChargeType.our;
  TransferPurposeCode _purposeCode = TransferPurposeCode.familySupport;
  SourceOfFundsCode _sourceOfFunds = SourceOfFundsCode.salary;

  bool _isLoadingQuote = false;

  @override
  void initState() {
    super.initState();
    _amountController.text = '500';
  }

  @override
  void dispose() {
    _amountController.dispose();
    _purposeTextController.dispose();
    super.dispose();
  }

  Future<void> _handleGetQuoteAndProceed() async {
    if (_selectedAccountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a sender account')),
      );
      return;
    }
    if (_selectedBeneficiary == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select or add a recipient beneficiary')),
      );
      return;
    }

    final amountText = _amountController.text.trim();
    final amountDouble = double.tryParse(amountText);
    if (amountDouble == null || amountDouble <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid transfer amount')),
      );
      return;
    }

    final amountMinor = (amountDouble * 100).toInt();

    setState(() => _isLoadingQuote = true);
    try {
      await ref.read(internationalQuoteProvider.notifier).fetchQuote(
            fromAccountId: _selectedAccountId!,
            beneficiaryId: _selectedBeneficiary!.id,
            sendAmountMinor: amountMinor,
            chargeType: _chargeType.code,
          );

      final quoteState = ref.read(internationalQuoteProvider);
      if (quoteState.quote != null && mounted) {
        final resultTx = await InternationalQuoteConfirmSheet.show(
          context,
          quote: quoteState.quote!,
          purposeCode: _purposeCode.code,
          purposeText: _purposeTextController.text.trim().isEmpty ? null : _purposeTextController.text.trim(),
          sourceOfFunds: _sourceOfFunds.code,
        );

        if (resultTx != null && mounted) {
          // Navigate to transfer detail tracker
          context.pushReplacement('/services/international-transfer/${resultTx.id}', extra: resultTx);
        }
      } else if (quoteState.error != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to get quote: ${quoteState.error}'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingQuote = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final overviewAsync = ref.watch(multiCurrencyOverviewProvider);
    final beneficiariesAsync = ref.watch(internationalBeneficiariesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ផ្ទេរប្រាក់ទៅក្រៅប្រទេស (SWIFT)', style: TextStyle(fontSize: 16)),
            Text('International Wire Transfer', style: TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Step 1: Select Source Account
            Text(
              '១. ជ្រើសរើសគណនីផ្ញើ (Source Account)',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            overviewAsync.when(
              data: (overview) {
                if (overview.accounts.isEmpty) {
                  return const Text('No accounts available.');
                }
                _selectedAccountId ??= overview.accounts.first.id;

                return DropdownButtonFormField<String>(
                  value: _selectedAccountId,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                    border: OutlineInputBorder(),
                  ),
                  items: overview.accounts.map((acc) {
                    final balanceStr = '${acc.balance.toStringAsFixed(acc.minorUnitExponent)} ${acc.currency}';
                    final masked = acc.accountNo.length > 4
                        ? '•••• ${acc.accountNo.substring(acc.accountNo.length - 4)}'
                        : acc.accountNo;
                    return DropdownMenuItem(
                      value: acc.id,
                      child: Text('Account $masked ($balanceStr)'),
                    );
                  }).toList(),
                  onChanged: (v) => setState(() => _selectedAccountId = v),
                );
              },
              loading: () => const LinearProgressIndicator(),
              error: (err, _) => Text('Error loading accounts: $err', style: const TextStyle(color: Colors.red)),
            ),
            const SizedBox(height: 20),

            // Step 2: Select or Add Beneficiary
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '២. អ្នកទទួលនៅបរទេស (Beneficiary)',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('បន្ថែមថ្មី'),
                  onPressed: () async {
                    final created = await AddEditBeneficiarySheet.show(context);
                    if (created != null && mounted) {
                      setState(() => _selectedBeneficiary = created);
                    }
                  },
                ),
              ],
            ),
            beneficiariesAsync.when(
              data: (beneficiaries) {
                if (beneficiaries.isEmpty) {
                  return OutlinedButton.icon(
                    icon: const Icon(Icons.person_add),
                    label: const Text('ចុចទីនេះដើម្បីបន្ថែមអ្នកទទួលនៅក្រៅប្រទេស'),
                    onPressed: () async {
                      final created = await AddEditBeneficiarySheet.show(context);
                      if (created != null && mounted) {
                        setState(() => _selectedBeneficiary = created);
                      }
                    },
                  );
                }

                _selectedBeneficiary ??= beneficiaries.first;

                return DropdownButtonFormField<String>(
                  value: _selectedBeneficiary?.id,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.public),
                    border: OutlineInputBorder(),
                  ),
                  items: beneficiaries.map((b) {
                    return DropdownMenuItem(
                      value: b.id,
                      child: Text('${b.displayName} - ${b.bankName} (${b.country})'),
                    );
                  }).toList(),
                  onChanged: (id) {
                    final found = beneficiaries.firstWhere((b) => b.id == id);
                    setState(() => _selectedBeneficiary = found);
                  },
                );
              },
              loading: () => const LinearProgressIndicator(),
              error: (err, _) => Text('Error loading recipients: $err', style: const TextStyle(color: Colors.red)),
            ),
            const SizedBox(height: 20),

            // Step 3: Enter Amount
            Text(
              '៣. ចំនួនទឹកប្រាក់ផ្ញើ (Send Amount)',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.attach_money),
                suffixText: _selectedBeneficiary?.currency ?? 'USD',
                border: const OutlineInputBorder(),
                hintText: 'Enter amount e.g. 1000',
              ),
            ),
            const SizedBox(height: 20),

            // Step 4: Charge Type (OUR / SHA / BEN)
            Text(
              '៤. ប្រភេទបង់ថ្លៃសេវា SWIFT (Charge Type)',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            ...SwiftChargeType.values.map((ct) {
              final isSelected = _chargeType == ct;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: isSelected ? theme.colorScheme.primary.withAlpha(20) : theme.cardColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected ? theme.colorScheme.primary : Colors.grey.withAlpha(40),
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: RadioListTile<SwiftChargeType>(
                  value: ct,
                  groupValue: _chargeType,
                  onChanged: (v) => setState(() => _chargeType = v ?? SwiftChargeType.our),
                  title: Text(ct.labelKm, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  subtitle: Text(ct.labelEn, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                ),
              );
            }),
            const SizedBox(height: 20),

            // Step 5: Purpose of Transfer & Source of Funds
            Text(
              '៥. គោលបំណងនៃការផ្ទេរប្រាក់ (AML Purpose & Funds)',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<TransferPurposeCode>(
              value: _purposeCode,
              decoration: const InputDecoration(
                labelText: 'គោលបំណងផ្ទេរ (Purpose) *',
                prefixIcon: Icon(Icons.description_outlined),
                border: OutlineInputBorder(),
              ),
              items: TransferPurposeCode.values.map((p) {
                return DropdownMenuItem(value: p, child: Text(p.labelKm));
              }).toList(),
              onChanged: (v) => setState(() => _purposeCode = v ?? TransferPurposeCode.familySupport),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _purposeTextController,
              decoration: const InputDecoration(
                labelText: 'កំណត់សម្គាល់បន្ថែម (e.g. Student ID, Invoice #)',
                prefixIcon: Icon(Icons.notes),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<SourceOfFundsCode>(
              value: _sourceOfFunds,
              decoration: const InputDecoration(
                labelText: 'ប្រភពចំណូល (Source of Funds) *',
                prefixIcon: Icon(Icons.monetization_on_outlined),
                border: OutlineInputBorder(),
              ),
              items: SourceOfFundsCode.values.map((s) {
                return DropdownMenuItem(value: s, child: Text(s.labelKm));
              }).toList(),
              onChanged: (v) => setState(() => _sourceOfFunds = v ?? SourceOfFundsCode.salary),
            ),
            const SizedBox(height: 28),

            // Review Quote & Send Button
            ElevatedButton(
              onPressed: _isLoadingQuote ? null : _handleGetQuoteAndProceed,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _isLoadingQuote
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('ពិនិត្យអត្រាប្តូរប្រាក់ និងថ្លៃសេវា (Get Quote & Review)'),
            ),
          ],
        ),
      ),
    );
  }
}

