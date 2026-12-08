import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/banking_suite/domain/banking_features_suite.dart';
import 'package:flutter/material.dart';

enum PaymentCategory {
  mobileTopUp,
  electricity,
  water,
  internet,
  other,
}

class Biller {
  const Biller({
    required this.id,
    required this.name,
    required this.category,
    required this.accentColor,
    required this.icon,
    this.currencyCode = CurrencyCode.usd,
    this.code = '',
    this.nameKh = '',
    this.nameEn = '',
    this.supportsBillInquiry = false,
    this.customerIdLabelKh = 'លេខសម្គាល់អតិថិជន / គណនី',
    this.customerIdPlaceholder = '12345678',
    this.supportedCurrencies = const [CurrencyCode.usd, CurrencyCode.khr],
    this.quickAmounts = const [5, 10, 25, 50, 100],
  });

  final String id;
  final String name;
  final PaymentCategory category;
  final Color accentColor;
  final IconData icon;
  final CurrencyCode currencyCode;
  final String code;
  final String nameKh;
  final String nameEn;
  final bool supportsBillInquiry;
  final String customerIdLabelKh;
  final String customerIdPlaceholder;
  final List<CurrencyCode> supportedCurrencies;
  final List<double> quickAmounts;

  String get effectiveCode => code.isNotEmpty ? code : id.toUpperCase();

  BillerCategoryFilter get suiteCategory => switch (category) {
        PaymentCategory.electricity => BillerCategoryFilter.electricity,
        PaymentCategory.water => BillerCategoryFilter.water,
        PaymentCategory.internet => BillerCategoryFilter.internet,
        PaymentCategory.mobileTopUp => BillerCategoryFilter.mobile,
        PaymentCategory.other => BillerCategoryFilter.other,
      };

  Map<String, dynamic> toSuiteJson() => {
        'id': id,
        'code': effectiveCode,
        'nameKh': nameKh.isNotEmpty ? nameKh : name,
        'nameEn': nameEn.isNotEmpty ? nameEn : name,
        'category': suiteCategory.wireValue,
        'iconKey': effectiveCode.toLowerCase(),
        'supportsBillInquiry': supportsBillInquiry,
        'customerIdLabelKh': customerIdLabelKh,
        'customerIdPlaceholder': customerIdPlaceholder,
        'supportedCurrencies': supportedCurrencies.map((c) => c.code).toList(),
        'quickAmounts': quickAmounts,
      };

  static const List<Biller> mobileOperators = [
    Biller(
      id: 'smart',
      code: 'SMART',
      name: 'Smart Axiata',
      nameKh: 'Smart Axiata',
      nameEn: 'Smart Axiata Mobile',
      category: PaymentCategory.mobileTopUp,
      accentColor: Color(0xFF10B981),
      icon: Icons.cell_tower_rounded,
      customerIdLabelKh: 'លេខទូរស័ព្ទ Smart',
      customerIdPlaceholder: '010 123 456',
      quickAmounts: [1, 2, 5, 10, 20],
    ),
    Biller(
      id: 'cellcard',
      code: 'CELLCARD',
      name: 'Cellcard',
      nameKh: 'Cellcard',
      nameEn: 'Cellcard Mobile',
      category: PaymentCategory.mobileTopUp,
      accentColor: Color(0xFFF59E0B),
      icon: Icons.signal_cellular_alt_rounded,
      customerIdLabelKh: 'លេខទូរស័ព្ទ Cellcard',
      customerIdPlaceholder: '012 123 456',
      quickAmounts: [1, 2, 5, 10, 20],
    ),
    Biller(
      id: 'metfone',
      code: 'METFONE',
      name: 'Metfone',
      nameKh: 'Metfone',
      nameEn: 'Metfone Mobile',
      category: PaymentCategory.mobileTopUp,
      accentColor: Color(0xFFEF4444),
      icon: Icons.phone_android_rounded,
      customerIdLabelKh: 'លេខទូរស័ព្ទ Metfone',
      customerIdPlaceholder: '097 123 4567',
      quickAmounts: [1, 2, 5, 10, 20],
    ),
  ];

  static const List<Biller> utilityBillers = [
    Biller(
      id: 'edc',
      code: 'EDC',
      name: 'EDC (Electricité du Cambodge)',
      nameKh: 'អគ្គិសនីកម្ពុជា (EDC)',
      nameEn: 'Electricité du Cambodge (EDC)',
      category: PaymentCategory.electricity,
      accentColor: Color(0xFF3B82F6),
      icon: Icons.bolt_rounded,
      supportsBillInquiry: true,
      customerIdLabelKh: 'លេខសម្គាល់អ្នកប្រើប្រាស់ EDC',
      customerIdPlaceholder: 'EDC-884012',
    ),
    Biller(
      id: 'ppwsa',
      code: 'PPWSA',
      name: 'PPWSA (Phnom Penh Water Supply)',
      nameKh: 'រដ្ឋាករទឹកស្វយ័តក្រុងភ្នំពេញ (PPWSA)',
      nameEn: 'Phnom Penh Water Supply (PPWSA)',
      category: PaymentCategory.water,
      accentColor: Color(0xFF06B6D4),
      icon: Icons.water_drop_rounded,
      supportsBillInquiry: true,
      customerIdLabelKh: 'លេខនាឡិកាទឹក PPWSA',
      customerIdPlaceholder: 'PPW-552190',
    ),
    Biller(
      id: 'ezecom',
      code: 'EZECOM',
      name: 'EZECOM Internet',
      nameKh: 'អ៊ីនធឺណិត EZECOM',
      nameEn: 'EZECOM Internet',
      category: PaymentCategory.internet,
      accentColor: Color(0xFF8B5CF6),
      icon: Icons.wifi_rounded,
      supportsBillInquiry: false,
      customerIdLabelKh: 'លេខគណនី EZECOM',
      customerIdPlaceholder: 'EZE-204188',
    ),
    Biller(
      id: 'sinet',
      code: 'SINET',
      name: 'SINET Fiber Internet',
      nameKh: 'អ៊ីនធឺណិត SINET Fiber',
      nameEn: 'SINET Fiber Internet',
      category: PaymentCategory.internet,
      accentColor: Color(0xFFEC4899),
      icon: Icons.router_rounded,
      supportsBillInquiry: false,
      customerIdLabelKh: 'លេខគណនី SINET',
      customerIdPlaceholder: 'SIN-771029',
    ),
  ];

  static const List<Biller> otherBillers = [
    Biller(
      id: 'waste',
      code: 'WASTE',
      name: 'Waste & City Service',
      nameKh: 'សេវាប្រមូលសំរាម',
      nameEn: 'City Waste Collection',
      category: PaymentCategory.other,
      accentColor: Color(0xFF14B8A6),
      icon: Icons.recycling_rounded,
      supportsBillInquiry: false,
      customerIdLabelKh: 'លេខវិក្កយបត្រសេវាសំរាម',
      customerIdPlaceholder: 'WST-100234',
    ),
  ];

  static const List<Biller> allBillers = [
    ...utilityBillers,
    ...mobileOperators,
    ...otherBillers,
  ];
}

class PaymentReceipt {
  const PaymentReceipt({
    required this.transactionId,
    required this.billerName,
    required this.reference,
    required this.amount,
    required this.timestamp,
    required this.isTopUp,
    this.customerName,
    this.fee,
  });

  final String transactionId;
  final String billerName;
  final String reference;
  final Money amount;
  final DateTime timestamp;
  final bool isTopUp;
  final String? customerName;
  final Money? fee;
}
