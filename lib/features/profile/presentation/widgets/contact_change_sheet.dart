import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:demo_bank_app/features/profile/domain/contact_verification_result.dart';
import 'package:demo_bank_app/features/profile/domain/profile_formatters.dart';
import 'package:demo_bank_app/features/profile/presentation/profile_providers.dart';

class ContactChangeSheet extends ConsumerStatefulWidget {
  final String channel; // 'phone' | 'email'
  final String currentValue;
  final bool isKhmer;

  const ContactChangeSheet({
    super.key,
    required this.channel,
    required this.currentValue,
    required this.isKhmer,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String channel,
    required String currentValue,
    required bool isKhmer,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: ContactChangeSheet(
          channel: channel,
          currentValue: currentValue,
          isKhmer: isKhmer,
        ),
      ),
    );
  }

  @override
  ConsumerState<ContactChangeSheet> createState() => _ContactChangeSheetState();
}

class _ContactChangeSheetState extends ConsumerState<ContactChangeSheet> {
  int _currentStep = 0; // 0: Input new contact, 1: Enter OTP
  final _controller = TextEditingController();
  final _otpController = TextEditingController();

  bool _isLoading = false;
  String? _errorMessage;
  ContactVerificationResult? _verificationResult;

  int _resendCountdown = 60;
  Timer? _timer;

