import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/features/spending/domain/spending_category.dart';
import 'package:demo_bank_app/features/spending/domain/spending_failure.dart';
import 'package:demo_bank_app/features/spending/domain/spending_visuals.dart';
import 'package:demo_bank_app/features/spending/presentation/spending_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ManageCategoriesScreen extends ConsumerStatefulWidget {
  const ManageCategoriesScreen({super.key});

  @override
  ConsumerState<ManageCategoriesScreen> createState() =>
      _ManageCategoriesScreenState();
}

class _ManageCategoriesScreenState
    extends ConsumerState<ManageCategoriesScreen> {
  String? _busyId;

  Future<void> _refresh() async {
    ref.invalidate(spendingCategoriesProvider(true));
    ref.invalidate(spendingCategoriesProvider(false));
  }

  Future<void> _toggleHidden(SpendingCategory cat) async {
    if (_busyId != null) return;
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    setState(() => _busyId = cat.id);
    try {
      await ref.read(spendingRepositoryProvider).setCategoryHidden(
            categoryId: cat.id,
            isHidden: !cat.isHidden,
          );
      await _refresh();
    } on SpendingFailure catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.localizedMessage(isKm: isKm))),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _openEditor({SpendingCategory? existing}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CategoryEditorSheet(
        existing: existing,
        onSave: ({
          required String nameKm,
          required String nameEn,
          required String icon,
          required String colorHex,
          required CategoryKind kind,
        }) async {
          await ref.read(spendingRepositoryProvider).upsertCustomCategory(
                categoryId: existing?.id,
                nameKm: nameKm,
                nameEn: nameEn,
                icon: icon,
                colorHex: colorHex,
                kind: kind,
              );
        },
      ),
    );
    if (saved == true && mounted) {
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isKm = Localizations.localeOf(context).languageCode == 'km';

    final categoriesAsync = ref.watch(spendingCategoriesProvider(true));

    return Scaffold(
      appBar: AppBar(
        title: Text(isKm ? 'គ្រប់គ្រងប្រភេទ' : 'Manage Categories'),
        actions: [
          IconButton(
            tooltip: isKm ? 'បន្ថែមប្រភេទថ្មី' : 'Add Category',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _openEditor(),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: categoriesAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) {
              final isOffline = err is SpendingFailure &&
                  err.code == SpendingFailureCode.network;
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isOffline
                            ? Icons.wifi_off_rounded
                            : Icons.error_outline_rounded,
                        size: 48,
                        color: theme.colorScheme.error,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        err is SpendingFailure
                            ? err.localizedMessage(isKm: isKm)
                            : (isKm
                                ? 'មិនអាចផ្ទុកប្រភេទបានទេ។'
                                : 'Failed to load categories.'),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.tonal(
                        onPressed: _refresh,
                        child: Text(isKm ? 'ព្យាយាមម្តងទៀត' : 'Retry'),
                      ),
                    ],
                  ),
                ),
              );
            },
            data: (categories) {
              if (categories.isEmpty) {
                return Center(
                  child: FilledButton.icon(
                    onPressed: () => _openEditor(),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(isKm ? 'បង្កើតប្រភេទថ្មី' : 'Create Category'),
                  ),
                );
              }

              final expenseCats = categories
                  .where((c) => c.kind == CategoryKind.expense)
                  .toList();
              final incomeCats = categories
                  .where((c) => c.kind == CategoryKind.income)
                  .toList();

              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                children: [
                  _SectionLabel(
                    title: isKm ? 'ប្រភេទចំណាយ' : 'Expense Categories',
                  ),
                  const SizedBox(height: 8),
                  GlassContainer(
                    borderRadius: 18,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        for (var i = 0; i < expenseCats.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 1,
                              color: isDark ? Colors.white10 : Colors.black12,
                            ),
                          _CategoryRow(
                            cat: expenseCats[i],
                            isKm: isKm,
                            isBusy: _busyId == expenseCats[i].id,
                            onEdit: expenseCats[i].isDefault
                                ? null
                                : () => _openEditor(existing: expenseCats[i]),
                            onToggleHide: () => _toggleHidden(expenseCats[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  _SectionLabel(
                    title: isKm ? 'ប្រភេទចំណូល' : 'Income Categories',
                  ),
                  const SizedBox(height: 8),
                  GlassContainer(
                    borderRadius: 18,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: [
                        for (var i = 0; i < incomeCats.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 1,
                              color: isDark ? Colors.white10 : Colors.black12,
                            ),
                          _CategoryRow(
                            cat: incomeCats[i],
                            isKm: isKm,
                            isBusy: _busyId == incomeCats[i].id,
                            onEdit: incomeCats[i].isDefault
                                ? null
                                : () => _openEditor(existing: incomeCats[i]),
                            onToggleHide: () => _toggleHidden(incomeCats[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: () => _openEditor(),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(
                      isKm ? 'បង្កើតប្រភេទផ្ទាល់ខ្លួនថ្មី' : 'Add Custom Category',
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(context)
          .textTheme
          .titleSmall
          ?.copyWith(fontWeight: FontWeight.w700),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.cat,
    required this.isKm,
    required this.isBusy,
    required this.onToggleHide,
    this.onEdit,
  });

  final SpendingCategory cat;
  final bool isKm;
  final bool isBusy;
  final VoidCallback onToggleHide;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final color = SpendingVisuals.colorFromHex(cat.colorHex);
    return ListTile(
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: color.withValues(alpha: cat.isHidden ? 0.07 : 0.18),
        child: Icon(
          SpendingVisuals.iconForKey(cat.icon),
          size: 18,
          color: cat.isHidden ? Colors.grey : color,
        ),
      ),
      title: Text(
        cat.localizedName(isKm: isKm),
        style: TextStyle(
          fontWeight: FontWeight.w600,
          decoration: cat.isHidden ? TextDecoration.lineThrough : null,
          color: cat.isHidden ? Colors.grey : null,
        ),
      ),
      subtitle: Text(
        cat.isDefault
            ? (isKm ? 'ប្រភេទដើម' : 'Default')
            : (isKm ? 'ផ្ទាល់ខ្លួន' : 'Custom'),
        style: const TextStyle(fontSize: 11.5),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onEdit != null)
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 18),
              onPressed: isBusy ? null : onEdit,
            ),
          IconButton(
            tooltip: cat.isHidden
                ? (isKm ? 'បង្ហាញវិញ' : 'Show')
                : (isKm ? 'លាក់ទុក' : 'Hide'),
            icon: Icon(
              cat.isHidden
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 19,
            ),
            onPressed: isBusy ? null : onToggleHide,
          ),
        ],
      ),
    );
  }
}

class _CategoryEditorSheet extends StatefulWidget {
  const _CategoryEditorSheet({required this.onSave, this.existing});

  final SpendingCategory? existing;
  final Future<void> Function({
    required String nameKm,
    required String nameEn,
    required String icon,
    required String colorHex,
    required CategoryKind kind,
  }) onSave;

  @override
  State<_CategoryEditorSheet> createState() => _CategoryEditorSheetState();
}

class _CategoryEditorSheetState extends State<_CategoryEditorSheet> {
  late final TextEditingController _kmCtrl;
  late final TextEditingController _enCtrl;
  late CategoryKind _kind;
  late String _icon;
  late String _colorHex;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _kmCtrl = TextEditingController(text: widget.existing?.nameKm ?? '');
    _enCtrl = TextEditingController(text: widget.existing?.nameEn ?? '');
    _kind = widget.existing?.kind ?? CategoryKind.expense;
    _icon = widget.existing?.icon ?? 'category';
    _colorHex = widget.existing?.colorHex ?? '#10B981';
  }

  @override
  void dispose() {
    _kmCtrl.dispose();
    _enCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    final km = _kmCtrl.text.trim();
    final en = _enCtrl.text.trim();
    if (km.isEmpty && en.isEmpty) {
      setState(() {
        _error = isKm ? 'សូមបញ្ចូលឈ្មោះប្រភេទ។' : 'Please enter a category name.';
      });
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(
        nameKm: km.isEmpty ? en : km,
        nameEn: en.isEmpty ? km : en,
        icon: _icon,
        colorHex: _colorHex,
        kind: _kind,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on SpendingFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.localizedMessage(isKm: isKm);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final accent = SpendingVisuals.colorFromHex(_colorHex);

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: GlassContainer(
        borderRadius: 24,
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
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
              widget.existing == null
                  ? (isKm ? 'បង្កើតប្រភេទថ្មី' : 'New Custom Category')
                  : (isKm ? 'កែប្រែប្រភេទ' : 'Edit Category'),
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      children: CategoryKind.values.map((k) {
                        return ChoiceChip(
                          label: Text(k.localizedLabel(isKm: isKm)),
                          selected: _kind == k,
                          onSelected: (_) => setState(() => _kind = k),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _kmCtrl,
                      decoration: InputDecoration(
                        labelText: isKm ? 'ឈ្មោះជាភាសាខ្មែរ' : 'Khmer Name',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _enCtrl,
                      decoration: InputDecoration(
                        labelText: isKm ? 'ឈ្មោះជាភាសាអង់គ្លេស' : 'English Name',
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: SpendingVisuals.iconChoices.map((opt) {
                        final selected = _icon == opt.key;
                        return InkWell(
                          onTap: () => setState(() => _icon = opt.key),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              color: selected
                                  ? accent.withValues(alpha: 0.2)
                                  : Colors.white.withValues(alpha: 0.05),
                              border: Border.all(
                                color: selected ? accent : Colors.white12,
                              ),
                            ),
                            child: Icon(
                              opt.icon,
                              size: 19,
                              color: selected ? accent : null,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: SpendingVisuals.colorChoices.map((hex) {
                        final c = SpendingVisuals.colorFromHex(hex);
                        final selected = _colorHex == hex;
                        return InkWell(
                          onTap: () => setState(() => _colorHex = hex),
                          customBorder: const CircleBorder(),
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: c,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: selected
                                    ? Colors.white
                                    : Colors.transparent,
                                width: 2,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(isKm ? 'រក្សាទុក' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }
}

