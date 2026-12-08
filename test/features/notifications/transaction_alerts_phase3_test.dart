import 'package:demo_bank_app/core/theme/app_theme.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';
import 'package:demo_bank_app/features/notifications/domain/notification_template_renderer.dart';
import 'package:demo_bank_app/features/notifications/domain/transaction_alert_rules.dart';
import 'package:demo_bank_app/features/notifications/presentation/widgets/transaction_alert_receipt_sheet.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Module 7 Phase 3 — Transaction Alert Rules & Aggregation', () {
    test('formats USD and KHR minor units with pure integer math', () {
      expect(
        TransactionAlertRules.formatMinorAmount(BigInt.from(123456), 'USD'),
        r'$1,234.56',
      );
      expect(
        TransactionAlertRules.formatMinorAmount(BigInt.from(50), 'USD'),
        r'$0.50',
      );
      expect(
        TransactionAlertRules.formatMinorAmount(BigInt.from(400000000), 'KHR'),
        '4,000,000 KHR',
      );
      expect(
        TransactionAlertRules.formatMinorAmount(BigInt.from(250050), 'KHR'),
        '2,500.50 KHR',
      );
    });

    test('masks raw account numbers and preserves merchant names', () {
      expect(
        TransactionAlertRules.maskPartyName('001234567890'),
        'Account ending 7890',
      );
      expect(
        TransactionAlertRules.maskPartyName(null, account: '0098-7654-3210'),
        'Account ending 3210',
      );
      expect(
        TransactionAlertRules.maskPartyName('Brown Coffee'),
        'Brown Coffee',
      );
    });

    test('localizes declined payment reasons in Khmer and English', () {
      expect(
        TransactionAlertRules.localizeFailureReason(
          'insufficient_funds',
          isKm: true,
        ),
        'សមតុល្យមិនគ្រប់គ្រាន់',
      );
      expect(
        TransactionAlertRules.localizeFailureReason(
          'card_frozen',
          isKm: false,
        ),
        'Card or account frozen',
      );

      final failedBodyKm = NotificationTemplateRenderer.renderBody(
        bodyKey: 'notif.payment_failed.body',
        params: const {
          'counterparty': 'EDC',
          'reason': 'insufficient_funds',
        },
        localeCode: 'km',
      );
      expect(failedBodyKm, contains('EDC'));
      expect(failedBodyKm, contains('សមតុល្យមិនគ្រប់គ្រាន់'));
    });

    test('triggers anti-spam aggregation when > 5 similar alerts occur within 1 minute', () {
      final now = DateTime(2026, 11, 18, 10, 0, 30);

      // 4 recent items -> do NOT aggregate yet
      final fourRecent = List.generate(
        4,
        (i) => NotificationItem(
          id: 'n-$i',
          type: 'payment_confirmed',
          timestamp: now.subtract(Duration(seconds: i * 10)),
        ),
      );
      expect(
        TransactionAlertRules.shouldAggregate(
          recentItems: fourRecent,
          type: 'payment_confirmed',
          now: now,
        ),
        isFalse,
      );

      // 5 recent items within 1 minute -> 6th alert MUST aggregate
      final fiveRecent = [
        ...fourRecent,
        NotificationItem(
          id: 'n-5',
          type: 'payment_confirmed',
          timestamp: now.subtract(const Duration(seconds: 55)),
        ),
      ];
      expect(
        TransactionAlertRules.shouldAggregate(
          recentItems: fiveRecent,
          type: 'payment_confirmed',
          now: now,
        ),
        isTrue,
      );

      // Different type does NOT trigger aggregation
      expect(
        TransactionAlertRules.shouldAggregate(
          recentItems: fiveRecent,
          type: 'money_received',
          now: now,
        ),
        isFalse,
      );
    });
  });

  group('Module 7 Phase 3 — TransactionAlertReceiptSheet UI', () {
    testWidgets('displays payment confirmation merchant, type, masked account, and reference', (
      tester,
    ) async {
      final paymentItem = NotificationItem(
        id: 'pay-1',
        type: 'payment_confirmed',
        category: NotificationCategory.transaction,
        titleKey: 'notif.payment_confirmed.title',
        bodyKey: 'notif.payment_confirmed.body',
        params: const {
          'amount_formatted': r'$12.50',
          'merchant': 'Brown Coffee',
          'payment_kind': 'qr',
          'account_last4': '5678',
          'reference': 'KHQR-20261118-01',
        },
        relatedEntityType: 'transaction',
        relatedEntityId: 'tx-100',
        timestamp: DateTime(2026, 11, 18, 14, 30),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: TransactionAlertReceiptSheet(
              item: paymentItem,
              localeCode: 'en',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Payment Confirmed'), findsOneWidget);
      expect(find.text(r'$12.50'), findsOneWidget);
      expect(find.text('Brown Coffee'), findsOneWidget);
      expect(find.text('KHQR Payment'), findsOneWidget);
      expect(find.text('•••• 5678'), findsOneWidget);
      expect(find.text('KHQR-20261118-01'), findsOneWidget);
      expect(find.text('View History'), findsOneWidget);
    });
  });
}

