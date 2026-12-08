import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Authenticated home placeholder for Phase 1 prior to Phase 2 Dashboard.
class PlaceholderHomeScreen extends ConsumerWidget {
  const PlaceholderHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final currentLocale = ref.watch(localeProvider);
    final currentThemeMode = ref.watch(themeModeProvider);
    final supabaseState = ref.watch(supabaseInitStateProvider);
    final profile = ref.watch(authControllerProvider).asData?.value.profile;

    final sampleUsd = Money.parse('1000.00', CurrencyCode.usd);
    final sampleKhr = Money.parse('4000000.00', CurrencyCode.khr);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appTitle),
        actions: [
          IconButton(
            onPressed: () => context.push(AppRoutes.settings),
            tooltip: l10n.settingsTitle,
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _StatusHeroCard(
              title: profile != null
                  ? l10n.signedInAsLabel(profile.fullName)
                  : l10n.phaseOneHomeTitle,
              subtitle: l10n.phaseOneHomeSubtitle,
              balanceLabel: l10n.sampleBalanceLabel,
              usdText: sampleUsd.format(locale: currentLocale.languageCode),
              khrText: sampleKhr.format(locale: currentLocale.languageCode),
            ),
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                leading: Icon(
                  Icons.settings_outlined,
                  color: colorScheme.primary,
                ),
                title: Text(l10n.settingsTitle),
                subtitle: Text(
                  '${l10n.languageLabel} • ${l10n.themeLabel} • ${l10n.securitySectionTitle}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(AppRoutes.settings),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          _statusIcon(supabaseState),
                          color: _statusColor(supabaseState, colorScheme),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            l10n.supabaseStatusTitle,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _statusMessage(supabaseState, l10n),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.languageLabel,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<String>(
                      segments: [
                        ButtonSegment<String>(
                          value: 'en',
                          label: Text(l10n.languageEnglish),
                        ),
                        ButtonSegment<String>(
                          value: 'km',
                          label: Text(l10n.languageKhmer),
                        ),
                      ],
                      selected: {currentLocale.languageCode},
                      onSelectionChanged: (selection) {
                        ref
                            .read(localeProvider.notifier)
                            .setLocale(Locale(selection.first));
                      },
                    ),
                    const SizedBox(height: 20),
                    Text(
                      l10n.themeLabel,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<ThemeMode>(
                      segments: [
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.system,
                          label: Text(l10n.themeSystem),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.light,
                          label: Text(l10n.themeLight),
                        ),
                        ButtonSegment<ThemeMode>(
                          value: ThemeMode.dark,
                          label: Text(l10n.themeDark),
                        ),
                      ],
                      selected: {currentThemeMode},
                      onSelectionChanged: (selection) {
                        ref
                            .read(themeModeProvider.notifier)
                            .setThemeMode(selection.first);
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              color: colorScheme.secondaryContainer.withValues(alpha: 0.45),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          color: colorScheme.onSecondaryContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.demoDisclaimerTitle,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colorScheme.onSecondaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.demoDisclaimerBody,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSecondaryContainer,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.nextPhaseNotice,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSecondaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _statusIcon(SupabaseInitState state) {
    return switch (state) {
      SupabaseInitReady() => Icons.check_circle_outline,
      SupabaseInitNotConfigured() => Icons.settings_suggest_outlined,
      SupabaseInitFailed() => Icons.error_outline,
    };
  }

  Color _statusColor(SupabaseInitState state, ColorScheme scheme) {
    return switch (state) {
      SupabaseInitReady() => scheme.secondary,
      SupabaseInitNotConfigured() => scheme.primary,
      SupabaseInitFailed() => scheme.error,
    };
  }

  String _statusMessage(SupabaseInitState state, AppLocalizations l10n) {
    return switch (state) {
      SupabaseInitReady() => l10n.supabaseConnected,
      SupabaseInitNotConfigured() => l10n.supabaseNotConfigured,
      SupabaseInitFailed(:final message) => l10n.supabaseInitError(message),
    };
  }
}

class _StatusHeroCard extends StatelessWidget {
  const _StatusHeroCard({
    required this.title,
    required this.subtitle,
    required this.balanceLabel,
    required this.usdText,
    required this.khrText,
  });

  final String title;
  final String subtitle;
  final String balanceLabel;
  final String usdText;
  final String khrText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colorScheme.primary,
            colorScheme.primaryContainer,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleLarge?.copyWith(
              color: colorScheme.onPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onPrimary.withValues(alpha: 0.9),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            balanceLabel,
            style: theme.textTheme.labelMedium?.copyWith(
              color: colorScheme.onPrimary.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              Text(
                usdText,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: colorScheme.onPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                khrText,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: colorScheme.onPrimary.withValues(alpha: 0.9),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
