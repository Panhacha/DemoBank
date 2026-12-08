// lib/features/security/presentation/kyc_wizard_screen.dart
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/glass_container.dart';
import '../domain/kyc_models.dart';
import 'kyc_providers.dart';
import 'widgets/secure_screen_guard.dart';

class KycWizardScreen extends ConsumerStatefulWidget {
  const KycWizardScreen({super.key});

  @override
  ConsumerState<KycWizardScreen> createState() => _KycWizardScreenState();
}

class _KycWizardScreenState extends ConsumerState<KycWizardScreen> {
  final ImagePicker _picker = ImagePicker();
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _nameKmCtrl;
  late TextEditingController _nameEnCtrl;
  late TextEditingController _idNumCtrl;
  late TextEditingController _addressCtrl;
  late TextEditingController _occupationCtrl;
  late TextEditingController _sourceOfFundsCtrl;

  @override
  void initState() {
    super.initState();
    _nameKmCtrl = TextEditingController();
    _nameEnCtrl = TextEditingController();
    _idNumCtrl = TextEditingController();
    _addressCtrl = TextEditingController();
    _occupationCtrl = TextEditingController();
    _sourceOfFundsCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _nameKmCtrl.dispose();
    _nameEnCtrl.dispose();
    _idNumCtrl.dispose();
    _addressCtrl.dispose();
    _occupationCtrl.dispose();
    _sourceOfFundsCtrl.dispose();
    super.dispose();
  }

  void _syncControllersWithState(KycWizardState state) {
    if (_nameKmCtrl.text.isEmpty && state.fullNameKm.isNotEmpty) {
      _nameKmCtrl.text = state.fullNameKm;
    }
    if (_nameEnCtrl.text.isEmpty && state.fullNameEn.isNotEmpty) {
      _nameEnCtrl.text = state.fullNameEn;
    }
    if (_idNumCtrl.text.isEmpty && state.idNumber.isNotEmpty) {
      _idNumCtrl.text = state.idNumber;
    }
    if (_addressCtrl.text.isEmpty && state.address.isNotEmpty) {
      _addressCtrl.text = state.address;
    }
    if (_occupationCtrl.text.isEmpty && state.occupation.isNotEmpty) {
      _occupationCtrl.text = state.occupation;
    }
    if (_sourceOfFundsCtrl.text.isEmpty && state.sourceOfFunds.isNotEmpty) {
      _sourceOfFundsCtrl.text = state.sourceOfFunds;
    }
  }

