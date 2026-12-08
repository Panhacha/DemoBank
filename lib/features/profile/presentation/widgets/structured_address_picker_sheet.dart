import 'package:flutter/material.dart';
import 'package:demo_bank_app/features/profile/domain/cambodia_address.dart';

class AddressSelectionResult {
  final CambodiaProvince province;
  final CambodiaDistrict district;
  final CambodiaCommune commune;

  AddressSelectionResult({
    required this.province,
    required this.district,
    required this.commune,
  });
}

class StructuredAddressPickerSheet extends StatefulWidget {
  final bool isKhmer;
  final CambodiaProvince? initialProvince;
  final CambodiaDistrict? initialDistrict;
  final CambodiaCommune? initialCommune;

  const StructuredAddressPickerSheet({
    super.key,
    required this.isKhmer,
    this.initialProvince,
    this.initialDistrict,
    this.initialCommune,
  });

  static Future<AddressSelectionResult?> show(
    BuildContext context, {
    required bool isKhmer,
    CambodiaProvince? initialProvince,
    CambodiaDistrict? initialDistrict,
    CambodiaCommune? initialCommune,
  }) {
    return showModalBottomSheet<AddressSelectionResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StructuredAddressPickerSheet(
        isKhmer: isKhmer,
        initialProvince: initialProvince,
        initialDistrict: initialDistrict,
        initialCommune: initialCommune,
      ),
    );
  }

  @override
  State<StructuredAddressPickerSheet> createState() =>
      _StructuredAddressPickerSheetState();
}

