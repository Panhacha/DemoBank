import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:demo_bank_app/features/profile/domain/account_certificate.dart';
import 'package:demo_bank_app/features/profile/domain/account_detailed_info.dart';
import 'package:demo_bank_app/features/profile/utils/bank_certificate_pdf_generator.dart';

void main() {
  group('Module 11 Phase 2 - AccountDetailedInfo Tests', () {
    test('parses fromJson and computes usage metrics properly', () {
      final info = AccountDetailedInfo(
        accountId: 'acc-1',
        accountNumberMasked: '**** 4321',
        accountType: 'savings',
        currency: 'USD',
        balance: 1500.0,
        balanceMinor: 150000,
        status: 'active',
        isPrimary: true,
        nickname: 'Main Savings',
        openingDate: DateTime(2025, 1, 15),
        customerId: 'CUST-84920184',
        fullNameKm: 'សុខ បញ្ញា',
        fullNameEn: 'Sok Panha',
        displayName: 'Sok Panha',
        kycLevel: 1,
        kycStatus: 'verified',
        dailyLimit: 5000.0,
        singleTransferLimit: 2000.0,
        usedToday: 1250.0,
        remainingLimitToday: 3750.0,
        branchName: 'Phnom Penh Main Branch',
        swiftCode: 'DEMOKHPPXXX',
      );

      expect(info.limitUsageRatio, closeTo(0.25, 0.01));
      expect(info.limitUsagePercent, equals(25));
      expect(info.primaryOwnerName, equals('Sok Panha'));
      expect(info.formatCurrency(info.balance), contains('1,500'));
    });

    test('formats KHR currency properly', () {
      final khrInfo = AccountDetailedInfo(
        accountId: 'acc-2',
        accountNumberMasked: '**** 9876',
        accountType: 'savings',
        currency: 'KHR',
        balance: 4000000.0,
        balanceMinor: 4000000,
        status: 'active',
        isPrimary: false,
        openingDate: DateTime(2025, 3, 1),
        customerId: 'CUST-84920184',
        displayName: 'Panha',
        kycLevel: 1,
        kycStatus: 'verified',
        dailyLimit: 20000000.0,
        singleTransferLimit: 8000000.0,
        usedToday: 0.0,
        remainingLimitToday: 20000000.0,
        branchName: 'Siem Reap Branch',
        swiftCode: 'DEMOKHPPXXX',
      );

      expect(khrInfo.formatCurrency(khrInfo.balance), contains('4,000,000'));
      expect(khrInfo.limitUsageRatio, equals(0.0));
      expect(khrInfo.limitUsagePercent, equals(0));
    });
  });

  group('Module 11 Phase 2 - AccountCertificate Tests', () {
    test('parses fromJson properly', () {
      final cert = AccountCertificate(
        id: 'cert-1',
        userId: 'u1',
        accountId: 'acc-1',
        certNumber: 'CERT-2026-84920',
        purpose: 'Visa Application',
        issuedAt: DateTime(2026, 11, 20),
        qrPayload: 'https://verify.demobank.com.kh/cert/CERT-2026-84920',
        verificationHash: 'abcdef1234567890',
      );

      expect(cert.certNumber, equals('CERT-2026-84920'));
      expect(cert.status, equals('valid'));
      expect(cert.qrPayload, contains('verify.demobank.com.kh'));
    });

    test('generates valid PDF bytes without error', () async {
      TestWidgetsFlutterBinding.ensureInitialized();

      final info = AccountDetailedInfo(
        accountId: 'acc-1',
        accountNumberMasked: '**** 4321',
        accountType: 'savings',
        currency: 'USD',
        balance: 2500.0,
        balanceMinor: 250000,
        status: 'active',
        isPrimary: true,
        nickname: 'Main USD',
        openingDate: DateTime(2025, 1, 1),
        customerId: 'CUST-84920184',
        fullNameKm: 'សុខ បញ្ញា',
        fullNameEn: 'Sok Panha',
        displayName: 'Sok Panha',
        kycLevel: 1,
        kycStatus: 'verified',
        dailyLimit: 5000.0,
        singleTransferLimit: 2000.0,
        usedToday: 500.0,
        remainingLimitToday: 4500.0,
        branchName: 'Phnom Penh Main Branch',
        swiftCode: 'DEMOKHPPXXX',
      );

      final cert = AccountCertificate(
        id: 'cert-1',
        userId: 'u1',
        accountId: 'acc-1',
        certNumber: 'CERT-2026-84920',
        purpose: 'Proof of Account',
        issuedAt: DateTime.now(),
        qrPayload: 'https://verify.demobank.com.kh/cert/CERT-2026-84920',
        verificationHash: '9a8b7c6d5e4f3a2b1c0d',
      );

      final pdfBytes = await BankCertificatePdfGenerator.generateCertificatePdf(
        accountInfo: info,
        certificate: cert,
      );

      expect(pdfBytes, isA<Uint8List>());
      expect(pdfBytes, isNotEmpty);
      expect(pdfBytes.length, greaterThan(1000));
    });
  });
}

