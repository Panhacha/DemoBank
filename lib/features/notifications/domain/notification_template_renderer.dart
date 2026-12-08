import 'package:demo_bank_app/features/notifications/domain/transaction_alert_rules.dart';

/// Localized Khmer / English template renderer & privacy checker for Module 7.
///
/// Server stores template keys (`title_key`, `body_key`) + safe `params` JSONB
/// so every notification renders dynamically in the user's active device language.
abstract final class NotificationTemplateRenderer {
  static final RegExp _cardPanRegex = RegExp(r'\b(?:\d[ -]?){13,19}\b');
  static final RegExp _pinOtpRegex = RegExp(
    r'\b(?:pin|otp|cvv|passcode)\s*[:=]\s*\d{3,8}\b',
    caseSensitive: false,
  );

  /// Renders a localized notification title for [localeCode] ('km' or 'en').
  static String renderTitle({
    required String titleKey,
    Map<String, dynamic> params = const {},
    required String localeCode,
    String fallback = '',
  }) {
    final isKm = localeCode.toLowerCase().startsWith('km');
    final key = titleKey.trim();
    if (key.isEmpty) {
      return fallback.isNotEmpty
          ? fallback
          : (isKm ? 'ការជូនដំណឹងធនាគារសាកល្បង' : 'Demo Bank Alert');
    }

    switch (key) {
      case 'notif.money_received.title':
        return isKm ? 'ទទួលបានប្រាក់' : 'Money Received';
      case 'notif.money_sent.title':
        return isKm ? 'ផ្ទេរប្រាក់ជោគជ័យ' : 'Money Sent';
      case 'notif.payment_confirmed.title':
        return isKm ? 'ទូទាត់ប្រាក់ជោគជ័យ' : 'Payment Confirmed';
      case 'notif.payment_failed.title':
        return isKm ? 'ការទូទាត់មិនជោគជ័យ' : 'Payment Failed';
      case 'notif.scheduled_transfer_success.title':
        return isKm
            ? 'ផ្ទេរប្រាក់តាមកាលវិភាគជោគជ័យ'
            : 'Scheduled Transfer Completed';
      case 'notif.scheduled_transfer_failed.title':
        return isKm
            ? 'ផ្ទេរប្រាក់តាមកាលវិភាគមិនជោគជ័យ'
            : 'Scheduled Transfer Failed';
      case 'notif.low_balance.title':
        return isKm ? 'ការជូនដំណឹងសមតុល្យទាប' : 'Low Balance Alert';
      case 'notif.large_transaction.title':
        return isKm ? 'ប្រតិបត្តិការទឹកប្រាក់ធំ' : 'Large Transaction Alert';
      case 'notif.bill_reminder.title':
        return isKm ? 'រំលឹកថ្ងៃផុតកំណត់បង់វិក្កយបត្រ' : 'Bill Due Reminder';
      case 'notif.bill_overdue.title':
        return isKm ? 'វិក្កយបត្រហួសកាលកំណត់' : 'Overdue Bill Reminder';
      case 'notif.savings_opened.title':
        return isKm ? 'បើកគណនីសន្សំជោគជ័យ' : 'Savings Account Opened';
      case 'notif.savings_interest.title':
        return isKm ? 'ទទួលបានការប្រាក់សន្សំ' : 'Savings Interest Credited';
      case 'notif.goal_completed.title':
        return isKm
            ? 'អបអរសាទរ! សម្រេចគោលដៅសន្សំ 100%'
            : 'Savings Goal Completed!';
      case 'notif.auto_save_success.title':
        return isKm ? 'សន្សំស្វ័យប្រវត្តិជោគជ័យ' : 'Auto Save Completed';
      case 'notif.auto_save_skipped.title':
        return isKm ? 'សន្សំស្វ័យប្រវត្តិត្រូវបានរំលង' : 'Auto Save Skipped';
      case 'notif.budget_warning.title':
        return isKm ? 'ព្រមានជិតដល់កម្រិតថវិកា' : 'Budget Warning';
      case 'notif.budget_exceeded.title':
        return isKm ? 'ចំណាយលើសថវិកាប្រចាំខែ' : 'Budget Exceeded';
      case 'notif.suspicious_activity.title':
        return isKm ? 'ការព្រមានសុវត្ថិភាព' : 'Security Alert';
      case 'notif.new_device_login.title':
        return isKm ? 'ការចូលពីឧបករណ៍ថ្មី' : 'New Device Login';
      case 'notif.pin_changed.title':
        return isKm ? 'លេខ PIN ត្រូវបានប្តូរ' : 'Security PIN Changed';
      case 'notif.card_frozen.title':
        return isKm ? 'ប័ណ្ណត្រូវបានបង្កក' : 'Card Frozen';
      case 'notif.transaction_summary.title':
        return isKm ? 'សង្ខេបប្រតិបត្តិការថ្មីៗ' : 'Recent Activity Summary';
      case 'notif.welcome.title':
        return isKm ? 'សូមស្វាគមន៍មកកាន់ធនាគារសាកល្បង' : 'Welcome to Demo Bank';
      case 'notif.test.title':
        return isKm ? 'ការជូនដំណឹងសាកល្បង' : 'Test Notification';
      default:
        return fallback.isNotEmpty ? fallback : key;
    }
  }

