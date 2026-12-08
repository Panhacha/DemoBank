import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Screen for opening a new bank account with user-chosen type and currency.
class OpenAccountScreen extends ConsumerStatefulWidget {
  const OpenAccountScreen({super.key});

  @override
  ConsumerState<OpenAccountScreen> createState() => _OpenAccountScreenState();
}

class _OpenAccountScreenState extends ConsumerState<OpenAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nicknameController = TextEditingController();

  AccountType _selectedType = AccountType.savings;
  CurrencyCode _selectedCurrency = CurrencyCode.usd;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nicknameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final l10n = AppLocalizations.of(context);
    try {
      final newAccount = await ref.read(accountsProvider.notifier).openAccount(
            type: _selectedType,
            currency: _selectedCurrency,
            nickname: _nicknameController.text.trim(),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.openAccountSuccess),
          backgroundColor: const Color(0xFF10B981),
        ),
      );
      context.pop(newAccount);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.openAccountTitle),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top subtitle
                Text(
                  l10n.openAccountSubtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isDark ? const Color(0xFF9E9EA7) : colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),

                if (_errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 20),
                    decoration: BoxDecoration(
                      color: colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.error_outline, color: colorScheme.onErrorContainer),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: TextStyle(color: colorScheme.onErrorContainer),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // 1. Account Type Selector
                Text(
                  l10n.accountTypeLabel,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                _AccountTypeOption(
                  type: AccountType.savings,
                  title: l10n.accountTypeSavings,
                  subtitle: 'Daily transactions & personal savings',
                  icon: Icons.savings_outlined,
                  isSelected: _selectedType == AccountType.savings,
                  onTap: () => setState(() => _selectedType = AccountType.savings),
                ),
                const SizedBox(height: 10),
                _AccountTypeOption(
                  type: AccountType.current,
                  title: l10n.accountTypeCurrent,
                  subtitle: 'High frequency payroll & business expenses',
                  icon: Icons.account_balance_wallet_outlined,
                  isSelected: _selectedType == AccountType.current,
                  onTap: () => setState(() => _selectedType = AccountType.current),
                ),
                const SizedBox(height: 10),
                _AccountTypeOption(
                  type: AccountType.fixed,
                  title: l10n.accountTypeFixed,
                  subtitle: 'Higher interest term deposit savings',
                  icon: Icons.lock_clock_outlined,
                  isSelected: _selectedType == AccountType.fixed,
                  onTap: () => setState(() => _selectedType = AccountType.fixed),
                ),
                const SizedBox(height: 24),

                // 2. Currency Selector
                Text(
                  l10n.accountCurrencyLabel,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _CurrencyChipOption(
                        label: 'USD (\$)',
                        currency: CurrencyCode.usd,
                        isSelected: _selectedCurrency == CurrencyCode.usd,
                        onTap: () => setState(() => _selectedCurrency = CurrencyCode.usd),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _CurrencyChipOption(
                        label: 'KHR (៛)',
                        currency: CurrencyCode.khr,
                        isSelected: _selectedCurrency == CurrencyCode.khr,
                        onTap: () => setState(() => _selectedCurrency = CurrencyCode.khr),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // 3. Nickname Input
                Text(
                  l10n.accountNicknameLabel,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _nicknameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    hintText: l10n.accountNicknameHint,
                    prefixIcon: const Icon(Icons.label_outline_rounded),
                  ),
                ),
                const SizedBox(height: 36),

                // 4. Submit Pill Button
                FilledButton(
                  onPressed: _isSubmitting ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.black,
                          ),
                        )
                      : Text(
                          l10n.openAccountSubmitButton,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountTypeOption extends StatelessWidget {
  const _AccountTypeOption({
    required this.type,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });

  final AccountType type;
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: GlassContainer(
        borderRadius: 16,
        padding: const EdgeInsets.all(16),
        color: isSelected
            ? (isDark ? const Color(0xFF1E212A) : Colors.white)
            : (isDark ? const Color(0xFF131418) : const Color(0xFFF6F7F9)),
        borderColor: isSelected
            ? (isDark ? Colors.white : theme.colorScheme.primary)
            : (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black12),
        borderWidth: isSelected ? 1.6 : 1,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isSelected
                    ? (isDark ? Colors.white : theme.colorScheme.primary)
                    : (isDark ? const Color(0xFF1C1D23) : Colors.black.withValues(alpha: 0.04)),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 22,
                color: isSelected
                    ? (isDark ? Colors.black : Colors.white)
                    : (isDark ? Colors.white70 : Colors.black87),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark ? const Color(0xFF9E9EA7) : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(
                Icons.check_circle_rounded,
                color: isDark ? Colors.white : theme.colorScheme.primary,
                size: 20,
              ),
          ],
        ),
      ),
    );
  }
}

class _CurrencyChipOption extends StatelessWidget {
  const _CurrencyChipOption({
    required this.label,
    required this.currency,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final CurrencyCode currency;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: isSelected
              ? (isDark ? const Color(0xFF1E212A) : Colors.white)
              : (isDark ? const Color(0xFF131418) : const Color(0xFFF6F7F9)),
          border: Border.all(
            color: isSelected
                ? (isDark ? Colors.white : theme.colorScheme.primary)
                : (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black12),
            width: isSelected ? 1.6 : 1,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
            fontSize: 15,
            color: isSelected
                ? (isDark ? Colors.white : theme.colorScheme.primary)
                : (isDark ? Colors.white70 : Colors.black87),
          ),
        ),
      ),
    );
  }
}
