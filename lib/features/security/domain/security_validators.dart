/// Password strength rating for onboarding & password change UI.
enum PasswordStrengthLevel {
  weak,
  fair,
  good,
  strong,
}

class PasswordValidationResult {
  const PasswordValidationResult({
    required this.isValid,
    required this.level,
    required this.score,
    this.errorKey,
  });

  final bool isValid;
  final PasswordStrengthLevel level;

  /// Score from 0 to 4.
  final int score;
  final String? errorKey;

  String localizedFeedback({required bool isKm}) {
    if (errorKey == 'too_short') {
      return isKm
          ? 'ពាក្យសម្ងាត់ត្រូវមានយ៉ាងតិច 8 តួអក្សរ'
          : 'Password must be at least 8 characters';
    }
    if (errorKey == 'breached_common') {
      return isKm
          ? 'ពាក្យសម្ងាត់នេះពេញនិយមពេក និងមិនមានសុវត្ថិភាពទេ។ សូមជ្រើសរើសពាក្យសម្ងាត់ផ្សេង។'
          : 'This password is too common and found in breach lists. Choose another.';
    }
    return switch (level) {
      PasswordStrengthLevel.weak => isKm ? 'ខ្សោយ' : 'Weak',
      PasswordStrengthLevel.fair => isKm ? 'មធ្យម' : 'Fair',
      PasswordStrengthLevel.good => isKm ? 'ល្អ' : 'Good',
      PasswordStrengthLevel.strong => isKm ? 'រឹងមាំខ្លាំង' : 'Strong',
    };
  }
}

/// Evaluates password strength with min-8 length & breach-style common blacklist.
abstract final class PasswordStrengthEvaluator {
  static const Set<String> _commonBreachedPasswords = {
    '12345678',
    '123456789',
    '1234567890',
    'password',
    'password1',
    'password123',
    'qwerty123',
    'qwertyui',
    'iloveyou',
    'admin123',
    'admin1234',
    'welcome1',
    'welcome123',
    'cambodia',
    'cambodia1',
    'cambodia123',
    'phnompenh',
    'demobank',
    'demobank123',
    'abc12345',
    '00000000',
    '11111111',
    '87654321',
    'letmein1',
    'passw0rd',
    'p@ssword',
    'p@ssw0rd',
    'football',
    '12341234',
  };

  static PasswordValidationResult evaluate(String password) {
    final trimmed = password;
    if (trimmed.length < 8) {
      return const PasswordValidationResult(
        isValid: false,
        level: PasswordStrengthLevel.weak,
        score: 0,
        errorKey: 'too_short',
      );
    }

    final lower = trimmed.toLowerCase();
    if (_commonBreachedPasswords.contains(lower)) {
      return const PasswordValidationResult(
        isValid: false,
        level: PasswordStrengthLevel.weak,
        score: 0,
        errorKey: 'breached_common',
      );
    }

    var score = 1;
    final hasLower = RegExp(r'[a-z]').hasMatch(trimmed);
    final hasUpper = RegExp(r'[A-Z]').hasMatch(trimmed);
    final hasDigit = RegExp(r'[0-9]').hasMatch(trimmed);
    final hasSymbol = RegExp(r'[^A-Za-z0-9]').hasMatch(trimmed);

    if (hasLower && hasUpper) score++;
    if (hasDigit) score++;
    if (hasSymbol || trimmed.length >= 12) score++;

    final level = switch (score) {
      <= 1 => PasswordStrengthLevel.weak,
      2 => PasswordStrengthLevel.fair,
      3 => PasswordStrengthLevel.good,
      _ => PasswordStrengthLevel.strong,
    };

    return PasswordValidationResult(
      isValid: true,
      level: level,
      score: score.clamp(1, 4),
    );
  }
}

/// Client-side UX mirror of server-side SQL `public._is_weak_pin(p_pin)`.
///
/// NOTE: Server ALWAYS enforces this inside `set_pin` / `change_pin` RPCs.
abstract final class PinPolicyValidator {
  static const String _asc = '0123456789012345';
  static const String _desc = '9876543210987654';
  static const Set<String> _commonTrivial = {
    '112233',
    '223344',
    '334455',
    '445566',
    '556677',
    '667788',
    '778899',
    '111222',
    '000111',
    '123321',
    '102030',
    '202020',
    '123400',
    '001234',
  };

  /// Returns `true` if [pin] is weak/trivial and must be rejected.
  static bool isWeakPin(String pin) {
    if (!RegExp(r'^[0-9]{6}$').hasMatch(pin)) return true;

    // All identical digits (000000..999999)
    if (RegExp(r'^([0-9])\1{5}$').hasMatch(pin)) return true;

    // 4+ consecutive identical digits (000012, 999911)
    if (RegExp(r'([0-9])\1{3}').hasMatch(pin)) return true;

    // Repeating 2-digit or 3-digit patterns (121212, 123123)
    if (RegExp(r'^([0-9]{2})\1\1$').hasMatch(pin) ||
        RegExp(r'^([0-9]{3})\1$').hasMatch(pin)) {
      return true;
    }

    if (_commonTrivial.contains(pin)) return true;

    // Ascending or descending sequential (012345, 123456, 654321, 987654)
    if (_asc.contains(pin) || _desc.contains(pin)) return true;

    // Starts/ends with 0000 / 1234 / 4321
    final first4Str = pin.substring(0, 4);
    final last4Str = pin.substring(2, 6);
    if (first4Str == '0000' ||
        first4Str == '1234' ||
        first4Str == '4321' ||
        last4Str == '0000' ||
        last4Str == '1234' ||
        last4Str == '4321') {
      return true;
    }

    // Birth-year patterns (1950..2029)
    final first4 = int.tryParse(first4Str) ?? 0;
    final last4 = int.tryParse(last4Str) ?? 0;
    if ((first4 >= 1950 && first4 <= 2029) ||
        (last4 >= 1950 && last4 <= 2029)) {
      return true;
    }

    return false;
  }

  static String? validateMessage(String pin, {required bool isKm}) {
    if (!RegExp(r'^[0-9]{6}$').hasMatch(pin)) {
      return isKm
          ? 'លេខ PIN ត្រូវតែជាលេខ 6 ខ្ទង់'
          : 'PIN must be exactly 6 digits';
    }
    if (isWeakPin(pin)) {
      return isKm
          ? 'លេខ PIN ងាយទាយពេក។ សូមជៀសវាងលេខដដែលៗ លេខរៀង (123456) ឬឆ្នាំកំណើត។'
          : 'PIN is too easy to guess. Avoid repeated digits, sequences (123456), or birth years.';
    }
    return null;
  }
}

/// Formats server-side lockout remaining duration cleanly in Khmer & English.
abstract final class LockoutFormatter {
  static String formatRemaining(int remainingSeconds, {required bool isKm}) {
    final safe = remainingSeconds < 0 ? 0 : remainingSeconds;
    final mins = safe ~/ 60;
    final secs = safe % 60;
    if (mins > 0) {
      return isKm
          ? '$mins នាទី ${secs > 0 ? '$secs វិនាទី' : ''}'.trim()
          : '$mins min${mins == 1 ? '' : 's'}${secs > 0 ? ' ${secs}s' : ''}';
    }
    return isKm ? '$safe វិនាទី' : '$safe seconds';
  }
}

