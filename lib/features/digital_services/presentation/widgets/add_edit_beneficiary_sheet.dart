import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/gateways/screening_gateway.dart';
import '../../domain/international_transfer_models.dart';
import '../international_transfer_providers.dart';

class AddEditBeneficiarySheet extends ConsumerStatefulWidget {
  final InternationalBeneficiary? existing;

  const AddEditBeneficiarySheet({super.key, this.existing});

  static Future<InternationalBeneficiary?> show(
    BuildContext context, {
    InternationalBeneficiary? existing,
  }) {
    return showModalBottomSheet<InternationalBeneficiary>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AddEditBeneficiarySheet(existing: existing),
    );
  }

  @override
  ConsumerState<AddEditBeneficiarySheet> createState() => _AddEditBeneficiarySheetState();
}

class _AddEditBeneficiarySheetState extends ConsumerState<AddEditBeneficiarySheet> {
  final _formKey = GlobalKey<FormState>();
  final _screeningGateway = MockScreeningGateway();

  late final TextEditingController _nameController;
  late final TextEditingController _countryController;
  late final TextEditingController _addressController;
  late final TextEditingController _bankNameController;
  late final TextEditingController _swiftController;
  late final TextEditingController _accountController;
  late final TextEditingController _nicknameController;

  String _selectedCurrency = 'USD';
  String _selectedRelationship = 'family';
  bool _isSaving = false;
  ScreeningResult? _liveScreeningResult;

  static const _popularCountries = [
    'United States',
    'Thailand',
    'Singapore',
    'France',
    'United Kingdom',
    'Australia',
    'China',
    'Japan',
    'Canada',
    'Germany',
  ];

  static const _supportedCurrencies = ['USD', 'EUR', 'THB', 'GBP', 'AUD', 'JPY', 'CNY', 'SGD'];

  @override
  void initState() {
    super.initState();
    final b = widget.existing;
    _nameController = TextEditingController(text: b?.fullName ?? '');
    _countryController = TextEditingController(text: b?.country ?? 'United States');
    _addressController = TextEditingController(text: b?.address ?? '');
    _bankNameController = TextEditingController(text: b?.bankName ?? '');
    _swiftController = TextEditingController(text: b?.swiftBic ?? '');
    _accountController = TextEditingController(text: b?.ibanOrAccount ?? '');
    _nicknameController = TextEditingController(text: b?.nickname ?? '');
    _selectedCurrency = b?.currency ?? 'USD';
    _selectedRelationship = b?.relationship ?? 'family';

    _nameController.addListener(_triggerLiveScreening);
    _swiftController.addListener(_triggerLiveScreening);
  }

  @override
  void dispose() {
    _nameController.removeListener(_triggerLiveScreening);
    _swiftController.removeListener(_triggerLiveScreening);
    _nameController.dispose();
    _countryController.dispose();
    _addressController.dispose();
    _bankNameController.dispose();
    _swiftController.dispose();
    _accountController.dispose();
    _nicknameController.dispose();
    super.dispose();
  }

  void _triggerLiveScreening() async {
    final name = _nameController.text.trim();
    final swift = _swiftController.text.trim();
    if (name.length >= 3) {
      final res = await _screeningGateway.screenBeneficiary(
        fullName: name,
        country: _countryController.text,
        swiftBic: swift,
      );
      if (mounted) {
        setState(() => _liveScreeningResult = res);
      }
    }
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    if (_liveScreeningResult?.isBlocked == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Recipient blocked by compliance: ${_liveScreeningResult?.reason}'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final saved = await ref.read(internationalBeneficiariesProvider.notifier).saveBeneficiary(
            id: widget.existing?.id,
            fullName: _nameController.text.trim(),
            country: _countryController.text.trim(),
            address: _addressController.text.trim(),
            bankName: _bankNameController.text.trim(),
            swiftBic: _swiftController.text.trim().toUpperCase(),
            ibanOrAccount: _accountController.text.trim(),
            currency: _selectedCurrency,
            relationship: _selectedRelationship,
            nickname: _nicknameController.text.trim().isEmpty ? null : _nicknameController.text.trim(),
          );
      if (mounted) {
        Navigator.of(context).pop(saved);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving beneficiary: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isEdit = widget.existing != null;

    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        left: 20,
        right: 20,
        top: 20,
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isEdit ? 'កែប្រែព័ត៌មានអ្នកទទួល' : 'បន្ថែមអ្នកទទួលនៅក្រៅប្រទេស',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          isEdit ? 'Edit International Beneficiary' : 'Add International Recipient (SWIFT)',
                          style: theme.textTheme.bodySmall?.copyWith(color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const Divider(height: 24),

              // Live screening alert banner
              if (_liveScreeningResult != null) ...[
                if (_liveScreeningResult!.isBlocked)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.withAlpha(30),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.red),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.block, color: Colors.red),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            '⚠️ ${_liveScreeningResult!.reason}',
                            style: const TextStyle(color: Colors.red, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  )
                else if (_liveScreeningResult!.status == ScreeningStatus.flaggedForReview)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.amber.withAlpha(30),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.amber),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline, color: Colors.amber),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'ℹ️ ${_liveScreeningResult!.reason}',
                            style: const TextStyle(color: Colors.amber, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],

