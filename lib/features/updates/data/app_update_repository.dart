import 'dart:async';
import 'dart:io';

import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class AppVersionInfo {
  const AppVersionInfo({
    required this.versionName,
    required this.buildNumber,
  });

  final String versionName;
  final int buildNumber;
}

class OtaPatchState {
  const OtaPatchState({
    required this.isAvailable,
    required this.status,
    this.currentPatchNumber,
    this.nextPatchNumber,
  });

  const OtaPatchState.unavailable()
      : isAvailable = false,
        status = UpdateStatus.unavailable,
        currentPatchNumber = null,
        nextPatchNumber = null;

  final bool isAvailable;
  final UpdateStatus status;
  final int? currentPatchNumber;
  final int? nextPatchNumber;

  bool get isRestartRequired => status == UpdateStatus.restartRequired;
  bool get isOutdated => status == UpdateStatus.outdated;
}

class RemoteAppRelease {
  const RemoteAppRelease({
    required this.versionName,
    required this.buildNumber,
    required this.minSupportedBuild,
    required this.apkUrl,
    required this.isForceUpdate,
    this.otaPatchTag,
    this.releaseNotesKm,
    this.releaseNotesEn,
  });

  final String versionName;
  final int buildNumber;
  final int minSupportedBuild;
  final String apkUrl;
  final bool isForceUpdate;
  final String? otaPatchTag;
  final String? releaseNotesKm;
  final String? releaseNotesEn;

  factory RemoteAppRelease.fromJson(Map<String, dynamic> json) {
    return RemoteAppRelease(
      versionName: (json['version_name'] ?? '1.0.0').toString(),
      buildNumber: (json['build_number'] as num?)?.toInt() ?? 1,
      minSupportedBuild: (json['min_supported_build'] as num?)?.toInt() ?? 1,
      apkUrl: (json['apk_url'] ?? '').toString(),
      isForceUpdate: (json['is_force_update'] as bool?) ?? false,
      otaPatchTag: json['ota_patch_tag']?.toString(),
      releaseNotesKm: json['release_notes_km']?.toString(),
      releaseNotesEn: json['release_notes_en']?.toString(),
    );
  }
}

class AppUpdateCheckResult {
  const AppUpdateCheckResult({
    required this.installed,
    this.latest,
    this.ota = const OtaPatchState.unavailable(),
  });

  final AppVersionInfo installed;
  final RemoteAppRelease? latest;
  final OtaPatchState ota;

  bool get hasNewerApk =>
      latest != null &&
      latest!.apkUrl.trim().isNotEmpty &&
      latest!.buildNumber > installed.buildNumber;

  bool get isMandatoryUpdate =>
      hasNewerApk &&
      (latest!.isForceUpdate || installed.buildNumber < latest!.minSupportedBuild);

  bool get isOtaRestartRequired => ota.isRestartRequired;
}

enum ApkInstallOutcome {
  started,
  installed,
  needsPermission,
  failed,
}

class ApkInstallResult {
  const ApkInstallResult({
    required this.outcome,
    this.errorDetail,
  });

  final ApkInstallOutcome outcome;
  final String? errorDetail;
}

class AppUpdateRepository {
  AppUpdateRepository(this._client, {ShorebirdUpdater? updater})
      : _updater = updater ?? ShorebirdUpdater();

  static const _channel = MethodChannel('com.demobank.demo_bank_app/app_update');
  final SupabaseClient? _client;
  final ShorebirdUpdater _updater;
  int? _pendingExpectedBuild;

  /// Records the remote release build number expected for the next install so
  /// mismatched or stale server APKs are rejected before installation.
  void setExpectedBuildNumber(int? buildNumber) {
    _pendingExpectedBuild = buildNumber;
  }

