import 'package:demo_bank_app/core/constants/app_config.dart';
import 'package:demo_bank_app/core/constants/supabase_status.dart';
import 'package:demo_bank_app/core/router/app_router.dart';
import 'package:demo_bank_app/core/security/secure_supabase_local_storage.dart';
import 'package:demo_bank_app/core/theme/app_theme.dart';
import 'package:demo_bank_app/core/widgets/app_wave_background.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/notifications/data/push_notification_service.dart';
import 'package:demo_bank_app/features/notifications/presentation/in_app_notification_overlay.dart';
import 'package:demo_bank_app/features/notifications/presentation/push_providers.dart';
import 'package:demo_bank_app/features/security/presentation/device_providers.dart';
import 'package:demo_bank_app/features/security/presentation/widgets/app_privacy_blur_overlay.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_providers.dart';
import 'package:demo_bank_app/features/updates/presentation/app_update_overlay.dart';
import 'package:demo_bank_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await dotenv.load(fileName: '.env');
  } catch (_) {
    // Falls back to const environment declarations or defaults.
  }

  final supabaseInitState = await _initSupabase();
  final pushService = PushNotificationService();
  await pushService.initialize();

  runApp(
    ProviderScope(
      overrides: [
        supabaseInitStateProvider.overrideWithValue(supabaseInitState),
        pushNotificationServiceProvider.overrideWithValue(pushService),
      ],
      child: const DemoBankApp(),
    ),
  );
}

Future<SupabaseInitState> _initSupabase() async {
  if (!AppConfig.isSupabaseConfigured) {
    return const SupabaseInitNotConfigured();
  }

  try {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseAnonKey,
      authOptions: FlutterAuthClientOptions(
        localStorage: SecureSupabaseLocalStorage(),
      ),
    );
    return const SupabaseInitReady();
  } catch (error) {
    return SupabaseInitFailed(error.toString());
  }
}

class DemoBankApp extends ConsumerStatefulWidget {
  const DemoBankApp({super.key});

  @override
  ConsumerState<DemoBankApp> createState() => _DemoBankAppState();
}

class _DemoBankAppState extends ConsumerState<DemoBankApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = ref.read(authControllerProvider.notifier);
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        controller.onAppPaused();
      case AppLifecycleState.resumed:
        controller.onAppResumed();
        ref.read(singleDeviceSessionGuardProvider.notifier).verifyNow();
        ref.read(appUpdateControllerProvider.notifier).checkNow();
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(pushBootstrapProvider);
    ref.watch(singleDeviceSessionGuardProvider);
    final router = ref.watch(appRouterProvider);
    final locale = ref.watch(localeProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
      builder: (context, child) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        final content = AppPrivacyBlurOverlay(
          child: AppUpdateOverlay(
            child: InAppNotificationOverlay(
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
        if (!isDark) return content;
        return Theme(
          data: theme.copyWith(scaffoldBackgroundColor: Colors.transparent),
          child: AppWaveBackground(child: content),
        );
      },
    );
  }
}
