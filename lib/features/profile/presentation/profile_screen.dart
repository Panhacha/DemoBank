import 'package:demo_bank_app/core/theme/glass_container.dart';
import 'package:demo_bank_app/core/widgets/async_state_view.dart';
import 'package:demo_bank_app/features/auth/domain/user_profile.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  bool _isSaving = false;
  String? _statusMessage;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(authControllerProvider).asData?.value.profile;
    _nameController = TextEditingController(text: profile?.fullName ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _saveProfile(UserProfile profile) async {
    if (!_formKey.currentState!.validate()) return;

    final newName = _nameController.text.trim();
    if (newName == profile.fullName) return;

    setState(() {
      _isSaving = true;
      _statusMessage = null;
      _errorMessage = null;
    });

    final l10n = AppLocalizations.of(context);

    try {
      await ref.read(authControllerProvider.notifier).updateProfile(
            fullName: newName,
          );
      if (mounted) {
        setState(() {
          _statusMessage = l10n.profileUpdatedSuccess;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.profileUpdatedSuccess),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final authAsync = ref.watch(authControllerProvider);
    final currentLocale = ref.watch(localeProvider);
    final bioEnabled = ref.watch(biometricEnabledProvider).asData?.value ?? false;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.profileTitle),
      ),
      body: SafeArea(
        child: AsyncStateView<AuthStateSnapshot>(
          isLoading: authAsync.isLoading,
          error: authAsync.error,
          data: authAsync.asData?.value,
          isEmpty: (snapshot) => snapshot.profile == null,
          onRetry: () => ref
              .read(authControllerProvider.notifier)
              .refreshProfile(unlockIfHasPin: true),
          builder: (context, snapshot) {
            final profile = snapshot.profile!;
            final memberSince = DateFormat.yMMMMd(currentLocale.languageCode)
                .format(profile.createdAt.toLocal());
            final initial = profile.fullName.trim().isEmpty
                ? 'D'
                : profile.fullName.trim().characters.first.toUpperCase();

            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Avatar & Overview Card
                      GlassContainer(
                        hasSheen: true,
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          children: [
                            CircleAvatar(
                              radius: 38,
                              backgroundColor: isDark
                                  ? const Color(0xFF22242B)
                                  : colorScheme.primaryContainer,
                              child: Text(
                                initial,
                                style: TextStyle(
                                  fontSize: 32,
                                  fontWeight: FontWeight.w800,
                                  color: isDark ? Colors.white : colorScheme.onPrimaryContainer,
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              profile.fullName,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (profile.email != null || profile.phone != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                profile.email ?? profile.phone ?? '',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.06)
                                    : colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.08)
                                      : colorScheme.outlineVariant,
                                ),
                              ),
                              child: Text(
                                '${l10n.memberSinceLabel}: $memberSince',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Edit Full Name Form
                      Text(
                        l10n.editNameTitle,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextFormField(
                              controller: _nameController,
                              textInputAction: TextInputAction.done,
                              decoration: InputDecoration(
                                labelText: l10n.fullNameLabel,
                                prefixIcon: const Icon(Icons.person_outline_rounded),
                              ),
                              validator: (val) {
                                if (val == null || val.trim().isEmpty) {
                                  return l10n.validationRequired;
                                }
                                return null;
                              },
                            ),
                            if (_statusMessage != null) ...[
                              const SizedBox(height: 10),
                              Text(
                                _statusMessage!,
                                style: const TextStyle(
                                  color: Color(0xFF10B981),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                            if (_errorMessage != null) ...[
                              const SizedBox(height: 10),
                              Text(
                                _errorMessage!,
                                style: TextStyle(
                                  color: colorScheme.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),
                            FilledButton(
                              onPressed: _isSaving ? null : () => _saveProfile(profile),
                              child: _isSaving
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : Text(l10n.saveProfileButton),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 28),

                      // Language Toggle (Khmer default & English)
                      Text(
                        l10n.languageLabel,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.translate_rounded, size: 22),
                                  const SizedBox(width: 12),
                                  Text(
                                    currentLocale.languageCode == 'km'
                                        ? l10n.languageKhmer
                                        : l10n.languageEnglish,
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                              SegmentedButton<String>(
                                showSelectedIcon: false,
                                segments: [
                                  ButtonSegment(
                                    value: 'km',
                                    label: Text(l10n.languageKhmer),
                                  ),
                                  ButtonSegment(
                                    value: 'en',
                                    label: Text(l10n.languageEnglish),
                                  ),
                                ],
                                selected: {currentLocale.languageCode},
                                onSelectionChanged: (selected) async {
                                  final newLang = selected.first;
                                  ref.read(localeProvider.notifier).setLocale(Locale(newLang));
                                  try {
                                    await ref
                                        .read(authControllerProvider.notifier)
                                        .updateProfile(
                                          fullName: profile.fullName,
                                          language: newLang,
                                        );
                                  } catch (_) {}
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 28),

                      // Security Summary Card
                      Text(
                        l10n.securitySettingsTitle,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.pin_rounded, size: 20),
                                      const SizedBox(width: 10),
                                      Text(l10n.pinStatusSet),
                                    ],
                                  ),
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    color: Color(0xFF10B981),
                                    size: 20,
                                  ),
                                ],
                              ),
                              const Divider(height: 24),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.fingerprint_rounded, size: 20),
                                      const SizedBox(width: 10),
                                      Text(l10n.biometricStatusLabel),
                                    ],
                                  ),
                                  Icon(
                                    bioEnabled ? Icons.check_circle_rounded : Icons.cancel_outlined,
                                    color: bioEnabled ? const Color(0xFF10B981) : Colors.grey,
                                    size: 20,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