  Future<AppVersionInfo> getInstalledVersion() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const AppVersionInfo(versionName: '1.0.0', buildNumber: 1);
    }

    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>('getVersionInfo');
      if (raw != null) {
        final name = (raw['versionName'] ?? '1.0.0').toString();
        final build = (raw['buildNumber'] as num?)?.toInt() ?? 1;
        return AppVersionInfo(versionName: name, buildNumber: build);
      }
    } catch (_) {
      // Fallback safely in tests or unsupported environments.
    }
    return const AppVersionInfo(versionName: '1.0.0', buildNumber: 1);
  }

  Future<OtaPatchState> checkOtaPatch({bool downloadIfAvailable = true}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const OtaPatchState.unavailable();
    }

    try {
      if (!_updater.isAvailable) {
        return const OtaPatchState.unavailable();
      }

      final currentPatch = await _updater.readCurrentPatch();
      var status = await _updater.checkForUpdate(track: UpdateTrack.stable);

      if (status == UpdateStatus.outdated && downloadIfAvailable) {
        try {
          await _updater.update(track: UpdateTrack.stable);
          status = await _updater.checkForUpdate(track: UpdateTrack.stable);
        } on UpdateException {
          // Non-fatal: next launch or manual retry can try again.
        }
      }

      final nextPatch = await _updater.readNextPatch();
      return OtaPatchState(
        isAvailable: true,
        status: status,
        currentPatchNumber: currentPatch?.number,
        nextPatchNumber: nextPatch?.number,
      );
    } catch (_) {
      return const OtaPatchState.unavailable();
    }
  }

  Future<AppUpdateCheckResult> checkForUpdate({
    bool downloadOtaIfAvailable = true,
  }) async {
    final installed = await getInstalledVersion();
    final otaFuture = checkOtaPatch(downloadIfAvailable: downloadOtaIfAvailable);

    RemoteAppRelease? latest;
    final client = _client;
    if (client != null) {
      try {
        final raw = await client.rpc(
          'get_latest_app_release',
          params: {'p_platform': 'android'},
        );
        if (raw is Map) {
          latest = RemoteAppRelease.fromJson(Map<String, dynamic>.from(raw));
        }
      } catch (_) {
        // Non-fatal: app stays usable offline or before SQL migration runs.
      }
    }

    final ota = await otaFuture;
    return AppUpdateCheckResult(installed: installed, latest: latest, ota: ota);
  }

  Uri _prepareDownloadUri(String rawUrl) {
    final trimmed = rawUrl.trim();
    final uri = Uri.parse(trimmed);
    if (uri.path.contains('/storage/v1/object/public/') &&
        !uri.queryParameters.containsKey('download')) {
      final qp = Map<String, String>.from(uri.queryParameters)
        ..['download'] = 'demo-bank-update.apk';
      return uri.replace(queryParameters: qp);
    }
    return uri;
  }

  Future<bool> canInstallPackages() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      final allowed = await _channel.invokeMethod<bool>('canInstallPackages');
      return allowed ?? true;
    } on MissingPluginException {
      return true;
    } catch (_) {
      return true;
    }
  }

  Future<Directory> _getUpdatesDirectory() async {
    try {
      final supportDir = await getApplicationSupportDirectory();
      final updatesDir = Directory('${supportDir.path}/updates');
      if (!await updatesDir.exists()) {
        await updatesDir.create(recursive: true);
      }
      // Best-effort cleanup of legacy cache directory files so storage stays clean.
      unawaited(_cleanupLegacyCacheUpdates());
      return updatesDir;
    } catch (_) {
      final tempDir = await getTemporaryDirectory();
      final updatesDir = Directory('${tempDir.path}/updates');
      if (!await updatesDir.exists()) {
        await updatesDir.create(recursive: true);
      }
      return updatesDir;
    }
  }

  Future<void> _cleanupLegacyCacheUpdates() async {
    try {
      final tempDir = await getTemporaryDirectory();
      final legacyDir = Directory('${tempDir.path}/updates');
      if (await legacyDir.exists()) {
        await legacyDir.delete(recursive: true);
      }
    } catch (_) {}
  }

  int _resolveExpectedTotal(HttpClientResponse response, int existingBytes) {
    final contentRange = response.headers.value(HttpHeaders.contentRangeHeader);
    if (contentRange != null) {
      final match = RegExp(r'bytes\s+\d+-\d+/(\d+)').firstMatch(contentRange);
      if (match != null) {
        final total = int.tryParse(match.group(1)!);
        if (total != null && total > 0) return total;
      }
    }
    final remaining = response.contentLength;
    return remaining > 0 ? existingBytes + remaining : -1;
  }

  Future<String?> _verifyNativeApk(
    String filePath, {
    int? expectedBuildNumber,
  }) async {
    try {
      await _channel.invokeMethod<String>('verifyApk', {
        'filePath': filePath,
        if (expectedBuildNumber != null && expectedBuildNumber > 0)
          'expectedBuildNumber': expectedBuildNumber,
      });
      return null;
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      return e.message ?? e.code;
    } catch (_) {
      return null;
    }
  }

  Future<({File? file, String? fatalError})> _getCachedValidApk(
    String url, {
    int? expectedBuildNumber,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return (file: null, fatalError: null);
    }
    try {
      final updatesDir = await _getUpdatesDirectory();
      final apkFile = File('${updatesDir.path}/demo-bank-update.apk');
      final metaFile = File('${updatesDir.path}/demo-bank-update.url');
      if (!await apkFile.exists() || !await metaFile.exists()) {
        return (file: null, fatalError: null);
      }

      final metaRaw = (await metaFile.readAsString()).trim();
      final parts = metaRaw.split('|');
      final savedUrl = parts.isNotEmpty ? parts[0] : metaRaw;
      final expectedBytes =
          parts.length >= 2 ? int.tryParse(parts[1]) ?? -1 : -1;
      final savedBuild =
          parts.length >= 3 ? int.tryParse(parts[2]) ?? -1 : -1;

      if (savedUrl != url.trim()) return (file: null, fatalError: null);
      if (expectedBuildNumber != null &&
          expectedBuildNumber > 0 &&
          savedBuild > 0 &&
          savedBuild != expectedBuildNumber) {
        await apkFile.delete();
        await metaFile.delete();
        return (file: null, fatalError: null);
      }

      final len = await apkFile.length();
      if (len < 1024 * 1024 || (expectedBytes > 0 && len != expectedBytes)) {
        await apkFile.delete();
        await metaFile.delete();
        return (file: null, fatalError: null);
      }

      final header = await apkFile.openRead(0, 2).first;
      if (header.length < 2 || header[0] != 0x50 || header[1] != 0x4B) {
        await apkFile.delete();
        await metaFile.delete();
        return (file: null, fatalError: null);
      }

      final nativeErr = await _verifyNativeApk(
        apkFile.path,
        expectedBuildNumber: expectedBuildNumber,
      );
      if (nativeErr != null) {
        final isPermanentCompatibilityErr =
            nativeErr.contains('signing key') ||
            nativeErr.contains('older than installed') ||
            nativeErr.contains('Server APK is build');
        if (!await apkFile.exists()) {
          await metaFile.delete().catchError((_) => metaFile);
          return (
            file: null,
            fatalError: isPermanentCompatibilityErr ? nativeErr : null,
          );
        }
        if (isPermanentCompatibilityErr) {
          return (file: null, fatalError: nativeErr);
        }
        await apkFile.delete();
        await metaFile.delete();
        return (file: null, fatalError: null);
      }

      return (file: apkFile, fatalError: null);
    } catch (_) {
      return (file: null, fatalError: null);
    }
  }

  Future<ApkInstallResult> _invokeNativeInstall(
    File apkFile, {
    int? expectedBuildNumber,
  }) async {
    final status = await _channel.invokeMethod<String>(
      'installApk',
      {
        'filePath': apkFile.path,
        if (expectedBuildNumber != null && expectedBuildNumber > 0)
          'expectedBuildNumber': expectedBuildNumber,
      },
    );
    if (status == 'NEEDS_PERMISSION') {
      return const ApkInstallResult(outcome: ApkInstallOutcome.needsPermission);
    }
    if (status == 'INSTALLED') {
      return const ApkInstallResult(outcome: ApkInstallOutcome.installed);
    }
    return ApkInstallResult(
      outcome: status == 'STARTED'
          ? ApkInstallOutcome.started
          : ApkInstallOutcome.failed,
    );
  }

  Future<ApkInstallResult> downloadAndInstallApk(
    String rawUrl, {
    void Function(int receivedBytes, int totalBytes)? onProgress,
  }) async {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty || kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return const ApkInstallResult(outcome: ApkInstallOutcome.failed);
    }

    try {
      try {
        final allowed = await _channel.invokeMethod<bool>(
          'requestInstallPermission',
        );
        if (allowed == false) {
          return const ApkInstallResult(
            outcome: ApkInstallOutcome.needsPermission,
          );
        }
      } on MissingPluginException {
        // Proceed in tests where native platform channel is unavailable.
      } catch (_) {
        // Fallback to post-download install check on older OEM wrappers.
      }

      final expectedBuild = _pendingExpectedBuild;
      final cached = await _getCachedValidApk(
        trimmed,
        expectedBuildNumber: expectedBuild,
      );
      if (cached.fatalError != null) {
        return ApkInstallResult(
          outcome: ApkInstallOutcome.failed,
          errorDetail: cached.fatalError,
        );
      }
      if (cached.file != null) {
        onProgress?.call(1, 1);
        return await _invokeNativeInstall(
          cached.file!,
          expectedBuildNumber: expectedBuild,
        );
      }

      final updatesDir = await _getUpdatesDirectory();
      final apkFile = File('${updatesDir.path}/demo-bank-update.apk');
      final tmpFile = File('${updatesDir.path}/demo-bank-update.apk.part');
      final metaFile = File('${updatesDir.path}/demo-bank-update.url');
      final urlFile = File('${updatesDir.path}/demo-bank-update.part.url');

      // Reset stale partial file if URL changed
      if (await urlFile.exists()) {
        final prevPartUrl = (await urlFile.readAsString()).trim();
        if (prevPartUrl != trimmed && await tmpFile.exists()) {
          await tmpFile.delete();
        }
      }
      await urlFile.writeAsString(trimmed, flush: true);

      final downloadUri = _prepareDownloadUri(trimmed);
      Object? lastDownloadError;
      var downloaded = false;
      var verifiedTotalBytes = -1;

      for (var attempt = 1; attempt <= 5 && !downloaded; attempt++) {
        final http = HttpClient()
          ..connectionTimeout = const Duration(seconds: 20)
          ..autoUncompress = false;
        try {
          var existingBytes = await tmpFile.exists() ? await tmpFile.length() : 0;
          final request = await http
              .getUrl(downloadUri)
              .timeout(const Duration(seconds: 25));
          if (existingBytes > 0) {
            request.headers.set(HttpHeaders.rangeHeader, 'bytes=$existingBytes-');
          }

          final response = await request
              .close()
              .timeout(const Duration(seconds: 30));

          if (response.statusCode == 416) {
            // Range unsatisfied (likely stale partial file); restart cleanly.
            if (await tmpFile.exists()) await tmpFile.delete();
            continue;
          }
          if (response.statusCode < 200 || response.statusCode >= 300) {
            lastDownloadError = 'HTTP ${response.statusCode}';
            if (response.statusCode >= 400 && response.statusCode < 500) {
              return ApkInstallResult(
                outcome: ApkInstallOutcome.failed,
                errorDetail: lastDownloadError.toString(),
              );
            }
            continue;
          }

          final isPartial = response.statusCode == 206 && existingBytes > 0;
          if (!isPartial && existingBytes > 0) {
            if (await tmpFile.exists()) await tmpFile.delete();
            existingBytes = 0;
          }

          final total = _resolveExpectedTotal(response, existingBytes);
          var received = existingBytes;
          var lastReportedAt = DateTime.fromMillisecondsSinceEpoch(0);
          onProgress?.call(received, total);

          final sink = tmpFile.openWrite(
            mode: isPartial ? FileMode.append : FileMode.write,
          );
          try {
            await for (final chunk
                in response.timeout(const Duration(seconds: 45))) {
              sink.add(chunk);
              received += chunk.length;
              final now = DateTime.now();
              if ((total > 0 && received == total) ||
                  now.difference(lastReportedAt).inMilliseconds >= 120) {
                lastReportedAt = now;
                onProgress?.call(received, total);
              }
            }
            await sink.flush();
          } finally {
            await sink.close();
          }

          // Reject early TCP/HTTP2 EOF truncation before marking complete!
          if (total > 0 && received < total) {
            throw HttpException(
              'Download interrupted at $received / $total bytes',
            );
          }

          onProgress?.call(received, total);
          verifiedTotalBytes = total > 0 ? total : received;
          downloaded = true;
        } catch (e) {
          lastDownloadError = e;
          if (attempt < 5) {
            await Future<void>.delayed(Duration(milliseconds: 500 * attempt));
          }
        } finally {
          http.close(force: true);
        }
      }

      if (!downloaded) {
        return ApkInstallResult(
          outcome: ApkInstallOutcome.failed,
          errorDetail: lastDownloadError?.toString() ?? 'Download interrupted',
        );
      }

      final length = await tmpFile.length();
      final header = await tmpFile.openRead(0, 2).first;
      if (length < 1024 * 1024 ||
          header.length < 2 ||
          header[0] != 0x50 ||
          header[1] != 0x4B) {
        if (await tmpFile.exists()) await tmpFile.delete();
        return const ApkInstallResult(
          outcome: ApkInstallOutcome.failed,
          errorDetail: 'Invalid APK binary',
        );
      }

      final nativeErr = await _verifyNativeApk(
        tmpFile.path,
        expectedBuildNumber: expectedBuild,
      );
      if (nativeErr != null) {
        if (!await tmpFile.exists()) {
          return ApkInstallResult(
            outcome: ApkInstallOutcome.failed,
            errorDetail: nativeErr,
          );
        }
        return ApkInstallResult(
          outcome: ApkInstallOutcome.failed,
          errorDetail: nativeErr,
        );
      }

      if (await apkFile.exists()) await apkFile.delete();
      await tmpFile.rename(apkFile.path);
      if (await urlFile.exists()) await urlFile.delete();
      final cachedSize = verifiedTotalBytes > 0 ? verifiedTotalBytes : length;
      await metaFile.writeAsString(
        '$trimmed|$cachedSize|${expectedBuild ?? 0}',
        flush: true,
      );

      return await _invokeNativeInstall(
        apkFile,
        expectedBuildNumber: expectedBuild,
      );
    } catch (e) {
      final detail = e is PlatformException ? (e.message ?? e.code) : e.toString();
      return ApkInstallResult(
        outcome: ApkInstallOutcome.failed,
        errorDetail: detail,
      );
    }
  }

  Future<bool> restartApp() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('restartApp');
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> openDownloadUrl(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return false;
    Uri uri;
    try {
      uri = _prepareDownloadUri(trimmed);
    } catch (_) {
      return false;
    }

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (launched) return true;
    } catch (_) {
      // Fall through to native channel / share sheet.
    }

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final ok = await _channel.invokeMethod<bool>(
          'openUpdateUrl',
          {'url': uri.toString()},
        );
        if (ok == true) return true;
      } catch (_) {}
    }

    try {
      await SharePlus.instance.share(ShareParams(uri: uri));
      return true;
    } catch (_) {
      return false;
    }
  }
}

final appUpdateRepositoryProvider = Provider<AppUpdateRepository>((ref) {
  final initState = ref.watch(supabaseInitStateProvider);
  if (initState is SupabaseInitReady) {
    return AppUpdateRepository(Supabase.instance.client);
  }
  return AppUpdateRepository(null);
});
