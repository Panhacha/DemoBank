import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:demo_bank_app/core/theme/app_colors.dart';
import 'package:demo_bank_app/features/security/presentation/kyc_providers.dart';
import 'package:demo_bank_app/features/digital_services/presentation/multicurrency_providers.dart';

class OpenCurrencyAccountSheet extends ConsumerStatefulWidget {
  const OpenCurrencyAccountSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const OpenCurrencyAccountSheet(),
    );
  }

  @override
  ConsumerState<OpenCurrencyAccountSheet> createState() =>
      _OpenCurrencyAccountSheetState();
}

class _OpenCurrencyAccountSheetState
    extends ConsumerState<OpenCurrencyAccountSheet> {
  String _selectedCurrency = 'THB';
  String _selectedType = 'savings';
  final _nicknameController = TextEditingController();

  @override
  void dispose() {
    _nicknameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(openCurrencyAccountProvider);
    final currenciesAsync = ref.watch(supportedCurrenciesProvider);
    final kycLimitsAsync = ref.watch(kycLimitsProvider);
    final kycLevel = kycLimitsAsync.asData?.value.level.value ?? 0;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.backgroundSecondary,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Title Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'បើកគណនីរូបិយប័ណ្ណថ្មី',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const Text(
                'Open Foreign Currency Account',
                style: TextStyle(fontSize: 13, color: Colors.white54),
              ),
              const SizedBox(height: 20),

              // If Success: Show success view
              if (state.createdAccount != null) ...[
                _buildSuccessView(state.createdAccount!),
              ] else ...[
                // KYC Level Banner
                if (kycLevel < 1) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.warning.withValues(alpha: 0.4),
                      ),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.shield_outlined,
                            color: AppColors.warning, size: 20),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'ការបើកគណនីរូបិយប័ណ្ណបរទេសទាមទារការផ្ទៀងផ្ទាត់អត្តសញ្ញាណប័ណ្ណ (KYC Level 1 ឡើងទៅ)។ ប្រសិនបើលោកអ្នកមិនទាន់ផ្ទៀងផ្ទាត់ សូមធ្វើការផ្ទៀងផ្ទាត់ជាមុនសិន។',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.white70,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Currency Selection
                const Text(
                  'ជ្រើសរើសរូបិយប័ណ្ណ (Select Currency)',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),

                currenciesAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text('Error loading currencies: $e',
                      style: const TextStyle(color: AppColors.error)),
                  data: (currencies) => Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: currencies.map((curr) {
                      final isSelected = curr.code == _selectedCurrency;
                      return ChoiceChip(
                        selected: isSelected,
                        onSelected: (val) {
                          if (val) {
                            setState(() => _selectedCurrency = curr.code);
                          }
                        },
                        avatar: Text(curr.flagEmoji ?? '💱'),
                        label: Text(
                          '${curr.code} (${curr.symbol})',
                          style: TextStyle(
                            color: isSelected ? Colors.black : Colors.white,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.surface,
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 20),

                // Account Type Selection
                const Text(
                  'ប្រភេទគណនី (Account Type)',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildTypeOption(
                        typeKey: 'savings',
                        titleKm: 'សន្សំ (Savings)',
                        subtitle: 'អត្រាការប្រាក់ខ្ពស់',
                        icon: Icons.savings_outlined,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildTypeOption(
                        typeKey: 'current',
                        titleKm: 'ចរន្ត (Current)',
                        subtitle: 'ប្រតិបត្តិការប្រចាំថ្ងៃ',
                        icon: Icons.account_balance_wallet_outlined,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Nickname Field
                const Text(
                  'ឈ្មោះសម្គាល់គណនី (ស្រេចចិត្ត)',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _nicknameController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'ឧ. គណនីដើរលេងថៃ, Savings EUR',
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true,
                    fillColor: AppColors.surface,
                    border: InputBorder.none,
                  ),
                ),
                const SizedBox(height: 20),

                // Error message if any
                if (state.errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.error),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline,
                            color: AppColors.error, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            state.errorMessage!,
                            style: const TextStyle(
                              color: AppColors.error,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Submit Button
                ElevatedButton(
                  onPressed: state.isLoading ? null : _handleOpenAccount,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: state.isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.black,
                          ),
                        )
                      : Text(
                          'បើកគណនី $_selectedCurrency ភ្លាមៗ',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTypeOption({
    required String typeKey,
    required String titleKm,
    required String subtitle,
    required IconData icon,
  }) {
    final isSelected = _selectedType == typeKey;
    return InkWell(
      onTap: () => setState(() => _selectedType = typeKey),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withValues(alpha: 0.15)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppColors.primary : Colors.white10,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              icon,
              color: isSelected ? AppColors.primary : Colors.white70,
              size: 22,
            ),
            const SizedBox(height: 8),
            Text(
              titleKm,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isSelected ? AppColors.primary : Colors.white,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 11, color: Colors.white54),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuccessView(Map<String, dynamic> acc) {
    return Column(
      children: [
        const Icon(Icons.check_circle, color: AppColors.success, size: 64),
        const SizedBox(height: 16),
        const Text(
          'បើកគណនីជោគជ័យ!',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'គណនី ${acc['currency']} របស់អ្នកត្រូវបានបង្កើតរួចរាល់ហើយ',
          style: const TextStyle(fontSize: 14, color: Colors.white70),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white10),
          ),
          child: Column(
            children: [
              _infoRow('លេខគណនី', acc['account_no']?.toString() ?? ''),
              const Divider(color: Colors.white10, height: 20),
              _infoRow('រូបិយប័ណ្ណ', acc['currency']?.toString() ?? ''),
              const Divider(color: Colors.white10, height: 20),
              _infoRow('ស្ថានភាព', 'សកម្ម (Active)'),
            ],
          ),
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: () {
            ref.read(openCurrencyAccountProvider.notifier).reset();
            Navigator.of(context).pop();
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.black,
            minimumSize: const Size.fromHeight(50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: const Text('រួចរាល់ (Done)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ),
      ],
    );
  }

  Widget _infoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Colors.white54, fontSize: 13)),
        Text(value,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
      ],
    );
  }

  void _handleOpenAccount() {
    ref.read(openCurrencyAccountProvider.notifier).openAccount(
          currency: _selectedCurrency,
          type: _selectedType,
          nickname: _nicknameController.text.trim().isEmpty
              ? null
              : _nicknameController.text.trim(),
        );
  }
}
