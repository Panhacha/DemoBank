// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Demo Bank';

  @override
  String get demoDisclaimerTitle => 'Demo Environment Only';

  @override
  String get demoDisclaimerBody =>
      'All balances and transactions are simulated in Supabase. KHQR is for demo purposes only and is not connected to Bakong.';

  @override
  String get phaseZeroTitle => 'Phase 0: Foundation Ready';

  @override
  String get phaseZeroSubtitle =>
      'Flutter + Riverpod + GoRouter + Localization + Supabase SQL schema';

  @override
  String get languageLabel => 'Language';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageKhmer => 'ខ្មែរ (Khmer)';

  @override
  String get themeLabel => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get supabaseStatusTitle => 'Supabase Connection';

  @override
  String get supabaseConnected => 'Configured and initialized';

  @override
  String get supabaseNotConfigured =>
      'Missing SUPABASE_URL or SUPABASE_ANON_KEY. Run with --dart-define-from-file=.env.';

  @override
  String supabaseInitError(String message) {
    return 'Initialization error: $message';
  }

  @override
  String get sampleBalanceLabel => 'Demo Starting Balance';

  @override
  String get loadingLabel => 'Loading...';

  @override
  String get emptyStateDefault => 'No items available yet.';

  @override
  String get errorStateDefault => 'Something went wrong.';

  @override
  String get retryButton => 'Retry';

  @override
  String get nextPhaseNotice =>
      'Phase 1 security active. Dashboard, transfers, and KHQR will be enabled in upcoming phases.';

  @override
  String get loginTitle => 'Welcome Back';

  @override
  String get loginSubtitle => 'Sign in to your Demo Bank account';

  @override
  String get registerTitle => 'Create Account';

  @override
  String get registerSubtitle => 'Start with a simulated USD & KHR demo wallet';

  @override
  String get fullNameLabel => 'Full Name';

  @override
  String get phoneLabel => 'Phone Number (Optional)';

  @override
  String get emailLabel => 'Email';

  @override
  String get passwordLabel => 'Password';

  @override
  String get confirmPasswordLabel => 'Confirm Password';

  @override
  String get signInButton => 'Sign In';

  @override
  String get createAccountButton => 'Create Account';

  @override
  String get noAccountPrompt => 'Don\'t have an account?';

  @override
  String get haveAccountPrompt => 'Already have an account?';

  @override
  String get goToRegister => 'Register';

  @override
  String get goToLogin => 'Sign In';

  @override
  String get validationRequired => 'This field is required';

  @override
  String get validationInvalidEmail => 'Enter a valid email address';

  @override
  String get validationPasswordLength =>
      'Password must be at least 6 characters';

  @override
  String get validationPasswordMismatch => 'Passwords do not match';

  @override
  String get authErrorInvalidCredentials => 'Invalid email or password.';

  @override
  String get authErrorEmailNotConfirmed =>
      'Please confirm your email address before signing in.';

  @override
  String get authErrorUserAlreadyExists =>
      'An account with this email or phone number already exists.';

  @override
  String get authErrorNetwork =>
      'Network error. Please check your connection and try again.';

  @override
  String get authErrorPinLocked =>
      'Too many wrong PIN attempts. Please wait 15 minutes before trying again.';

  @override
  String get authErrorPinNotSet => 'No PIN is configured for this account yet.';

  @override
  String get authErrorInvalidPinFormat => 'PIN must be exactly 6 digits.';

  @override
  String get authErrorWrongPin => 'Incorrect PIN. Please try again.';

  @override
  String get authErrorNotConfigured =>
      'Supabase is not configured yet. Create .env and run with --dart-define-from-file=.env.';

  @override
  String get authErrorUnknown => 'Authentication failed. Please try again.';

  @override
  String get registerCheckEmailNotice =>
      'Account created. Please check your email to confirm, then sign in.';

  @override
  String get pinSetupTitle => 'Create Your 6-Digit PIN';

  @override
  String get pinSetupSubtitle =>
      'Used to unlock the app and authorize transfers';

  @override
  String get pinConfirmTitle => 'Confirm Your PIN';

  @override
  String get pinConfirmSubtitle => 'Re-enter the same 6-digit PIN';

  @override
  String get pinChangeTitle => 'Change PIN';

  @override
  String get pinChangeSubtitle => 'Enter a new 6-digit PIN';

  @override
  String get pinMismatchError => 'PINs do not match. Please start again.';

  @override
  String get pinSavedSuccess => 'PIN updated successfully.';

  @override
  String get lockScreenTitle => 'Unlock Demo Bank';

  @override
  String lockScreenGreeting(String name) {
    return 'Hello, $name';
  }

  @override
  String get lockScreenEnterPin => 'Enter your 6-digit PIN';

  @override
  String get biometricPromptReason =>
      'Verify your identity to unlock Demo Bank';

  @override
  String get useBiometricsButton => 'Use Biometrics';

  @override
  String get biometricUnavailableNotice =>
      'Biometrics unavailable. Please use your PIN.';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get profileSectionTitle => 'Profile';

  @override
  String get preferencesSectionTitle => 'Preferences';

  @override
  String get securitySectionTitle => 'Security';

  @override
  String get biometricUnlockLabel => 'Biometric Unlock';

  @override
  String get biometricUnlockSubtitle => 'Unlock using fingerprint or Face ID';

  @override
  String get biometricNotSupportedSubtitle =>
      'Not supported or not enrolled on this device';

  @override
  String get changePinLabel => 'Change 6-Digit PIN';

  @override
  String get logoutButton => 'Sign Out';

  @override
  String get logoutConfirmTitle => 'Sign Out?';

  @override
  String get logoutConfirmMessage =>
      'You will need your email and password to sign back in.';

  @override
  String get cancelButton => 'Cancel';

  @override
  String signedInAsLabel(String name) {
    return 'Signed in as $name';
  }

  @override
  String get phaseOneHomeTitle => 'Account Ready';

  @override
  String get phaseOneHomeSubtitle =>
      'Your session, 6-digit PIN, and biometric lock are active.';

  @override
  String dashboardGreeting(String name) {
    return 'Hello, $name';
  }

  @override
  String get availableBalanceLabel => 'Available Balance';

  @override
  String accountNumberLabel(String accountNo) {
    return 'Account $accountNo';
  }

  @override
  String get accountNumberCopied => 'Account number copied';

  @override
  String get hideBalanceTooltip => 'Hide balance';

  @override
  String get showBalanceTooltip => 'Show balance';

  @override
  String get noAccountsEmpty => 'No accounts found for this profile.';

  @override
  String get accountsLoadError => 'Could not load your accounts.';

  @override
  String get quickActionsTitle => 'Quick Actions';

  @override
  String get yourCardTitle => 'Your Card';

  @override
  String get actionTransfer => 'Transfer';

  @override
  String get actionScanQr => 'Scan QR';

  @override
  String get actionReceive => 'Receive';

  @override
  String get actionMore => 'More';

  @override
  String actionComingSoon(String feature) {
    return '$feature will be enabled in the next phase.';
  }

  @override
  String get recentTransactionsTitle => 'Recent Transactions';

  @override
  String get recentTransactionsEmpty => 'No transactions yet for this account.';

  @override
  String get recentTransactionsError => 'Could not load recent transactions.';

  @override
  String get txTypeTransfer => 'Transfer';

  @override
  String get txTypeQrPayment => 'KHQR Payment';

  @override
  String get txStatusFailed => 'Failed';

  @override
  String get transferTitle => 'Transfer Money';

  @override
  String get fromAccountLabel => 'From Account';

  @override
  String get toAccountLabel => 'To Account';

  @override
  String get toAccountHint => '9-digit account number';

  @override
  String get lookupRecipientButton => 'Verify';

  @override
  String get recipientVerifiedLabel => 'Verified Recipient';

  @override
  String get recipientNotFoundError =>
      'Account not found. Check the 9-digit number.';

  @override
  String currencyMismatchError(String currency) {
    return 'Currency mismatch: recipient account is $currency.';
  }

  @override
  String get sameAccountError => 'Cannot transfer to the same account.';

  @override
  String get amountLabel => 'Amount';

  @override
  String get noteLabel => 'Note (Optional)';

  @override
  String get noteHint => 'Lunch, rent, etc.';

  @override
  String get reviewTransferButton => 'Review Transfer';

  @override
  String get reviewTransferTitle => 'Confirm Transfer';

  @override
  String get confirmAndSendButton => 'Confirm & Send';

  @override
  String get authorizeTransferTitle => 'Authorize Transfer';

  @override
  String authorizeTransferSubtitle(String amount) {
    return 'Enter your 6-digit PIN to confirm sending $amount';
  }

  @override
  String get saveToContactsLabel => 'Save recipient to contacts';

  @override
  String get savedContactsTitle => 'Saved Contacts';

  @override
  String get savedContactsEmpty => 'No saved contacts yet.';

  @override
  String get addContactTitle => 'Add Contact';

  @override
  String get contactNameLabel => 'Contact Name';

  @override
  String get saveButton => 'Save';

  @override
  String get deleteContactTooltip => 'Delete contact';

  @override
  String get contactSavedNotice => 'Contact saved';

  @override
  String get transferErrorInsufficientFunds =>
      'Insufficient balance in selected account.';

  @override
  String get transferErrorInvalidAmount =>
      'Enter a valid positive amount (up to 2 decimals).';

  @override
  String get transferErrorAccountNotFound =>
      'Source or recipient account was not found.';

  @override
  String get transferErrorInvalidPin =>
      'Incorrect PIN. Transfer was cancelled.';

  @override
  String get transferErrorCurrencyMismatch =>
      'Accounts must use the same currency.';

  @override
  String get transferErrorSameAccount => 'Cannot transfer to the same account.';

  @override
  String get transferErrorUnknown => 'Transfer failed. Please try again.';

  @override
  String get receiptTitle => 'Transfer Successful';

  @override
  String get receiptSubtitle => 'Your transfer has been completed';

  @override
  String get receiptReferenceLabel => 'Reference ID';

  @override
  String get receiptRecipientLabel => 'Recipient';

  @override
  String get receiptToAccountLabel => 'To Account';

  @override
  String get receiptFromAccountLabel => 'From Account';

  @override
  String get receiptDateLabel => 'Date & Time';

  @override
  String get receiptNoteLabel => 'Note';

  @override
  String get shareReceiptButton => 'Share Receipt';

  @override
  String get copyReceiptButton => 'Copy Summary';

  @override
  String get receiptCopiedNotice => 'Receipt summary copied';

  @override
  String get doneButton => 'Done';

  @override
  String get validationAccountNo => 'Enter a 9-digit account number';

  @override
  String get validationInvalidAmount => 'Enter a valid amount greater than 0';

  @override
  String get receiveQrTitle => 'My KHQR';

  @override
  String get receiveQrSubtitle => 'Scan to pay into your Demo Bank wallet';

  @override
  String get optionalAmountLabel => 'Request Amount (Optional)';

  @override
  String get staticQrBadge => 'Static KHQR (Any Amount)';

  @override
  String get dynamicQrBadge => 'Dynamic KHQR (Fixed Amount)';

  @override
  String get copyPayloadButton => 'Copy KHQR Code';

  @override
  String get sharePayloadButton => 'Share KHQR';

  @override
  String get payloadCopiedNotice => 'KHQR payload copied';

  @override
  String get scanQrTitle => 'Scan KHQR';

  @override
  String get scanQrInstruction =>
      'Align an internal Demo Bank KHQR code inside the frame';

  @override
  String get pasteQrButton => 'Paste KHQR';

  @override
  String get pasteQrDialogTitle => 'Paste KHQR Payload';

  @override
  String get pasteQrHint => 'Paste EMVCo KHQR string';

  @override
  String get toggleTorchTooltip => 'Toggle flashlight';

  @override
  String get qrPayConfirmTitle => 'KHQR Payment';

  @override
  String get qrPayButton => 'Pay Now';

  @override
  String get qrFixedAmountNote => 'Amount locked by dynamic KHQR';

  @override
  String get qrErrorInvalidFormat => 'Not a valid Demo Bank KHQR code.';

  @override
  String get qrErrorInvalidChecksum => 'KHQR checksum verification failed.';

  @override
  String get qrErrorUnsupportedCurrency => 'Unsupported KHQR currency.';

  @override
  String qrErrorNoMatchingAccount(String currency) {
    return 'You do not have a $currency wallet to pay this KHQR.';
  }

  @override
  String get qrScannerCameraError =>
      'Camera unavailable. You can paste a KHQR code below.';

  @override
  String get qrLoginApproveTitle => 'Approve Web Portal Login?';

  @override
  String qrLoginApproveSubtitle(String name) {
    return 'Sign in to Demo Bank Web Portal as $name.';
  }

  @override
  String get qrLoginTokenLabel => 'Session Token';

  @override
  String get qrLoginApproveButton => 'Approve Login';

  @override
  String get qrLoginSuccessTitle => 'Web Portal Approved';

  @override
  String get qrLoginSuccessSubtitle =>
      'The Demo Bank Web Portal is now signed in.';

  @override
  String get qrLoginErrorNotFound => 'QR login session was not found.';

  @override
  String get qrLoginErrorExpired =>
      'This QR login code has expired. Refresh it on the web portal.';

  @override
  String get qrLoginErrorAlreadyApproved =>
      'This QR login code has already been used.';

  @override
  String get webPortalLoginLabel => 'Web Portal QR Login';

  @override
  String get webPortalLoginSubtitle =>
      'Scan the QR code on the web portal to sign in';

  @override
  String get historyTitle => 'Transaction History';

  @override
  String get searchTransactionsHint => 'Search by note, account, amount...';

  @override
  String get filterAll => 'All';

  @override
  String get filterToday => 'Today';

  @override
  String get filterThisWeek => 'This Week';

  @override
  String get filterThisMonth => 'This Month';

  @override
  String get filterCustom => 'Custom';

  @override
  String get filterTypeLabel => 'Type';

  @override
  String get filterCurrencyLabel => 'Currency';

  @override
  String get filterDateRangeLabel => 'Date Range';

  @override
  String get noMatchingTransactions => 'No transactions match your search.';

  @override
  String get clearFiltersButton => 'Reset Filters';

  @override
  String get seeAllTransactions => 'See All';

  @override
  String get transactionDetailTitle => 'Transaction Details';

  @override
  String get transactionIdLabel => 'Transaction ID';

  @override
  String get transactionTypeLabel => 'Type';

  @override
  String get transactionStatusLabel => 'Status';

  @override
  String get transactionTimeLabel => 'Time';

  @override
  String get transactionNoteLabel => 'Note';

  @override
  String get copyIdTooltip => 'Copy ID';

  @override
  String get idCopiedNotice => 'Transaction ID copied';

  @override
  String get typeTransfer => 'Transfer';

  @override
  String get typeQrPayment => 'QR Payment';

  @override
  String get statusSuccess => 'Success';

  @override
  String get statusFailed => 'Failed';

  @override
  String get analyticsTitle => 'Spending & Analytics';

  @override
  String get spendingSummaryTitle => 'Spending Breakdown';

  @override
  String get totalSpentLabel => 'Total Spent';

  @override
  String get totalReceivedLabel => 'Total Received';

  @override
  String get netBalanceLabel => 'Net Flow';

  @override
  String get monthlyOverviewLabel => 'Monthly Activity';

  @override
  String get dailyOverviewLabel => 'Daily Activity';

  @override
  String get noSpendingData => 'No transactions recorded for this period.';

  @override
  String get periodThisMonth => 'This Month';

  @override
  String get periodLast3Months => 'Last 3 Months';

  @override
  String get periodAllTime => 'All Time';

  @override
  String get notificationsTitle => 'Notifications';

  @override
  String get noNotificationsEmpty => 'No notifications yet.';

  @override
  String get markAllAsRead => 'Mark all as read';

  @override
  String get notificationTransferReceived => 'Money Received';

  @override
  String incomingTransferNotice(String amount, String account) {
    return 'Received $amount from $account';
  }

  @override
  String get paymentHubTitle => 'Payments & Services';

  @override
  String get servicesTitle => 'Services';

  @override
  String get serviceMobileTopUp => 'Mobile Top-Up';

  @override
  String get serviceElectricity => 'Electricity (EDC)';

  @override
  String get serviceWater => 'Water (PPWSA)';

  @override
  String get serviceInternet => 'Internet & Wifi';

  @override
  String get phoneTopUpTitle => 'Mobile Top-Up';

  @override
  String get phoneTopUpSubtitle => 'Instant mobile balance reload';

  @override
  String get selectOperatorLabel => 'Select Operator';

  @override
  String get phoneNumberLabel => 'Phone Number';

  @override
  String get selectAmountLabel => 'Select Amount';

  @override
  String get topUpSuccessTitle => 'Top-Up Successful';

  @override
  String get topUpSuccessSubtitle => 'Your mobile reload has been processed';

  @override
  String get topUpButton => 'Top-Up Now';

  @override
  String get billPaymentTitle => 'Bill Payments';

  @override
  String get billPaymentSubtitle =>
      'Pay utilities, water, electricity & internet';

  @override
  String get selectBillerLabel => 'Select Biller';

  @override
  String get billReferenceLabel => 'Consumer / Account ID';

  @override
  String get billReferenceHint => 'e.g. MTR-98213';

  @override
  String get billPaySuccessTitle => 'Bill Paid Successfully';

  @override
  String get billPaySuccessSubtitle => 'Your payment has been completed';

  @override
  String get payBillButton => 'Pay Bill';

  @override
  String get authorizePaymentTitle => 'Authorize Payment';

  @override
  String authorizePaymentSubtitle(String amount, String biller) {
    return 'Enter your 6-digit PIN to pay $amount for $biller';
  }

  @override
  String get validationPhone => 'Enter a valid phone number';

  @override
  String get validationBillReference => 'Enter a valid consumer / bill ID';

  @override
  String get profileTitle => 'User Profile';

  @override
  String get editNameTitle => 'Personal Details';

  @override
  String get saveProfileButton => 'Save Profile';

  @override
  String get profileUpdatedSuccess => 'Profile updated successfully';

  @override
  String get memberSinceLabel => 'Member Since';

  @override
  String get securitySettingsTitle => 'Security Settings';

  @override
  String get pinStatusSet => '6-Digit Security PIN (Active)';

  @override
  String get biometricStatusLabel => 'Biometric Authentication';

  @override
  String get phoneOrEmailLabel => 'Phone Number or Email';

  @override
  String get accountsTitle => 'My Accounts';

  @override
  String get openAccountTitle => 'Open New Account';

  @override
  String get openAccountSubtitle => 'Select your account type and currency';

  @override
  String get accountTypeLabel => 'Account Type';

  @override
  String get accountTypeSavings => 'Savings';

  @override
  String get accountTypeCurrent => 'Current';

  @override
  String get accountTypeFixed => 'Fixed Deposit';

  @override
  String get accountCurrencyLabel => 'Currency';

  @override
  String get accountNicknameLabel => 'Account Nickname (Optional)';

  @override
  String get accountNicknameHint => 'e.g. Vacation Fund, Shopping';

  @override
  String get openAccountSubmitButton => 'Open Account Now';

  @override
  String get openAccountSuccess => 'Account created successfully';

  @override
  String get accountDetailTitle => 'Account Details';

  @override
  String get accountStatusActive => 'Active';

  @override
  String get accountStatusFrozen => 'Frozen';

  @override
  String get accountStatusClosed => 'Closed';

  @override
  String get primaryAccountBadge => 'Primary';

  @override
  String get setPrimaryAccountButton => 'Set as Primary Account';

  @override
  String get setPrimaryAccountSuccess => 'Primary account updated';

  @override
  String get editNicknameButton => 'Edit Nickname';

  @override
  String get editNicknameTitle => 'Edit Account Nickname';

  @override
  String get nicknameUpdatedSuccess => 'Nickname updated successfully';

  @override
  String get freezeAccountButton => 'Freeze Account';

  @override
  String get freezeAccountConfirmTitle => 'Freeze Account?';

  @override
  String get freezeAccountConfirmMessage =>
      'Enter your 6-digit PIN to freeze this account. Outgoing transactions will be paused.';

  @override
  String get accountFrozenSuccess => 'Account has been frozen';

  @override
  String get unfreezeAccountButton => 'Unfreeze Account';

  @override
  String get unfreezeAccountConfirmTitle => 'Unfreeze Account?';

  @override
  String get unfreezeAccountConfirmMessage =>
      'Enter your 6-digit PIN to restore normal account operations.';

  @override
  String get accountUnfrozenSuccess => 'Account has been unfrozen';

  @override
  String get closeAccountButton => 'Close Account';

  @override
  String get closeAccountConfirmTitle => 'Close Account?';

  @override
  String get closeAccountConfirmMessage =>
      'Enter your 6-digit PIN to close this account permanently. This action cannot be undone.';

  @override
  String get accountClosedSuccess => 'Account has been closed';

  @override
  String get accountErrorPositiveBalance =>
      'Cannot close account with remaining balance. Please transfer out all funds first.';

  @override
  String get accountErrorAlreadyClosed => 'This account is already closed.';

  @override
  String get accountErrorNotActive => 'Account is not in active state.';

  @override
  String get accountErrorNotFrozen => 'Account is not in frozen state.';

  @override
  String get accountErrorNotFound => 'Account was not found.';

  @override
  String get accountErrorUnknown =>
      'Account operation failed. Please try again.';

  @override
  String get openedOnLabel => 'Opened On';

  @override
  String get accountSummaryTitle => 'Account Summary';

  @override
  String get accountNumberTitle => 'Account Number';

  @override
  String get noAccountsTitle => 'No Accounts Found';

  @override
  String get totalBalanceTitle => 'Total Balance';

  @override
  String get currentBalanceLabel => 'Current Balance';

  @override
  String get totalUsdLabel => 'Total USD';

  @override
  String get totalKhrLabel => 'Total KHR';

  @override
  String get monthlySummaryTitle => 'Monthly Summary';

  @override
  String get incomeLabel => 'Income';

  @override
  String get expenseLabel => 'Expense';

  @override
  String weekLabel(int week) {
    return 'Week $week';
  }

  @override
  String holdBalanceNotice(String amount) {
    return 'Held: $amount';
  }

  @override
  String get typeDeposit => 'Deposit';

  @override
  String get typeWithdraw => 'Withdrawal';

  @override
  String get typePayment => 'Payment';

  @override
  String get typeFee => 'Bank Fee';

  @override
  String get typeTransferIn => 'Transfer In';

  @override
  String get typeTransferOut => 'Transfer Out';

  @override
  String get statusPending => 'Pending';

  @override
  String get groupToday => 'Today';

  @override
  String get groupYesterday => 'Yesterday';

  @override
  String get filterBottomSheetTitle => 'Filter Transactions';

  @override
  String get filterStatusLabel => 'Status';

  @override
  String get filterAccountLabel => 'Account';

  @override
  String get filterAmountRangeLabel => 'Amount Range';

  @override
  String get minAmountLabel => 'Min Amount';

  @override
  String get maxAmountLabel => 'Max Amount';

  @override
  String get applyFiltersButton => 'Apply Filters';

  @override
  String get resetFiltersButton => 'Reset Filters';

  @override
  String get mockActionsTitle => 'Demo Simulation';

  @override
  String get mockDepositButton => 'Mock Deposit';

  @override
  String get mockTransferButton => 'Mock Transfer';

  @override
  String get mockDepositSuccess => 'Demo deposit successful';

  @override
  String get mockTransferSuccess => 'Demo transfer generated successfully';

  @override
  String get counterpartyLabel => 'Counterparty';

  @override
  String get referenceLabel => 'Reference';

  @override
  String get balanceAfterLabel => 'Balance After';

  @override
  String get downloadPdfReceipt => 'Save / Print PDF';

  @override
  String get shareReceiptText => 'Share Receipt';

  @override
  String get enterDepositAmount => 'Deposit amount';

  @override
  String get enterTransferAmount => 'Transfer amount';

  @override
  String get recipientAccount => 'Recipient Account';

  @override
  String get recipientName => 'Recipient Name';

  @override
  String get filterCustomRange => 'Custom Range';

  @override
  String get promotionsTitle => 'Promotions & Services';

  @override
  String get promoFixedDepositTag => 'Up to 7.5% p.a.';

  @override
  String get promoFixedDepositTitle => 'High-Yield Fixed Deposit';

  @override
  String get promoFixedDepositSubtitle =>
      'Grow your wealth with guaranteed high returns';

  @override
  String get promoFixedDepositAction => 'Open Now';

  @override
  String get promoVirtualCardTag => 'Virtual Mastercard';

  @override
  String get promoVirtualCardTitle => 'Safe Online Shopping';

  @override
  String get promoVirtualCardSubtitle =>
      'Instant issuance with freeze & security controls';

  @override
  String get promoVirtualCardAction => 'View Cards';

  @override
  String get promoKhqrTag => 'National KHQR';

  @override
  String get promoKhqrTitle => 'Instant QR Payments';

  @override
  String get promoKhqrSubtitle =>
      'Zero fee, fast and secure at over 1.5M merchants';

  @override
  String get promoKhqrAction => 'Scan QR';

  @override
  String get personalInfoLink => 'Personal Info ›';

  @override
  String get bankingServicesTitle => 'Banking Services';

  @override
  String get serviceBillPayment => 'Bill Payment';

  @override
  String get serviceBillPaymentSubtitle => 'Utilities & services';

  @override
  String get serviceTransfer => 'Transfer';

  @override
  String get serviceTransferSubtitle => 'Instant & zero fee';

  @override
  String get serviceCards => 'Cards';

  @override
  String get serviceTopUp => 'Phone Top-up';

  @override
  String get serviceQrPay => 'QR Payment';

  @override
  String get serviceDeposits => 'Deposits';

  @override
  String get serviceLoans => 'Loans';

  @override
  String get serviceQuickCash => 'Quick Cash';

  @override
  String get exchangeRateTitle => 'Exchange Rates';

  @override
  String get exchangeRatePill => '1 USD = 4,115 KHR';

  @override
  String get myPointsTitle => 'My Rewards Points';

  @override
  String get myPointsPill => '1,250 pts';

  @override
  String get quickLoanTitle => 'Quick Cash Loan';

  @override
  String get quickLoanSubtitle =>
      'Instant loan approval with immediate disbursement';

  @override
  String get loanAmountLabel => 'Loan Amount';

  @override
  String get loanTenureLabel => 'Tenure (Months)';

  @override
  String get loanMonthlyPaymentLabel => 'Estimated Monthly Payment';

  @override
  String get loanInterestRateLabel => 'Interest Rate';

  @override
  String get loanDisburseAccount => 'Disburse To Account';

  @override
  String get applyLoanButton => 'Apply & Disburse Now';

  @override
  String get loanSuccessMessage =>
      'Loan disbursed successfully into your account!';

  @override
  String get cardlessCashTitle => 'Cardless Quick Cash';

  @override
  String get cardlessCashSubtitle =>
      'Withdraw cash at any Demo Bank ATM without a card';

  @override
  String get cashCodeLabel => 'ATM Cash Code';

  @override
  String get cashCodeExpiresNotice => 'Code valid for 15 minutes';

  @override
  String get cashWithdrawalStep1 => 'Go to any Demo Bank ATM';

  @override
  String get cashWithdrawalStep2 =>
      'Select \'Cardless Cash\' on the ATM screen';

  @override
  String get cashWithdrawalStep3 =>
      'Scan the QR code or enter this 6-digit code + your PIN';

  @override
  String get simulateAtmCashOut => 'Simulate ATM Cash Out';

  @override
  String get cashOutSuccessMessage => 'Cash withdrawn successfully from ATM!';

  @override
  String get cardsManagementTitle => 'Cards & Security';

  @override
  String get cardsManagementSubtitle =>
      'Manage your Virtual Mastercard and Debit controls';

  @override
  String get cardFreezeToggle => 'Freeze Card';

  @override
  String get cardOnlineShoppingToggle => 'Online Shopping';

  @override
  String get cardContactlessToggle => 'Contactless Payments';

  @override
  String get cardDailyLimit => 'Daily Spending Limit';

  @override
  String get showCardDetails => 'Show Card Details';

  @override
  String get hideCardDetails => 'Hide Card Details';

  @override
  String get fixedDepositTitle => 'Fixed Deposit Hub';

  @override
  String get fixedDepositSubtitle =>
      'Earn up to 7.5% per annum with guaranteed returns';

  @override
  String get openDepositButton => 'Open Fixed Deposit';

  @override
  String get calculateInterest => 'Calculate Returns';

  @override
  String get maturityDateLabel => 'Maturity Date';

  @override
  String get projectedInterestLabel => 'Projected Earnings';
}
