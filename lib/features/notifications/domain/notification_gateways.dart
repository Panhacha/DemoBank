/// Abstract SMS delivery gateway contract.
///
/// Production banking apps plug in an SMS provider (Twilio, Plasgate, etc.)
/// on the server. In this demo/learning app, only [MockSmsGateway] is provided.
abstract interface class SmsGateway {
  bool get isMock;

  Future<GatewayDispatchResult> sendSms({
    required String maskedRecipient,
    required String safeBody,
  });
}

/// Abstract Email delivery gateway contract.
///
/// Production banking apps plug in an Email provider (Resend, SendGrid, SES)
/// on the server. In this demo/learning app, only [MockEmailGateway] is provided.
abstract interface class EmailGateway {
  bool get isMock;

  Future<GatewayDispatchResult> sendEmail({
    required String maskedRecipient,
    required String subject,
    required String safeBody,
  });
}

class GatewayDispatchResult {
  const GatewayDispatchResult({
    required this.channel,
    required this.delivered,
    required this.isMock,
    required this.timestamp,
  });

  final String channel;
  final bool delivered;
  final bool isMock;
  final DateTime timestamp;
}

/// MOCK SMS gateway: never sends real SMS messages; records only safe in-memory
/// dispatch metadata (server-side mock logs go to `public.mock_gateway_logs`).
class MockSmsGateway implements SmsGateway {
  @override
  bool get isMock => true;

  final List<GatewayDispatchResult> _history = [];
  List<GatewayDispatchResult> get history => List.unmodifiable(_history);

  @override
  Future<GatewayDispatchResult> sendSms({
    required String maskedRecipient,
    required String safeBody,
  }) async {
    final result = GatewayDispatchResult(
      channel: 'sms',
      delivered: true,
      isMock: true,
      timestamp: DateTime.now(),
    );
    _history.add(result);
    return result;
  }
}

/// MOCK Email gateway: never sends real emails; records only safe in-memory
/// dispatch metadata (server-side mock logs go to `public.mock_gateway_logs`).
class MockEmailGateway implements EmailGateway {
  @override
  bool get isMock => true;

  final List<GatewayDispatchResult> _history = [];
  List<GatewayDispatchResult> get history => List.unmodifiable(_history);

  @override
  Future<GatewayDispatchResult> sendEmail({
    required String maskedRecipient,
    required String subject,
    required String safeBody,
  }) async {
    final result = GatewayDispatchResult(
      channel: 'email',
      delivered: true,
      isMock: true,
      timestamp: DateTime.now(),
    );
    _history.add(result);
    return result;
  }
}