              // Full Name
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'ឈ្មោះពេញអ្នកទទួល (Full Name) *',
                  hintText: 'e.g. John Doe',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter full name' : null,
              ),
              const SizedBox(height: 12),

              // Country Selector
              DropdownButtonFormField<String>(
                value: _popularCountries.contains(_countryController.text)
                    ? _countryController.text
                    : _popularCountries.first,
                decoration: const InputDecoration(
                  labelText: 'ប្រទេសគោលដៅ (Country) *',
                  prefixIcon: Icon(Icons.public),
                ),
                items: _popularCountries
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (val) {
                  if (val != null) {
                    _countryController.text = val;
                    _triggerLiveScreening();
                  }
                },
              ),
              const SizedBox(height: 12),

              // Bank Name
              TextFormField(
                controller: _bankNameController,
                decoration: const InputDecoration(
                  labelText: 'ឈ្មោះធនាគារ (Bank Name) *',
                  hintText: 'e.g. JPMorgan Chase, Kasikornbank, BNP Paribas',
                  prefixIcon: Icon(Icons.account_balance),
                ),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter bank name' : null,
              ),
              const SizedBox(height: 12),

              // SWIFT / BIC Code
              TextFormField(
                controller: _swiftController,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'SWIFT / BIC Code (8 ឬ 11 តួអក្សរ) *',
                  hintText: 'e.g. CHASUS33XXX',
                  prefixIcon: Icon(Icons.vpn_key_outlined),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'SWIFT BIC is required';
                  final clean = v.trim().toUpperCase();
                  if (clean.length != 8 && clean.length != 11) {
                    return 'SWIFT BIC must be 8 or 11 characters';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),

              // IBAN or Account Number
              TextFormField(
                controller: _accountController,
                decoration: const InputDecoration(
                  labelText: 'លេខគណនី ឬ IBAN (Account / IBAN) *',
                  hintText: 'e.g. US64CHAS12345678901234',
                  prefixIcon: Icon(Icons.numbers),
                ),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Account number / IBAN required' : null,
              ),
              const SizedBox(height: 12),

              // Currency & Relationship
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _selectedCurrency,
                      decoration: const InputDecoration(
                        labelText: 'រូបិយប័ណ្ណទទួល',
                        prefixIcon: Icon(Icons.currency_exchange),
                      ),
                      items: _supportedCurrencies
                          .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                          .toList(),
                      onChanged: (v) => setState(() => _selectedCurrency = v ?? 'USD'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _selectedRelationship,
                      decoration: const InputDecoration(
                        labelText: 'ទំនាក់ទំនង',
                        prefixIcon: Icon(Icons.people_outline),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'family', child: Text('គ្រួសារ / Family')),
                        DropdownMenuItem(value: 'friend', child: Text('មិត្តភក្តិ / Friend')),
                        DropdownMenuItem(value: 'business', child: Text('អាជីវកម្ម / Business')),
                        DropdownMenuItem(value: 'education', child: Text('សាលា / Education')),
                        DropdownMenuItem(value: 'self', child: Text('ខ្លួនឯង / Self')),
                        DropdownMenuItem(value: 'other', child: Text('ផ្សេងទៀត / Other')),
                      ],
                      onChanged: (v) => setState(() => _selectedRelationship = v ?? 'family'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Address
              TextFormField(
                controller: _addressController,
                decoration: const InputDecoration(
                  labelText: 'អាសយដ្ឋានអ្នកទទួល (Address)',
                  hintText: 'Street, City, Postal Code',
                  prefixIcon: Icon(Icons.location_on_outlined),
                ),
              ),
              const SizedBox(height: 12),

              // Nickname
              TextFormField(
                controller: _nicknameController,
                decoration: const InputDecoration(
                  labelText: 'ឈ្មោះសម្គាល់ (Nickname / Optional)',
                  hintText: 'e.g. My Brother USA, Paris Tuition',
                  prefixIcon: Icon(Icons.label_outline),
                ),
              ),
              const SizedBox(height: 24),

              // Submit Button
              ElevatedButton(
                onPressed: _isSaving ? null : _handleSave,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: _isSaving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(isEdit ? 'រក្សាទុកការកែប្រែ (Save Changes)' : 'បន្ថែមអ្នកទទួល (Add Beneficiary)'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

