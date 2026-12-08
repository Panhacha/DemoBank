import 'dart:math';

/// Abstract SWIFT / Cross-border wire gateway interface.
/// In production, connects via SWIFT Alliance Gateway or ISO 20022 API.
abstract class SwiftGateway {
  Future<SwiftDispatchResult> dispatchTransfer({
    required String swiftReference,
    required String beneficiarySwiftBic,
    required String beneficiaryIban,
    required int amountMinor,
    required String currency,
  });

  Future<SwiftTrackingResult> queryTrackingStatus(String swiftReference);
}

class SwiftDispatchResult {
  final bool success;
  final String swiftReference;
  final String uetr; // Unique End-to-end Transaction Reference (UUID)
  final String? failureMessage;
  final DateTime dispatchedAt;

  const SwiftDispatchResult({
    required this.success,
    required this.swiftReference,
    required this.uetr,
    this.failureMessage,
    required this.dispatchedAt,
  });
}

class SwiftTrackingResult {
  final String swiftReference;
  final String status; // 'submitted', 'in_transit', 'completed'
  final String correspondentBank;
  final DateTime estimatedCreditDate;

  const SwiftTrackingResult({
    required this.swiftReference,
    required this.status,
    required this.correspondentBank,
    required this.estimatedCreditDate,
  });
}

/// Mock SWIFT Gateway for demo / testing.
/// Explicitly tagged as MOCK.
class MockSwiftGateway implements SwiftGateway {
  final Random _random = Random();

  @override
  Future<SwiftDispatchResult> dispatchTransfer({
    required String swiftReference,
    required String beneficiarySwiftBic,
    required String beneficiaryIban,
    required int amountMinor,
    required String currency,
  }) async {
    // Generate valid mock SWIFT UETR (UUIDv4)
    final uetr = 'f81d4fae-7dec-11d0-a765-${_random.nextInt(900000) + 100000}';

    return SwiftDispatchResult(
      success: true,
      swiftReference: swiftReference,
      uetr: uetr,
      dispatchedAt: DateTime.now(),
    );
  }

  @override
  Future<SwiftTrackingResult> queryTrackingStatus(String swiftReference) async {
    return SwiftTrackingResult(
      swiftReference: swiftReference,
      status: 'in_transit',
      correspondentBank: 'JPMorgan Chase NY / Standard Chartered SG',
      estimatedCreditDate: DateTime.now().add(const Duration(days: 2)),
    );
  }
}