  @override
  void dispose() {
    _controller.dispose();
    _otpController.dispose();
    _timer?.cancel();
    super.dispose();
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _resendCountdown = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_resendCountdown > 1) {
        setState(() => _resendCountdown--);
      } else {
        t.cancel();
        setState(() => _resendCountdown = 0);
      }
    });
  }

  bool get _isPhone => widget.channel == 'phone';

  Future<void> _handleRequestOtp() async {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() {
        _errorMessage = widget.isKhmer
            ? 'សូមបញ្ចូលព័ត៌មាន'
            : 'Please enter value';
      });
      return;
    }

    if (_isPhone) {
      if (!ProfileFormatters.isValidPhone(text)) {
        setState(() {
          _errorMessage = widget.isKhmer
              ? 'លេខទូរស័ព្ទមិនត្រឹមត្រូវ (ឧ. 012345678)'
              : 'Invalid phone number format';
        });
        return;
      }
    } else {
      if (!ProfileFormatters.isValidEmail(text)) {
        setState(() {
          _errorMessage = widget.isKhmer
              ? 'អាសយដ្ឋានអ៊ីមែលមិនត្រឹមត្រូវ'
              : 'Invalid email address';
        });
        return;
      }
    }

    if (text == widget.currentValue) {
      setState(() {
        _errorMessage = widget.isKhmer
            ? 'តម្លៃថ្មីដូចគ្នានឹងតម្លៃចាស់'
            : 'New value cannot be the same as current';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final notifier = ref.read(customerProfileProvider.notifier);
      final result = await notifier.requestContactChange(
        channel: widget.channel,
        newValue: text,
      );

      setState(() {
        _verificationResult = result;
        _currentStep = 1;
        _isLoading = false;
      });
      _startCountdown();
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString();
      });
    }
  }

  Future<void> _handleVerifyOtp() async {
    final otp = _otpController.text.trim();
    if (otp.length < 6) {
      setState(() {
        _errorMessage = widget.isKhmer
            ? 'សូមបញ្ចូលលេខកូដ OTP ៦ ខ្ទង់'
            : 'Please enter 6-digit OTP';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final notifier = ref.read(customerProfileProvider.notifier);
      final success = await notifier.verifyContactChange(
        requestId: _verificationResult?.requestId ?? '',
        otp: otp,
      );

      if (success && mounted) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = widget.isKhmer
            ? 'លេខកូដ OTP មិនត្រឹមត្រូវ ឬផុតកំណត់'
            : 'Invalid or expired OTP';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isKhmer = widget.isKhmer;
    final title = _isPhone
        ? (isKhmer ? 'ផ្លាស់ប្តូរលេខទូរស័ព្ទ' : 'Change Phone Number')
        : (isKhmer ? 'ផ្លាស់ប្តូរអាសយដ្ឋានអ៊ីមែល' : 'Change Email Address');

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 44,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _isPhone ? Icons.phone_android : Icons.email_outlined,
                  color: const Color(0xFF60A5FA),
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isKhmer
                          ? 'បច្ចុប្បន្ន: ${widget.currentValue}'
                          : 'Current: ${widget.currentValue}',
                      style: const TextStyle(color: Colors.white60, fontSize: 13),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white60),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Cooling-off notice banner
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF3B82F6).withOpacity(0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.shield_outlined, color: Color(0xFF60A5FA), size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isKhmer
                        ? 'វិធានការសុវត្ថិភាព៖ ការកែប្រែនឹងបន្ថយកម្រិតផ្ទេរប្រាក់ក្នុងរយៈពេល ២៤ ម៉ោង (Cooling-off) ដើម្បីការពារគណនី។'
                        : 'Security Notice: Changes will apply a 24-hour cooling-off limit to protect your account.',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          if (_errorMessage != null) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withOpacity(0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFEF4444).withOpacity(0.4)),
              ),
              child: Text(
                _errorMessage!,
                style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 13),
              ),
            ),
            const SizedBox(height: 12),
          ],

          if (_currentStep == 0) ...[
            Text(
              _isPhone
                  ? (isKhmer ? 'លេខទូរស័ព្ទថ្មី' : 'New Phone Number')
                  : (isKhmer ? 'អាសយដ្ឋានអ៊ីមែលថ្មី' : 'New Email Address'),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              keyboardType: _isPhone ? TextInputType.phone : TextInputType.emailAddress,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: _isPhone ? '098 765 432' : 'user@example.com',
                hintStyle: TextStyle(color: Colors.white.withOpacity(0.3)),
                filled: true,
                fillColor: Colors.white.withOpacity(0.06),
                prefixIcon: Icon(
                  _isPhone ? Icons.phone : Icons.mail,
                  color: Colors.white54,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
                ),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _isLoading ? null : _handleRequestOtp,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      isKhmer ? 'ផ្ញើលេខកូដ OTP' : 'Send Verification OTP',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
            ),
          ] else ...[
            // Step 1: OTP Entry
            Text(
              isKhmer
                  ? 'សូមបញ្ចូលលេខកូដ OTP ៦ ខ្ទង់ដែលបានផ្ញើទៅកាន់ ${_verificationResult?.targetMasked ?? _controller.text}'
                  : 'Enter the 6-digit OTP sent to ${_verificationResult?.targetMasked ?? _controller.text}',
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
            if (_verificationResult?.simulatedOtp != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Demo OTP: ${_verificationResult!.simulatedOtp}',
                  style: const TextStyle(
                    color: Color(0xFF34D399),
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _otpController,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                letterSpacing: 8,
                fontWeight: FontWeight.bold,
              ),
              decoration: InputDecoration(
                counterText: '',
                hintText: '000000',
                hintStyle: TextStyle(
                  color: Colors.white.withOpacity(0.2),
                  letterSpacing: 8,
                ),
                filled: true,
                fillColor: Colors.white.withOpacity(0.06),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
                ),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _isLoading ? null : _handleVerifyOtp,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(
                      isKhmer ? 'បញ្ជាក់ការកែប្រែ' : 'Confirm Change',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
            ),
            const SizedBox(height: 12),
            Center(
              child: TextButton(
                onPressed: _resendCountdown == 0 ? _handleRequestOtp : null,
                child: Text(
                  _resendCountdown > 0
                      ? (isKhmer
                          ? 'ផ្ញើលេខកូដម្តងទៀត ($_resendCountdown s)'
                          : 'Resend code in $_resendCountdown s')
                      : (isKhmer ? 'ផ្ញើលេខកូដម្តងទៀត' : 'Resend OTP'),
                  style: TextStyle(
                    color: _resendCountdown == 0 ? const Color(0xFF60A5FA) : Colors.white38,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
