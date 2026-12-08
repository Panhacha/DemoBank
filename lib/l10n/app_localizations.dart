import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_km.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('km'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Demo Bank'**
  String get appTitle;

  /// No description provided for @demoDisclaimerTitle.
  ///
  /// In en, this message translates to:
  /// **'Demo Environment Only'**
  String get demoDisclaimerTitle;

  /// No description provided for @demoDisclaimerBody.
  ///
  /// In en, this message translates to:
  /// **'All balances and transactions are simulated in Supabase. KHQR is for demo purposes only and is not connected to Bakong.'**
  String get demoDisclaimerBody;

  /// No description provided for @phaseZeroTitle.
  ///
  /// In en, this message translates to:
  /// **'Phase 0: Foundation Ready'**
  String get phaseZeroTitle;

  /// No description provided for @phaseZeroSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Flutter + Riverpod + GoRouter + Localization + Supabase SQL schema'**
  String get phaseZeroSubtitle;

  /// No description provided for @languageLabel.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageLabel;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageKhmer.
  ///
  /// In en, this message translates to:
  /// **'ខ្មែរ (Khmer)'**
  String get languageKhmer;

  /// No description provided for @themeLabel.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get themeLabel;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @supabaseStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'Supabase Connection'**
  String get supabaseStatusTitle;

  /// No description provided for @supabaseConnected.
  ///
  /// In en, this message translates to:
  /// **'Configured and initialized'**
  String get supabaseConnected;

  /// No description provided for @supabaseNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Missing SUPABASE_URL or SUPABASE_ANON_KEY. Run with --dart-define-from-file=.env.'**
  String get supabaseNotConfigured;

  /// No description provided for @supabaseInitError.
  ///
  /// In en, this message translates to:
  /// **'Initialization error: {message}'**
  String supabaseInitError(String message);

  /// No description provided for @sampleBalanceLabel.
  ///
  /// In en, this message translates to:
  /// **'Demo Starting Balance'**
  String get sampleBalanceLabel;

  /// No description provided for @loadingLabel.
  ///
  /// In en, this message translates to:
  /// **'Loading...'**
  String get loadingLabel;

  /// No description provided for @emptyStateDefault.
  ///
  /// In en, this message translates to:
  /// **'No items available yet.'**
  String get emptyStateDefault;

  /// No description provided for @errorStateDefault.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong.'**
  String get errorStateDefault;

  /// No description provided for @retryButton.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retryButton;

  /// No description provided for @nextPhaseNotice.
  ///
  /// In en, this message translates to:
  /// **'Phase 1 security active. Dashboard, transfers, and KHQR will be enabled in upcoming phases.'**
  String get nextPhaseNotice;

  /// No description provided for @loginTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome Back'**
  String get loginTitle;

  /// No description provided for @loginSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in to your Demo Bank account'**
  String get loginSubtitle;

  /// No description provided for @registerTitle.
  ///
  /// In en, this message translates to:
  /// **'Create Account'**
  String get registerTitle;

  /// No description provided for @registerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Start with a simulated USD & KHR demo wallet'**
  String get registerSubtitle;

  /// No description provided for @fullNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Full Name'**
  String get fullNameLabel;

  /// No description provided for @phoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Phone Number (Optional)'**
  String get phoneLabel;

  /// No description provided for @emailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get emailLabel;

  /// No description provided for @passwordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// No description provided for @confirmPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Confirm Password'**
  String get confirmPasswordLabel;

  /// No description provided for @signInButton.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get signInButton;

  /// No description provided for @createAccountButton.
  ///
  /// In en, this message translates to:
  /// **'Create Account'**
  String get createAccountButton;

  /// No description provided for @noAccountPrompt.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account?'**
  String get noAccountPrompt;

  /// No description provided for @haveAccountPrompt.
  ///
  /// In en, this message translates to:
  /// **'Already have an account?'**
  String get haveAccountPrompt;

  /// No description provided for @goToRegister.
  ///
  /// In en, this message translates to:
  /// **'Register'**
  String get goToRegister;

  /// No description provided for @goToLogin.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get goToLogin;

  /// No description provided for @validationRequired.
  ///
  /// In en, this message translates to:
  /// **'This field is required'**
  String get validationRequired;

  /// No description provided for @validationInvalidEmail.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address'**
  String get validationInvalidEmail;

  /// No description provided for @validationPasswordLength.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 6 characters'**
  String get validationPasswordLength;

  /// No description provided for @validationPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get validationPasswordMismatch;

  /// No description provided for @authErrorInvalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'Invalid email or password.'**
  String get authErrorInvalidCredentials;

  /// No description provided for @authErrorEmailNotConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Please confirm your email address before signing in.'**
  String get authErrorEmailNotConfirmed;

  /// No description provided for @authErrorUserAlreadyExists.
  ///
  /// In en, this message translates to:
  /// **'An account with this email or phone number already exists.'**
  String get authErrorUserAlreadyExists;

  /// No description provided for @authErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network error. Please check your connection and try again.'**
  String get authErrorNetwork;

  /// No description provided for @authErrorPinLocked.
  ///
  /// In en, this message translates to:
  /// **'Too many wrong PIN attempts. Please wait 15 minutes before trying again.'**
  String get authErrorPinLocked;

  /// No description provided for @authErrorPinNotSet.
  ///
  /// In en, this message translates to:
  /// **'No PIN is configured for this account yet.'**
  String get authErrorPinNotSet;

  /// No description provided for @authErrorInvalidPinFormat.
  ///
  /// In en, this message translates to:
  /// **'PIN must be exactly 6 digits.'**
  String get authErrorInvalidPinFormat;

  /// No description provided for @authErrorWrongPin.
  ///
  /// In en, this message translates to:
  /// **'Incorrect PIN. Please try again.'**
  String get authErrorWrongPin;

  /// No description provided for @authErrorNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Supabase is not configured yet. Create .env and run with --dart-define-from-file=.env.'**
  String get authErrorNotConfigured;

  /// No description provided for @authErrorUnknown.
  ///
  /// In en, this message translates to:
  /// **'Authentication failed. Please try again.'**
  String get authErrorUnknown;

  /// No description provided for @registerCheckEmailNotice.
  ///
  /// In en, this message translates to:
  /// **'Account created. Please check your email to confirm, then sign in.'**
  String get registerCheckEmailNotice;

  /// No description provided for @pinSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Create Your 6-Digit PIN'**
  String get pinSetupTitle;

  /// No description provided for @pinSetupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Used to unlock the app and authorize transfers'**
  String get pinSetupSubtitle;

  /// No description provided for @pinConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm Your PIN'**
  String get pinConfirmTitle;

  /// No description provided for @pinConfirmSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Re-enter the same 6-digit PIN'**
  String get pinConfirmSubtitle;

  /// No description provided for @pinChangeTitle.
  ///
  /// In en, this message translates to:
  /// **'Change PIN'**
  String get pinChangeTitle;

  /// No description provided for @pinChangeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter a new 6-digit PIN'**
  String get pinChangeSubtitle;

  /// No description provided for @pinMismatchError.
  ///
  /// In en, this message translates to:
  /// **'PINs do not match. Please start again.'**
  String get pinMismatchError;

  /// No description provided for @pinSavedSuccess.
  ///
  /// In en, this message translates to:
  /// **'PIN updated successfully.'**
  String get pinSavedSuccess;

  /// No description provided for @lockScreenTitle.
  ///
  /// In en, this message translates to:
  /// **'Unlock Demo Bank'**
  String get lockScreenTitle;

  /// No description provided for @lockScreenGreeting.
  ///
  /// In en, this message translates to:
  /// **'Hello, {name}'**
  String lockScreenGreeting(String name);

  /// No description provided for @lockScreenEnterPin.
  ///
  /// In en, this message translates to:
  /// **'Enter your 6-digit PIN'**
  String get lockScreenEnterPin;

  /// No description provided for @biometricPromptReason.
  ///
  /// In en, this message translates to:
  /// **'Verify your identity to unlock Demo Bank'**
  String get biometricPromptReason;

  /// No description provided for @useBiometricsButton.
  ///
  /// In en, this message translates to:
  /// **'Use Biometrics'**
  String get useBiometricsButton;

  /// No description provided for @biometricUnavailableNotice.
  ///
  /// In en, this message translates to:
  /// **'Biometrics unavailable. Please use your PIN.'**
  String get biometricUnavailableNotice;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @profileSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profileSectionTitle;

  /// No description provided for @preferencesSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get preferencesSectionTitle;

  /// No description provided for @securitySectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get securitySectionTitle;

  /// No description provided for @biometricUnlockLabel.
  ///
  /// In en, this message translates to:
  /// **'Biometric Unlock'**
  String get biometricUnlockLabel;

  /// No description provided for @biometricUnlockSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Unlock using fingerprint or Face ID'**
  String get biometricUnlockSubtitle;

  /// No description provided for @biometricNotSupportedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Not supported or not enrolled on this device'**
  String get biometricNotSupportedSubtitle;

  /// No description provided for @changePinLabel.
  ///
  /// In en, this message translates to:
  /// **'Change 6-Digit PIN'**
  String get changePinLabel;

  /// No description provided for @logoutButton.
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get logoutButton;

  /// No description provided for @logoutConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign Out?'**
  String get logoutConfirmTitle;

  /// No description provided for @logoutConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'You will need your email and password to sign back in.'**
  String get logoutConfirmMessage;

  /// No description provided for @cancelButton.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancelButton;

  /// No description provided for @signedInAsLabel.
  ///
  /// In en, this message translates to:
  /// **'Signed in as {name}'**
  String signedInAsLabel(String name);

  /// No description provided for @phaseOneHomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Account Ready'**
  String get phaseOneHomeTitle;

  /// No description provided for @phaseOneHomeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your session, 6-digit PIN, and biometric lock are active.'**
  String get phaseOneHomeSubtitle;

  /// No description provided for @dashboardGreeting.
  ///
  /// In en, this message translates to:
  /// **'Hello, {name}'**
  String dashboardGreeting(String name);

  /// No description provided for @availableBalanceLabel.
  ///
  /// In en, this message translates to:
  /// **'Available Balance'**
  String get availableBalanceLabel;

  /// No description provided for @accountNumberLabel.
  ///
  /// In en, this message translates to:
  /// **'Account {accountNo}'**
  String accountNumberLabel(String accountNo);

  /// No description provided for @accountNumberCopied.
  ///
  /// In en, this message translates to:
  /// **'Account number copied'**
  String get accountNumberCopied;

  /// No description provided for @hideBalanceTooltip.
  ///
  /// In en, this message translates to:
  /// **'Hide balance'**
  String get hideBalanceTooltip;

  /// No description provided for @showBalanceTooltip.
  ///
  /// In en, this message translates to:
  /// **'Show balance'**
  String get showBalanceTooltip;

  /// No description provided for @noAccountsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No accounts found for this profile.'**
  String get noAccountsEmpty;

  /// No description provided for @accountsLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load your accounts.'**
  String get accountsLoadError;

  /// No description provided for @quickActionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Quick Actions'**
  String get quickActionsTitle;

  /// No description provided for @yourCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Your Card'**
  String get yourCardTitle;

  /// No description provided for @actionTransfer.
  ///
  /// In en, this message translates to:
  /// **'Transfer'**
  String get actionTransfer;

  /// No description provided for @actionScanQr.
  ///
  /// In en, this message translates to:
  /// **'Scan QR'**
  String get actionScanQr;

  /// No description provided for @actionReceive.
  ///
  /// In en, this message translates to:
  /// **'Receive'**
  String get actionReceive;

  /// No description provided for @actionMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get actionMore;

  /// No description provided for @actionComingSoon.
  ///
  /// In en, this message translates to:
  /// **'{feature} will be enabled in the next phase.'**
  String actionComingSoon(String feature);

  /// No description provided for @recentTransactionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Recent Transactions'**
  String get recentTransactionsTitle;

  /// No description provided for @recentTransactionsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No transactions yet for this account.'**
  String get recentTransactionsEmpty;

  /// No description provided for @recentTransactionsError.
  ///
  /// In en, this message translates to:
  /// **'Could not load recent transactions.'**
  String get recentTransactionsError;

  /// No description provided for @txTypeTransfer.
  ///
  /// In en, this message translates to:
  /// **'Transfer'**
  String get txTypeTransfer;

  /// No description provided for @txTypeQrPayment.
  ///
  /// In en, this message translates to:
  /// **'KHQR Payment'**
  String get txTypeQrPayment;

  /// No description provided for @txStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get txStatusFailed;

  /// No description provided for @transferTitle.
  ///
  /// In en, this message translates to:
  /// **'Transfer Money'**
  String get transferTitle;

  /// No description provided for @fromAccountLabel.
  ///
  /// In en, this message translates to:
  /// **'From Account'**
  String get fromAccountLabel;

  /// No description provided for @toAccountLabel.
  ///
  /// In en, this message translates to:
  /// **'To Account'**
  String get toAccountLabel;

  /// No description provided for @toAccountHint.
  ///
  /// In en, this message translates to:
  /// **'9-digit account number'**
  String get toAccountHint;

  /// No description provided for @lookupRecipientButton.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get lookupRecipientButton;

  /// No description provided for @recipientVerifiedLabel.
  ///
  /// In en, this message translates to:
  /// **'Verified Recipient'**
  String get recipientVerifiedLabel;

  /// No description provided for @recipientNotFoundError.
  ///
  /// In en, this message translates to:
  /// **'Account not found. Check the 9-digit number.'**
  String get recipientNotFoundError;

  /// No description provided for @currencyMismatchError.
  ///
  /// In en, this message translates to:
  /// **'Currency mismatch: recipient account is {currency}.'**
  String currencyMismatchError(String currency);

  /// No description provided for @sameAccountError.
  ///
  /// In en, this message translates to:
  /// **'Cannot transfer to the same account.'**
  String get sameAccountError;

  /// No description provided for @amountLabel.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get amountLabel;

  /// No description provided for @noteLabel.
  ///
  /// In en, this message translates to:
  /// **'Note (Optional)'**
  String get noteLabel;

  /// No description provided for @noteHint.
  ///
  /// In en, this message translates to:
  /// **'Lunch, rent, etc.'**
  String get noteHint;

  /// No description provided for @reviewTransferButton.
  ///
  /// In en, this message translates to:
  /// **'Review Transfer'**
  String get reviewTransferButton;

  /// No description provided for @reviewTransferTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm Transfer'**
  String get reviewTransferTitle;

  /// No description provided for @confirmAndSendButton.
  ///
  /// In en, this message translates to:
  /// **'Confirm & Send'**
  String get confirmAndSendButton;

  /// No description provided for @authorizeTransferTitle.
  ///
  /// In en, this message translates to:
  /// **'Authorize Transfer'**
  String get authorizeTransferTitle;

  /// No description provided for @authorizeTransferSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter your 6-digit PIN to confirm sending {amount}'**
  String authorizeTransferSubtitle(String amount);

  /// No description provided for @saveToContactsLabel.
  ///
  /// In en, this message translates to:
  /// **'Save recipient to contacts'**
  String get saveToContactsLabel;

  /// No description provided for @savedContactsTitle.
  ///
  /// In en, this message translates to:
  /// **'Saved Contacts'**
  String get savedContactsTitle;

  /// No description provided for @savedContactsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No saved contacts yet.'**
  String get savedContactsEmpty;

  /// No description provided for @addContactTitle.
  ///
  /// In en, this message translates to:
  /// **'Add Contact'**
  String get addContactTitle;

  /// No description provided for @contactNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Contact Name'**
  String get contactNameLabel;

  /// No description provided for @saveButton.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get saveButton;

  /// No description provided for @deleteContactTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delete contact'**
  String get deleteContactTooltip;

  /// No description provided for @contactSavedNotice.
  ///
  /// In en, this message translates to:
  /// **'Contact saved'**
  String get contactSavedNotice;

  /// No description provided for @transferErrorInsufficientFunds.
  ///
  /// In en, this message translates to:
  /// **'Insufficient balance in selected account.'**
  String get transferErrorInsufficientFunds;

  /// No description provided for @transferErrorInvalidAmount.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid positive amount (up to 2 decimals).'**
  String get transferErrorInvalidAmount;

  /// No description provided for @transferErrorAccountNotFound.
  ///
  /// In en, this message translates to:
  /// **'Source or recipient account was not found.'**
  String get transferErrorAccountNotFound;

  /// No description provided for @transferErrorInvalidPin.
  ///
  /// In en, this message translates to:
  /// **'Incorrect PIN. Transfer was cancelled.'**
  String get transferErrorInvalidPin;

  /// No description provided for @transferErrorCurrencyMismatch.
  ///
  /// In en, this message translates to:
  /// **'Accounts must use the same currency.'**
  String get transferErrorCurrencyMismatch;

  /// No description provided for @transferErrorSameAccount.
  ///
  /// In en, this message translates to:
  /// **'Cannot transfer to the same account.'**
  String get transferErrorSameAccount;

  /// No description provided for @transferErrorUnknown.
  ///
  /// In en, this message translates to:
  /// **'Transfer failed. Please try again.'**
  String get transferErrorUnknown;

  /// No description provided for @receiptTitle.
  ///
  /// In en, this message translates to:
  /// **'Transfer Successful'**
  String get receiptTitle;

  /// No description provided for @receiptSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your transfer has been completed'**
  String get receiptSubtitle;

  /// No description provided for @receiptReferenceLabel.
  ///
  /// In en, this message translates to:
  /// **'Reference ID'**
  String get receiptReferenceLabel;

  /// No description provided for @receiptRecipientLabel.
  ///
  /// In en, this message translates to:
  /// **'Recipient'**
  String get receiptRecipientLabel;

  /// No description provided for @receiptToAccountLabel.
  ///
  /// In en, this message translates to:
  /// **'To Account'**
  String get receiptToAccountLabel;

  /// No description provided for @receiptFromAccountLabel.
  ///
  /// In en, this message translates to:
  /// **'From Account'**
  String get receiptFromAccountLabel;

  /// No description provided for @receiptDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Date & Time'**
  String get receiptDateLabel;

  /// No description provided for @receiptNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get receiptNoteLabel;

  /// No description provided for @shareReceiptButton.
  ///
  /// In en, this message translates to:
  /// **'Share Receipt'**
  String get shareReceiptButton;

  /// No description provided for @copyReceiptButton.
  ///
  /// In en, this message translates to:
  /// **'Copy Summary'**
  String get copyReceiptButton;

  /// No description provided for @receiptCopiedNotice.
  ///
  /// In en, this message translates to:
  /// **'Receipt summary copied'**
  String get receiptCopiedNotice;

  /// No description provided for @doneButton.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get doneButton;

  /// No description provided for @validationAccountNo.
  ///
  /// In en, this message translates to:
  /// **'Enter a 9-digit account number'**
  String get validationAccountNo;

  /// No description provided for @validationInvalidAmount.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid amount greater than 0'**
  String get validationInvalidAmount;

  /// No description provided for @receiveQrTitle.
  ///
  /// In en, this message translates to:
  /// **'My KHQR'**
  String get receiveQrTitle;

  /// No description provided for @receiveQrSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Scan to pay into your Demo Bank wallet'**
  String get receiveQrSubtitle;

  /// No description provided for @optionalAmountLabel.
  ///
  /// In en, this message translates to:
  /// **'Request Amount (Optional)'**
  String get optionalAmountLabel;

  /// No description provided for @staticQrBadge.
  ///
  /// In en, this message translates to:
  /// **'Static KHQR (Any Amount)'**
  String get staticQrBadge;

  /// No description provided for @dynamicQrBadge.
  ///
  /// In en, this message translates to:
  /// **'Dynamic KHQR (Fixed Amount)'**
  String get dynamicQrBadge;

  /// No description provided for @copyPayloadButton.
  ///
  /// In en, this message translates to:
  /// **'Copy KHQR Code'**
  String get copyPayloadButton;

  /// No description provided for @sharePayloadButton.
  ///
  /// In en, this message translates to:
  /// **'Share KHQR'**
  String get sharePayloadButton;

  /// No description provided for @payloadCopiedNotice.
  ///
  /// In en, this message translates to:
  /// **'KHQR payload copied'**
  String get payloadCopiedNotice;

  /// No description provided for @scanQrTitle.
  ///
  /// In en, this message translates to:
  /// **'Scan KHQR'**
  String get scanQrTitle;

  /// No description provided for @scanQrInstruction.
  ///
  /// In en, this message translates to:
  /// **'Align an internal Demo Bank KHQR code inside the frame'**
  String get scanQrInstruction;

  /// No description provided for @pasteQrButton.
  ///
  /// In en, this message translates to:
  /// **'Paste KHQR'**
  String get pasteQrButton;

  /// No description provided for @pasteQrDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Paste KHQR Payload'**
  String get pasteQrDialogTitle;

  /// No description provided for @pasteQrHint.
  ///
  /// In en, this message translates to:
  /// **'Paste EMVCo KHQR string'**
  String get pasteQrHint;

  /// No description provided for @toggleTorchTooltip.
  ///
  /// In en, this message translates to:
  /// **'Toggle flashlight'**
  String get toggleTorchTooltip;

  /// No description provided for @qrPayConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'KHQR Payment'**
  String get qrPayConfirmTitle;

  /// No description provided for @qrPayButton.
  ///
  /// In en, this message translates to:
  /// **'Pay Now'**
  String get qrPayButton;

  /// No description provided for @qrFixedAmountNote.
  ///
  /// In en, this message translates to:
  /// **'Amount locked by dynamic KHQR'**
  String get qrFixedAmountNote;

  /// No description provided for @qrErrorInvalidFormat.
  ///
  /// In en, this message translates to:
  /// **'Not a valid Demo Bank KHQR code.'**
  String get qrErrorInvalidFormat;

  /// No description provided for @qrErrorInvalidChecksum.
  ///
  /// In en, this message translates to:
  /// **'KHQR checksum verification failed.'**
  String get qrErrorInvalidChecksum;

  /// No description provided for @qrErrorUnsupportedCurrency.
  ///
  /// In en, this message translates to:
  /// **'Unsupported KHQR currency.'**
  String get qrErrorUnsupportedCurrency;

  /// No description provided for @qrErrorNoMatchingAccount.
  ///
  /// In en, this message translates to:
  /// **'You do not have a {currency} wallet to pay this KHQR.'**
  String qrErrorNoMatchingAccount(String currency);

  /// No description provided for @qrScannerCameraError.
  ///
  /// In en, this message translates to:
  /// **'Camera unavailable. You can paste a KHQR code below.'**
  String get qrScannerCameraError;

  /// No description provided for @qrLoginApproveTitle.
  ///
  /// In en, this message translates to:
  /// **'Approve Web Portal Login?'**
  String get qrLoginApproveTitle;

  /// No description provided for @qrLoginApproveSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in to Demo Bank Web Portal as {name}.'**
  String qrLoginApproveSubtitle(String name);

  /// No description provided for @qrLoginTokenLabel.
  ///
  /// In en, this message translates to:
  /// **'Session Token'**
  String get qrLoginTokenLabel;

  /// No description provided for @qrLoginApproveButton.
  ///
  /// In en, this message translates to:
  /// **'Approve Login'**
  String get qrLoginApproveButton;

  /// No description provided for @qrLoginSuccessTitle.
  ///
  /// In en, this message translates to:
  /// **'Web Portal Approved'**
  String get qrLoginSuccessTitle;

  /// No description provided for @qrLoginSuccessSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The Demo Bank Web Portal is now signed in.'**
  String get qrLoginSuccessSubtitle;

  /// No description provided for @qrLoginErrorNotFound.
  ///
  /// In en, this message translates to:
  /// **'QR login session was not found.'**
  String get qrLoginErrorNotFound;

  /// No description provided for @qrLoginErrorExpired.
  ///
  /// In en, this message translates to:
  /// **'This QR login code has expired. Refresh it on the web portal.'**
  String get qrLoginErrorExpired;

  /// No description provided for @qrLoginErrorAlreadyApproved.
  ///
  /// In en, this message translates to:
  /// **'This QR login code has already been used.'**
  String get qrLoginErrorAlreadyApproved;

  /// No description provided for @webPortalLoginLabel.
  ///
  /// In en, this message translates to:
  /// **'Web Portal QR Login'**
  String get webPortalLoginLabel;

  /// No description provided for @webPortalLoginSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Scan the QR code on the web portal to sign in'**
  String get webPortalLoginSubtitle;

  /// No description provided for @historyTitle.
  ///
  /// In en, this message translates to:
  /// **'Transaction History'**
  String get historyTitle;

  /// No description provided for @searchTransactionsHint.
  ///
  /// In en, this message translates to:
  /// **'Search by note, account, amount...'**
  String get searchTransactionsHint;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @filterToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get filterToday;

  /// No description provided for @filterThisWeek.
  ///
  /// In en, this message translates to:
  /// **'This Week'**
  String get filterThisWeek;

  /// No description provided for @filterThisMonth.
  ///
  /// In en, this message translates to:
  /// **'This Month'**
  String get filterThisMonth;

  /// No description provided for @filterCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get filterCustom;

  /// No description provided for @filterTypeLabel.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get filterTypeLabel;

  /// No description provided for @filterCurrencyLabel.
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get filterCurrencyLabel;

  /// No description provided for @filterDateRangeLabel.
  ///
  /// In en, this message translates to:
  /// **'Date Range'**
  String get filterDateRangeLabel;

  /// No description provided for @noMatchingTransactions.
  ///
  /// In en, this message translates to:
  /// **'No transactions match your search.'**
  String get noMatchingTransactions;

  /// No description provided for @clearFiltersButton.
  ///
  /// In en, this message translates to:
  /// **'Reset Filters'**
  String get clearFiltersButton;

  /// No description provided for @seeAllTransactions.
  ///
  /// In en, this message translates to:
  /// **'See All'**
  String get seeAllTransactions;

  /// No description provided for @transactionDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Transaction Details'**
  String get transactionDetailTitle;

  /// No description provided for @transactionIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Transaction ID'**
  String get transactionIdLabel;

  /// No description provided for @transactionTypeLabel.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get transactionTypeLabel;

  /// No description provided for @transactionStatusLabel.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get transactionStatusLabel;

  /// No description provided for @transactionTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get transactionTimeLabel;

  /// No description provided for @transactionNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get transactionNoteLabel;

  /// No description provided for @copyIdTooltip.
  ///
  /// In en, this message translates to:
  /// **'Copy ID'**
  String get copyIdTooltip;

  /// No description provided for @idCopiedNotice.
  ///
  /// In en, this message translates to:
  /// **'Transaction ID copied'**
  String get idCopiedNotice;

  /// No description provided for @typeTransfer.
  ///
  /// In en, this message translates to:
  /// **'Transfer'**
  String get typeTransfer;

  /// No description provided for @typeQrPayment.
  ///
  /// In en, this message translates to:
  /// **'QR Payment'**
  String get typeQrPayment;

  /// No description provided for @statusSuccess.
  ///
  /// In en, this message translates to:
  /// **'Success'**
  String get statusSuccess;

  /// No description provided for @statusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get statusFailed;

  /// No description provided for @analyticsTitle.
  ///
  /// In en, this message translates to:
  /// **'Spending & Analytics'**
  String get analyticsTitle;

  /// No description provided for @spendingSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Spending Breakdown'**
  String get spendingSummaryTitle;

  /// No description provided for @totalSpentLabel.
  ///
  /// In en, this message translates to:
  /// **'Total Spent'**
  String get totalSpentLabel;

  /// No description provided for @totalReceivedLabel.
  ///
  /// In en, this message translates to:
  /// **'Total Received'**
  String get totalReceivedLabel;

  /// No description provided for @netBalanceLabel.
  ///
  /// In en, this message translates to:
  /// **'Net Flow'**
  String get netBalanceLabel;

  /// No description provided for @monthlyOverviewLabel.
  ///
  /// In en, this message translates to:
  /// **'Monthly Activity'**
  String get monthlyOverviewLabel;

  /// No description provided for @dailyOverviewLabel.
  ///
  /// In en, this message translates to:
  /// **'Daily Activity'**
  String get dailyOverviewLabel;

  /// No description provided for @noSpendingData.
  ///
  /// In en, this message translates to:
  /// **'No transactions recorded for this period.'**
  String get noSpendingData;

  /// No description provided for @periodThisMonth.
  ///
  /// In en, this message translates to:
  /// **'This Month'**
  String get periodThisMonth;

  /// No description provided for @periodLast3Months.
  ///
  /// In en, this message translates to:
  /// **'Last 3 Months'**
  String get periodLast3Months;

  /// No description provided for @periodAllTime.
  ///
  /// In en, this message translates to:
  /// **'All Time'**
  String get periodAllTime;

  /// No description provided for @notificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notificationsTitle;

  /// No description provided for @noNotificationsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No notifications yet.'**
  String get noNotificationsEmpty;

  /// No description provided for @markAllAsRead.
  ///
  /// In en, this message translates to:
  /// **'Mark all as read'**
  String get markAllAsRead;

  /// No description provided for @notificationTransferReceived.
  ///
  /// In en, this message translates to:
  /// **'Money Received'**
  String get notificationTransferReceived;

  /// No description provided for @incomingTransferNotice.
  ///
  /// In en, this message translates to:
  /// **'Received {amount} from {account}'**
  String incomingTransferNotice(String amount, String account);

  /// No description provided for @paymentHubTitle.
  ///
  /// In en, this message translates to:
  /// **'Payments & Services'**
  String get paymentHubTitle;

  /// No description provided for @servicesTitle.
  ///
  /// In en, this message translates to:
  /// **'Services'**
  String get servicesTitle;

  /// No description provided for @serviceMobileTopUp.
  ///
  /// In en, this message translates to:
  /// **'Mobile Top-Up'**
  String get serviceMobileTopUp;

  /// No description provided for @serviceElectricity.
  ///
  /// In en, this message translates to:
  /// **'Electricity (EDC)'**
  String get serviceElectricity;

  /// No description provided for @serviceWater.
  ///
  /// In en, this message translates to:
  /// **'Water (PPWSA)'**
  String get serviceWater;

  /// No description provided for @serviceInternet.
  ///
  /// In en, this message translates to:
  /// **'Internet & Wifi'**
  String get serviceInternet;

  /// No description provided for @phoneTopUpTitle.
  ///
  /// In en, this message translates to:
  /// **'Mobile Top-Up'**
  String get phoneTopUpTitle;

  /// No description provided for @phoneTopUpSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Instant mobile balance reload'**
  String get phoneTopUpSubtitle;

  /// No description provided for @selectOperatorLabel.
  ///
  /// In en, this message translates to:
  /// **'Select Operator'**
  String get selectOperatorLabel;

  /// No description provided for @phoneNumberLabel.
  ///
  /// In en, this message translates to:
  /// **'Phone Number'**
  String get phoneNumberLabel;

  /// No description provided for @selectAmountLabel.
  ///
  /// In en, this message translates to:
  /// **'Select Amount'**
  String get selectAmountLabel;

  /// No description provided for @topUpSuccessTitle.
  ///
  /// In en, this message translates to:
  /// **'Top-Up Successful'**
  String get topUpSuccessTitle;

  /// No description provided for @topUpSuccessSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your mobile reload has been processed'**
  String get topUpSuccessSubtitle;

  /// No description provided for @topUpButton.
  ///
  /// In en, this message translates to:
  /// **'Top-Up Now'**
  String get topUpButton;

  /// No description provided for @billPaymentTitle.
  ///
  /// In en, this message translates to:
  /// **'Bill Payments'**
  String get billPaymentTitle;

  /// No description provided for @billPaymentSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Pay utilities, water, electricity & internet'**
  String get billPaymentSubtitle;

  /// No description provided for @selectBillerLabel.
  ///
  /// In en, this message translates to:
  /// **'Select Biller'**
  String get selectBillerLabel;

  /// No description provided for @billReferenceLabel.
  ///
  /// In en, this message translates to:
  /// **'Consumer / Account ID'**
  String get billReferenceLabel;

  /// No description provided for @billReferenceHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. MTR-98213'**
  String get billReferenceHint;

  /// No description provided for @billPaySuccessTitle.
  ///
  /// In en, this message translates to:
  /// **'Bill Paid Successfully'**
  String get billPaySuccessTitle;

  /// No description provided for @billPaySuccessSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your payment has been completed'**
  String get billPaySuccessSubtitle;

  /// No description provided for @payBillButton.
  ///
  /// In en, this message translates to:
  /// **'Pay Bill'**
  String get payBillButton;

  /// No description provided for @authorizePaymentTitle.
  ///
  /// In en, this message translates to:
  /// **'Authorize Payment'**
  String get authorizePaymentTitle;

  /// No description provided for @authorizePaymentSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enter your 6-digit PIN to pay {amount} for {biller}'**
  String authorizePaymentSubtitle(String amount, String biller);

  /// No description provided for @validationPhone.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid phone number'**
  String get validationPhone;

  /// No description provided for @validationBillReference.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid consumer / bill ID'**
  String get validationBillReference;

  /// No description provided for @profileTitle.
  ///
  /// In en, this message translates to:
  /// **'User Profile'**
  String get profileTitle;

  /// No description provided for @editNameTitle.
  ///
  /// In en, this message translates to:
  /// **'Personal Details'**
  String get editNameTitle;

  /// No description provided for @saveProfileButton.
  ///
  /// In en, this message translates to:
  /// **'Save Profile'**
  String get saveProfileButton;

  /// No description provided for @profileUpdatedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Profile updated successfully'**
  String get profileUpdatedSuccess;

  /// No description provided for @memberSinceLabel.
  ///
  /// In en, this message translates to:
  /// **'Member Since'**
  String get memberSinceLabel;

  /// No description provided for @securitySettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Security Settings'**
  String get securitySettingsTitle;

  /// No description provided for @pinStatusSet.
  ///
  /// In en, this message translates to:
  /// **'6-Digit Security PIN (Active)'**
  String get pinStatusSet;

  /// No description provided for @biometricStatusLabel.
  ///
  /// In en, this message translates to:
  /// **'Biometric Authentication'**
  String get biometricStatusLabel;

  /// No description provided for @phoneOrEmailLabel.
  ///
  /// In en, this message translates to:
  /// **'Phone Number or Email'**
  String get phoneOrEmailLabel;

  /// No description provided for @accountsTitle.
  ///
  /// In en, this message translates to:
  /// **'My Accounts'**
  String get accountsTitle;

  /// No description provided for @openAccountTitle.
  ///
  /// In en, this message translates to:
  /// **'Open New Account'**
  String get openAccountTitle;

  /// No description provided for @openAccountSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Select your account type and currency'**
  String get openAccountSubtitle;

  /// No description provided for @accountTypeLabel.
  ///
  /// In en, this message translates to:
  /// **'Account Type'**
  String get accountTypeLabel;

  /// No description provided for @accountTypeSavings.
  ///
  /// In en, this message translates to:
  /// **'Savings'**
  String get accountTypeSavings;

  /// No description provided for @accountTypeCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get accountTypeCurrent;

  /// No description provided for @accountTypeFixed.
  ///
  /// In en, this message translates to:
  /// **'Fixed Deposit'**
  String get accountTypeFixed;

  /// No description provided for @accountCurrencyLabel.
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get accountCurrencyLabel;

  /// No description provided for @accountNicknameLabel.
  ///
  /// In en, this message translates to:
  /// **'Account Nickname (Optional)'**
  String get accountNicknameLabel;

  /// No description provided for @accountNicknameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Vacation Fund, Shopping'**
  String get accountNicknameHint;

  /// No description provided for @openAccountSubmitButton.
  ///
  /// In en, this message translates to:
  /// **'Open Account Now'**
  String get openAccountSubmitButton;

  /// No description provided for @openAccountSuccess.
  ///
  /// In en, this message translates to:
  /// **'Account created successfully'**
  String get openAccountSuccess;

  /// No description provided for @accountDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Account Details'**
  String get accountDetailTitle;

  /// No description provided for @accountStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get accountStatusActive;

  /// No description provided for @accountStatusFrozen.
  ///
  /// In en, this message translates to:
  /// **'Frozen'**
  String get accountStatusFrozen;

  /// No description provided for @accountStatusClosed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get accountStatusClosed;

  /// No description provided for @primaryAccountBadge.
  ///
  /// In en, this message translates to:
  /// **'Primary'**
  String get primaryAccountBadge;

  /// No description provided for @setPrimaryAccountButton.
  ///
  /// In en, this message translates to:
  /// **'Set as Primary Account'**
  String get setPrimaryAccountButton;

  /// No description provided for @setPrimaryAccountSuccess.
  ///
  /// In en, this message translates to:
  /// **'Primary account updated'**
  String get setPrimaryAccountSuccess;

  /// No description provided for @editNicknameButton.
  ///
  /// In en, this message translates to:
  /// **'Edit Nickname'**
  String get editNicknameButton;

  /// No description provided for @editNicknameTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Account Nickname'**
  String get editNicknameTitle;

  /// No description provided for @nicknameUpdatedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Nickname updated successfully'**
  String get nicknameUpdatedSuccess;

  /// No description provided for @freezeAccountButton.
  ///
  /// In en, this message translates to:
  /// **'Freeze Account'**
  String get freezeAccountButton;

  /// No description provided for @freezeAccountConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Freeze Account?'**
  String get freezeAccountConfirmTitle;

  /// No description provided for @freezeAccountConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Enter your 6-digit PIN to freeze this account. Outgoing transactions will be paused.'**
  String get freezeAccountConfirmMessage;

  /// No description provided for @accountFrozenSuccess.
  ///
  /// In en, this message translates to:
  /// **'Account has been frozen'**
  String get accountFrozenSuccess;

  /// No description provided for @unfreezeAccountButton.
  ///
  /// In en, this message translates to:
  /// **'Unfreeze Account'**
  String get unfreezeAccountButton;

  /// No description provided for @unfreezeAccountConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Unfreeze Account?'**
  String get unfreezeAccountConfirmTitle;

  /// No description provided for @unfreezeAccountConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Enter your 6-digit PIN to restore normal account operations.'**
  String get unfreezeAccountConfirmMessage;

  /// No description provided for @accountUnfrozenSuccess.
  ///
  /// In en, this message translates to:
  /// **'Account has been unfrozen'**
  String get accountUnfrozenSuccess;

  /// No description provided for @closeAccountButton.
  ///
  /// In en, this message translates to:
  /// **'Close Account'**
  String get closeAccountButton;

  /// No description provided for @closeAccountConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Close Account?'**
  String get closeAccountConfirmTitle;

  /// No description provided for @closeAccountConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Enter your 6-digit PIN to close this account permanently. This action cannot be undone.'**
  String get closeAccountConfirmMessage;

  /// No description provided for @accountClosedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Account has been closed'**
  String get accountClosedSuccess;

  /// No description provided for @accountErrorPositiveBalance.
  ///
  /// In en, this message translates to:
  /// **'Cannot close account with remaining balance. Please transfer out all funds first.'**
  String get accountErrorPositiveBalance;

  /// No description provided for @accountErrorAlreadyClosed.
  ///
  /// In en, this message translates to:
  /// **'This account is already closed.'**
  String get accountErrorAlreadyClosed;

  /// No description provided for @accountErrorNotActive.
  ///
  /// In en, this message translates to:
  /// **'Account is not in active state.'**
  String get accountErrorNotActive;

  /// No description provided for @accountErrorNotFrozen.
  ///
  /// In en, this message translates to:
  /// **'Account is not in frozen state.'**
  String get accountErrorNotFrozen;

  /// No description provided for @accountErrorNotFound.
  ///
  /// In en, this message translates to:
  /// **'Account was not found.'**
  String get accountErrorNotFound;

  /// No description provided for @accountErrorUnknown.
  ///
  /// In en, this message translates to:
  /// **'Account operation failed. Please try again.'**
  String get accountErrorUnknown;

  /// No description provided for @openedOnLabel.
  ///
  /// In en, this message translates to:
  /// **'Opened On'**
  String get openedOnLabel;

  /// No description provided for @accountSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Account Summary'**
  String get accountSummaryTitle;

  /// No description provided for @accountNumberTitle.
  ///
  /// In en, this message translates to:
  /// **'Account Number'**
  String get accountNumberTitle;

  /// No description provided for @noAccountsTitle.
  ///
  /// In en, this message translates to:
  /// **'No Accounts Found'**
  String get noAccountsTitle;

  /// No description provided for @totalBalanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Total Balance'**
  String get totalBalanceTitle;

  /// No description provided for @currentBalanceLabel.
  ///
  /// In en, this message translates to:
  /// **'Current Balance'**
  String get currentBalanceLabel;

  /// No description provided for @totalUsdLabel.
  ///
  /// In en, this message translates to:
  /// **'Total USD'**
  String get totalUsdLabel;

  /// No description provided for @totalKhrLabel.
  ///
  /// In en, this message translates to:
  /// **'Total KHR'**
  String get totalKhrLabel;

  /// No description provided for @monthlySummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Monthly Summary'**
  String get monthlySummaryTitle;

  /// No description provided for @incomeLabel.
  ///
  /// In en, this message translates to:
  /// **'Income'**
  String get incomeLabel;

  /// No description provided for @expenseLabel.
  ///
  /// In en, this message translates to:
  /// **'Expense'**
  String get expenseLabel;

  /// No description provided for @weekLabel.
  ///
  /// In en, this message translates to:
  /// **'Week {week}'**
  String weekLabel(int week);

  /// No description provided for @holdBalanceNotice.
  ///
  /// In en, this message translates to:
  /// **'Held: {amount}'**
  String holdBalanceNotice(String amount);

  /// No description provided for @typeDeposit.
  ///
  /// In en, this message translates to:
  /// **'Deposit'**
  String get typeDeposit;

  /// No description provided for @typeWithdraw.
  ///
  /// In en, this message translates to:
  /// **'Withdrawal'**
  String get typeWithdraw;

  /// No description provided for @typePayment.
  ///
  /// In en, this message translates to:
  /// **'Payment'**
  String get typePayment;

  /// No description provided for @typeFee.
  ///
  /// In en, this message translates to:
  /// **'Bank Fee'**
  String get typeFee;

  /// No description provided for @typeTransferIn.
  ///
  /// In en, this message translates to:
  /// **'Transfer In'**
  String get typeTransferIn;

  /// No description provided for @typeTransferOut.
  ///
  /// In en, this message translates to:
  /// **'Transfer Out'**
  String get typeTransferOut;

  /// No description provided for @statusPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get statusPending;

  /// No description provided for @groupToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get groupToday;

  /// No description provided for @groupYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get groupYesterday;

  /// No description provided for @filterBottomSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Filter Transactions'**
  String get filterBottomSheetTitle;

  /// No description provided for @filterStatusLabel.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get filterStatusLabel;

  /// No description provided for @filterAccountLabel.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get filterAccountLabel;

  /// No description provided for @filterAmountRangeLabel.
  ///
  /// In en, this message translates to:
  /// **'Amount Range'**
  String get filterAmountRangeLabel;

  /// No description provided for @minAmountLabel.
  ///
  /// In en, this message translates to:
  /// **'Min Amount'**
  String get minAmountLabel;

  /// No description provided for @maxAmountLabel.
  ///
  /// In en, this message translates to:
  /// **'Max Amount'**
  String get maxAmountLabel;

  /// No description provided for @applyFiltersButton.
  ///
  /// In en, this message translates to:
  /// **'Apply Filters'**
  String get applyFiltersButton;

  /// No description provided for @resetFiltersButton.
  ///
  /// In en, this message translates to:
  /// **'Reset Filters'**
  String get resetFiltersButton;

  /// No description provided for @mockActionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Demo Simulation'**
  String get mockActionsTitle;

  /// No description provided for @mockDepositButton.
  ///
  /// In en, this message translates to:
  /// **'Mock Deposit'**
  String get mockDepositButton;

  /// No description provided for @mockTransferButton.
  ///
  /// In en, this message translates to:
  /// **'Mock Transfer'**
  String get mockTransferButton;

  /// No description provided for @mockDepositSuccess.
  ///
  /// In en, this message translates to:
  /// **'Demo deposit successful'**
  String get mockDepositSuccess;

  /// No description provided for @mockTransferSuccess.
  ///
  /// In en, this message translates to:
  /// **'Demo transfer generated successfully'**
  String get mockTransferSuccess;

  /// No description provided for @counterpartyLabel.
  ///
  /// In en, this message translates to:
  /// **'Counterparty'**
  String get counterpartyLabel;

  /// No description provided for @referenceLabel.
  ///
  /// In en, this message translates to:
  /// **'Reference'**
  String get referenceLabel;

  /// No description provided for @balanceAfterLabel.
  ///
  /// In en, this message translates to:
  /// **'Balance After'**
  String get balanceAfterLabel;

  /// No description provided for @downloadPdfReceipt.
  ///
  /// In en, this message translates to:
  /// **'Save / Print PDF'**
  String get downloadPdfReceipt;

  /// No description provided for @shareReceiptText.
  ///
  /// In en, this message translates to:
  /// **'Share Receipt'**
  String get shareReceiptText;

  /// No description provided for @enterDepositAmount.
  ///
  /// In en, this message translates to:
  /// **'Deposit amount'**
  String get enterDepositAmount;

  /// No description provided for @enterTransferAmount.
  ///
  /// In en, this message translates to:
  /// **'Transfer amount'**
  String get enterTransferAmount;

  /// No description provided for @recipientAccount.
  ///
  /// In en, this message translates to:
  /// **'Recipient Account'**
  String get recipientAccount;

  /// No description provided for @recipientName.
  ///
  /// In en, this message translates to:
  /// **'Recipient Name'**
  String get recipientName;

  /// No description provided for @filterCustomRange.
  ///
  /// In en, this message translates to:
  /// **'Custom Range'**
  String get filterCustomRange;

  /// No description provided for @promotionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Promotions & Services'**
  String get promotionsTitle;

  /// No description provided for @promoFixedDepositTag.
  ///
  /// In en, this message translates to:
  /// **'Up to 7.5% p.a.'**
  String get promoFixedDepositTag;

  /// No description provided for @promoFixedDepositTitle.
  ///
  /// In en, this message translates to:
  /// **'High-Yield Fixed Deposit'**
  String get promoFixedDepositTitle;

  /// No description provided for @promoFixedDepositSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Grow your wealth with guaranteed high returns'**
  String get promoFixedDepositSubtitle;

  /// No description provided for @promoFixedDepositAction.
  ///
  /// In en, this message translates to:
  /// **'Open Now'**
  String get promoFixedDepositAction;

  /// No description provided for @promoVirtualCardTag.
  ///
  /// In en, this message translates to:
  /// **'Virtual Mastercard'**
  String get promoVirtualCardTag;

  /// No description provided for @promoVirtualCardTitle.
  ///
  /// In en, this message translates to:
  /// **'Safe Online Shopping'**
  String get promoVirtualCardTitle;

  /// No description provided for @promoVirtualCardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Instant issuance with freeze & security controls'**
  String get promoVirtualCardSubtitle;

  /// No description provided for @promoVirtualCardAction.
  ///
  /// In en, this message translates to:
  /// **'View Cards'**
  String get promoVirtualCardAction;

  /// No description provided for @promoKhqrTag.
  ///
  /// In en, this message translates to:
  /// **'National KHQR'**
  String get promoKhqrTag;

  /// No description provided for @promoKhqrTitle.
  ///
  /// In en, this message translates to:
  /// **'Instant QR Payments'**
  String get promoKhqrTitle;

  /// No description provided for @promoKhqrSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Zero fee, fast and secure at over 1.5M merchants'**
  String get promoKhqrSubtitle;

  /// No description provided for @promoKhqrAction.
  ///
  /// In en, this message translates to:
  /// **'Scan QR'**
  String get promoKhqrAction;

  /// No description provided for @personalInfoLink.
  ///
  /// In en, this message translates to:
  /// **'Personal Info ›'**
  String get personalInfoLink;

  /// No description provided for @bankingServicesTitle.
  ///
  /// In en, this message translates to:
  /// **'Banking Services'**
  String get bankingServicesTitle;

  /// No description provided for @serviceBillPayment.
  ///
  /// In en, this message translates to:
  /// **'Bill Payment'**
  String get serviceBillPayment;

  /// No description provided for @serviceBillPaymentSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Utilities & services'**
  String get serviceBillPaymentSubtitle;

  /// No description provided for @serviceTransfer.
  ///
  /// In en, this message translates to:
  /// **'Transfer'**
  String get serviceTransfer;

  /// No description provided for @serviceTransferSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Instant & zero fee'**
  String get serviceTransferSubtitle;

  /// No description provided for @serviceCards.
  ///
  /// In en, this message translates to:
  /// **'Cards'**
  String get serviceCards;

  /// No description provided for @serviceTopUp.
  ///
  /// In en, this message translates to:
  /// **'Phone Top-up'**
  String get serviceTopUp;

  /// No description provided for @serviceQrPay.
  ///
  /// In en, this message translates to:
  /// **'QR Payment'**
  String get serviceQrPay;

  /// No description provided for @serviceDeposits.
  ///
  /// In en, this message translates to:
  /// **'Deposits'**
  String get serviceDeposits;

  /// No description provided for @serviceLoans.
  ///
  /// In en, this message translates to:
  /// **'Loans'**
  String get serviceLoans;

  /// No description provided for @serviceQuickCash.
  ///
  /// In en, this message translates to:
  /// **'Quick Cash'**
  String get serviceQuickCash;

  /// No description provided for @exchangeRateTitle.
  ///
  /// In en, this message translates to:
  /// **'Exchange Rates'**
  String get exchangeRateTitle;

  /// No description provided for @exchangeRatePill.
  ///
  /// In en, this message translates to:
  /// **'1 USD = 4,115 KHR'**
  String get exchangeRatePill;

  /// No description provided for @myPointsTitle.
  ///
  /// In en, this message translates to:
  /// **'My Rewards Points'**
  String get myPointsTitle;

  /// No description provided for @myPointsPill.
  ///
  /// In en, this message translates to:
  /// **'1,250 pts'**
  String get myPointsPill;

  /// No description provided for @quickLoanTitle.
  ///
  /// In en, this message translates to:
  /// **'Quick Cash Loan'**
  String get quickLoanTitle;

  /// No description provided for @quickLoanSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Instant loan approval with immediate disbursement'**
  String get quickLoanSubtitle;

  /// No description provided for @loanAmountLabel.
  ///
  /// In en, this message translates to:
  /// **'Loan Amount'**
  String get loanAmountLabel;

  /// No description provided for @loanTenureLabel.
  ///
  /// In en, this message translates to:
  /// **'Tenure (Months)'**
  String get loanTenureLabel;

  /// No description provided for @loanMonthlyPaymentLabel.
  ///
  /// In en, this message translates to:
  /// **'Estimated Monthly Payment'**
  String get loanMonthlyPaymentLabel;

  /// No description provided for @loanInterestRateLabel.
  ///
  /// In en, this message translates to:
  /// **'Interest Rate'**
  String get loanInterestRateLabel;

  /// No description provided for @loanDisburseAccount.
  ///
  /// In en, this message translates to:
  /// **'Disburse To Account'**
  String get loanDisburseAccount;

  /// No description provided for @applyLoanButton.
  ///
  /// In en, this message translates to:
  /// **'Apply & Disburse Now'**
  String get applyLoanButton;

  /// No description provided for @loanSuccessMessage.
  ///
  /// In en, this message translates to:
  /// **'Loan disbursed successfully into your account!'**
  String get loanSuccessMessage;

  /// No description provided for @cardlessCashTitle.
  ///
  /// In en, this message translates to:
  /// **'Cardless Quick Cash'**
  String get cardlessCashTitle;

  /// No description provided for @cardlessCashSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Withdraw cash at any Demo Bank ATM without a card'**
  String get cardlessCashSubtitle;

  /// No description provided for @cashCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'ATM Cash Code'**
  String get cashCodeLabel;

  /// No description provided for @cashCodeExpiresNotice.
  ///
  /// In en, this message translates to:
  /// **'Code valid for 15 minutes'**
  String get cashCodeExpiresNotice;

  /// No description provided for @cashWithdrawalStep1.
  ///
  /// In en, this message translates to:
  /// **'Go to any Demo Bank ATM'**
  String get cashWithdrawalStep1;

  /// No description provided for @cashWithdrawalStep2.
  ///
  /// In en, this message translates to:
  /// **'Select \'Cardless Cash\' on the ATM screen'**
  String get cashWithdrawalStep2;

  /// No description provided for @cashWithdrawalStep3.
  ///
  /// In en, this message translates to:
  /// **'Scan the QR code or enter this 6-digit code + your PIN'**
  String get cashWithdrawalStep3;

  /// No description provided for @simulateAtmCashOut.
  ///
  /// In en, this message translates to:
  /// **'Simulate ATM Cash Out'**
  String get simulateAtmCashOut;

  /// No description provided for @cashOutSuccessMessage.
  ///
  /// In en, this message translates to:
  /// **'Cash withdrawn successfully from ATM!'**
  String get cashOutSuccessMessage;

  /// No description provided for @cardsManagementTitle.
  ///
  /// In en, this message translates to:
  /// **'Cards & Security'**
  String get cardsManagementTitle;

  /// No description provided for @cardsManagementSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manage your Virtual Mastercard and Debit controls'**
  String get cardsManagementSubtitle;

  /// No description provided for @cardFreezeToggle.
  ///
  /// In en, this message translates to:
  /// **'Freeze Card'**
  String get cardFreezeToggle;

  /// No description provided for @cardOnlineShoppingToggle.
  ///
  /// In en, this message translates to:
  /// **'Online Shopping'**
  String get cardOnlineShoppingToggle;

  /// No description provided for @cardContactlessToggle.
  ///
  /// In en, this message translates to:
  /// **'Contactless Payments'**
  String get cardContactlessToggle;

  /// No description provided for @cardDailyLimit.
  ///
  /// In en, this message translates to:
  /// **'Daily Spending Limit'**
  String get cardDailyLimit;

  /// No description provided for @showCardDetails.
  ///
  /// In en, this message translates to:
  /// **'Show Card Details'**
  String get showCardDetails;

  /// No description provided for @hideCardDetails.
  ///
  /// In en, this message translates to:
  /// **'Hide Card Details'**
  String get hideCardDetails;

  /// No description provided for @fixedDepositTitle.
  ///
  /// In en, this message translates to:
  /// **'Fixed Deposit Hub'**
  String get fixedDepositTitle;

  /// No description provided for @fixedDepositSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Earn up to 7.5% per annum with guaranteed returns'**
  String get fixedDepositSubtitle;

  /// No description provided for @openDepositButton.
  ///
  /// In en, this message translates to:
  /// **'Open Fixed Deposit'**
  String get openDepositButton;

  /// No description provided for @calculateInterest.
  ///
  /// In en, this message translates to:
  /// **'Calculate Returns'**
  String get calculateInterest;

  /// No description provided for @maturityDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Maturity Date'**
  String get maturityDateLabel;

  /// No description provided for @projectedInterestLabel.
  ///
  /// In en, this message translates to:
  /// **'Projected Earnings'**
  String get projectedInterestLabel;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'km'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'km':
      return AppLocalizationsKm();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
