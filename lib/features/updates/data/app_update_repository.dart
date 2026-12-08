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

  Future<File?> _getCachedValidApk(String url) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final tempDir = await getTemporaryDirectory();
      final updatesDir = Directory('${tempDir.path}/updates');
      final apkFile = File('${updatesDir.path}/demo-bank-update.apk');
      final metaFile = File('${updatesDir.path}/demo-bank-update.url');
      if (!await apkFile.exists() || !await metaFile.exists()) return null;

      final savedUrl = (await metaFile.readAsString()).trim();
      if (savedUrl != url.trim()) return null;

      final len = await apkFile.length();
      if (len < 1024 * 1024) return null;

      final header = await apkFile.openRead(0, 2).first;
      if (header.length < 2 || header[0] != 0x50 || header[1] != 0x4B) {
        return null;
      }
      return apkFile;
    } catch (_) {
      return null;
    }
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
      final existing = await _getCachedValidApk(trimmed);
      if (existing != null) {
        onProgress?.call(1, 1);
        final status = await _channel.invokeMethod<String>(
          'installApk',
          {'filePath': existing.path},
        );
        if (status == 'NEEDS_PERMISSION') {
          return const ApkInstallResult(outcome: ApkInstallOutcome.needsPermission);
        }
        return ApkInstallResult(
          outcome: status == 'STARTED'
              ? ApkInstallOutcome.started
              : ApkInstallOutcome.failed,
        );
      }

      final tempDir = await getTemporaryDirectory();
      final updatesDir = Directory('${tempDir.path}/updates');
      if (!await updatesDir.exists()) {
        await updatesDir.create(recursive: true);
      }

      final apkFile = File('${updatesDir.path}/demo-bank-update.apk');
      final tmpFile = File('${updatesDir.path}/demo-bank-update.apk.part');
      final metaFile = File('${updatesDir.path}/demo-bank-update.url');
      if (await tmpFile.exists()) await tmpFile.delete();

      final downloadUri = _prepareDownloadUri(trimmed);
      final http = HttpClient()..connectionTimeout = const Duration(seconds: 20);
      try {
        final request = await http.getUrl(downloadUri);
        final response = await request.close();
        if (response.statusCode < 200 || response.statusCode >= 300) {
          return ApkInstallResult(
            outcome: ApkInstallOutcome.failed,
            errorDetail: 'HTTP ${response.statusCode}',
          );
        }

        final total = response.contentLength;
        var received = 0;
        final sink = tmpFile.openWrite();
        try {
          await for (final chunk in response) {
            sink.add(chunk);
            received += chunk.length;
            onProgress?.call(received, total);
          }
          await sink.flush();
        } finally {
          await sink.close();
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

        if (await apkFile.exists()) await apkFile.delete();
        await tmpFile.rename(apkFile.path);
        await metaFile.writeAsString(trimmed, flush: true);
      } finally {
        http.close(force: true);
      }

      final status = await _channel.invokeMethod<String>(
        'installApk',
        {'filePath': apkFile.path},
      );
      if (status == 'NEEDS_PERMISSION') {
        return const ApkInstallResult(outcome: ApkInstallOutcome.needsPermission);
      }
      return ApkInstallResult(
        outcome: status == 'STARTED'
            ? ApkInstallOutcome.started
            : ApkInstallOutcome.failed,
      );
    } catch (e) {
      return ApkInstallResult(
        outcome: ApkInstallOutcome.failed,
        errorDetail: e.toString(),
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