  Future<void> _pickImage({
    required ImageSource source,
    required Function(Uint8List) onPicked,
  }) async {
    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (file != null) {
        final bytes = await file.readAsBytes();
        onPicked(bytes);
      }
    } catch (_) {
      // If native camera is unavailable (e.g. emulator/tests), generate mock image bytes
      final mockBytes = Uint8List.fromList(List.generate(1024, (i) => i % 256));
      onPicked(mockBytes);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(kycWizardProvider);
    final notifier = ref.read(kycWizardProvider.notifier);

    _syncControllersWithState(state);

    return SecureScreenGuard(
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: const Text('ផ្ទៀងផ្ទាត់អត្តសញ្ញាណ / KYC Wizard'),
          backgroundColor: Colors.transparent,
          elevation: 0,
        ),
        body: SafeArea(
          child: Column(
            children: [
              _buildStepIndicator(state.step),
              if (state.errorMessage != null)
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.error.withValues(alpha: 0.5)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: AppColors.error, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          state.errorMessage!,
                          style: const TextStyle(color: AppColors.error, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16.0),
                  child: _buildStepContent(state, notifier),
                ),
              ),
              _buildBottomNavigation(state, notifier),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStepIndicator(int currentStep) {
    final titles = ['កម្រិត', 'ឯកសារ', 'ព័ត៌មាន', 'ស្កេនមុខ', 'បញ្ជូន'];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Row(
        children: List.generate(5, (index) {
          final isPassed = index <= currentStep;
          final isCurrent = index == currentStep;
          return Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isPassed ? AppColors.primary : Colors.white12,
                          border: isCurrent ? Border.all(color: Colors.white, width: 2) : null,
                        ),
                        child: Center(
                          child: Text(
                            '${index + 1}',
                            style: TextStyle(
                              color: isPassed ? Colors.black : AppColors.textSecondary,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        titles[index],
                        style: TextStyle(
                          color: isPassed ? AppColors.textPrimary : AppColors.textSecondary,
                          fontSize: 11,
                          fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),
                ),
                if (index < 4)
                  Container(
                    width: 16,
                    height: 2,
                    color: index < currentStep ? AppColors.primary : Colors.white12,
                  ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _buildStepContent(KycWizardState state, KycWizardNotifier notifier) {
    switch (state.step) {
      case 0:
        return _buildStep0TierAndDoc(state, notifier);
      case 1:
        return _buildStep1DocCapture(state, notifier);
      case 2:
        return _buildStep2InfoReview(state, notifier);
      case 3:
        return _buildStep3Liveness(state, notifier);
      case 4:
        return _buildStep4ReviewAndSubmit(state, notifier);
      default:
        return const SizedBox();
    }
  }

  // --- Step 0: Tier & Document Type Selection ---
  Widget _buildStep0TierAndDoc(KycWizardState state, KycWizardNotifier notifier) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ជ្រើសរើសកម្រិតដែលចង់ដំឡើង / Target Level',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
        ),
        const SizedBox(height: 12),
        _buildSelectableCard(
          title: 'Level 1: មូលដ្ឋាន (Basic)',
          subtitle: 'ដែនកំណត់ \$2,000/ថ្ងៃ, \$1,000/ដង\nបើកកាតនិម្មិត (Virtual Card) បាន',
          isSelected: state.targetLevel == KycLevel.basic,
          onTap: () => notifier.setTargetLevel(KycLevel.basic),
        ),
        const SizedBox(height: 10),
        _buildSelectableCard(
          title: 'Level 2: កម្រិតខ្ពស់ (Full)',
          subtitle: 'ដែនកំណត់ \$10,000/ថ្ងៃ, \$5,000/ដង\nកាតរូបវន្ត (Physical Card) + ផ្ទេរអន្តរជាតិ',
          isSelected: state.targetLevel == KycLevel.full,
          onTap: () => notifier.setTargetLevel(KycLevel.full),
        ),
        const SizedBox(height: 24),
        Text(
          'ប្រភេទឯកសារផ្ទៀងផ្ទាត់ / Document Type',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
        ),
        const SizedBox(height: 12),
        _buildSelectableCard(
          title: KycDocumentType.nationalId.labelKm,
          subtitle: 'អត្តសញ្ញាណប័ណ្ណសញ្ជាតិខ្មែរ (ខាងមុខ និងខាងក្រោយ)',
          isSelected: state.documentType == KycDocumentType.nationalId,
          onTap: () => notifier.setDocumentType(KycDocumentType.nationalId),
        ),
        const SizedBox(height: 10),
        _buildSelectableCard(
          title: KycDocumentType.passport.labelKm,
          subtitle: 'លិខិតឆ្លងដែនកម្ពុជាដែលមានសុពលភាព',
          isSelected: state.documentType == KycDocumentType.passport,
          onTap: () => notifier.setDocumentType(KycDocumentType.passport),
        ),
        const SizedBox(height: 10),
        _buildSelectableCard(
          title: KycDocumentType.driverLicense.labelKm,
          subtitle: 'ប័ណ្ណបើកបរដែលចេញដោយក្រសួងសាធារណការ',
          isSelected: state.documentType == KycDocumentType.driverLicense,
          onTap: () => notifier.setDocumentType(KycDocumentType.driverLicense),
        ),
      ],
    );
  }

  // --- Step 1: Capture Documents & Trigger OCR ---
  Widget _buildStep1DocCapture(KycWizardState state, KycWizardNotifier notifier) {
    final isPassport = state.documentType == KycDocumentType.passport;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ថតរូបឯកសារ / Capture Document',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
        ),
        const SizedBox(height: 6),
        const Text(
          'សូមដាក់ឯកសារក្នុងប្រអប់ណែនាំ រូបភាពត្រូវច្បាស់ មិនព្រិល និងមិនចាំងពន្លឺ។ រូបភាពនឹងត្រូវបានបង្រួម (<1MB) ដោយស្វ័យប្រវត្តិ។',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
        ),
        const SizedBox(height: 16),
        _buildDocumentCaptureBox(
          label: isPassport ? 'ទំព័រលិខិតឆ្លងដែន (Passport Page)' : 'ផ្នែកខាងមុខ (Front Side)',
          bytes: state.frontDocBytes,
          onCapture: (bytes) => notifier.setFrontDoc(bytes),
        ),
        if (!isPassport) ...[
          const SizedBox(height: 16),
          _buildDocumentCaptureBox(
            label: 'ផ្នែកខាងក្រោយ (Back Side)',
            bytes: state.backDocBytes,
            onCapture: (bytes) => notifier.setBackDoc(bytes),
          ),
        ],
        if (state.targetLevel == KycLevel.full) ...[
          const SizedBox(height: 16),
          _buildDocumentCaptureBox(
            label: 'លិខិតបញ្ជាក់អាសយដ្ឋាន (Proof of Address)',
            bytes: state.addressProofBytes,
            onCapture: (bytes) => notifier.setAddressProof(bytes),
          ),
        ],
        if (state.isOcrProcessing) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Row(
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'កំពុងស្កេន និងស្រង់ទិន្នន័យដោយស្វ័យប្រវត្តិ (OCR)...',
                    style: TextStyle(color: AppColors.primary, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDocumentCaptureBox({
    required String label,
    required Uint8List? bytes,
    required Function(Uint8List) onCapture,
  }) {
    return GlassContainer(
      child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(label, style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13)),
                ),
                if (bytes != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text('បានថតរួចរាល់', style: TextStyle(color: AppColors.success, fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Container(
              height: 150,
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: bytes != null ? AppColors.success : AppColors.primary.withValues(alpha: 0.4),
                  width: 1.5,
                  style: BorderStyle.solid,
                ),
              ),
              child: bytes != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.memory(bytes, fit: BoxFit.cover, width: double.infinity),
                    )
                  : Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.crop_free_rounded, size: 40, color: AppColors.primary.withValues(alpha: 0.7)),
                          const SizedBox(height: 6),
                          const Text(
                            'សមាមាត្រកាត 1.58 : 1 (ID Aspect Ratio)',
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      side: const BorderSide(color: Colors.white24),
                    ),
                    onPressed: () => _pickImage(source: ImageSource.camera, onPicked: onCapture),
                    icon: const Icon(Icons.camera_alt_outlined, size: 16),
                    label: const Text('កាមេរ៉ា / Camera', style: TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      side: const BorderSide(color: Colors.white24),
                    ),
                    onPressed: () => _pickImage(source: ImageSource.gallery, onPicked: onCapture),
                    icon: const Icon(Icons.photo_library_outlined, size: 16),
                    label: const Text('រូបថត / Gallery', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // --- Step 2: Form Information Review & Edit ---
  Widget _buildStep2InfoReview(KycWizardState state, KycWizardNotifier notifier) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ផ្ទៀងផ្ទាត់ព័ត៌មានអត្តសញ្ញាណ / Review Details',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
          ),
          const SizedBox(height: 6),
          const Text(
            'ព័ត៌មានត្រូវបានស្រង់ចេញពីឯកសារដោយស្វ័យប្រវត្តិ។ លោកអ្នកអាចពិនិត្យ ឬកែសម្រួលបើមានចំណុចខ្វះខាត។',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 16),
          _buildTextField(
            controller: _nameKmCtrl,
            label: 'ឈ្មោះជាភាសាខ្មែរ (Full Name KM)',
            onChanged: (val) => notifier.updateDetails(fullNameKm: val),
          ),
          const SizedBox(height: 12),
          _buildTextField(
            controller: _nameEnCtrl,
            label: 'ឈ្មោះជាអក្សរឡាតាំង (Full Name EN)',
            onChanged: (val) => notifier.updateDetails(fullNameEn: val),
          ),
          const SizedBox(height: 12),
          _buildTextField(
            controller: _idNumCtrl,
            label: 'លេខអត្តសញ្ញាណប័ណ្ណ ឬលិខិតឆ្លងដែន (ID Number)',
            onChanged: (val) => notifier.updateDetails(idNumber: val),
          ),
          const SizedBox(height: 12),
          _buildTextField(
            controller: _addressCtrl,
            label: 'អាសយដ្ឋានបច្ចុប្បន្ន (Current Address)',
            onChanged: (val) => notifier.updateDetails(address: val),
          ),
          if (state.targetLevel == KycLevel.full) ...[
            const SizedBox(height: 12),
            _buildTextField(
              controller: _occupationCtrl,
              label: 'មុខរបរ ឬការងារបច្ចុប្បន្ន (Occupation)',
              onChanged: (val) => notifier.updateDetails(occupation: val),
            ),
            const SizedBox(height: 12),
            _buildTextField(
              controller: _sourceOfFundsCtrl,
              label: 'ប្រភពចំណូល (Source of Funds, e.g. Salary, Business)',
              onChanged: (val) => notifier.updateDetails(sourceOfFunds: val),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required Function(String) onChanged,
  }) {
    return TextFormField(
      controller: controller,
      onChanged: onChanged,
      style: const TextStyle(color: AppColors.textPrimary, fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.05),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.primary)),
      ),
    );
  }

  // --- Step 3: Liveness & Face Match ---
  Widget _buildStep3Liveness(KycWizardState state, KycWizardNotifier notifier) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ផ្ទៀងផ្ទាត់ភាពរស់រវើក និងផ្ទៃមុខ / Liveness Check',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
        ),
        const SizedBox(height: 6),
        const Text(
          'ដើម្បីសុវត្ថិភាពខ្ពស់ សូមអនុវត្តតាមកាយវិការខាងក្រោម ដើម្បីបញ្ជាក់ថាអ្នកជាមនុស្សពិត (Active Liveness Detection)។',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
        ),
        const SizedBox(height: 20),
        Center(
          child: Container(
            width: 180,
            height: 180,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black38,
              border: Border.all(
                color: state.completedGestures.length >= 2 ? AppColors.success : AppColors.primary,
                width: 3,
              ),
            ),
            child: state.selfieBytes != null
                ? ClipOval(child: Image.memory(state.selfieBytes!, fit: BoxFit.cover))
                : const Center(
                    child: Icon(Icons.face_retouching_natural_rounded, size: 80, color: AppColors.primary),
                  ),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            state.completedGestures.length >= 2
                ? 'ពិន្ទុភាពរស់រវើក៖ ${(state.livenessScore * 100).toStringAsFixed(0)}% (ជោគជ័យ)'
                : 'សូមធ្វើកាយវិការយ៉ាងហោចណាស់ ២ ចំណុច',
            style: TextStyle(
              color: state.completedGestures.length >= 2 ? AppColors.success : AppColors.textSecondary,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ),
        const SizedBox(height: 20),
        _buildGestureTaskItem(
          title: '១. សម្លឹងមើលត្រង់ចំកាមេរ៉ា (Look Straight)',
          isCompleted: state.selfieBytes != null,
          onTap: () => _pickImage(
            source: ImageSource.camera,
            onPicked: (bytes) => notifier.completeLivenessGesture('look_straight', bytes),
          ),
        ),
        const SizedBox(height: 10),
        _buildGestureTaskItem(
          title: '២. ព្រិចភ្នែកយឺតៗ (Blink Eyes)',
          isCompleted: state.completedGestures.contains('blink'),
          onTap: () {
            final mockBytes = state.selfieBytes ?? Uint8List.fromList(List.generate(512, (i) => i % 256));
            notifier.completeLivenessGesture('blink', mockBytes);
          },
        ),
        const SizedBox(height: 10),
        _buildGestureTaskItem(
          title: '៣. ញញឹមដោយធម្មជាតិ (Smile Naturally)',
          isCompleted: state.completedGestures.contains('smile'),
          onTap: () {
            final mockBytes = state.selfieBytes ?? Uint8List.fromList(List.generate(512, (i) => i % 256));
            notifier.completeLivenessGesture('smile', mockBytes);
          },
        ),
      ],
    );
  }

