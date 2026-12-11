import 'package:demo_bank_app/core/utils/money.dart';
import 'package:demo_bank_app/core/widgets/persistent_bottom_nav_shell.dart';
import 'package:demo_bank_app/features/accounts/presentation/account_detail_screen.dart';
import 'package:demo_bank_app/features/accounts/presentation/accounts_screen.dart';
import 'package:demo_bank_app/features/accounts/presentation/open_account_screen.dart';
import 'package:demo_bank_app/features/analytics/presentation/analytics_screen.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_providers.dart';
import 'package:demo_bank_app/features/auth/presentation/auth_splash_screen.dart';
import 'package:demo_bank_app/features/auth/presentation/lock_screen.dart';
import 'package:demo_bank_app/features/auth/presentation/login_screen.dart';
import 'package:demo_bank_app/features/auth/presentation/onboarding_demo_screen.dart';
import 'package:demo_bank_app/features/auth/presentation/pin_setup_screen.dart';
import 'package:demo_bank_app/features/auth/presentation/register_screen.dart';
import 'package:demo_bank_app/features/dashboard/presentation/dashboard_screen.dart';
import 'package:demo_bank_app/features/history/presentation/transaction_history_screen.dart';
import 'package:demo_bank_app/features/khqr/presentation/qr_pay_confirm_screen.dart';
import 'package:demo_bank_app/features/khqr/presentation/receive_qr_screen.dart';
import 'package:demo_bank_app/features/khqr/presentation/scan_qr_screen.dart';
import 'package:demo_bank_app/features/cards/presentation/cards_screen.dart';
import 'package:demo_bank_app/features/deposits/presentation/fixed_deposit_screen.dart';
import 'package:demo_bank_app/features/loans/presentation/quick_loan_screen.dart';
import 'package:demo_bank_app/features/digital_services/presentation/currency_exchange_screen.dart';
import 'package:demo_bank_app/features/digital_services/presentation/multicurrency_overview_screen.dart';
import 'package:demo_bank_app/features/digital_services/presentation/international_transfer_screen.dart';
import 'package:demo_bank_app/features/digital_services/presentation/international_transfer_wizard_screen.dart';
import 'package:demo_bank_app/features/digital_services/presentation/international_transfer_detail_screen.dart';
import 'package:demo_bank_app/features/digital_services/domain/international_transfer_models.dart';
import 'package:demo_bank_app/features/notifications/presentation/alert_rules_screen.dart';
import 'package:demo_bank_app/features/notifications/presentation/notification_center_screen.dart';
import 'package:demo_bank_app/features/notifications/presentation/push_permission_screen.dart';
import 'package:demo_bank_app/features/payments/domain/payment_models.dart';
import 'package:demo_bank_app/features/payments/presentation/bill_payment_screen.dart';
import 'package:demo_bank_app/features/payments/presentation/payment_hub_screen.dart';
import 'package:demo_bank_app/features/payments/presentation/payment_receipt_screen.dart';
import 'package:demo_bank_app/features/payments/presentation/phone_top_up_screen.dart';
import 'package:demo_bank_app/features/profile/presentation/account_info_screen.dart';
import 'package:demo_bank_app/features/profile/presentation/change_request_status_screen.dart';
import 'package:demo_bank_app/features/profile/presentation/identity_change_request_screen.dart';
import 'package:demo_bank_app/features/profile/presentation/personal_info_screen.dart';
import 'package:demo_bank_app/features/profile/presentation/profile_history_screen.dart';
import 'package:demo_bank_app/features/profile/presentation/profile_home_screen.dart';
import 'package:demo_bank_app/features/qr_login/domain/qr_login_payload.dart';
import 'package:demo_bank_app/features/qr_login/presentation/qr_login_approve_screen.dart';
import 'package:demo_bank_app/features/quick_cash/presentation/quick_cash_screen.dart';
import 'package:demo_bank_app/features/savings/domain/auto_save_rule.dart';
import 'package:demo_bank_app/features/savings/presentation/auto_save_history_screen.dart';
import 'package:demo_bank_app/features/savings/presentation/auto_save_rules_screen.dart';
import 'package:demo_bank_app/features/savings/presentation/create_goal_screen.dart';
import 'package:demo_bank_app/features/savings/presentation/open_savings_account_screen.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_account_detail_screen.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_goal_detail_screen.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_goals_screen.dart';
import 'package:demo_bank_app/features/savings/presentation/savings_home_screen.dart';
import 'package:demo_bank_app/features/savings/presentation/upsert_auto_save_rule_screen.dart';
import 'package:demo_bank_app/features/security/presentation/change_password_screen.dart';
import 'package:demo_bank_app/features/security/presentation/change_pin_screen.dart';
import 'package:demo_bank_app/features/security/presentation/devices_screen.dart';
import 'package:demo_bank_app/features/security/presentation/forgot_pin_screen.dart';
import 'package:demo_bank_app/features/security/presentation/kyc_admin_review_screen.dart';
import 'package:demo_bank_app/features/security/presentation/kyc_limits_screen.dart';
import 'package:demo_bank_app/features/security/presentation/kyc_wizard_screen.dart';
import 'package:demo_bank_app/features/security/presentation/login_activity_screen.dart';
import 'package:demo_bank_app/features/security/presentation/mfa_manage_screen.dart';
import 'package:demo_bank_app/features/security/presentation/mfa_setup_wizard_screen.dart';
import 'package:demo_bank_app/features/security/presentation/security_center_screen.dart';
import 'package:demo_bank_app/features/settings/presentation/settings_screen.dart';
import 'package:demo_bank_app/features/support/presentation/support_tickets_screen.dart';
import 'package:demo_bank_app/features/spending/presentation/budget_history_screen.dart';
import 'package:demo_bank_app/features/spending/presentation/budgets_screen.dart';
import 'package:demo_bank_app/features/spending/presentation/manage_categories_screen.dart';
import 'package:demo_bank_app/features/spending/presentation/spending_dashboard_screen.dart';
import 'package:demo_bank_app/features/transfer/domain/transfer_receipt.dart';
import 'package:demo_bank_app/features/transfer/presentation/transfer_receipt_screen.dart';
import 'package:demo_bank_app/features/transfer/presentation/transfer_review_screen.dart';
import 'package:demo_bank_app/features/transfer/presentation/transfer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Global navigator key for presenting modals, overlays, and top alerts.
final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'rootNavigator');

