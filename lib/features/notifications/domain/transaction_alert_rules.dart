import 'package:demo_bank_app/features/notifications/domain/notification_item.dart';

/// Pure, unit-testable transaction alert rules mirroring SQL Migration 00020.
abstract final class TransactionAlertRules {
  static const int aggregationThreshold = 5;
  static const Duration aggregationWindow = Duration(minutes: 1);

  /// Formats integer minor units (1/100th) using pure integer math (no floats).
  static String formatMinorAmount(BigInt amountMinor, String currency) {
    final absVal = amountMinor.abs();
    final major = absVal ~/ BigInt.from(100);
    final cents = (absVal % BigInt.from(100)).toInt();
    final formattedMajor = _withCommas(major.toString());
    final curr = currency.toUpperCase().trim();

    if (curr == 'KHR') {
      if (cents == 0) return '$formattedMajor KHR';
      return '$formattedMajor.${cents.toString().padLeft(2, '0')} KHR';
    }
    return '\$$formattedMajor.${cents.toString().padLeft(2, '0')}';
  }

  /// Never leaks full account or card numbers; masks raw 8+ digit strings.
  static String maskPartyName(String? name, {String? account}) {
    final cleanName = (name ?? '').trim();
    if (cleanName.isNotEmpty) {
      if (RegExp(r'^\d{8,}$').hasMatch(cleanName)) {
        return 'Account ending ${cleanName.substring(cleanName.length - 4)}';
      }
      return cleanName.length > 64 ? cleanName.substring(0, 64) : cleanName;
    }
    final digits = (account ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 4) {
      return 'Account ending ${digits.substring(digits.length - 4)}';
    }
    return 'Another account';
  }

  /// Localizes server decline/failure reason codes into Khmer or English.
  static String localizeFailureReason(String? rawReason, {required bool isKm}) {
    final norm = (rawReason ?? '').toLowerCase().trim();
    if (norm.contains('insufficient')) {
      return isKm ? 'សមតុល្យមិនគ្រប់គ្រាន់' : 'Insufficient funds';
    }
    if (norm.contains('card_frozen') || norm.contains('frozen')) {
      return isKm ? 'ប័ណ្ណ ឬគណនីត្រូវបានបង្កក' : 'Card or account frozen';
    }
    if (norm.contains('limit')) {
      return isKm ? 'លើសដែនកំណត់ប្រតិបត្តិការ' : 'Transaction limit exceeded';
    }
    if (norm.contains('international')) {
      return isKm
          ? 'ការទូទាត់អន្តរជាតិត្រូវបានបិទ'
          : 'International payments disabled';
    }
    if (norm.contains('pin')) {
      return isKm ? 'លេខ PIN មិនត្រឹមត្រូវ' : 'Invalid PIN';
    }
    if (norm.isEmpty || norm == 'declined') {
      return isKm ? 'ត្រូវបានបដិសេធ' : 'Declined';
    }
    return rawReason!.trim();
  }

  /// Localizes payment channel kind (`qr`, `bill`, `top_up`, `card_or_merchant`).
  static String localizePaymentKind(String? kind, {required bool isKm}) {
    switch ((kind ?? '').toLowerCase().trim()) {
      case 'qr':
        return isKm ? 'ទូទាត់តាម KHQR' : 'KHQR Payment';
      case 'bill':
        return isKm ? 'បង់វិក្កយបត្រ' : 'Bill Payment';
      case 'top_up':
        return isKm ? 'បញ្ចូលលុយទូរស័ព្ទ' : 'Mobile Top-Up';
      case 'card_or_merchant':
        return isKm ? 'ការទូទាត់តាមប័ណ្ណ' : 'Card Payment';
      default:
        return isKm ? 'ការទូទាត់ប្រាក់' : 'Payment';
    }
  }

  /// Evaluates the >5-in-1-minute anti-spam aggregation rule.
  ///
  /// Returns `true` when there are already at least 5 notifications of [type]
  /// within the last 1 minute before [now], meaning the next alert should be
  /// collapsed into a single `transaction_summary` alert.
  static bool shouldAggregate({
    required List<NotificationItem> recentItems,
    required String type,
    required DateTime now,
  }) {
    final cutoff = now.subtract(aggregationWindow);
    final matchingCount = recentItems
        .where((n) => n.type == type && !n.createdAt.isBefore(cutoff))
        .length;
    return matchingCount >= aggregationThreshold;
  }

  static String _withCommas(String digits) {
    final buf = StringBuffer();
    final len = digits.length;
    for (var i = 0; i < len; i++) {
      if (i > 0 && (len - i) % 3 == 0) buf.write(',');
      buf.write(digits[i]);
    }
    return buf.toString();
  }
}

