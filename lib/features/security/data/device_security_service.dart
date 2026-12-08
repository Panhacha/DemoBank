import 'dart:io';

import 'package:demo_bank_app/core/security/secure_storage_service.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

const String _kBiometricUnlockSecretKey = 'demo_bank_biometric_unlock_secret';

/// Platform security helper handling:
/// 1. Android `FLAG_SECURE` screenshot blocking on sensitive screens
/// 2. Rooted / jailbroken device detection (demo: warns, never blocks)
/// 3. Local biometric keystore unlock secret (biometric data NEVER leaves device)
class DeviceSecurityService {
  DeviceSecurityService({
    SecureStorageService? secureStorage,
    DeviceInfoPlugin? deviceInfo,
  })  : _secureStorage = secureStorage ?? FlutterSecureStorageService(),
        _deviceInfo = deviceInfo ?? DeviceInfoPlugin();

  static const MethodChannel _channel =
      MethodChannel('com.demobank.demo_bank_app/security');

  final SecureStorageService _secureStorage;
  final DeviceInfoPlugin _deviceInfo;

  /// Enables/disables OS screenshot & recent-apps snapshot protection (`FLAG_SECURE`).
  Future<void> setSecureScreen(bool secure) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<bool>('setSecureScreen', {'secure': secure});
    } catch (_) {
      // Safe no-op in unit tests / unsupported platforms.
    }
  }

  /// Checks common root/jailbreak indicators. Used for a non-blocking demo warning.
  Future<bool> isDeviceRootedOrJailbroken() async {
    if (kIsWeb) return false;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final rooted = await _channel.invokeMethod<bool>('isDeviceRooted');
        return rooted == true;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        const jailbreakPaths = [
          '/Applications/Cydia.app',
          '/Library/MobileSubstrate/MobileSubstrate.dylib',
          '/bin/bash',
          '/usr/sbin/sshd',
          '/etc/apt',
          '/private/var/lib/apt/',
        ];
        for (final path in jailbreakPaths) {
          if (File(path).existsSync()) return true;
        }
      }
    } catch (_) {
      return false;
    }
    return false;
  }

  /// Stores a random local unlock secret inside platform Keystore/Keychain when
  /// biometrics are enabled. Biometric verification releases this local secret
  /// only — raw biometric data never touches our backend.
  Future<void> provisionBiometricUnlockSecret() async {
    final secret = const Uuid().v4();
    await _secureStorage.write(_kBiometricUnlockSecretKey, secret);
  }

  Future<bool> hasBiometricUnlockSecret() async {
    final secret = await _secureStorage.read(_kBiometricUnlockSecretKey);
    return secret != null && secret.isNotEmpty;
  }

  Future<void> clearBiometricUnlockSecret() async {
    await _secureStorage.delete(_kBiometricUnlockSecretKey);
  }

  /// Safe non-PII device metadata for diagnostics and Phase 3 device registry.
  Future<Map<String, String>> readDeviceSummary() async {
    try {
      if (kIsWeb) {
        return {
          'platform': 'web',
          'name': 'Web Browser',
          'model': 'Web Browser',
        };
      }
      if (defaultTargetPlatform == TargetPlatform.android) {
        final info = await _deviceInfo.androidInfo;
        final brand = info.brand.trim();
        final rawModel = info.model.trim();
        final brandModel = [
          if (brand.isNotEmpty) brand,
          if (rawModel.isNotEmpty &&
              !rawModel.toLowerCase().startsWith(brand.toLowerCase()))
            rawModel,
        ].join(' ').trim();
        final effectiveModel =
            brandModel.isNotEmpty ? brandModel : rawModel;
        final customName = info.name.trim();
        final displayName = customName.isNotEmpty &&
                customName.toLowerCase() != effectiveModel.toLowerCase() &&
                customName.toLowerCase() != rawModel.toLowerCase()
            ? '$customName ($effectiveModel)'
            : (effectiveModel.isNotEmpty ? effectiveModel : customName);

        return {
          'platform': 'android',
          'name': displayName.isNotEmpty ? displayName : 'Android Device',
          'model': effectiveModel.isNotEmpty ? effectiveModel : 'Android',
          'os_version': 'Android ${info.version.release}',
        };
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final info = await _deviceInfo.iosInfo;
        final customName = info.name.trim();
        final modelLabel = info.modelName.trim().isNotEmpty
            ? info.modelName.trim()
            : info.utsname.machine;
        final displayName = customName.isNotEmpty &&
                customName.toLowerCase() != modelLabel.toLowerCase()
            ? '$customName ($modelLabel)'
            : modelLabel;
        return {
          'platform': 'ios',
          'name': displayName.isNotEmpty ? displayName : 'iPhone',
          'model': modelLabel,
          'os_version': 'iOS ${info.systemVersion}',
        };
      }
    } catch (_) {}
    return {
      'platform': defaultTargetPlatform.name,
      'name': 'Demo Device',
      'model': 'Demo Device',
    };
  }
}

