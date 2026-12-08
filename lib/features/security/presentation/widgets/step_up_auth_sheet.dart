import 'package:demo_bank_app/features/auth/presentation/widgets/pin_keypad.dart';
import 'package:demo_bank_app/features/security/domain/security_models.dart';
import 'package:demo_bank_app/features/security/domain/security_validators.dart';
import 'package:demo_bank_app/features/security/presentation/security_providers.dart';
import 'package:demo_bank_app/features/security/presentation/widgets/secure_screen_guard.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reusable Step-Up Authentication bottom sheet (Module 8 Phase 1).
///
/// Verifies the user's 6-digit PIN server-side via `verify_pin_with_step_up`
/// and returns a short-lived 5-minute [StepUpToken] (kept in memory only).
class StepUpAuthSheet extends ConsumerStatefulWidget {
  const StepUpAuthSheet({
    super.key,
    required this.actionScope,
    required this.subtitleKm,
    required this.subtitleEn,
  });

  final String actionScope;
  final String subtitleKm;
  final String subtitleEn;

  /// Returns a valid [StepUpToken] (reusing a fresh cached token if still valid),
  /// or `null` if the user cancels.
  static Future<StepUpToken?> requireStepUp(
    BuildContext context,
    WidgetRef ref, {
    required String actionScope,
    required String subtitleKm,
    required String subtitleEn,
    bool forceFresh = false,
  }) async {
    if (!forceFresh) {
      final cached =
          ref.read(stepUpTokenProvider.notifier).validTokenFor(actionScope);
      if (cached != null) return cached;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    return showModalBottomSheet<StepUpToken>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF14171E) : null,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => StepUpAuthSheet(
        actionScope: actionScope,
        subtitleKm: subtitleKm,
        subtitleEn: subtitleEn,
      ),
    );
  }

  @override
  ConsumerState<StepUpAuthSheet> createState() => _StepUpAuthSheetState();
}

class _StepUpAuthSheetState extends ConsumerState<StepUpAuthSheet> {
  static const int _pinLen = 6;
  String _pin = '';
  bool _verifying = false;
  String? _error;

  void _onDigit(String digit) {
    if (_verifying || _pin.length >= _pinLen) return;
    setState(() {
      _error = null;
      _pin += digit;
    });
    if (_pin.length == _pinLen) {
      _submit();
    }
  }

  void _onBackspace() {
    if (_verifying || _pin.isEmpty) return;
    setState(() {
      _error = null;
      _pin = _pin.substring(0, _pin.length - 1);
    });
  }

  Future<void> _submit() async {
    final isKm = ref.read(localeProvider).languageCode == 'km';
    setState(() => _verifying = true);
    try {
      final result = await ref
          .read(securityRepositoryProvider)
          .verifyPinWithStepUp(pin: _pin, action: widget.actionScope);

      if (!mounted) return;
      if (result.verified && result.stepUpToken != null) {
        ref.read(stepUpTokenProvider.notifier).setToken(result.stepUpToken!);
        Navigator.of(context).pop(result.stepUpToken);
        return;
      }

      if (result.locked) {
        final remText = LockoutFormatter.formatRemaining(
          result.remainingSeconds,
          isKm: isKm,
        );
        setState(() {
          _pin = '';
          _error = isKm
              ? 'លេខ PIN ត្រូវបានចាក់សោរ។ សូមរង់ចាំ $remText មុនសាកល្បងម្តងទៀត។'
              : 'PIN is locked. Try again in $remText.';
        });
      } else {
        setState(() {
          _pin = '';
          _error = SecurityFailure(
            SecurityFailureCode.invalidPin,
            attemptsRemaining: result.attemptsRemaining,
          ).localizedMessage(isKm: isKm);
        });
      }
    } on SecurityFailure catch (f) {
      if (mounted) {
        setState(() {
          _pin = '';
          _error = f.localizedMessage(isKm: isKm);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _pin = '';
          _error = const SecurityFailure(SecurityFailureCode.unknown)
              .localizedMessage(isKm: isKm);
        });
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isKm = ref.watch(localeProvider).languageCode == 'km';
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return SecureScreenGuard(
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                isKm ? 'ផ្ទៀងផ្ទាត់សុវត្ថិភាព (Step-Up)' : 'Security Verification',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isKm ? widget.subtitleKm : widget.subtitleEn,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
              const SizedBox(height: 16),
              PinKeypad(
                pinLength: _pin.length,
                isBusy: _verifying,
                errorText: _error,
                onDigitPressed: _onDigit,
                onBackspacePressed: _onBackspace,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