  /// Renders a localized notification body for [localeCode] ('km' or 'en').
  ///
  /// When [maskAmount] is `true` (e.g. lock-screen push preview with privacy ON),
  /// exact amounts are intentionally omitted.
  static String renderBody({
    required String bodyKey,
    Map<String, dynamic> params = const {},
    required String localeCode,
    String fallback = '',
    bool maskAmount = false,
  }) {
    final isKm = localeCode.toLowerCase().startsWith('km');
    final key = bodyKey.trim();
    if (key.isEmpty) {
      return fallback.isNotEmpty
          ? fallback
          : (isKm
              ? 'បើកកម្មវិធីដើម្បីមើលព័ត៌មានលម្អិត។'
              : 'Open Demo Bank to view details.');
    }

    final amount =
        maskAmount ? '' : (params['amount_formatted']?.toString().trim() ?? '');
    final counterparty = (params['counterparty'] ??
            params['merchant'] ??
            params['biller_name'] ??
            params['sender_masked'] ??
            (isKm ? 'គណនីផ្សេងទៀត' : 'another account'))
        .toString();
    final last4 = (params['account_last4'] ??
            params['card_last4'] ??
            '****')
        .toString();
    final goalName = (params['goal_name'] ?? (isKm ? 'គោលដៅសន្សំ' : 'Savings Goal')).toString();
    final reason = TransactionAlertRules.localizeFailureReason(
      params['reason']?.toString(),
      isKm: isKm,
    );
    final daysLeft = params['days_before']?.toString() ?? '0';
    final categoryName = (isKm
            ? (params['category_name_km'] ?? params['category_name_en'])
            : (params['category_name_en'] ?? params['category_name_km']))
        ?.toString() ??
        (isKm ? 'ថវិកាសរុប' : 'Overall Budget');
    final count = params['count']?.toString() ?? '5+';

    switch (key) {
      case 'notif.money_received.body':
        if (amount.isNotEmpty) {
          return isKm
              ? 'អ្នកទទួលបាន $amount ពី $counterparty ចូលគណនីបញ្ចប់ដោយ $last4។'
              : 'You received $amount from $counterparty into account ending $last4.';
        }
        return isKm
            ? 'អ្នកទទួលបានប្រាក់ចូលគណនីបញ្ចប់ដោយ $last4។ បើកកម្មវិធីដើម្បីមើល។'
            : 'You received funds into account ending $last4. Open app to view.';

      case 'notif.money_sent.body':
        if (amount.isNotEmpty) {
          return isKm
              ? 'អ្នកបានផ្ទេរប្រាក់ $amount ទៅកាន់ $counterparty ជោគជ័យ។'
              : 'You sent $amount to $counterparty.';
        }
        return isKm
            ? 'អ្នកបានផ្ទេរប្រាក់ទៅកាន់ $counterparty។ បើកកម្មវិធីដើម្បីមើល។'
            : 'You sent a transfer to $counterparty. Open app to view.';

      case 'notif.payment_confirmed.body':
        if (amount.isNotEmpty) {
          return isKm
              ? 'ការទូទាត់ $amount ទៅកាន់ $counterparty ជោគជ័យ។ ចុចដើម្បីមើលបង្កាន់ដៃ។'
              : 'Payment of $amount to $counterparty confirmed. Tap for receipt.';
        }
        return isKm
            ? 'ការទូទាត់ទៅកាន់ $counterparty ជោគជ័យ។ ចុចដើម្បីមើលបង្កាន់ដៃ។'
            : 'Payment to $counterparty confirmed. Tap to view receipt.';

      case 'notif.payment_failed.body':
        return isKm
            ? 'ការទូទាត់ទៅកាន់ $counterparty មិនជោគជ័យ ($reason)។'
            : 'Payment to $counterparty failed ($reason).';

      case 'notif.scheduled_transfer_success.body':
        if (amount.isNotEmpty) {
          return isKm
              ? 'ការផ្ទេរប្រាក់តាមកាលវិភាគ $amount ទៅកាន់ $counterparty បានបញ្ចប់។'
              : 'Scheduled transfer of $amount to $counterparty completed.';
        }
        return isKm
            ? 'ការផ្ទេរប្រាក់តាមកាលវិភាគទៅកាន់ $counterparty បានបញ្ចប់។'
            : 'Scheduled transfer to $counterparty completed.';

      case 'notif.scheduled_transfer_failed.body':
        return isKm
            ? 'ការផ្ទេរប្រាក់តាមកាលវិភាគទៅកាន់ $counterparty មិនជោគជ័យ ($reason)។'
            : 'Scheduled transfer to $counterparty failed ($reason).';

      case 'notif.low_balance.body':
        return isKm
            ? 'គណនីបញ្ចប់ដោយ $last4 មានសមតុល្យទាបជាងកម្រិតដែលអ្នកបានកំណត់។ ចុចដើម្បីបញ្ចូលប្រាក់។'
            : 'Account ending $last4 dropped below your threshold. Tap to top up.';

      case 'notif.large_transaction.body':
        if (amount.isNotEmpty) {
          return isKm
              ? 'មានប្រតិបត្តិការធំ $amount លើគណនីបញ្ចប់ដោយ $last4។'
              : 'A large transaction of $amount occurred on account ending $last4.';
        }
        return isKm
            ? 'មានប្រតិបត្តិការទឹកប្រាក់ធំលើគណនីបញ្ចប់ដោយ $last4។'
            : 'A large transaction occurred on account ending $last4.';

      case 'notif.bill_reminder.body':
        return isKm
            ? 'វិក្កយបត្រ $counterparty នឹងដល់កំណត់ក្នុងរយៈពេល $daysLeft ថ្ងៃ។ ចុចដើម្បីបង់ឥឡូវ។'
            : 'Bill $counterparty is due in $daysLeft day(s). Tap to pay now.';

      case 'notif.bill_overdue.body':
        return isKm
            ? 'វិក្កយបត្រ $counterparty ហួសកាលកំណត់ហើយ។ ចុចដើម្បីបង់ឥឡូវ។'
            : 'Your bill $counterparty is overdue. Tap to pay now.';

      case 'notif.goal_completed.body':
        return isKm
            ? 'គោលដៅសន្សំ "$goalName" របស់អ្នកបានឈានដល់ 100% ហើយ!'
            : 'Your savings goal "$goalName" has reached 100%!';

      case 'notif.savings_interest.body':
        if (amount.isNotEmpty) {
          return isKm
              ? 'អ្នកទទួលបានការប្រាក់សន្សំ $amount ក្នុងគណនីបញ្ចប់ដោយ $last4។'
              : 'You earned $amount in savings interest on account ending $last4.';
        }
        return isKm
            ? 'ការប្រាក់សន្សំត្រូវបានបញ្ចូលក្នុងគណនីបញ្ចប់ដោយ $last4។'
            : 'Savings interest was credited to account ending $last4.';

      case 'notif.auto_save_success.body':
        if (amount.isNotEmpty) {
          return isKm
              ? 'បានសន្សំស្វ័យប្រវត្តិ $amount ចូលគោលដៅ "$goalName"។'
              : 'Auto-saved $amount into "$goalName".';
        }
        return isKm
            ? 'បានសន្សំស្វ័យប្រវត្តិចូលគោលដៅ "$goalName" ជោគជ័យ។'
            : 'Auto-save into "$goalName" succeeded.';

      case 'notif.auto_save_skipped.body':
        return isKm
            ? 'ការសន្សំស្វ័យប្រវត្តិសម្រាប់ "$goalName" ត្រូវបានរំលង ($reason)។'
            : 'Auto-save for "$goalName" was skipped ($reason).';

      case 'notif.budget_warning.body':
        return isKm
            ? 'ចំណាយលើ "$categoryName" ជិតដល់កម្រិតថវិកាប្រចាំខែហើយ។'
            : 'Spending in "$categoryName" is approaching your monthly budget limit.';

      case 'notif.budget_exceeded.body':
        return isKm
            ? 'ចំណាយលើ "$categoryName" បានលើសថវិកាប្រចាំខែហើយ។'
            : 'Spending in "$categoryName" has exceeded your monthly budget limit.';

      case 'notif.suspicious_activity.body':
        return isKm
            ? 'រកឃើញសកម្មភាពគួរឲ្យសង្ស័យលើគណនីរបស់អ្នក។ សូមពិនិត្យភ្លាមៗ។'
            : 'Unusual activity detected on your account. Please review immediately.';

      case 'notif.new_device_login.body':
        return isKm
            ? 'មានការចូលគណនីពីឧបករណ៍ថ្មី។ ចុចភ្លាមៗប្រសិនបើមិនមែនជាអ្នក។'
            : 'A new device signed in to your account. Tap immediately if this was not you.';

      case 'notif.pin_changed.body':
        return isKm
            ? 'លេខ PIN សុវត្ថិភាពរបស់អ្នកត្រូវបានផ្លាស់ប្តូរ។'
            : 'Your security PIN was recently changed.';

      case 'notif.card_frozen.body':
        return isKm
            ? 'ប័ណ្ណបញ្ចប់ដោយ $last4 ត្រូវបានបង្កកដើម្បីសុវត្ថិភាព។'
            : 'Card ending $last4 has been frozen for your protection.';

      case 'notif.transaction_summary.body':
        return isKm
            ? 'មានប្រតិបត្តិការថ្មីចំនួន $count ក្នុងរយៈពេល 1 នាទីចុងក្រោយ។ ចុចដើម្បីមើល។'
            : 'You had $count recent transactions in the last minute. Tap to view.';

      case 'notif.welcome.body':
        return isKm
            ? 'គណនីសាកល្បង និងប្រព័ន្ធជូនដំណឹងរបស់អ្នកដំណើរការរួចរាល់ហើយ។'
            : 'Your demo banking accounts and notifications are active and ready.';

      case 'notif.test.body':
        return isKm
            ? 'ការជូនដំណឹងដំណើរការល្អប្រសើរលើឧបករណ៍នេះ។'
            : 'Notifications are working properly on this device.';

      default:
        return fallback.isNotEmpty ? fallback : key;
    }
  }

  /// Automated safety check ensuring push payloads NEVER leak card PANs,
  /// full account numbers, PINs, or OTPs.
  static bool containsSensitiveData(String text) {
    if (text.isEmpty) return false;
    if (_cardPanRegex.hasMatch(text)) return true;
    if (_pinOtpRegex.hasMatch(text)) return true;
    return false;
  }
}

