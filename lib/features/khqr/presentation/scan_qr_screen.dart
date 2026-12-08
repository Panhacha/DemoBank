import 'dart:io';

import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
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
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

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
  final TextEditingController _myQrAmountController = TextEditingController();
  bool _isProcessing = false;
  String? _errorMessage;
  bool _isCameraReady = false;
  String? _myQrAccountId;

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
    _myQrAmountController.dispose();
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
        if (ref.read(khqrScannerStateProvider).mode == KhqrMode.scanQr) {
          await _scannerController?.start();
        }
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

  Future<void> _switchMode(KhqrMode mode) async {
    ref.read(khqrScannerStateProvider.notifier).setMode(mode);
    if (widget.scannerBuilder != null) return;
    try {
      if (mode == KhqrMode.myQr) {
        await _scannerController?.stop();
      } else if (_isCameraReady) {
        await _scannerController?.start();
      }
    } catch (_) {}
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

  Future<void> _openPasteDialog() async {
    final pasted = await showDialog<String>(
      context: context,
      builder: (_) => const _PasteKhqrDialog(),
    );
    if (pasted != null && pasted.trim().isNotEmpty && mounted) {
      await _handleRawPayload(
        pasted,
        sourceType: KhqrSourceType.pastedText,
      );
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
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(msg)),
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    }
  }

  Future<void> _saveQrImage(
    BuildContext context,
    String qrPayload,
    String accountNo,
    bool isKm,
  ) async {
    try {
      final painter = QrPainter(
        data: qrPayload,
        version: QrVersions.auto,
        gapless: true,
        color: Colors.black,
        emptyColor: Colors.white,
      );
      final data = await painter.toImageData(600);
      if (data == null) return;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/khqr_$accountNo.png');
      await file.writeAsBytes(data.buffer.asUint8List());
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'KHQR $accountNo',
        ),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isKm ? 'មិនអាចរក្សាទុករូបភាព QR បានទេ' : 'Could not save QR image',
          ),
        ),
      );
    }
  }

  BankAccount? _resolveMyQrAccount(List<BankAccount> accounts) {
    if (accounts.isEmpty) return null;
    if (_myQrAccountId != null) {
      for (final a in accounts) {
        if (a.id == _myQrAccountId) return a;
      }
    }
    final active = ref.read(selectedAccountProvider);
    if (active != null) return active;
    return accounts.first;
  }

  Widget _buildMyKhqrView(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    final accounts = ref.watch(accountsProvider).asData?.value ?? const [];
    final profile = ref.watch(authControllerProvider).asData?.value.profile;
    final holderName = profile?.fullName ?? 'Demo Bank User';
    final account = _resolveMyQrAccount(accounts);

    if (account == null) {
      return const Center(
        child: CircularProgressIndicator(color: MonoRedTokens.accentRed),
      );
    }

    Money? optionalAmount;
    final rawAmt = _myQrAmountController.text.trim();
    if (rawAmt.isNotEmpty) {
      try {
        final p = Money.parse(rawAmt, account.currency);
        if (p.minorUnits > BigInt.zero) optionalAmount = p;
      } catch (_) {}
    }

    final qrPayload = KhqrCodec.encode(
      accountNo: account.accountNo,
      currency: account.currency,
      merchantName: holderName,
      amount: optionalAmount,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      child: Column(
        children: [
          if (accounts.length > 1) ...[
            Wrap(
              spacing: 8,
              children: [
                for (final acc in accounts)
                  ChoiceChip(
                    label: Text(
                      '${acc.currency.code} (${acc.formattedAccountNo})',
                      style: TextStyle(
                        color: acc.id == account.id
                            ? MonoRedTokens.onAccentWhite
                            : MonoRedTokens.textSecondary,
                        fontWeight: FontWeight.w700,
                        fontSize: MonoRedTokens.captionSize,
                      ),
                    ),
                    selected: acc.id == account.id,
                    selectedColor: MonoRedTokens.accentWhite,
                    backgroundColor: MonoRedTokens.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(MonoRedTokens.pillRadius),
                    ),
                    side: BorderSide(
                      color: acc.id == account.id
                          ? MonoRedTokens.accentWhite
                          : MonoRedTokens.border,
                    ),
                    onSelected: (_) {
                      setState(() => _myQrAccountId = acc.id);
                      ref.read(khqrScannerStateProvider.notifier).updateMyKhqr(
                            account: acc,
                            holderName: holderName,
                            amount: optionalAmount,
                          );
                    },
                  ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: MonoRedTokens.border),
            ),
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: MonoRedTokens.accentRed,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'KHQR',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.5,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        holderName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                QrImageView(
                  data: qrPayload,
                  size: 210,
                  backgroundColor: Colors.white,
                ),
                const SizedBox(height: 12),
                Text(
                  '${account.formattedAccountNo} • ${account.currency.code}',
                  style: const TextStyle(
                    color: MonoRedTokens.onAccentWhite,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    fontFeatures: MonoRedTokens.tabularNums,
                  ),
                ),
                if (optionalAmount != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    optionalAmount.format(locale: isKm ? 'km' : 'en'),
                    style: const TextStyle(
                      color: MonoRedTokens.accentRed,
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      fontFeatures: MonoRedTokens.tabularNums,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _myQrAmountController,
            onChanged: (_) => setState(() {}),
            style: const TextStyle(
              color: MonoRedTokens.textPrimary,
              fontFeatures: MonoRedTokens.tabularNums,
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: isKm
                  ? 'កំណត់ចំនួនទឹកប្រាក់ទទួល (${account.currency.code} - ស្រេចចិត្ត)'
                  : 'Request Amount (${account.currency.code} - Optional)',
              labelStyle: const TextStyle(color: MonoRedTokens.textSecondary),
              prefixText: '${account.currency.symbol} ',
              prefixStyle: const TextStyle(color: MonoRedTokens.accentRed),
              filled: true,
              fillColor: MonoRedTokens.surface,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(MonoRedTokens.inputRadius),
                borderSide: const BorderSide(color: MonoRedTokens.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(MonoRedTokens.inputRadius),
                borderSide: const BorderSide(color: MonoRedTokens.accentRed),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: MonoRedTokens.textPrimary,
                    side: const BorderSide(color: MonoRedTokens.border),
                    shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(MonoRedTokens.buttonRadius),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  onPressed: () => _saveQrImage(
                    context,
                    qrPayload,
                    account.accountNo,
                    isKm,
                  ),
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: Text(isKm ? 'រក្សាទុករូប' : 'Save Image'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: MonoRedTokens.textPrimary,
                    side: const BorderSide(color: MonoRedTokens.border),
                    shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(MonoRedTokens.buttonRadius),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: qrPayload));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(l10n.payloadCopiedNotice)),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: Text(isKm ? 'ចម្លង' : 'Copy'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: MonoRedTokens.accentRed,
                    foregroundColor: MonoRedTokens.onAccentRed,
                    shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(MonoRedTokens.buttonRadius),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  onPressed: () async {
                    await SharePlus.instance.share(ShareParams(text: qrPayload));
                  },
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: Text(isKm ? 'ចែករំលែក' : 'Share'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isKm = Localizations.localeOf(context).languageCode == 'km';
    final suiteState = ref.watch(khqrScannerStateProvider);

    return Scaffold(
      backgroundColor: MonoRedTokens.background,
      appBar: AppBar(
        backgroundColor: MonoRedTokens.background,
        elevation: 0,
        iconTheme: const IconThemeData(color: MonoRedTokens.textPrimary),
        title: Text(
          l10n.scanQrTitle,
          style: const TextStyle(
            color: MonoRedTokens.textPrimary,
            fontSize: MonoRedTokens.titleSize,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          if (_scannerController != null && suiteState.mode == KhqrMode.scanQr)
            IconButton(
              tooltip: l10n.toggleTorchTooltip,
              onPressed: _toggleTorch,
              icon: Icon(
                suiteState.camera.torchEnabled
                    ? Icons.flashlight_on_rounded
                    : Icons.flashlight_on_outlined,
                color: suiteState.camera.torchEnabled
                    ? MonoRedTokens.accentRed
                    : MonoRedTokens.textPrimary,
              ),
            ),
          if (_scannerController != null && suiteState.mode == KhqrMode.scanQr)
            IconButton(
              tooltip: isKm ? 'ជ្រើសរូបពី Gallery' : 'Scan from Gallery',
              onPressed: _isProcessing ? null : _pickFromGallery,
              icon: const Icon(
                Icons.photo_library_outlined,
                color: MonoRedTokens.textPrimary,
              ),
            ),
          if (suiteState.mode == KhqrMode.scanQr)
            IconButton(
              tooltip: l10n.pasteQrButton,
              onPressed: _isProcessing ? null : _openPasteDialog,
              icon: const Icon(
                Icons.content_paste_go_outlined,
                color: MonoRedTokens.textPrimary,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Mode Switcher: SCAN_QR vs MY_QR
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: MonoRedTokens.surface,
                  borderRadius: BorderRadius.circular(MonoRedTokens.pillRadius),
                  border: Border.all(color: MonoRedTokens.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _ModeTogglePill(
                        icon: Icons.qr_code_scanner_rounded,
                        label: isKm ? 'ស្កេន QR' : 'Scan QR',
                        isSelected: suiteState.mode == KhqrMode.scanQr,
                        onTap: () => _switchMode(KhqrMode.scanQr),
                      ),
                    ),
                    Expanded(
                      child: _ModeTogglePill(
                        icon: Icons.qr_code_2_rounded,
                        label: isKm ? 'QR របស់ខ្ញុំ' : 'My KHQR',
                        isSelected: suiteState.mode == KhqrMode.myQr,
                        onTap: () => _switchMode(KhqrMode.myQr),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (suiteState.mode == KhqrMode.myQr)
              Expanded(child: _buildMyKhqrView(context))
            else ...[
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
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
                                horizontal: 24,
                                vertical: 16,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 56,
                                    height: 56,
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
                                      color: MonoRedTokens.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    isKm
                                        ? 'សូមចុចប៊ូតុងខាងក្រោមដើម្បីបើក Settings រួចចុច Allow Camera លើទូរស័ព្ទរបស់អ្នក។'
                                        : 'Tap below to open App Settings and allow Camera permission on your device.',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: MonoRedTokens.textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  FilledButton.icon(
                                    onPressed: () async {
                                      await openAppSettings();
                                    },
                                    style: FilledButton.styleFrom(
                                      backgroundColor: MonoRedTokens.accentRed,
                                      foregroundColor: MonoRedTokens.onAccentRed,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 22,
                                        vertical: 12,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          MonoRedTokens.buttonRadius,
                                        ),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.settings_outlined,
                                      size: 18,
                                    ),
                                    label: Text(
                                      isKm
                                          ? 'បើកការកំណត់ទូរស័ព្ទ (Open Settings)'
                                          : 'Open App Settings',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  TextButton.icon(
                                    onPressed: _requestCameraPermission,
                                    icon: const Icon(
                                      Icons.refresh_rounded,
                                      size: 16,
                                      color: MonoRedTokens.textSecondary,
                                    ),
                                    label: Text(
                                      isKm
                                          ? 'សាកល្បងបើកកាមេរ៉ាឡើងវិញ'
                                          : 'Retry Camera',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: MonoRedTokens.textSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    if (widget.scannerBuilder != null || _isCameraReady)
                      IgnorePointer(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Container(color: MonoRedTokens.scannerBackdrop.withValues(alpha: 0.25)),
                            Center(
                              child: CustomPaint(
                                painter: _ScannerFramePainter(),
                                child: const SizedBox(width: 240, height: 240),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (_isProcessing)
                      Container(
                        color: MonoRedTokens.scannerBackdrop,
                        child: const Center(
                          child: CircularProgressIndicator(
                            color: MonoRedTokens.accentRed,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Container(
                color: MonoRedTokens.background,
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: MonoRedTokens.accentRedSoft,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: MonoRedTokens.accentRed.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline,
                              color: MonoRedTokens.accentRed,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: const TextStyle(
                                  color: MonoRedTokens.textPrimary,
                                  fontSize: MonoRedTokens.captionSize,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    Text(
                      l10n.scanQrInstruction,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: MonoRedTokens.textSecondary,
                        fontSize: MonoRedTokens.captionSize,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: MonoRedTokens.textPrimary,
                        backgroundColor: MonoRedTokens.surface,
                        side: const BorderSide(color: MonoRedTokens.border),
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(MonoRedTokens.buttonRadius),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      onPressed: _isProcessing ? null : _openPasteDialog,
                      icon: const Icon(Icons.paste_outlined, size: 18),
                      label: Text(l10n.pasteQrButton),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ModeTogglePill extends StatelessWidget {
  const _ModeTogglePill({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color:
              isSelected ? MonoRedTokens.accentWhite : Colors.transparent,
          borderRadius: BorderRadius.circular(MonoRedTokens.pillRadius),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected
                  ? MonoRedTokens.onAccentWhite
                  : MonoRedTokens.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected
                    ? MonoRedTokens.onAccentWhite
                    : MonoRedTokens.textSecondary,
                fontWeight: FontWeight.w700,
                fontSize: MonoRedTokens.captionSize,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScannerFramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final basePaint = Paint()
      ..color = MonoRedTokens.textPrimary.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(20),
    );
    canvas.drawRRect(rrect, basePaint);

    final cornerPaint = Paint()
      ..color = MonoRedTokens.accentRed
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    const c = 28.0;
    const r = 20.0;
    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(0, c)
        ..lineTo(0, r)
        ..quadraticBezierTo(0, 0, r, 0)
        ..lineTo(c, 0),
      cornerPaint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - c, 0)
        ..lineTo(size.width - r, 0)
        ..quadraticBezierTo(size.width, 0, size.width, r)
        ..lineTo(size.width, c),
      cornerPaint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height - c)
        ..lineTo(0, size.height - r)
        ..quadraticBezierTo(0, size.height, r, size.height)
        ..lineTo(c, size.height),
      cornerPaint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - c, size.height)
        ..lineTo(size.width - r, size.height)
        ..quadraticBezierTo(
          size.width,
          size.height,
          size.width,
          size.height - r,
        )
        ..lineTo(size.width, size.height - c),
      cornerPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PasteKhqrDialog extends StatefulWidget {
  const _PasteKhqrDialog();

  @override
  State<_PasteKhqrDialog> createState() => _PasteKhqrDialogState();
}

class _PasteKhqrDialogState extends State<_PasteKhqrDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      backgroundColor: MonoRedTokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MonoRedTokens.cardRadius),
        side: const BorderSide(color: MonoRedTokens.border),
      ),
      title: Text(
        l10n.pasteQrDialogTitle,
        style: const TextStyle(color: MonoRedTokens.textPrimary),
      ),
      content: TextField(
        controller: _controller,
        maxLines: 3,
        style: const TextStyle(color: MonoRedTokens.textPrimary),
        decoration: InputDecoration(
          hintText: l10n.pasteQrHint,
          hintStyle: const TextStyle(color: MonoRedTokens.textMuted),
          filled: true,
          fillColor: MonoRedTokens.surfaceElevated,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(MonoRedTokens.inputRadius),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            l10n.cancelButton,
            style: const TextStyle(color: MonoRedTokens.textSecondary),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: MonoRedTokens.accentRed,
            foregroundColor: MonoRedTokens.onAccentRed,
          ),
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: Text(l10n.lookupRecipientButton),
        ),
      ],
    );
  }
}