class _StructuredAddressPickerSheetState
    extends State<StructuredAddressPickerSheet> {
  int _step = 0; // 0: Province, 1: District, 2: Commune
  CambodiaProvince? _selectedProvince;
  CambodiaDistrict? _selectedDistrict;
  CambodiaCommune? _selectedCommune;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _selectedProvince = widget.initialProvince;
    _selectedDistrict = widget.initialDistrict;
    _selectedCommune = widget.initialCommune;
    if (_selectedProvince != null && _selectedDistrict != null) {
      _step = 2;
    } else if (_selectedProvince != null) {
      _step = 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isKhmer = widget.isKhmer;

    return Container(
      height: MediaQuery.of(context).size.height * 0.78,
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Column(
        children: [
          // Drag handle
          Container(
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Header with back navigation
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                if (_step > 0)
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: () {
                      setState(() {
                        _searchQuery = '';
                        _step--;
                      });
                    },
                  )
                else
                  const SizedBox(width: 48),
                Expanded(
                  child: Text(
                    _step == 0
                        ? (isKhmer ? 'ជ្រើសរើសរាជធានី / ខេត្ត' : 'Select Province / City')
                        : _step == 1
                            ? (isKhmer ? 'ជ្រើសរើសខណ្ឌ / ស្រុក' : 'Select District / Khan')
                            : (isKhmer ? 'ជ្រើសរើសសង្កាត់ / ឃុំ' : 'Select Commune / Sangkat'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white70),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),

          // Breadcrumb indicator
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
            child: Row(
              children: [
                _buildStepPill(
                  label: _selectedProvince != null
                      ? _selectedProvince!.localizedName(isKhmer)
                      : (isKhmer ? '១. ខេត្ត' : '1. Province'),
                  isActive: _step == 0,
                  isDone: _step > 0,
                  onTap: () => setState(() => _step = 0),
                ),
                const Icon(Icons.chevron_right, size: 16, color: Colors.white38),
                _buildStepPill(
                  label: _selectedDistrict != null
                      ? _selectedDistrict!.localizedName(isKhmer)
                      : (isKhmer ? '២. ស្រុក' : '2. District'),
                  isActive: _step == 1,
                  isDone: _step > 1,
                  onTap: _selectedProvince != null
                      ? () => setState(() => _step = 1)
                      : null,
                ),
                const Icon(Icons.chevron_right, size: 16, color: Colors.white38),
                _buildStepPill(
                  label: _selectedCommune != null
                      ? _selectedCommune!.localizedName(isKhmer)
                      : (isKhmer ? '៣. ឃុំ' : '3. Commune'),
                  isActive: _step == 2,
                  isDone: false,
                  onTap: _selectedDistrict != null
                      ? () => setState(() => _step = 2)
                      : null,
                ),
              ],
            ),
          ),

          // Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: isKhmer ? 'ស្វែងរក...' : 'Search...',
                hintStyle: TextStyle(color: Colors.white.withOpacity(0.4)),
                prefixIcon: const Icon(Icons.search, color: Colors.white60),
                filled: true,
                fillColor: Colors.white.withOpacity(0.06),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
          ),

          const Divider(color: Colors.white12, height: 1),

          // List options
          Expanded(
            child: _buildList(context, isKhmer),
          ),
        ],
      ),
    );
  }

  Widget _buildStepPill({
    required String label,
    required bool isActive,
    required bool isDone,
    VoidCallback? onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          decoration: BoxDecoration(
            color: isActive
                ? const Color(0xFF2563EB).withOpacity(0.25)
                : isDone
                    ? const Color(0xFF10B981).withOpacity(0.15)
                    : Colors.white.withOpacity(0.04),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isActive
                  ? const Color(0xFF3B82F6)
                  : isDone
                      ? const Color(0xFF10B981).withOpacity(0.5)
                      : Colors.transparent,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isActive || isDone ? FontWeight.bold : FontWeight.normal,
              color: isActive
                  ? const Color(0xFF60A5FA)
                  : isDone
                      ? const Color(0xFF34D399)
                      : Colors.white54,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildList(BuildContext context, bool isKhmer) {
    if (_step == 0) {
      final filtered = CambodiaAddressData.provinces.where((p) {
        if (_searchQuery.isEmpty) return true;
        return p.nameKm.toLowerCase().contains(_searchQuery) ||
            p.nameEn.toLowerCase().contains(_searchQuery);
      }).toList();

      return ListView.separated(
        itemCount: filtered.length,
        separatorBuilder: (_, _) => const Divider(color: Colors.white10, height: 1),
        itemBuilder: (ctx, index) {
          final prov = filtered[index];
          final isSelected = _selectedProvince?.code == prov.code;
          return ListTile(
            title: Text(
              '${prov.nameKm} (${prov.nameEn})',
              style: TextStyle(
                color: isSelected ? const Color(0xFF60A5FA) : Colors.white,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            trailing: isSelected
                ? const Icon(Icons.check_circle, color: Color(0xFF3B82F6), size: 20)
                : const Icon(Icons.chevron_right, color: Colors.white38, size: 20),
            onTap: () {
              setState(() {
                _selectedProvince = prov;
                _selectedDistrict = null;
                _selectedCommune = null;
                _searchQuery = '';
                _step = 1;
              });
            },
          );
        },
      );
    } else if (_step == 1) {
      final districts = _selectedProvince?.districts ?? [];
      final filtered = districts.where((d) {
        if (_searchQuery.isEmpty) return true;
        return d.nameKm.toLowerCase().contains(_searchQuery) ||
            d.nameEn.toLowerCase().contains(_searchQuery);
      }).toList();

      if (filtered.isEmpty) {
        return Center(
          child: Text(
            isKhmer ? 'គ្មានទិន្នន័យស្រុក' : 'No districts found',
            style: const TextStyle(color: Colors.white54),
          ),
        );
      }

      return ListView.separated(
        itemCount: filtered.length,
        separatorBuilder: (_, _) => const Divider(color: Colors.white10, height: 1),
        itemBuilder: (ctx, index) {
          final dist = filtered[index];
          final isSelected = _selectedDistrict?.nameEn == dist.nameEn;
          return ListTile(
            title: Text(
              '${dist.nameKm} (${dist.nameEn})',
              style: TextStyle(
                color: isSelected ? const Color(0xFF60A5FA) : Colors.white,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            trailing: isSelected
                ? const Icon(Icons.check_circle, color: Color(0xFF3B82F6), size: 20)
                : const Icon(Icons.chevron_right, color: Colors.white38, size: 20),
            onTap: () {
              setState(() {
                _selectedDistrict = dist;
                _selectedCommune = null;
                _searchQuery = '';
                _step = 2;
              });
            },
          );
        },
      );
    } else {
      final communes = _selectedDistrict?.communes ?? [];
      final filtered = communes.where((c) {
        if (_searchQuery.isEmpty) return true;
        return c.nameKm.toLowerCase().contains(_searchQuery) ||
            c.nameEn.toLowerCase().contains(_searchQuery) ||
            (c.postalCode ?? '').contains(_searchQuery);
      }).toList();

      if (filtered.isEmpty) {
        return Center(
          child: Text(
            isKhmer ? 'គ្មានទិន្នន័យឃុំ' : 'No communes found',
            style: const TextStyle(color: Colors.white54),
          ),
        );
      }

      return ListView.separated(
        itemCount: filtered.length,
        separatorBuilder: (_, _) => const Divider(color: Colors.white10, height: 1),
        itemBuilder: (ctx, index) {
          final comm = filtered[index];
          final isSelected = _selectedCommune?.nameEn == comm.nameEn;
          return ListTile(
            title: Text(
              '${comm.nameKm} (${comm.nameEn})',
              style: TextStyle(
                color: isSelected ? const Color(0xFF34D399) : Colors.white,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            subtitle: Text(
              '${isKhmer ? "កូដប្រៃសណីយ៍" : "Postal code"}: ${comm.postalCode ?? "---"}',
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
            trailing: isSelected
                ? const Icon(Icons.check_circle, color: Color(0xFF10B981), size: 20)
                : null,
            onTap: () {
              _selectedCommune = comm;
              if (_selectedProvince != null && _selectedDistrict != null) {
                Navigator.pop(
                  context,
                  AddressSelectionResult(
                    province: _selectedProvince!,
                    district: _selectedDistrict!,
                    commune: comm,
                  ),
                );
              }
            },
          );
        },
      );
    }
  }
}