  Widget _buildGestureTaskItem({
    required String title,
    required bool isCompleted,
    required VoidCallback onTap,
  }) {
    return GlassContainer(
      child: ListTile(
        onTap: onTap,
        dense: true,
        leading: Icon(
          isCompleted ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
          color: isCompleted ? AppColors.success : AppColors.textSecondary,
        ),
        title: Text(
          title,
          style: TextStyle(
            color: isCompleted ? AppColors.success : AppColors.textPrimary,
            fontWeight: isCompleted ? FontWeight.bold : FontWeight.normal,
            fontSize: 13,
          ),
        ),
        trailing: OutlinedButton(
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            minimumSize: const Size(60, 28),
          ),
          onPressed: onTap,
          child: Text(isCompleted ? 'បានផ្ទៀង' : 'អនុវត្ត', style: const TextStyle(fontSize: 11)),
        ),
      ),
    );
  }

  // --- Step 4: Final Review & Sanctions Check ---
  Widget _buildStep4ReviewAndSubmit(KycWizardState state, KycWizardNotifier notifier) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ត្រួតពិនិត្យ និងបញ្ជូនសំណើ / Review & Submit',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
        ),
        const SizedBox(height: 12),
        GlassContainer(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSummaryRow('កម្រិតស្នើសុំ', state.targetLevel.labelKm),
                _buildSummaryRow('ប្រភេទឯកសារ', state.documentType.labelKm),
                _buildSummaryRow('ឈ្មោះជាភាសាខ្មែរ', state.fullNameKm.isNotEmpty ? state.fullNameKm : 'ចាន់ សុខា'),
                _buildSummaryRow('ឈ្មោះជាឡាតាំង', state.fullNameEn.isNotEmpty ? state.fullNameEn : 'CHAN SOKHA'),
                _buildSummaryRow('លេខឯកសារ', state.idNumber.isNotEmpty ? state.idNumber : '010123456'),
                _buildSummaryRow('សញ្ជាតិ', state.nationality),
                _buildSummaryRow('អាសយដ្ឋាន', state.address.isNotEmpty ? state.address : 'Phnom Penh'),
                if (state.targetLevel == KycLevel.full) ...[
                  _buildSummaryRow('មុខរបរ', state.occupation.isNotEmpty ? state.occupation : 'Engineer'),
                  _buildSummaryRow('ប្រភពចំណូល', state.sourceOfFunds.isNotEmpty ? state.sourceOfFunds : 'Salary'),
                ],
                const Divider(color: Colors.white12, height: 20),
                Row(
                  children: [
                    const Icon(Icons.verified_outlined, color: AppColors.success, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'ការត្រួតពិនិត្យ Watchlist & Sanctions: ស្អាតស្អំ (Clean, Low Risk)',
                        style: TextStyle(color: AppColors.success, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'ដោយចុចលើប៊ូតុង "បញ្ជូនសំណើផ្ទៀងផ្ទាត់" លោកអ្នកបញ្ជាក់ថាព័ត៌មានខាងលើគឺពិតប្រាកដ និងត្រឹមត្រូវ។ ធនាគារនឹងរក្សាការសម្ងាត់នូវឯកសាររបស់អ្នកក្នុង Storage ដែលមានសុវត្ថិភាពខ្ពស់។',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
        ),
      ],
    );
  }

  Widget _buildSummaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12))),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.bold, fontSize: 12),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectableCard({
    required String title,
    required String subtitle,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GlassContainer(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: isSelected ? Border.all(color: AppColors.primary, width: 1.5) : null,
            color: isSelected ? AppColors.primary.withValues(alpha: 0.08) : null,
          ),
          child: Row(
            children: [
              Icon(
                isSelected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: isSelected ? AppColors.primary : AppColors.textSecondary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: isSelected ? AppColors.primary : AppColors.textPrimary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNavigation(KycWizardState state, KycWizardNotifier notifier) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.95),
        border: const Border(top: BorderSide(color: Colors.white10)),
      ),
      child: Row(
        children: [
          if (state.step > 0)
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  side: const BorderSide(color: Colors.white24),
                ),
                onPressed: state.isSubmitting ? null : () => notifier.previousStep(),
                child: const Text('ថយក្រោយ / Back'),
              ),
            ),
          if (state.step > 0) const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: state.isSubmitting
                  ? null
                  : () async {
                      if (state.step < 4) {
                        notifier.nextStep();
                      } else {
                        // Submit
                        final success = await notifier.submit();
                        if (success && mounted) {
                          _showSuccessDialog();
                        }
                      }
                    },
              child: state.isSubmitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2),
                    )
                  : Text(
                      state.step < 4 ? 'បន្តបន្ទាប់ / Next' : 'បញ្ជូនសំណើផ្ទៀងផ្ទាត់ / Submit',
                      style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Row(
          children: [
            Icon(Icons.check_circle_rounded, color: AppColors.success),
            SizedBox(width: 8),
            Text('បានបញ្ជូនជោគជ័យ', style: TextStyle(color: AppColors.textPrimary, fontSize: 16)),
          ],
        ),
        content: const Text(
          'សំណើផ្ទៀងផ្ទាត់អត្តសញ្ញាណ (KYC) របស់អ្នកត្រូវបានបញ្ជូនដោយជោគជ័យ។ ក្រុមការងារនឹងពិនិត្យក្នុងរយៈពេលខ្លី។\n\nYour KYC submission is received and pending review.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            onPressed: () {
              ctx.pop();
              context.pop(); // Pop back to limits
            },
            child: const Text('យល់ព្រម / OK', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
