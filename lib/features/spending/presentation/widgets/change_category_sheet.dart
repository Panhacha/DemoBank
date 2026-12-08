import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/features/spending/domain/spending_category.dart';
import 'package:demo_bank_app/features/spending/domain/spending_failure.dart';
import 'package:demo_bank_app/features/spending/domain/spending_visuals.dart';
import 'package:flutter/material.dart';

class ChangeCategorySheet extends StatefulWidget {
  const ChangeCategorySheet({
    super.key,
    required this.transaction,
    required this.categories,
    required this.onSave,
  });

  final CategorizedTransaction transaction;
  final List<SpendingCategory> categories;
  final Future<SetCategoryResult> Function({
    required String categoryId,
    required bool applyToSimilar,
  }) onSave;

  static Future<SetCategoryResult?> show(
    BuildContext context, {
    required CategorizedTransaction transaction,
    required List<SpendingCategory> categories,
    required Future<SetCategoryResult> Function({
      required String categoryId,
      required bool applyToSimilar,
    }) onSave,
  }) {
    return showModalBottomSheet<SetCategoryResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ChangeCategorySheet(
        transaction: transaction,
        categories: categories,
        onSave: onSave,
      ),
    );
  }

  @override
  State<ChangeCategorySheet> createState() => _ChangeCategorySheetState();
}

class _ChangeCategorySheetState extends State<ChangeCategorySheet> {
  String? _selectedCategoryId;
  bool _applyToSimilar = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedCategoryId = widget.transaction.categoryId ??
        widget.categories.firstOrNull?.id;
  }

  Future<void> _submit() async {
    if (_saving || _selectedCategoryId == null) return;
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final result = await widget.onSave(
        categoryId: _selectedCategoryId!,
        applyToSimilar: _applyToSimilar,
      );
      if (mounted) Navigator.of(context).pop(result);
    } on SpendingFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.localizedMessage(isKm: isKm);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final locale = Localizations.localeOf(context).languageCode;
    final isKm = locale == 'km';
    final maxHeight = MediaQuery.of(context).size.height * 0.82;

    return GlassContainer(
      borderRadius: 24,
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              isKm ? 'ផ្លាស់ប្តូរប្រភេទប្រតិបត្តិការ' : 'Change Transaction Category',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              '${widget.transaction.displayTitle(isKm: isKm)} • ${widget.transaction.amount.formatBanking(locale: locale)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
            const SizedBox(height: 14),
            Flexible(
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: widget.categories.map((cat) {
                    final selected = cat.id == _selectedCategoryId;
                    final color = SpendingVisuals.colorFromHex(cat.colorHex);
                    return InkWell(
                      onTap: () =>
                          setState(() => _selectedCategoryId = cat.id),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: selected
                              ? color.withValues(alpha: 0.2)
                              : (isDark
                                  ? Colors.white.withValues(alpha: 0.05)
                                  : Colors.black.withValues(alpha: 0.04)),
                          border: Border.all(
                            color: selected
                                ? color
                                : (isDark ? Colors.white12 : Colors.black12),
                            width: selected ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              SpendingVisuals.iconForKey(cat.icon),
                              size: 16,
                              color: selected
                                  ? color
                                  : (isDark ? Colors.white70 : Colors.black87),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              cat.localizedName(isKm: isKm),
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(
                isKm
                    ? 'អនុវត្តលើប្រតិបត្តិការស្រដៀងគ្នា?'
                    : 'Apply to similar transactions?',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                isKm
                    ? 'បង្កើតក្បួនស្វ័យប្រវត្តិសម្រាប់អ្នកទទួល/ប្រភេទដូចគ្នានេះនាពេលអនាគត'
                    : 'Saves an auto-categorization rule for matching merchants',
                style: TextStyle(
                  fontSize: 11.5,
                  color: isDark ? Colors.white54 : Colors.black54,
                ),
              ),
              value: _applyToSimilar,
              onChanged: _saving
                  ? null
                  : (v) => setState(() => _applyToSimilar = v),
            ),
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(
                _error!,
                style: TextStyle(
                  color: theme.colorScheme.error,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _saving || _selectedCategoryId == null ? null : _submit,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(isKm ? 'រក្សាទុកប្រភេទ' : 'Save Category'),
            ),
          ],
        ),
      ),
    );
  }
}

