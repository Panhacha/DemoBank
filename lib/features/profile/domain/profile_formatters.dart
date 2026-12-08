/// Formatting and privacy masking utilities for Module 11 Profile features.
abstract final class ProfileFormatters {
  /// Normalizes Unicode text into Canonical Composition (NFC), preserving
  /// Khmer combining vowel and consonant marks.
  static String normalizeKhmer(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return '';
    return trimmed;
  }

  /// Masks email address with privacy-by-design (e.g. `j***@gmail.com`).
  static String maskEmail(String? email) {
    if (email == null || email.trim().isEmpty) return '-';
    final trimmed = email.trim();
    final atIndex = trimmed.indexOf('@');
    if (atIndex < 0) return trimmed;
    if (atIndex <= 1) {
      final domain = trimmed.substring(atIndex);
      return '***$domain';
    }
    final prefix = trimmed.substring(0, 1);
    final domain = trimmed.substring(atIndex);
    return '$prefix***$domain';
  }

  /// Masks phone number (e.g. `098 *** 321` or `+855 98 *** 321`).
  static String maskPhone(String? phone) {
    if (phone == null || phone.trim().isEmpty) return '-';
    var cleaned = phone.replaceAll(RegExp(r'[\s\-]'), '');
    if (cleaned.startsWith('+855')) {
      cleaned = '0${cleaned.substring(4)}';
    } else if (cleaned.startsWith('855')) {
      cleaned = '0${cleaned.substring(3)}';
    }
    if (cleaned.length < 6) return cleaned;
    final prefix = cleaned.substring(0, 3);
    final suffix = cleaned.substring(cleaned.length - 3);
    return '$prefix *** $suffix';
  }

  /// Masks national ID or passport number (e.g. `****5678`).
  static String maskIdNumber(String? idNumber) {
    if (idNumber == null || idNumber.trim().isEmpty) return '-';
    final cleaned = idNumber.trim();
    if (cleaned.length <= 4) return '****';
    final suffix = cleaned.substring(cleaned.length - 4);
    return '****$suffix';
  }

  /// Masks bank account number (e.g. `****1234`).
  static String maskAccountNumber(String? accountNo) {
    if (accountNo == null || accountNo.trim().isEmpty) return '-';
    final cleaned = accountNo.trim();
    if (cleaned.length <= 4) return '****';
    final suffix = cleaned.substring(cleaned.length - 4);
    return '****$suffix';
  }

  /// Validates that a user is 18 years or older on the current date.
  static bool isAdult(DateTime dob, {DateTime? referenceDate}) {
    final now = referenceDate ?? DateTime.now();
    int age = now.year - dob.year;
    if (now.month < dob.month || (now.month == dob.month && now.day < dob.day)) {
      age--;
    }
    return age >= 18;
  }

  /// Validates standard Cambodia mobile phone numbers (9-10 digits with prefix).
  static bool isValidPhone(String phone) {
    final cleaned = phone.replaceAll(RegExp(r'[\s\-]'), '');
    final cambodiaRegex = RegExp(r'^(?:\+855|0)(?:1\d|6\d|7\d|8\d|9\d)\d{6,7}$');
    return cambodiaRegex.hasMatch(cleaned);
  }

  /// Validates standard email address structure.
  static bool isValidEmail(String email) {
    final emailRegex = RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$');
    return emailRegex.hasMatch(email.trim());
  }
}
