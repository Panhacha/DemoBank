import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:demo_bank_app/features/digital_services/domain/gateways/screening_gateway.dart';
import 'package:demo_bank_app/features/digital_services/domain/international_transfer_models.dart';
import 'package:demo_bank_app/features/digital_services/presentation/international_transfer_screen.dart';
import 'package:demo_bank_app/features/digital_services/presentation/international_transfer_detail_screen.dart';
import 'package:demo_bank_app/core/theme/app_theme.dart';

void main() {
  group('Module 9 Phase 4 — International Transfer Domain & Gateways', () {
    test('MockScreeningGateway correctly classifies clean, PEP, and blocked sanctions', () async {
      final gateway = MockScreeningGateway();

      // 1. Clean
      final cleanRes = await gateway.screenBeneficiary(
        fullName: 'Jane Smith',
        country: 'Australia',
        swiftBic: 'ANZBAU3MXXX',
      );
      expect(cleanRes.isClean, isTrue);
      expect(cleanRes.isBlocked, isFalse);
      expect(cleanRes.riskScore, lessThan(0.2));

      // 2. Blocked sanction
      final blockedRes = await gateway.screenBeneficiary(
        fullName: 'Terrorist Syndicate Org',
        country: 'Iran',
        swiftBic: 'MELIIRTHXXX',
      );
      expect(blockedRes.isBlocked, isTrue);
      expect(blockedRes.isClean, isFalse);
      expect(blockedRes.riskScore, greaterThan(0.9));
      expect(blockedRes.reason, contains('prohibited sanctions term'));

      // 3. PEP review flag
      final pepRes = await gateway.screenBeneficiary(
        fullName: 'General Secretary Minister John',
        country: 'Singapore',
        swiftBic: 'DBSSSGSGXXX',
      );
      expect(pepRes.status, ScreeningStatus.flaggedForReview);
      expect(pepRes.riskScore, greaterThan(0.5));
    });

    test('InternationalBeneficiary serialization and masked account', () {
      final bene = InternationalBeneficiary(
        id: 'b-123',
        userId: 'u-456',
        fullName: 'Robert Paulson',
        country: 'United Kingdom',
        address: '10 Downing St, London',
        bankName: 'Barclays Bank UK',
        swiftBic: 'BARCGB22XXX',
        ibanOrAccount: 'GB29BARC20000012345678',
        currency: 'GBP',
        relationship: 'business',
        nickname: 'UK Partner',
        status: 'active',
        createdAt: DateTime(2026, 11, 20),
      );

      expect(bene.displayName, 'UK Partner (Robert Paulson)');
      expect(bene.maskedAccount, '•••• 5678');

      final json = bene.toJson();
      final fromJson = InternationalBeneficiary.fromJson(json);
      expect(fromJson.id, 'b-123');
      expect(fromJson.swiftBic, 'BARCGB22XXX');
      expect(fromJson.currency, 'GBP');
    });

    test('SwiftChargeType parses and exposes Khmer & English labels', () {
      expect(SwiftChargeType.fromString('OUR'), SwiftChargeType.our);
      expect(SwiftChargeType.fromString('sha'), SwiftChargeType.sha);
      expect(SwiftChargeType.fromString('BEN'), SwiftChargeType.ben);
      expect(SwiftChargeType.fromString('UNKNOWN'), SwiftChargeType.our);

      expect(SwiftChargeType.our.labelKm, contains('អ្នកផ្ញើចេញថ្លៃសេវាទាំងអស់'));
      expect(SwiftChargeType.sha.labelKm, contains('ចែកគ្នាចេញថ្លៃសេវា'));
      expect(SwiftChargeType.ben.labelKm, contains('អ្នកទទួលចេញថ្លៃសេវា'));
    });

    test('InternationalTransfer canCancel check works strictly for early stages', () {
      final transferSubmitted = InternationalTransfer(
        id: 't-1',
        userId: 'u-1',
        fromAccountId: 'acc-1',
        beneficiaryId: 'b-1',
        sendAmountMinor: 100000,
        sendCurrency: 'USD',
        receiveAmountMinor: 91700,
        receiveCurrency: 'EUR',
        rateScaled: 917000,
        feeMinor: 1500,
        intermediaryFeeMinor: 1000,
        chargeType: SwiftChargeType.our,
        purposeCode: TransferPurposeCode.educationTuition,
        sourceOfFunds: SourceOfFundsCode.salary,
        status: InternationalTransferStatus.submitted,
        statusHistory: const [],
        estimatedArrival: DateTime.now().add(const Duration(days: 2)),
        swiftReference: 'SWIFT-EUR-001',
        createdAt: DateTime.now(),
      );
      expect(transferSubmitted.canCancel, isTrue);

      final transferInTransit = InternationalTransfer(
        id: 't-2',
        userId: 'u-1',
        fromAccountId: 'acc-1',
        beneficiaryId: 'b-1',
        sendAmountMinor: 100000,
        sendCurrency: 'USD',
        receiveAmountMinor: 91700,
        receiveCurrency: 'EUR',
        rateScaled: 917000,
        feeMinor: 1500,
        intermediaryFeeMinor: 1000,
        chargeType: SwiftChargeType.our,
        purposeCode: TransferPurposeCode.educationTuition,
        sourceOfFunds: SourceOfFundsCode.salary,
        status: InternationalTransferStatus.inTransit,
        statusHistory: const [],
        estimatedArrival: DateTime.now().add(const Duration(days: 2)),
        swiftReference: 'SWIFT-EUR-002',
        createdAt: DateTime.now(),
      );
      expect(transferInTransit.canCancel, isFalse);
    });
  });

  group('Module 9 Phase 4 — International Transfer UI Screens', () {
    testWidgets('InternationalTransferScreen renders hero banner, beneficiaries carousel, and wires list',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const InternationalTransferScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Check header text
      expect(find.text('ផ្ទេរប្រាក់ទៅក្រៅប្រទេស'), findsOneWidget);
      expect(find.text('International Transfer (SWIFT)'), findsOneWidget);

      // Check hero CTA button
      expect(find.text('ផ្ទេរប្រាក់ឥឡូវនេះ (Start Wire Transfer)'), findsOneWidget);

      // Check saved beneficiaries section
      expect(find.text('អ្នកទទួលដែលបានរក្សាទុក (Saved Beneficiaries)'), findsOneWidget);

      // Check recent wires section
      expect(find.text('ប្រវត្តិផ្ទេរប្រាក់អន្តរជាតិ (Recent Wires)'), findsOneWidget);
    });

    testWidgets('InternationalTransferDetailScreen renders SWIFT UETR and live timeline',
        (tester) async {
      final mockTransfer = InternationalTransfer(
        id: 'test-wire-999',
        userId: 'demo-user-id',
        fromAccountId: 'demo-acc-1',
        beneficiaryId: 'bene-1',
        beneficiaryName: 'Johnathan Edwards',
        beneficiaryBank: 'JPMorgan Chase Bank, N.A.',
        beneficiaryCountry: 'United States',
        swiftBic: 'CHASUS33XXX',
        ibanOrAccount: 'US64CHAS12345678901234',
        sendAmountMinor: 50000,
        sendCurrency: 'USD',
        receiveAmountMinor: 50000,
        receiveCurrency: 'USD',
        rateScaled: 1000000,
        feeMinor: 1500,
        intermediaryFeeMinor: 1000,
        chargeType: SwiftChargeType.our,
        purposeCode: TransferPurposeCode.familySupport,
        sourceOfFunds: SourceOfFundsCode.salary,
        reference: 'SWIFT-USD-TEST-999',
        status: InternationalTransferStatus.submitted,
        statusHistory: [
          TransferStatusHistoryEntry(
            status: 'submitted',
            timestamp: DateTime.now(),
            noteKm: 'បានទទួលសំណើផ្ទេរប្រាក់តាមប្រព័ន្ធ SWIFT',
            noteEn: 'International transfer request submitted',
          ),
        ],
        estimatedArrival: DateTime.now().add(const Duration(days: 2)),
        swiftReference: 'SWIFT-USD-TEST-999',
        createdAt: DateTime.now(),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark,
            home: InternationalTransferDetailScreen(
              transferId: 'test-wire-999',
              initialTransfer: mockTransfer,
            ),
          ),
        ),
      );

      await tester.pump();

      // Verify status label
      expect(find.text('បានដាក់ស្នើ'), findsWidgets);
      expect(find.text('Submitted'), findsWidgets);

      // Verify SWIFT reference
      expect(find.text('SWIFT-USD-TEST-999'), findsOneWidget);

      // Verify recipient details
      expect(find.text('Johnathan Edwards'), findsOneWidget);
      expect(find.text('CHASUS33XXX'), findsOneWidget);

      // Verify timeline
      expect(find.text('ដំណើរការផ្ទេរប្រាក់ (Transfer Timeline)'), findsOneWidget);
      expect(find.text('Request Submitted'), findsOneWidget);
      expect(find.text('Sanctions Screening'), findsOneWidget);

      // Verify Advance Action button is shown
      expect(find.text('បញ្ជូនទៅបណ្តាញ SWIFT (Advance to In Transit / Demo)'), findsOneWidget);
    });
  });
}

