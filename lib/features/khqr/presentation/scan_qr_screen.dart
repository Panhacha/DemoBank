import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/features/banking_suite/domain/banking_features_suite.dart';
import 'package:demo_bank_app/features/banking_suite/domain/mono_red_tokens.dart';
import 'package:demo_bank_app/features/dashboard/domain/bank_account.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_providers.dart';
import 'package:demo_bank_app/features/khqr/domain/khqr_codec.dart';
import 'package:demo_bank_app/features/khqr/presentation/khqr_providers.dart';
import 'package:demo_bank_app/features/khqr/presentation/qr_pay_confirm_screen.dart';
import 'package:demo_bank_app/features/qr_login/domain/qr_login_payload.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_failure.dart';
import 'package:demo_bank_app/features/transfer/presentation/transfer_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

class ScanQrScreen extends ConsumerStatefulWidget {
  const ScanQrScreen({
    super.key,
    this.scannerBuilder,
  });

  /// Optional builder override used in widget tests to avoid native camera
  /// platform channels.
  final Widget Function(
    BuildContext context,
    Future<void> Function(String raw) onRawPayload,
  )? scannerBuilder;

  @override
  ConsumerState<ScanQrScreen> createState() => _ScanQrScreenState();
}

class _ScanQrScreenState extends ConsumerState<ScanQrScreen>
    with WidgetsBindingObserver {
  MobileScannerController? _scannerController;
  bool _isProcessing = false;
  String? _errorMessage;
  bool _isCameraReady = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.scannerBuilder == null) {
      _scannerController = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
      );
      _requestCameraPermission();
    } else {
      Future.microtask(() {
        if (!mounted) return;
        ref.read(khqrScannerStateProvider.notifier).updateCamera(
              permissionStatus: CameraPermissionState.granted,
            );
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scannerController?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.scannerBuilder != null) return;
    if (state == AppLifecycleState.resumed) {
      _checkPermissionOnResume();
    }
  }

  CameraPermissionState _mapPermission(PermissionStatus status) {
    if (status.isGranted) return CameraPermissionState.granted;
    if (status.isRestricted) return CameraPermissionState.restricted;
    if (status.isDenied || status.isPermanentlyDenied) {
      return CameraPermissionState.denied;
    }
    return CameraPermissionState.undetermined;
  }

  Future<void> _checkPermissionOnResume() async {
    final status = await Permission.camera.status;
    if (!mounted) return;
    ref
        .read(khqrScannerStateProvider.notifier)
        .updateCamera(permissionStatus: _mapPermission(status));
    if (status.isGranted) {
      setState(() => _isCameraReady = true);
      try {
        await _scannerController?.start();
      } catch (_) {}
    }
  }

  Future<void> _requestCameraPermission() async {
    final status = await Permission.camera.request();
    if (!mounted) return;
    final mapped = _mapPermission(status);
    ref
        .read(khqrScannerStateProvider.notifier)
        .updateCamera(permissionStatus: mapped);

    if (status.isGranted) {
      setState(() => _isCameraReady = true);
      try {
        await _scannerController?.start();
      } catch (_) {}
    } else {
      setState(() => _isCameraReady = false);
      ref.read(khqrScannerStateProvider.notifier).setError(
            code: KhqrErrorCode.cameraPermissionDenied,
            messageKh: 'ទាមទារសិទ្ធិប្រើប្រាស់កាមេរ៉ា',
            messageEn: 'Camera permission denied',
          );
    }
  }

  Future<void> _toggleTorch() async {
    final controller = _scannerController;
    if (controller == null) return;
    await controller.toggleTorch();
    final curTorch = ref.read(khqrScannerStateProvider).camera.torchEnabled;
    ref
        .read(khqrScannerStateProvider.notifier)
        .updateCamera(torchEnabled: !curTorch);
  }

  Future<void> _handleRawPayload(
    String raw, {
    KhqrSourceType sourceType = KhqrSourceType.camera,
  }) async {
    if (_isProcessing) return;
    final l10n = AppLocalizations.of(context);
    final notifier = ref.read(khqrScannerStateProvider.notifier);

    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });
    notifier.startDecoding();
    notifier.updateCamera(isPaused: true);

    try {
      final loginPayload = QrLoginPayload.tryParse(raw);
      if (loginPayload != null) {
        await context.push(
          AppRoutes.qrLoginApprove,
          extra: loginPayload,
        );
        if (mounted) {
          setState(() => _isProcessing = false);
          notifier.resetToScanning();
        }
        return;
      }

      final parsed = KhqrCodec.decode(raw);

      var accounts = ref.read(accountsProvider).asData?.value ?? const [];
      if (accounts.isEmpty) {
        accounts = await ref.read(accountRepositoryProvider).fetchAccounts();
      }

      BankAccount? matchingFromAccount;
      for (final account in accounts) {
        if (account.currency == parsed.currency) {
          matchingFromAccount = account;
          break;
        }
      }

      if (matchingFromAccount == null) {
        if (!mounted) return;
        final msg = l10n.qrErrorNoMatchingAccount(parsed.currency.code);
        notifier.setError(
          code: KhqrErrorCode.unsupportedQr,
          messageKh: msg,
          messageEn: msg,
        );
        setState(() {
          _isProcessing = false;
          _errorMessage = msg;
        });
        return;
      }

      final isPartnerQr = parsed.isPartnerBankQr;
      if (!isPartnerQr && matchingFromAccount.accountNo == parsed.accountNo) {
        if (!mounted) return;
        notifier.setError(
          code: KhqrErrorCode.invalidKhqr,
          messageKh: l10n.sameAccountError,
          messageEn: l10n.sameAccountError,
        );
        setState(() {
          _isProcessing = false;
          _errorMessage = l10n.sameAccountError;
        });
        return;
      }

      final repo = ref.read(transferRepositoryProvider);
      final recipient = isPartnerQr
          ? await repo.lookupPartnerAccount(
              bankCode: parsed.resolvedBankCode!,
              accountNo: parsed.accountNo,
              currency: parsed.currency,
            )
          : await repo.lookupAccount(parsed.accountNo);
      if (!mounted) return;

      if (recipient == null) {
        notifier.setError(
          code: KhqrErrorCode.invalidKhqr,
          messageKh: l10n.transferErrorAccountNotFound,
          messageEn: l10n.transferErrorAccountNotFound,
        );
        setState(() {
          _isProcessing = false;
          _errorMessage = l10n.transferErrorAccountNotFound;
        });
        return;
      }

      if (recipient.currency != matchingFromAccount.currency) {
        final msg = l10n.currencyMismatchError(recipient.currency.code);
        notifier.setError(
          code: KhqrErrorCode.unsupportedQr,
          messageKh: msg,
          messageEn: msg,
        );
        setState(() {
          _isProcessing = false;
          _errorMessage = msg;
        });
        return;
      }

      notifier.setDecodedConfirmation(
        payload: parsed,
        sourceType: sourceType,
        fromAccount: matchingFromAccount,
        merchantDisplayName: recipient.ownerName,
      );

      await context.push(
        AppRoutes.qrPayConfirm,
        extra: QrPayConfirmArgs(
          fromAccount: matchingFromAccount,
          recipient: recipient,
          qrPayload: parsed,
        ),
      );
      if (mounted) {
        setState(() => _isProcessing = false);
        notifier.updateCamera(isPaused: false);
      }
    } on KhqrParseFailure catch (failure) {
      if (!mounted) return;
      final msg = failure.localizedMessage(l10n);
      notifier.setError(
        code: failure.toSuiteErrorCode(),
        messageKh: msg,
        messageEn: msg,
      );
      setState(() {
        _isProcessing = false;
        _errorMessage = msg;
      });
    } on TransferFailure catch (failure) {
      if (!mounted) return;
      final msg = failure.localizedMessage(l10n);
      notifier.setError(
        code: KhqrErrorCode.networkError,
        messageKh: msg,
        messageEn: msg,
      );
      setState(() {
        _isProcessing = false;
        _errorMessage = msg;
      });
    } catch (_) {
      if (!mounted) return;
      notifier.setError(
        code: KhqrErrorCode.networkError,
        messageKh: l10n.transferErrorUnknown,
        messageEn: l10n.transferErrorUnknown,
      );
      setState(() {
        _isProcessing = false;
        _errorMessage = l10n.transferErrorUnknown;
      });
    }
  }

  Future<void> _pickFromGallery() async {
    if (_isProcessing) return;
    try {
      final picker = ImagePicker();
      final image = await picker.pickImage(source: ImageSource.gallery);
      if (image == null) return;
      if (_scannerController != null) {
        final capture = await _scannerController!.analyzeImage(image.path);
        if (capture != null && capture.barcodes.isNotEmpty) {
          final val = capture.barcodes.first.rawValue;
          if (val != null && val.isNotEmpty) {
            await _handleRawPayload(
              val,
              sourceType: KhqrSourceType.gallery,
            );
            return;
          }
        }
        if (mounted) {
          final isKm = Localizations.localeOf(context).languageCode == 'km';
          final msg = isKm
              ? 'រកមិនឃើញ KHQR ក្នុងរូបភាពនេះទេ'
              : 'No KHQR code detected in the selected image.';
          ref.read(khqrScannerStateProvider.notifier).setError(
                code: KhqrErrorCode.invalidKhqr,
                messageKh: msg,
                messageEn: msg,
              );
          setState(() => _errorMessage = msg);
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    final suiteState = ref.watch(khqrScannerStateProvider);
    final torchOn = suiteState.camera.torchEnabled;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Live Camera Feed / Test Scanner Builder
          if (widget.scannerBuilder != null)
            widget.scannerBuilder!(
              context,
              (raw) => _handleRawPayload(
                raw,
                sourceType: KhqrSourceType.camera,
              ),
            )
          else if (_scannerController != null)
            MobileScanner(
              controller: _scannerController,
              onDetect: (capture) {
                for (final barcode in capture.barcodes) {
                  final value = barcode.rawValue;
                  if (value != null && value.isNotEmpty) {
                    _handleRawPayload(
                      value,
                      sourceType: KhqrSourceType.camera,
                    );
                    break;
                  }
                }
              },
              errorBuilder: (context, error) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 20,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 60,
                          height: 60,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: MonoRedTokens.accentRedSoft,
                          ),
                          child: const Icon(
                            Icons.no_photography_outlined,
                            size: 30,
                            color: MonoRedTokens.accentRed,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          isKm
                              ? 'ទាមទារសិទ្ធិប្រើប្រាស់កាមេរ៉ា'
                              : 'Camera Permission Required',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isKm
                              ? 'សូមចុចប៊ូតុងខាងក្រោមដើម្បីបើក Settings រួចចុច Allow Camera លើទូរស័ព្ទរបស់អ្នក។'
                              : 'Tap below to open App Settings and allow Camera permission on your device.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12.5,
                          ),
                        ),
                        const SizedBox(height: 18),
                        FilledButton.icon(
                          onPressed: () async {
                            await openAppSettings();
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: MonoRedTokens.accentRed,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 12,
                            ),
                            shape: const StadiumBorder(),
                          ),
                          icon: const Icon(Icons.settings_outlined, size: 18),
                          label: Text(
                            isKm
                                ? 'បើកការកំណត់ (Settings)'
                                : 'Open App Settings',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: _requestCameraPermission,
                          icon: const Icon(
                            Icons.refresh_rounded,
                            size: 16,
                            color: Colors.white70,
                          ),
                          label: Text(
                            isKm
                                ? 'សាកល្បងបើកកាមេរ៉ាឡើងវិញ'
                                : 'Retry Camera',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),

          // 2. Dark Vignette + Clean KHQR Frame Cutout Overlay
          if (widget.scannerBuilder != null || _isCameraReady)
            IgnorePointer(
              child: CustomPaint(
                painter: _ScannerCutoutOverlayPainter(),
                child: const SizedBox.expand(),
              ),
            ),

          // 3. Floating Minimal Top Header
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: Row(
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go(AppRoutes.home);
                        }
                      },
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.48),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.16),
                          ),
                        ),
                        child: const Icon(
                          Icons.chevron_left_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Row(
                        children: [
                          Text(
                            l10n.scanQrTitle,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: MonoRedTokens.accentRed
                                  .withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text(
                              'KHQR',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.asset(
                        'assets/images/bank_logo.png',
                        width: 28,
                        height: 28,
                        errorBuilder: (_, _, _) => const SizedBox(
                          width: 28,
                          height: 28,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // 4. Floating Bottom Instruction, Flash/Upload Pills & Error Card
          Positioned(
            left: 20,
            right: 20,
            bottom: 18,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_errorMessage != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2B1219).withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: MonoRedTokens.accentRed.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: Color(0xFFF87171),
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () => setState(() => _errorMessage = null),
                            child: const Icon(
                              Icons.close_rounded,
                              color: Colors.white70,
                              size: 18,
                            ),
                          ),
                        ],
                      ),
                    ),

                  // Sleek frosted instruction badge
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                    child: Text(
                      l10n.scanQrInstruction,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Ergonomic Flash & Gallery Pills right below scanner
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_scannerController != null) ...[
                        _ScannerActionPill(
                          icon: torchOn
                              ? Icons.flashlight_on_rounded
                              : Icons.flashlight_off_outlined,
                          label: isKm ? 'ពិល' : 'Flash',
                          isActive: torchOn,
                          onTap: _toggleTorch,
                        ),
                        const SizedBox(width: 12),
                      ],
                      _ScannerActionPill(
                        icon: Icons.photo_library_outlined,
                        label: isKm ? 'រូបភាព QR' : 'Upload QR',
                        onTap: _isProcessing ? null : _pickFromGallery,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // 5. Decoding Loading Overlay
          if (_isProcessing)
            Container(
              color: Colors.black.withValues(alpha: 0.65),
              child: const Center(
                child: CircularProgressIndicator(
                  color: MonoRedTokens.accentRed,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ScannerActionPill extends StatelessWidget {
  const _ScannerActionPill({
    required this.icon,
    required this.label,
    this.isActive = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
        decoration: BoxDecoration(
          color: isActive
              ? MonoRedTokens.accentRed
              : Colors.black.withValues(alpha: 0.58),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isActive
                ? MonoRedTokens.accentRed
                : Colors.white.withValues(alpha: 0.22),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScannerCutoutOverlayPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scanSide = (size.width * 0.66).clamp(210.0, 265.0);
    final frameRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.44),
      width: scanSide,
      height: scanSide,
    );
    final frameRRect = RRect.fromRectAndRadius(
      frameRect,
      const Radius.circular(22),
    );

    // Darken outside the scan window cleanly
    canvas.saveLayer(Offset.zero & size, Paint());
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Colors.black.withValues(alpha: 0.52),
    );
    canvas.drawRRect(
      frameRRect,
      Paint()..blendMode = BlendMode.dstOut,
    );
    canvas.restore();

    // Subtle thin outline
    canvas.drawRRect(
      frameRRect,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Bold crimson corner brackets
    final cornerPaint = Paint()
      ..color = MonoRedTokens.accentRed
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round;

    const c = 30.0;
    const r = 22.0;
    final l = frameRect.left;
    final t = frameRect.top;
    final ri = frameRect.right;
    final b = frameRect.bottom;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(l, t + c)
        ..lineTo(l, t + r)
        ..quadraticBezierTo(l, t, l + r, t)
        ..lineTo(l + c, t),
      cornerPaint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(ri - c, t)
        ..lineTo(ri - r, t)
        ..quadraticBezierTo(ri, t, ri, t + r)
        ..lineTo(ri, t + c),
      cornerPaint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(l, b - c)
        ..lineTo(l, b - r)
        ..quadraticBezierTo(l, b, l + r, b)
        ..lineTo(l + c, b),
      cornerPaint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(ri - c, b)
        ..lineTo(ri - r, b)
        ..quadraticBezierTo(ri, b, ri, b - r)
        ..lineTo(ri, b - c),
      cornerPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
