import 'dart:convert';

/// Parsed Web Portal QR login payload.
///
/// Primary format emitted by the web portal: `demobank://qr-login?token=<token>`.
class QrLoginPayload {
  const QrLoginPayload({
    required this.token,
    required this.rawPayload,
  });

  final String token;
  final String rawPayload;

  String get maskedToken {
    if (token.length <= 10) return token;
    return '${token.substring(0, 6)}...${token.substring(token.length - 4)}';
  }

  /// Attempts to parse [raw] as a Demo Bank Web Portal QR login payload.
  /// Returns `null` if [raw] is not a web portal login QR (e.g. an EMVCo KHQR).
  static QrLoginPayload? tryParse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('demobank://qr-login')) {
      final uri = Uri.tryParse(trimmed);
      final token = uri?.queryParameters['token']?.trim() ?? '';
      if (token.isNotEmpty) {
        return QrLoginPayload(token: token, rawPayload: trimmed);
      }
      return null;
    }

    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map && decoded['type'] == 'demobank_qr_login') {
          final token = (decoded['token'] as String?)?.trim() ?? '';
          if (token.isNotEmpty) {
            return QrLoginPayload(token: token, rawPayload: trimmed);
          }
        }
      } on FormatException {
        return null;
      }
    }

    return null;
  }
}