/// Shell navigator key hosting all authenticated screens above the persistent bottom bar.
final shellNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'shellNavigator',
);

/// Named route paths used across the Demo Bank app.
abstract final class AppRoutes {
  static const String splash = '/splash';
  static const String login = '/login';
  static const String register = '/register';
  static const String welcome = '/welcome';
  static const String passwordResetDemo = '/password-reset/demo';
  static const String setupPin = '/setup-pin';
  static const String lock = '/lock';
  static const String home = '/';
  static const String profile = '/profile';
  static const String accounts = '/accounts';
  static const String openAccount = '/accounts/new';
  static const String accountDetail = '/accounts/:id';
  static const String settings = '/settings';
  static const String changePin = '/change-pin';
  static const String transfer = '/transfer';
  static const String transferReview = '/transfer/review';
  static const String transferReceipt = '/transfer/receipt';
  static const String receiveQr = '/khqr/receive';
  static const String scanQr = '/khqr/scan';
  static const String qrPayConfirm = '/khqr/pay';
  static const String qrLoginApprove = '/qr-login/approve';
  static const String history = '/history';
  static const String analytics = '/analytics';
  static const String paymentHub = '/payments';
  static const String phoneTopUp = '/payments/topup';
  static const String billPayment = '/payments/bill';
  static const String paymentReceipt = '/payments/receipt';
  static const String cards = '/cards';
  static const String support = '/support';
  static const String loans = '/loans';
  static const String quickCash = '/quick-cash';
  static const String deposits = '/deposits';
  static const String savings = '/savings';
  static const String openSavings = '/savings/open';
  static const String savingsGoals = '/savings/goals';
  static const String createSavingsGoal = '/savings/goals/new';
  static const String savingsGoalDetail = '/savings/goals/:goalId';
  static const String autoSaveRules = '/savings/auto-save';
  static const String upsertAutoSaveRule = '/savings/auto-save/new';
  static const String autoSaveHistory = '/savings/auto-save/history';
  static const String savingsDetail = '/savings/:accountId';
  static const String spending = '/spending';
  static const String manageCategories = '/spending/categories';
  static const String budgets = '/budgets';
  static const String budgetHistory = '/budgets/history';
  static const String notifications = '/notifications';
  static const String pushPermission = '/notifications/push-permission';
  static const String alertRules = '/notifications/alert-rules';
  static const String security = '/security';
  static const String securityChangePin = '/security/change-pin';
  static const String securityChangePassword = '/security/change-password';
  static const String securityForgotPin = '/security/forgot-pin';
  static const String securityMfa = '/security/2fa';
  static const String securityMfaSetup = '/security/2fa/setup';
  static const String securityDevices = '/security/devices';
  static const String securityLoginActivity = '/security/login-activity';
  static const String securityKyc = '/security/kyc';
  static const String securityKycWizard = '/security/kyc/wizard';
  static const String securityKycAdmin = '/security/kyc/admin';
  static const String multiCurrency = '/services/multicurrency';
  static const String currencyExchange = '/services/exchange';
  static const String internationalTransfer =
      '/services/international-transfer';
  static const String internationalTransferWizard =
      '/services/international-transfer/new';
  static const String internationalTransferDetail =
      '/services/international-transfer/:id';
  static const String profilePersonalInfo = '/profile/personal-info';
  static const String profileHistory = '/profile/history';
  static const String profileChangeRequests = '/profile/change-requests';
  static const String profileRequestIdentityChange =
      '/profile/request-identity-change';
  static const String profileAccountInfo = '/profile/account-info';

