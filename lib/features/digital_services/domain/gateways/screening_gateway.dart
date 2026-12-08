/// Abstract compliance & sanctions screening gateway interface (AML/CFT).
/// Real production implementations integrate with LexisNexis, Dow Jones, or ComplyAdvantage.
abstract class ScreeningGateway {
  Future<ScreeningResult> screenBeneficiary({
    required String fullName,
    required String country,
    required String swiftBic,
  });
}

enum ScreeningStatus {
  clean,
  flaggedForReview,
  blocked,
}

class ScreeningResult {
  final ScreeningStatus status;
  final String? matchedList;
  final String? reason;
  final double riskScore; // 0.00 to 1.00

  const ScreeningResult({
    required this.status,
    this.matchedList,
    this.reason,
    required this.riskScore,
  });

  bool get isClean => status == ScreeningStatus.clean;
  bool get isBlocked => status == ScreeningStatus.blocked;
}

/// Mock Screening Gateway for Demo / Testing purposes.
/// Explicitly tagged as MOCK.
class MockScreeningGateway implements ScreeningGateway {
  static final List<String> _blockedKeywords = [
    'sanction',
    'blocked',
    'terror',
    'criminal',
    'embargo',
    'blacklist',
  ];

  static final List<String> _reviewKeywords = [
    'pep',
    'minister',
    'ambassador',
    'senator',
    'general',
  ];

  @override
  Future<ScreeningResult> screenBeneficiary({
    required String fullName,
    required String country,
    required String swiftBic,
  }) async {
    final lowerName = fullName.toLowerCase();
    final upperBic = swiftBic.toUpperCase();

    // 1. Check for blocked sanctions list
    for (final word in _blockedKeywords) {
      if (lowerName.contains(word) || upperBic.contains(word.toUpperCase())) {
        return ScreeningResult(
          status: ScreeningStatus.blocked,
          matchedList: 'UN / OFAC Consolidated Sanctions List',
          reason: 'Beneficiary name or SWIFT BIC contains prohibited sanctions term ($word)',
          riskScore: 0.99,
        );
      }
    }

    // 2. Check for Politically Exposed Person (PEP) flag
    for (final word in _reviewKeywords) {
      if (lowerName.contains(word)) {
        return ScreeningResult(
          status: ScreeningStatus.flaggedForReview,
          matchedList: 'Global Politically Exposed Persons (PEP) Database',
          reason: 'Potential political affiliation requires manual compliance verification',
          riskScore: 0.65,
        );
      }
    }

    // 3. Clean record
    return const ScreeningResult(
      status: ScreeningStatus.clean,
      riskScore: 0.05,
    );
  }
}

