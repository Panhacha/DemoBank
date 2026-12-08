class ContactVerificationResult {
  final String requestId;
  final String channel; // 'phone' | 'email'
  final String targetMasked;
  final int expiresInSeconds;
  final String? simulatedOtp; // Available in demo/test mode

  const ContactVerificationResult({
    required this.requestId,
    required this.channel,
    required this.targetMasked,
    this.expiresInSeconds = 300,
    this.simulatedOtp,
  });

  factory ContactVerificationResult.fromJson(Map<String, dynamic> json) {
    return ContactVerificationResult(
      requestId: json['request_id'] as String? ?? json['id'] as String? ?? '',
      channel: json['channel'] as String? ?? 'phone',
      targetMasked: json['target_masked'] as String? ?? '',
      expiresInSeconds: json['expires_in'] as int? ?? 300,
      simulatedOtp: json['simulated_otp'] as String?,
    );
  }
}

