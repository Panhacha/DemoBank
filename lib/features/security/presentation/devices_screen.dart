import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/features/security/domain/device_models.dart';
import 'package:demo_bank_app/features/security/domain/security_models.dart';
import 'package:demo_bank_app/features/security/presentation/device_providers.dart';
import 'package:demo_bank_app/features/security/presentation/widgets/step_up_auth_sheet.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Device Management & Single-Active-Device Control Screen (Module 8 Phase 3).
class DevicesScreen extends ConsumerStatefulWidget {
  const DevicesScreen({super.key});

  @override
  ConsumerState<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends ConsumerState<DevicesScreen> {
  bool _busy = false;

  Future<void> _trustDevice(RegisteredDevice device, bool isKm) async {
    final stepUp = await StepUpAuthSheet.requireStepUp(
      context,
      ref,
      actionScope: 'trust_device',
      subtitleKm: 'ផ្ទៀងផ្ទាត់ PIN ដើម្បីទុកចិត្តឧបករណ៍ "${device.name}"។',
      subtitleEn: 'Verify PIN to mark "${device.name}" as trusted.',
      forceFresh: true,
    );
    if (stepUp == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await ref.read(deviceRepositoryProvider).trustDevice(
            deviceId: device.deviceId,
            stepUpToken: stepUp.token,
          );
      await ref.read(myDevicesProvider.notifier).refresh();
      _snack(
        isKm
            ? 'បានទុកចិត្តឧបករណ៍! (ដែនកំណត់ការពារ 24 ម៉ោងត្រូវបានអនុវត្ត)'
            : 'Device marked trusted! (24h cooling-off transfer limit active)',
      );
    } on SecurityFailure catch (f) {
      _snack(f.localizedMessage(isKm: isKm), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeOrBlock(
    RegisteredDevice device, {
    required bool block,
    required bool isKm,
  }) async {
    final stepUp = await StepUpAuthSheet.requireStepUp(
      context,
      ref,
      actionScope: block ? 'block_device' : 'remove_device',
      subtitleKm: block
          ? 'ផ្ទៀងផ្ទាត់ PIN ដើម្បីបិទឧបករណ៍ "${device.name}" ជាអចិន្ត្រៃយ៍។'
          : 'ផ្ទៀងផ្ទាត់ PIN ដើម្បីលុប និងចាកចេញពីឧបករណ៍ "${device.name}"។',
      subtitleEn: block
          ? 'Verify PIN to block "${device.name}" from signing in again.'
          : 'Verify PIN to remove and remotely sign out "${device.name}".',
      forceFresh: true,
    );
    if (stepUp == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final repo = ref.read(deviceRepositoryProvider);
      if (block) {
        await repo.blockDevice(id: device.id, stepUpToken: stepUp.token);
      } else {
        await repo.removeDevice(id: device.id, stepUpToken: stepUp.token);
      }
      await ref.read(myDevicesProvider.notifier).refresh();
      _snack(
        block
            ? (isKm ? 'បានបិទឧបករណ៍ជោគជ័យ' : 'Device blocked & signed out')
            : (isKm ? 'បានលុបឧបករណ៍ជោគជ័យ' : 'Device removed & signed out'),
      );
    } on SecurityFailure catch (f) {
      _snack(f.localizedMessage(isKm: isKm), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logoutAllOthers(String currentDeviceId, bool isKm) async {
    final stepUp = await StepUpAuthSheet.requireStepUp(
      context,
      ref,
      actionScope: 'revoke_other_sessions',
      subtitleKm: 'ផ្ទៀងផ្ទាត់ PIN ដើម្បីចាកចេញពីឧបករណ៍ផ្សេងទាំងអស់។',
      subtitleEn: 'Verify PIN to sign out of all other devices.',
      forceFresh: true,
    );
    if (stepUp == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final count = await ref
          .read(deviceRepositoryProvider)
          .revokeAllOtherDevices(
            currentDeviceId: currentDeviceId,
            stepUpToken: stepUp.token,
          );
      await ref.read(myDevicesProvider.notifier).refresh();
      _snack(
        isKm
            ? 'បានចាកចេញពីឧបករណ៍ផ្សេងចំនួន $count ដោយជោគជ័យ!'
            : 'Signed out $count other device(s)!',
      );
    } on SecurityFailure catch (f) {
      _snack(f.localizedMessage(isKm: isKm), isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError ? const Color(0xFFB91C1C) : null,
          content: Text(msg),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final localeCode = ref.watch(localeProvider).languageCode;
    final isKm = localeCode == 'km';
    final devicesAsync = ref.watch(myDevicesProvider);
    final currentDeviceId =
        ref.watch(currentDeviceIdProvider).asData?.value ?? '';

    return Scaffold(
      appBar: AppBar(
        title: Text(isKm ? 'គ្រប់គ្រងឧបករណ៍' : 'Trusted Devices'),
      ),
      body: devicesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) {
          final f = err is SecurityFailure
              ? err
              : const SecurityFailure(SecurityFailureCode.unknown);
          final isOffline = f.code == SecurityFailureCode.network;
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isOffline
                        ? Icons.wifi_off_rounded
                        : Icons.error_outline_rounded,
                    size: 50,
                    color: isOffline
                        ? const Color(0xFF64748B)
                        : const Color(0xFFEF4444),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isOffline
                        ? (isKm ? 'គ្មានការភ្ជាប់អ៊ីនធឺណិត' : 'You are offline')
                        : f.localizedMessage(isKm: isKm),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: () =>
                        ref.read(myDevicesProvider.notifier).refresh(),
                    child: Text(isKm ? 'ព្យាយាមម្តងទៀត' : 'Try again'),
                  ),
                ],
              ),
            ),
          );
        },
        data: (devices) {
          return RefreshIndicator(
            onRefresh: () => ref.read(myDevicesProvider.notifier).refresh(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                // Strict 1-Account = 1-Device policy banner
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFF10B981).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.phonelink_lock_rounded,
                        color: Color(0xFF10B981),
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isKm
                                  ? 'គោលការណ៍ 1 គណនី = 1 ឧបករណ៍តែប៉ុណ្ណោះ'
                                  : 'Strict Single-Device Protection Active',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF10B981),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              isKm
                                  ? 'គណនីធនាគារមួយមិនអាចប្រើលើ 2 ឧបករណ៍ក្នុងពេលតែមួយបានជាដាច់ខាត។ បើចូលលើឧបករណ៍ថ្មី ឧបករណ៍ចាស់នឹងត្រូវចាកចេញភ្លាមៗដោយស្វ័យប្រវត្តិ។'
                                  : 'Only one device can be signed in at a time. Signing in on a new device immediately signs out the previous device.',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                if (devices.isEmpty)
                  GlassContainer(
                    borderRadius: 18,
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      isKm
                          ? 'មិនទាន់មានឧបករណ៍បានចុះឈ្មោះទេ។'
                          : 'No registered devices yet.',
                      textAlign: TextAlign.center,
                    ),
                  )
                else
                  for (final d in devices) ...[
                    _DeviceCard(
                      device: d,
                      isThisDevice: d.deviceId == currentDeviceId,
                      localeCode: localeCode,
                      isKm: isKm,
                      isDark: isDark,
                      busy: _busy,
                      onTrust: d.status == DeviceStatus.pending
                          ? () => _trustDevice(d, isKm)
                          : null,
                      onRemove: d.deviceId != currentDeviceId
                          ? () => _removeOrBlock(d, block: false, isKm: isKm)
                          : null,
                      onBlock: d.deviceId != currentDeviceId &&
                              d.status != DeviceStatus.blocked
                          ? () => _removeOrBlock(d, block: true, isKm: isKm)
                          : null,
                    ),
                    const SizedBox(height: 10),
                  ],

                const SizedBox(height: 10),
                OutlinedButton.icon(
                  key: const ValueKey('devices-logout-others-btn'),
                  onPressed: _busy
                      ? null
                      : () => _logoutAllOthers(currentDeviceId, isKm),
                  icon: const Icon(
                    Icons.logout_rounded,
                    color: Color(0xFFEF4444),
                  ),
                  label: Text(
                    isKm
                        ? 'ចាកចេញពីឧបករណ៍ផ្សេងទាំងអស់'
                        : 'Log out of all other devices',
                    style: const TextStyle(color: Color(0xFFEF4444)),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({
    required this.device,
    required this.isThisDevice,
    required this.localeCode,
    required this.isKm,
    required this.isDark,
    required this.busy,
    this.onTrust,
    this.onRemove,
    this.onBlock,
  });

  final RegisteredDevice device;
  final bool isThisDevice;
  final String localeCode;
  final bool isKm;
  final bool isDark;
  final bool busy;
  final VoidCallback? onTrust;
  final VoidCallback? onRemove;
  final VoidCallback? onBlock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lastSeenStr =
        DateFormat.MMMd(localeCode).add_jm().format(device.lastSeenAt.toLocal());

    final statusColor = switch (device.status) {
      DeviceStatus.trusted => const Color(0xFF10B981),
      DeviceStatus.pending => const Color(0xFF60A5FA),
      DeviceStatus.blocked => const Color(0xFFEF4444),
      DeviceStatus.removed => Colors.grey,
    };

    final statusLabel = switch (device.status) {
      DeviceStatus.trusted => isKm ? 'ទុកចិត្ត' : 'Trusted',
      DeviceStatus.pending => isKm ? 'រង់ចាំផ្ទៀងផ្ទាត់' : 'Pending',
      DeviceStatus.blocked => isKm ? 'បានបិទ' : 'Blocked',
      DeviceStatus.removed => isKm ? 'បានលុប' : 'Removed',
    };

    return GlassContainer(
      borderRadius: 18,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: statusColor.withValues(alpha: 0.16),
                child: Icon(
                  device.platform == 'ios'
                      ? Icons.phone_iphone_rounded
                      : Icons.phone_android_rounded,
                  color: statusColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            device.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (isThisDevice)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              isKm ? 'ឧបករណ៍នេះ' : 'This device',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${device.osVersion.isNotEmpty ? '${device.osVersion} • ' : ''}${device.lastLocation} • $lastSeenStr',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _Pill(label: statusLabel, color: statusColor),
              if (device.isCurrentActive)
                _Pill(
                  label: isKm ? 'កំពុងប្រើប្រាស់ (Active)' : 'Active Session',
                  color: const Color(0xFF10B981),
                ),
              if (device.isInCoolingOff)
                _Pill(
                  label: isKm
                      ? 'ដែនកំណត់ការពារ 24h (\$200)'
                      : '24h Cooling-Off (\$200 limit)',
                  color: const Color(0xFF38BDF8),
                ),
              if (device.isRootedFlag)
                _Pill(
                  label: isKm ? 'Rooted Warning' : 'Rooted Warning',
                  color: const Color(0xFFEF4444),
                ),
            ],
          ),
          if (onTrust != null || onRemove != null || onBlock != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (onTrust != null)
                  FilledButton.tonal(
                    onPressed: busy ? null : onTrust,
                    child: Text(isKm ? 'ផ្ទៀងផ្ទាត់ & ទុកចិត្ត' : 'Verify & Trust'),
                  ),
                if (onRemove != null)
                  OutlinedButton(
                    onPressed: busy ? null : onRemove,
                    child: Text(isKm ? 'លុបឧបករណ៍' : 'Remove'),
                  ),
                if (onBlock != null)
                  TextButton(
                    onPressed: busy ? null : onBlock,
                    child: Text(
                      isKm ? 'បិទឧបករណ៍' : 'Block',
                      style: const TextStyle(color: Color(0xFFEF4444)),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

