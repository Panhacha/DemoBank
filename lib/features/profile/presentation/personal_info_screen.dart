import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:demo_bank_app/core/widgets/async_state_view.dart';
import 'package:demo_bank_app/features/profile/domain/customer_profile.dart';
import 'package:demo_bank_app/features/profile/domain/profile_formatters.dart';
import 'package:demo_bank_app/features/profile/presentation/profile_providers.dart';
import 'package:demo_bank_app/features/profile/presentation/widgets/contact_change_sheet.dart';
import 'package:demo_bank_app/features/profile/presentation/widgets/structured_address_picker_sheet.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';

class PersonalInfoScreen extends ConsumerStatefulWidget {
  const PersonalInfoScreen({super.key});

  @override
  ConsumerState<PersonalInfoScreen> createState() => _PersonalInfoScreenState();
}

class _PersonalInfoScreenState extends ConsumerState<PersonalInfoScreen> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _displayNameController;
  late TextEditingController _addressLineController;
  late TextEditingController _postalCodeController;

  String? _selectedProvince;
  String? _selectedDistrict;
  String? _selectedCommune;
  ProfileGender _selectedGender = ProfileGender.preferNotToSay;
  String _selectedNationality = 'KHM';

  bool _isInitialized = false;
  bool _isSaving = false;
  bool _hasUnsavedChanges = false;

  @override
  void initState() {
    super.initState();
    _displayNameController = TextEditingController();
    _addressLineController = TextEditingController();
    _postalCodeController = TextEditingController();
  }

  void _initFromProfile(CustomerProfile profile) {
    if (_isInitialized) return;
    _displayNameController.text = profile.displayName;
    _addressLineController.text = profile.addressLine ?? '';
    _postalCodeController.text = profile.postalCode ?? '';
    _selectedProvince = profile.province;
    _selectedDistrict = profile.khanDistrict;
    _selectedCommune = profile.sangkatCommune;
    _selectedGender = profile.gender;
    _selectedNationality = profile.nationality;
    _isInitialized = true;
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _addressLineController.dispose();
    _postalCodeController.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadAvatar(ImageSource source) async {
    final picker = ImagePicker();
    try {
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );

      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      // Compress with image package
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return;

      final jpgBytes = Uint8List.fromList(img.encodeJpg(decoded, quality: 80));

      await ref.read(customerProfileProvider.notifier).uploadAvatar(jpgBytes, 'jpg');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile picture updated successfully'),
            backgroundColor: Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update picture: $e'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    }
  }

  void _showAvatarOptions(bool isKhmer) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Color(0xFF60A5FA)),
              title: Text(
                isKhmer ? 'ថតរូបថ្មី' : 'Take a photo',
                style: const TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.pop(ctx);
                _pickAndUploadAvatar(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: Color(0xFF34D399)),
              title: Text(
                isKhmer ? 'ជ្រើសរើសពីរូបថត' : 'Choose from gallery',
                style: const TextStyle(color: Colors.white),
              ),
              onTap: () {
                Navigator.pop(ctx);
                _pickAndUploadAvatar(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Color(0xFFEF4444)),
              title: Text(
                isKhmer ? 'លុបរូបថត' : 'Remove current photo',
                style: const TextStyle(color: Color(0xFFF87171)),
              ),
              onTap: () async {
                Navigator.pop(ctx);
                await ref.read(customerProfileProvider.notifier).removeAvatar();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleSave(CustomerProfile profile, bool isKhmer) async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    try {
      final normName = ProfileFormatters.normalizeKhmer(_displayNameController.text.trim());
      await ref.read(customerProfileProvider.notifier).updateBasic(
            displayName: normName,
            addressLine: _addressLineController.text.trim(),
            province: _selectedProvince,
            khanDistrict: _selectedDistrict,
            sangkatCommune: _selectedCommune,
            postalCode: _postalCodeController.text.trim(),
            gender: _selectedGender.code,
            nationality: _selectedNationality,
          );

      if (mounted) {
        setState(() {
          _hasUnsavedChanges = false;
          _isSaving = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isKhmer
                  ? 'ព័ត៌មានត្រូវបានរក្សាទុកដោយជោគជ័យ'
                  : 'Profile updated successfully',
            ),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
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
    final profileAsync = ref.watch(customerProfileProvider);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? Colors.transparent : const Color(0xFF090D16),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          isKhmer ? 'ព័ត៌មានផ្ទាល់ខ្លួន' : 'Personal Information',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.history, color: Colors.white70),
            tooltip: isKhmer ? 'ប្រវត្តិផ្លាស់ប្តូរ' : 'History',
            onPressed: () => context.push('/profile/history'),
          ),
        ],
      ),
      body: AsyncStateView<CustomerProfile>(
        isLoading: profileAsync.isLoading,
        error: profileAsync.error,
        data: profileAsync.asData?.value,
        onRetry: () => ref.read(customerProfileProvider.notifier).refresh(),
        builder: (context, profile) {
          _initFromProfile(profile);

          return Form(
            key: _formKey,
            onChanged: () {
              if (!_hasUnsavedChanges) {
                setState(() => _hasUnsavedChanges = true);
              }
            },
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Avatar Section
                  Center(
                    child: Stack(
                      children: [
                        CircleAvatar(
                          radius: 46,
                          backgroundColor: const Color(0xFF1E293B),
                          backgroundImage: profile.avatarUrl != null
                              ? NetworkImage(profile.avatarUrl!)
                              : null,
                          child: profile.avatarUrl == null
                              ? Text(
                                  profile.primaryName.isNotEmpty
                                      ? profile.primaryName[0].toUpperCase()
                                      : 'U',
                                  style: const TextStyle(
                                    fontSize: 34,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF60A5FA),
                                  ),
                                )
                              : null,
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: GestureDetector(
                            onTap: () => _showAvatarOptions(isKhmer),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: const BoxDecoration(
                                color: Color(0xFF2563EB),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.camera_alt,
                                size: 18,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // 2. KYC Verified Identity Banner (if locked)
                  if (profile.identityLocked) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFF3B82F6).withOpacity(0.4)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.verified_user, color: Color(0xFF60A5FA), size: 24),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isKhmer
                                      ? 'អត្តសញ្ញាណត្រូវបានផ្ទៀងផ្ទាត់ (ចាក់សោ)'
                                      : 'Verified Identity (Locked)',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  isKhmer
                                      ? 'ទិន្នន័យផ្លូវការមិនអាចកែប្រែផ្ទាល់បានទេ។ ដើម្បីកែប្រែ សូមដាក់សំណើស្នើសុំ។'
                                      : 'Legal identity fields cannot be edited directly. Submit a change request to update.',
                                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => context.push('/profile/request-identity-change'),
                            child: Text(
                              isKhmer ? 'ស្នើសុំ' : 'Request',
                              style: const TextStyle(
                                color: Color(0xFF60A5FA),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // 3. KYC-Locked Fields
                  _buildSectionHeader(
                    isKhmer ? 'ព័ត៌មានអត្តសញ្ញាណផ្លូវការ (KYC)' : 'Legal Identity (KYC)',
                  ),
                  _buildLockedField(
                    label: isKhmer ? 'ឈ្មោះពេញជាអក្សរខ្មែរ' : 'Full Name (Khmer)',
                    value: profile.fullNameKm ?? '---',
                    icon: Icons.badge,
                  ),
                  const SizedBox(height: 10),
                  _buildLockedField(
                    label: isKhmer ? 'ឈ្មោះពេញជាអក្សរឡាតាំង' : 'Full Name (Latin)',
                    value: profile.fullNameEn ?? profile.displayName,
                    icon: Icons.person,
                  ),
                  const SizedBox(height: 10),
                  _buildLockedField(
                    label: isKhmer ? 'ថ្ងៃខែឆ្នាំកំណើត' : 'Date of Birth',
                    value: profile.dateOfBirth != null
                        ? '${profile.dateOfBirth!.year}-${profile.dateOfBirth!.month.toString().padLeft(2, '0')}-${profile.dateOfBirth!.day.toString().padLeft(2, '0')}'
                        : '---',
                    icon: Icons.cake,
                  ),
                  const SizedBox(height: 10),
                  _buildLockedField(
                    label: isKhmer ? 'សញ្ជាតិ' : 'Nationality',
                    value: profile.nationality,
                    icon: Icons.flag,
                  ),

                  const SizedBox(height: 24),

                  // 4. Contact Fields (Requires OTP Change Flow)
                  _buildSectionHeader(
                    isKhmer ? 'ទំនាក់ទំនង និងសុវត្ថិភាព' : 'Contact & Verification',
                  ),
                  _buildContactCard(
                    icon: Icons.phone_android,
                    label: isKhmer ? 'លេខទូរស័ព្ទ' : 'Phone Number',
                    value: profile.maskedPhone,
                    isKhmer: isKhmer,
                    onEdit: () async {
                      final updated = await ContactChangeSheet.show(
                        context,
                        channel: 'phone',
                        currentValue: profile.phoneE164 ?? '',
                        isKhmer: isKhmer,
                      );
                      if (updated == true) {
                        ref.read(customerProfileProvider.notifier).refresh();
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  _buildContactCard(
                    icon: Icons.mail_outline,
                    label: isKhmer ? 'អាសយដ្ឋានអ៊ីមែល' : 'Email Address',
                    value: profile.maskedEmail,
                    isKhmer: isKhmer,
                    onEdit: () async {
                      final updated = await ContactChangeSheet.show(
                        context,
                        channel: 'email',
                        currentValue: profile.email,
                        isKhmer: isKhmer,
                      );
                      if (updated == true) {
                        ref.read(customerProfileProvider.notifier).refresh();
                      }
                    },
                  ),

                  const SizedBox(height: 24),

                  // 5. Editable Profile Information
                  _buildSectionHeader(
                    isKhmer ? 'ព័ត៌មានដែលអាចកែប្រែបាន' : 'Editable Details',
                  ),
                  _buildTextFormField(
                    controller: _displayNameController,
                    label: isKhmer ? 'ឈ្មោះហៅក្រៅ / Display Name' : 'Display Name / Nickname',
                    icon: Icons.badge_outlined,
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) {
                        return isKhmer ? 'សូមបញ្ចូលឈ្មោះ' : 'Name is required';
                      }
                      return null;
                    },
                  ),

                  const SizedBox(height: 16),

                  // Cascading Cambodian Address Picker
                  InkWell(
                    onTap: () async {
                      final result = await StructuredAddressPickerSheet.show(
                        context,
                        isKhmer: isKhmer,
                      );
                      if (result != null) {
                        setState(() {
                          _selectedProvince = '${result.province.nameKm} (${result.province.nameEn})';
                          _selectedDistrict = '${result.district.nameKm} (${result.district.nameEn})';
                          _selectedCommune = '${result.commune.nameKm} (${result.commune.nameEn})';
                          _postalCodeController.text = result.commune.postalCode ?? '';
                          _hasUnsavedChanges = true;
                        });
                      }
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF131D31),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white.withOpacity(0.08)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.location_on_outlined, color: Color(0xFF60A5FA), size: 20),
                              const SizedBox(width: 8),
                              Text(
                                isKhmer ? 'រាជធានី / ខេត្ត / ស្រុក / ឃុំ' : 'Province / District / Commune',
                                style: const TextStyle(color: Colors.white70, fontSize: 13),
                              ),
                              const Spacer(),
                              const Icon(Icons.arrow_drop_down, color: Colors.white54),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _selectedProvince != null
                                ? '$_selectedProvince, $_selectedDistrict, $_selectedCommune'
                                : (isKhmer ? 'ចុចដើម្បីជ្រើសរើសអាសយដ្ឋាន' : 'Tap to select address'),
                            style: TextStyle(
                              color: _selectedProvince != null ? Colors.white : Colors.white38,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  _buildTextFormField(
                    controller: _addressLineController,
                    label: isKhmer ? 'ផ្ទះលេខ / ផ្លូវ (Street / Building)' : 'Street / House No.',
                    icon: Icons.home_outlined,
                  ),

                  const SizedBox(height: 14),

                  _buildTextFormField(
                    controller: _postalCodeController,
                    label: isKhmer ? 'កូដប្រៃសណីយ៍ (Postal Code)' : 'Postal Code',
                    icon: Icons.markunread_mailbox_outlined,
                    keyboardType: TextInputType.number,
                  ),

                  const SizedBox(height: 28),

                  // Save Button
                  ElevatedButton(
                    onPressed: _isSaving ? null : () => _handleSave(profile, isKhmer),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            isKhmer ? 'រក្សាទុកការផ្លាស់ប្តូរ' : 'Save Changes',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                  ),

                  const SizedBox(height: 36),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          color: Colors.white60,
          fontSize: 13,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildLockedField({
    required String label,
    required String value,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF101625),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.04)),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.white38, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(color: Colors.white38, fontSize: 11)),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.lock_outline, size: 16, color: Colors.white30),
        ],
      ),
    );
  }

  Widget _buildContactCard({
    required IconData icon,
    required String label,
    required String value,
    required bool isKhmer,
    required VoidCallback onEdit,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF131D31),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF60A5FA), size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          OutlinedButton(
            onPressed: onEdit,
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Color(0xFF3B82F6)),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: Text(
              isKhmer ? 'ប្តូរ' : 'Change',
              style: const TextStyle(
                color: Color(0xFF60A5FA),
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextFormField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      validator: validator,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
        prefixIcon: Icon(icon, color: Colors.white54, size: 20),
        filled: true,
        fillColor: const Color(0xFF131D31),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
        ),
      ),
    );
  }
}