  static String savingsDetailPath(String accountId) => '/savings/$accountId';
  static String savingsGoalDetailPath(String goalId) =>
      '/savings/goals/$goalId';
}

/// Global [GoRouter] provider with authentication, PIN setup, and lock guards.
final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.splash,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final location = state.matchedLocation;
      final authAsync = ref.read(authControllerProvider);
      final splashReady = ref.read(splashHoldReadyProvider);

      if (!splashReady || authAsync.isLoading || authAsync.hasError) {
        return location == AppRoutes.splash ? null : AppRoutes.splash;
      }

      final snapshot = authAsync.requireValue;
      switch (snapshot.status) {
        case AuthFlowStatus.unauthenticated:
          final isPublicRoute =
              location == AppRoutes.login ||
              location == AppRoutes.register ||
              location == AppRoutes.welcome ||
              location == AppRoutes.passwordResetDemo;
          if (isPublicRoute) return null;
          return location == AppRoutes.splash
              ? AppRoutes.welcome
              : AppRoutes.login;

        case AuthFlowStatus.needsPinSetup:
          return location == AppRoutes.setupPin ? null : AppRoutes.setupPin;

        case AuthFlowStatus.locked:
          return location == AppRoutes.lock ? null : AppRoutes.lock;

        case AuthFlowStatus.authenticated:
          final isPreHomeRoute =
              location == AppRoutes.splash ||
              location == AppRoutes.login ||
              location == AppRoutes.register ||
              location == AppRoutes.welcome ||
              location == AppRoutes.passwordResetDemo ||
              location == AppRoutes.setupPin ||
              location == AppRoutes.lock;
          return isPreHomeRoute ? AppRoutes.home : null;
      }
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        name: 'splash',
        builder: (context, state) => const AuthSplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.welcome,
        name: 'welcome',
        builder: (context, state) => const DemoBankWelcomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.passwordResetDemo,
        name: 'passwordResetDemo',
        builder: (context, state) => const DemoPasswordResetScreen(),
      ),
      GoRoute(
        path: AppRoutes.register,
        name: 'register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: AppRoutes.setupPin,
        name: 'setupPin',
        builder: (context, state) => const PinSetupScreen(isChangeFlow: false),
      ),
      GoRoute(
        path: AppRoutes.lock,
        name: 'lock',
        builder: (context, state) => const LockScreen(),
      ),
      ShellRoute(
        navigatorKey: shellNavigatorKey,
        builder: (context, state, child) => PersistentBottomNavShell(
          location: state.uri.path.isEmpty ? AppRoutes.home : state.uri.path,
          child: child,
        ),
        routes: [
          GoRoute(
            path: AppRoutes.home,
            name: 'home',
            builder: (context, state) => const DashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.profile,
            name: 'profile',
            builder: (context, state) => const ProfileHomeScreen(),
          ),
          GoRoute(
            path: AppRoutes.profilePersonalInfo,
            name: 'profilePersonalInfo',
            builder: (context, state) => const PersonalInfoScreen(),
          ),
          GoRoute(
            path: AppRoutes.profileHistory,
            name: 'profileHistory',
            builder: (context, state) => const ProfileHistoryScreen(),
          ),
          GoRoute(
            path: AppRoutes.profileChangeRequests,
            name: 'profileChangeRequests',
            builder: (context, state) => const ChangeRequestStatusScreen(),
          ),
          GoRoute(
            path: AppRoutes.profileRequestIdentityChange,
            name: 'profileRequestIdentityChange',
            builder: (context, state) => const IdentityChangeRequestScreen(),
          ),
          GoRoute(
            path: AppRoutes.profileAccountInfo,
            name: 'profileAccountInfo',
            builder: (context, state) {
              final accountId = state.extra is String
                  ? state.extra as String
                  : null;
              return AccountInfoScreen(initialAccountId: accountId);
            },
          ),
          GoRoute(
            path: AppRoutes.accounts,
            name: 'accounts',
            builder: (context, state) => const AccountsScreen(),
          ),
          GoRoute(
            path: AppRoutes.openAccount,
            name: 'openAccount',
            builder: (context, state) => const OpenAccountScreen(),
          ),
          GoRoute(
            path: AppRoutes.accountDetail,
            name: 'accountDetail',
            builder: (context, state) {
              final id = state.pathParameters['id'] ?? '';
              return AccountDetailScreen(accountId: id);
            },
          ),
          GoRoute(
            path: AppRoutes.settings,
            name: 'settings',
            builder: (context, state) => const SettingsScreen(),
          ),
          GoRoute(
            path: AppRoutes.changePin,
            name: 'changePin',
            builder: (context, state) =>
                const PinSetupScreen(isChangeFlow: true),
          ),
          GoRoute(
            path: AppRoutes.transfer,
            name: 'transfer',
            builder: (context, state) => const TransferScreen(),
          ),
          GoRoute(
            path: AppRoutes.transferReview,
            name: 'transferReview',
            builder: (context, state) {
              final args = state.extra;
              if (args is! TransferReviewArgs) {
                return const TransferScreen();
              }
              return TransferReviewScreen(args: args);
            },
          ),
          GoRoute(
            path: AppRoutes.transferReceipt,
            name: 'transferReceipt',
            builder: (context, state) {
              final receipt = state.extra;
              if (receipt is! TransferReceipt) {
                return const DashboardScreen();
              }
              return TransferReceiptScreen(receipt: receipt);
            },
          ),
          GoRoute(
            path: AppRoutes.receiveQr,
            name: 'receiveQr',
            builder: (context, state) => const ReceiveQrScreen(),
          ),
          GoRoute(
            path: AppRoutes.scanQr,
            name: 'scanQr',
            builder: (context, state) => const ScanQrScreen(),
          ),
          GoRoute(
            path: AppRoutes.qrPayConfirm,
            name: 'qrPayConfirm',
            builder: (context, state) {
              final args = state.extra;
              if (args is! QrPayConfirmArgs) {
                return const ScanQrScreen();
              }
              return QrPayConfirmScreen(args: args);
            },
          ),
          GoRoute(
            path: AppRoutes.qrLoginApprove,
            name: 'qrLoginApprove',
            builder: (context, state) {
              final payload = state.extra;
              if (payload is! QrLoginPayload) {
                return const ScanQrScreen();
              }
              return QrLoginApproveScreen(payload: payload);
            },
          ),
          GoRoute(
            path: AppRoutes.history,
            name: 'history',
            builder: (context, state) => const TransactionHistoryScreen(),
          ),
          GoRoute(
            path: AppRoutes.analytics,
            name: 'analytics',
            builder: (context, state) => const AnalyticsScreen(),
          ),
          GoRoute(
            path: AppRoutes.paymentHub,
            name: 'paymentHub',
            builder: (context, state) => const PaymentHubScreen(),
          ),
          GoRoute(
            path: AppRoutes.phoneTopUp,
            name: 'phoneTopUp',
            builder: (context, state) => const PhoneTopUpScreen(),
          ),
          GoRoute(
            path: AppRoutes.billPayment,
            name: 'billPayment',
            builder: (context, state) => const BillPaymentScreen(),
          ),
          GoRoute(
            path: AppRoutes.paymentReceipt,
            name: 'paymentReceipt',
            builder: (context, state) {
              final receipt = state.extra;
              if (receipt is! PaymentReceipt) {
                return const DashboardScreen();
              }
              return PaymentReceiptScreen(receipt: receipt);
            },
          ),
          GoRoute(
            path: AppRoutes.cards,
            name: 'cards',
            builder: (context, state) => const CardsScreen(),
          ),
          GoRoute(
            path: AppRoutes.support,
            name: 'support',
            builder: (context, state) => const SupportTicketsScreen(),
          ),
          GoRoute(
            path: AppRoutes.loans,
            name: 'loans',
            builder: (context, state) => const QuickLoanScreen(),
          ),
          GoRoute(
            path: AppRoutes.quickCash,
            name: 'quickCash',
            builder: (context, state) => const QuickCashScreen(),
          ),
          GoRoute(
            path: AppRoutes.deposits,
            name: 'deposits',
            builder: (context, state) => const FixedDepositScreen(),
          ),
          GoRoute(
            path: AppRoutes.savings,
            name: 'savings',
            builder: (context, state) => const SavingsHomeScreen(),
          ),
          GoRoute(
            path: AppRoutes.openSavings,
            name: 'openSavings',
            builder: (context, state) => const OpenSavingsAccountScreen(),
          ),
          GoRoute(
            path: AppRoutes.savingsGoals,
            name: 'savingsGoals',
            builder: (context, state) {
              final accountId = state.extra is String
                  ? state.extra as String
                  : null;
              return SavingsGoalsScreen(initialAccountId: accountId);
            },
          ),
          GoRoute(
            path: AppRoutes.createSavingsGoal,
            name: 'createSavingsGoal',
            builder: (context, state) {
              final accountId = state.extra is String
                  ? state.extra as String
                  : null;
              return CreateGoalScreen(preselectedAccountId: accountId);
            },
          ),
          GoRoute(
            path: AppRoutes.savingsGoalDetail,
            name: 'savingsGoalDetail',
            builder: (context, state) {
              final goalId = state.pathParameters['goalId'] ?? '';
              return SavingsGoalDetailScreen(goalId: goalId);
            },
          ),
          GoRoute(
            path: AppRoutes.autoSaveRules,
            name: 'autoSaveRules',
            builder: (context, state) => const AutoSaveRulesScreen(),
          ),
          GoRoute(
            path: AppRoutes.upsertAutoSaveRule,
            name: 'upsertAutoSaveRule',
            builder: (context, state) {
              final existing = state.extra is AutoSaveRule
                  ? state.extra as AutoSaveRule
                  : null;
              return UpsertAutoSaveRuleScreen(existingRule: existing);
            },
          ),
          GoRoute(
            path: AppRoutes.autoSaveHistory,
            name: 'autoSaveHistory',
            builder: (context, state) {
              final ruleId = state.extra is String
                  ? state.extra as String
                  : null;
              return AutoSaveHistoryScreen(ruleId: ruleId);
            },
          ),
          GoRoute(
            path: AppRoutes.savingsDetail,
            name: 'savingsDetail',
            builder: (context, state) {
              final accountId = state.pathParameters['accountId'] ?? '';
              return SavingsAccountDetailScreen(accountId: accountId);
            },
          ),
          GoRoute(
            path: AppRoutes.spending,
            name: 'spending',
            builder: (context, state) => const SpendingDashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.manageCategories,
            name: 'manageCategories',
            builder: (context, state) => const ManageCategoriesScreen(),
          ),
          GoRoute(
            path: AppRoutes.budgets,
            name: 'budgets',
            builder: (context, state) => const BudgetsScreen(),
          ),
          GoRoute(
            path: AppRoutes.budgetHistory,
            name: 'budgetHistory',
            builder: (context, state) {
              final curr = state.extra is CurrencyCode
                  ? state.extra as CurrencyCode
                  : CurrencyCode.usd;
              return BudgetHistoryScreen(initialCurrency: curr);
            },
          ),
          GoRoute(
            path: AppRoutes.notifications,
            name: 'notifications',
            builder: (context, state) => const NotificationCenterScreen(),
          ),
          GoRoute(
            path: AppRoutes.pushPermission,
            name: 'pushPermission',
            builder: (context, state) => const PushPermissionScreen(),
          ),
          GoRoute(
            path: AppRoutes.alertRules,
            name: 'alertRules',
            builder: (context, state) => const AlertRulesScreen(),
          ),
          GoRoute(
            path: AppRoutes.security,
            name: 'security',
            builder: (context, state) => const SecurityCenterScreen(),
          ),
          GoRoute(
            path: AppRoutes.securityChangePin,
            name: 'securityChangePin',
            builder: (context, state) => const ChangePinScreen(),
          ),
          GoRoute(
            path: AppRoutes.securityChangePassword,
            name: 'securityChangePassword',
            builder: (context, state) => const ChangePasswordScreen(),
          ),
          GoRoute(
            path: AppRoutes.securityForgotPin,
            name: 'securityForgotPin',
            builder: (context, state) => const ForgotPinScreen(),
          ),
          GoRoute(
            path: AppRoutes.securityMfa,
            name: 'securityMfa',
            builder: (context, state) => const MfaManageScreen(),
          ),
          GoRoute(
            path: AppRoutes.securityMfaSetup,
            name: 'securityMfaSetup',
            builder: (context, state) => const MfaSetupWizardScreen(),
          ),
          GoRoute(
            path: AppRoutes.securityDevices,
            name: 'securityDevices',
            builder: (context, state) => const DevicesScreen(),
          ),
          GoRoute(
            path: AppRoutes.securityLoginActivity,
            name: 'securityLoginActivity',
            builder: (context, state) => const LoginActivityScreen(),
          ),
          GoRoute(
            path: AppRoutes.securityKyc,
            name: 'securityKyc',
            builder: (context, state) => const KycLimitsScreen(),
          ),
          GoRoute(
            path: AppRoutes.securityKycWizard,
            name: 'securityKycWizard',
            builder: (context, state) => const KycWizardScreen(),
          ),
          GoRoute(
            path: AppRoutes.securityKycAdmin,
            name: 'securityKycAdmin',
            builder: (context, state) => const KycAdminReviewScreen(),
          ),
          GoRoute(
            path: AppRoutes.multiCurrency,
            name: 'multiCurrency',
            builder: (context, state) => const MultiCurrencyOverviewScreen(),
          ),
          GoRoute(
            path: AppRoutes.currencyExchange,
            name: 'currencyExchange',
            builder: (context, state) => const CurrencyExchangeScreen(),
          ),
          GoRoute(
            path: AppRoutes.internationalTransfer,
            name: 'internationalTransfer',
            builder: (context, state) => const InternationalTransferScreen(),
          ),
          GoRoute(
            path: AppRoutes.internationalTransferWizard,
            name: 'internationalTransferWizard',
            builder: (context, state) =>
                const InternationalTransferWizardScreen(),
          ),
          GoRoute(
            path: AppRoutes.internationalTransferDetail,
            name: 'internationalTransferDetail',
            builder: (context, state) {
              final id = state.pathParameters['id'] ?? '';
              final extra = state.extra as InternationalTransfer?;
              return InternationalTransferDetailScreen(
                transferId: id,
                initialTransfer: extra,
              );
            },
          ),
        ],
      ),
    ],
  );
});
