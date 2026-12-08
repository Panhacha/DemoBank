import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Standard RFC 6238 / RFC 4226 TOTP implementation (HMAC-SHA1, 6 digits, 30s period).
///
/// Mirrors server-side Postgres `_totp_code_for_counter` & `_verify_totp_window`.
/// Used for unit testing, offline diagnostic verification, and standard compliance.
abstract final class TotpRfc6238 {
  static const String _alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  static const int defaultPeriodSeconds = 30;
  static const int defaultDigits = 6;

  /// Encodes raw secret bytes into RFC 4648 Base32 (without padding).
  static String base32Encode(Uint8List bytes) {
    final out = StringBuffer();
    var buffer = 0;
    var bits = 0;
    for (final b in bytes) {
      buffer = (buffer << 8) | (b & 0xff);
      bits += 8;
      while (bits >= 5) {
        bits -= 5;
        out.write(_alphabet[(buffer >> bits) & 31]);
      }
    }
    if (bits > 0) {
      out.write(_alphabet[(buffer << (5 - bits)) & 31]);
    }
    return out.toString();
  }

  /// Decodes RFC 4648 Base32 (case-insensitive, ignores spaces/hyphens/padding).
  static Uint8List base32Decode(String input) {
    final cleaned = input
        .toUpperCase()
        .replaceAll(RegExp(r'[\s\-=]'), '');
    final out = <int>[];
    var buffer = 0;
    var bits = 0;
    for (var i = 0; i < cleaned.length; i++) {
      final idx = _alphabet.indexOf(cleaned[i]);
      if (idx < 0) {
        throw FormatException('Invalid Base32 character: ${cleaned[i]}');
      }
      buffer = (buffer << 5) | idx;
      bits += 5;
      if (bits >= 8) {
        bits -= 8;
        out.add((buffer >> bits) & 0xff);
      }
    }
    return Uint8List.fromList(out);
  }

  /// Generates a 6-digit RFC 6238 TOTP code for [base32Secret] at [timestamp].
  static String generateCode({
    required String base32Secret,
    required DateTime timestamp,
    int periodSeconds = defaultPeriodSeconds,
    int digits = defaultDigits,
  }) {
    final secretBytes = base32Decode(base32Secret);
    final counter = (timestamp.toUtc().millisecondsSinceEpoch ~/ 1000) ~/
        periodSeconds;
    return generateCodeForCounter(
      secretBytes: secretBytes,
      counter: counter,
      digits: digits,
    );
  }

  /// Generates HOTP/TOTP code for an explicit integer counter.
  static String generateCodeForCounter({
    required Uint8List secretBytes,
    required int counter,
    int digits = defaultDigits,
  }) {
    final counterBytes = Uint8List(8);
    var value = counter;
    for (var i = 7; i >= 0; i--) {
      counterBytes[i] = value & 0xff;
      value >>= 8;
    }

    final digest = Hmac(sha1, secretBytes).convert(counterBytes).bytes;
    final offset = digest[digest.length - 1] & 0x0f;
    final binary = ((digest[offset] & 0x7f) << 24) |
        ((digest[offset + 1] & 0xff) << 16) |
        ((digest[offset + 2] & 0xff) << 8) |
        (digest[offset + 3] & 0xff);

    var mod = 1;
    for (var i = 0; i < digits; i++) {
      mod *= 10;
    }
    return (binary % mod).toString().padLeft(digits, '0');
  }

  /// Verifies [code] allowing +/- [windowSteps] (default +/-1 = +/-30s skew).
  static bool verifyCode({
    required String base32Secret,
    required String code,
    required DateTime timestamp,
    int windowSteps = 1,
    int periodSeconds = defaultPeriodSeconds,
  }) {
    final cleanCode = code.replaceAll(RegExp(r'\D'), '');
    if (cleanCode.length != defaultDigits) return false;
    final secretBytes = base32Decode(base32Secret);
    final currentStep =
        (timestamp.toUtc().millisecondsSinceEpoch ~/ 1000) ~/ periodSeconds;

    for (var delta = -windowSteps; delta <= windowSteps; delta++) {
      final expected = generateCodeForCounter(
        secretBytes: secretBytes,
        counter: currentStep + delta,
      );
      if (_constantTimeEquals(expected, cleanCode)) return true;
    }
    return false;
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}

