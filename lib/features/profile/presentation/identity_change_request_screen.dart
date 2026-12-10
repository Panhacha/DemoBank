import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:demo_bank_app/features/profile/presentation/profile_providers.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';

class IdentityChangeRequestScreen extends ConsumerStatefulWidget {
  const IdentityChangeRequestScreen({super.key});

  @override
  ConsumerState<IdentityChangeRequestScreen> createState() =>
      _IdentityChangeRequestScreenState();
}

class _IdentityChangeRequestScreenState
    extends ConsumerState<IdentityChangeRequestScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameKmController = TextEditingController();
  final _fullNameEnController = TextEditingController();
  final _reasonController = TextEditingController();
  DateTime? _selectedDob;
  String? _documentPath;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _fullNameKmController.dispose();
    _fullNameEnController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _pickDocument() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked != null) {
      setState(() => _documentPath = picked.path);
    }
  }

  Future<void> _handleSubmit(bool isKhmer) async {
    if (!_formKey.currentState!.validate()) return;
    if (_documentPath == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isKhmer
                ? 'សូមភ្ជាប់ឯកសារផ្លូវការបញ្ជាក់ (អត្តសញ្ញាណប័ណ្ណ ឬលិខិតឆ្លងដែន)'
                : 'Please attach a supporting legal document (ID or Passport)',
          ),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final newValues = <String, dynamic>{};
      if (_fullNameKmController.text.trim().isNotEmpty) {
        newValues['full_name_km'] = _fullNameKmController.text.trim();
      }
      if (_fullNameEnController.text.trim().isNotEmpty) {
        newValues['full_name_en'] = _fullNameEnController.text.trim();
      }
      if (_selectedDob != null) {
        newValues['date_of_birth'] = _selectedDob!.toIso8601String().split('T').first;
      }

      await ref.read(customerProfileProvider.notifier).submitIdentityChangeRequest(
            newValues: newValues,
            reason: _reasonController.text.trim(),
            docPath: _documentPath,
          );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isKhmer
                  ? 'សំណើកែប្រែទិន្នន័យត្រូវបានបញ្ជូនទៅក្រុមការងារពិនិត្យ'
                  : 'Identity change request submitted for admin review',
            ),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
        context.pushReplacement('/profile/change-requests');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isKhmer = ref.watch(localeProvider).languageCode == 'km';

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? Colors.transparent : const Color(0xFF090D16),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          isKhmer ? 'ស្នើសុំកែប្រែអត្តសញ្ញាណ' : 'Request Identity Change',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Notice Card
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFF3B82F6).withOpacity(0.3)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline, color: Color(0xFF60A5FA), size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        isKhmer
                            ? 'ការកែប្រែទិន្នន័យផ្លូវការ (ឈ្មោះ ថ្ងៃខែឆ្នាំកំណើត) ទាមទារឱ្យមានការត្រួតពិនិត្យឯកសារផ្លូវការដោយក្រុមការងារ KYC ដើម្បីអនុលោមតាមច្បាប់ធនាគារ។'
                            : 'Changing official identity fields requires manual verification of legal documents by the KYC team per banking compliance.',
                        style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Full Name Khmer
              TextFormField(
                controller: _fullNameKmController,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: isKhmer ? 'ឈ្មោះថ្មីជាភាសាខ្មែរ (ជម្រើស)' : 'New Full Name (Khmer - Optional)',
                  labelStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
                  filled: true,
                  fillColor: const Color(0xFF131D31),
                  prefixIcon: const Icon(Icons.badge, color: Colors.white54),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),

              const SizedBox(height: 14),

              // Full Name English
              TextFormField(
                controller: _fullNameEnController,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: isKhmer ? 'ឈ្មោះថ្មីជាអក្សរឡាតាំង' : 'New Full Name (Latin / English)',
                  labelStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
                  filled: true,
                  fillColor: const Color(0xFF131D31),
                  prefixIcon: const Icon(Icons.person, color: Colors.white54),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),

              const SizedBox(height: 14),

              // Date of Birth picker
              ListTile(
                tileColor: const Color(0xFF131D31),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                leading: const Icon(Icons.calendar_today, color: Color(0xFF60A5FA)),
                title: Text(
                  _selectedDob != null
                      ? '${_selectedDob!.year}-${_selectedDob!.month.toString().padLeft(2, '0')}-${_selectedDob!.day.toString().padLeft(2, '0')}'
                      : (isKhmer ? 'កាលបរិច្ឆេទកំណើតថ្មី (ជម្រើស)' : 'New Date of Birth (Optional)'),
                  style: TextStyle(
                    color: _selectedDob != null ? Colors.white : Colors.white38,
                    fontWeight: _selectedDob != null ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
                trailing: const Icon(Icons.arrow_drop_down, color: Colors.white54),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: DateTime(1998, 1, 1),
                    firstDate: DateTime(1940),
                    lastDate: DateTime.now().subtract(const Duration(days: 365 * 18)),
                  );
                  if (picked != null) {
                    setState(() => _selectedDob = picked);
                  }
                },
              ),

              const SizedBox(height: 14),

              // Reason
              TextFormField(
                controller: _reasonController,
                maxLines: 3,
                style: const TextStyle(color: Colors.white),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return isKhmer ? 'សូមបញ្ជាក់មូលហេតុនៃការកែប្រែ' : 'Please state reason for change';
                  }
                  return null;
                },
                decoration: InputDecoration(
                  labelText: isKhmer ? 'មូលហេតុនៃការស្នើសុំកែប្រែ' : 'Reason for Request',
                  labelStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
                  alignLabelWithHint: true,
                  filled: true,
                  fillColor: const Color(0xFF131D31),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),

              const SizedBox(height: 16),

              // Supporting Document Picker
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF131D31),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _documentPath != null
                        ? const Color(0xFF10B981).withOpacity(0.5)
                        : Colors.white.withOpacity(0.08),
                  ),
                ),
                child: Column(
                  children: [
                    Icon(
                      _documentPath != null ? Icons.check_circle : Icons.upload_file,
                      color: _documentPath != null ? const Color(0xFF10B981) : const Color(0xFF60A5FA),
                      size: 36,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _documentPath != null
                          ? (isKhmer ? 'បានភ្ជាប់ឯកសាររួចរាល់' : 'Supporting Document Attached')
                          : (isKhmer ? 'ភ្ជាប់រូបថតអត្តសញ្ញាណប័ណ្ណ ឬលិខិតឆ្លងដែន' : 'Attach ID Card or Passport photo'),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _pickDocument,
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFF3B82F6)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text(
                        _documentPath != null
                            ? (isKhmer ? 'ផ្លាស់ប្តូរឯកសារ' : 'Change Document')
                            : (isKhmer ? 'ជ្រើសរើសឯកសារ' : 'Select Document'),
                        style: const TextStyle(color: Color(0xFF60A5FA)),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),

              // Submit Button
              ElevatedButton(
                onPressed: _isSubmitting ? null : () => _handleSubmit(isKhmer),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Text(
                        isKhmer ? 'បញ្ជូនសំណើ' : 'Submit Request',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
