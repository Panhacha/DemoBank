// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Khmer Central Khmer (`km`).
class AppLocalizationsKm extends AppLocalizations {
  AppLocalizationsKm([String locale = 'km']) : super(locale);

  @override
  String get appTitle => 'ធនាគារសាកល្បង';

  @override
  String get demoDisclaimerTitle => 'សម្រាប់ការសាកល្បងប៉ុណ្ណោះ';

  @override
  String get demoDisclaimerBody =>
      'សមតុល្យ និងប្រតិបត្តិការទាំងអស់គឺជាទិន្នន័យសាកល្បងនៅក្នុង Supabase ប៉ុណ្ណោះ។ KHQR នេះសម្រាប់ការសាកល្បង និងមិនភ្ជាប់ជាមួយប្រព័ន្ធបាគងពិតទេ។';

  @override
  String get phaseZeroTitle => 'ដំណាក់កាលទី ០៖ មូលដ្ឋានគ្រឹះរួចរាល់';

  @override
  String get phaseZeroSubtitle =>
      'Flutter + Riverpod + GoRouter + ពហុភាសា + Supabase SQL';

  @override
  String get languageLabel => 'ភាសា';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageKhmer => 'ខ្មែរ';

  @override
  String get themeLabel => 'រូបរាង';

  @override
  String get themeSystem => 'តាមប្រព័ន្ធ';

  @override
  String get themeLight => 'ភ្លឺ';

  @override
  String get themeDark => 'ងងឹត';

  @override
  String get supabaseStatusTitle => 'ការតភ្ជាប់ Supabase';

  @override
  String get supabaseConnected => 'បានកំណត់រចនាសម្ព័ន្ធ និងចាប់ផ្តើមរួចរាល់';

  @override
  String get supabaseNotConfigured =>
      'ខ្វះ SUPABASE_URL ឬ SUPABASE_ANON_KEY។ សូមដំណើរការជាមួយ --dart-define-from-file=.env។';

  @override
  String supabaseInitError(String message) {
    return 'កំហុសក្នុងការចាប់ផ្តើម៖ $message';
  }

  @override
  String get sampleBalanceLabel => 'សមតុល្យចាប់ផ្តើមសាកល្បង';

  @override
  String get loadingLabel => 'កំពុងផ្ទុក...';

  @override
  String get emptyStateDefault => 'មិនទាន់មានទិន្នន័យនៅឡើយទេ។';

  @override
  String get errorStateDefault => 'មានបញ្ហាមួយបានកើតឡើង។';

  @override
  String get retryButton => 'ព្យាយាមម្តងទៀត';

  @override
  String get nextPhaseNotice =>
      'ប្រព័ន្ធសុវត្ថិភាពដំណាក់កាលទី ១ កំពុងដំណើរការ។ ផ្ទាំងគណនី ផ្ទេរប្រាក់ និង KHQR នឹងបន្ថែមក្នុងដំណាក់កាលបន្ទាប់។';

  @override
  String get loginTitle => 'សូមស្វាគមន៍';

  @override
  String get loginSubtitle => 'ចូលទៅកាន់គណនីធនាគារសាកល្បងរបស់អ្នក';

  @override
  String get registerTitle => 'បង្កើតគណនី';

  @override
  String get registerSubtitle => 'ចាប់ផ្តើមជាមួយកាបូបសាកល្បង USD និង KHR';

  @override
  String get fullNameLabel => 'ឈ្មោះពេញ';

  @override
  String get phoneLabel => 'លេខទូរស័ព្ទ (ជាជម្រើស)';

  @override
  String get emailLabel => 'អ៊ីមែល';

  @override
  String get passwordLabel => 'ពាក្យសម្ងាត់';

  @override
  String get confirmPasswordLabel => 'បញ្ជាក់ពាក្យសម្ងាត់';

  @override
  String get signInButton => 'ចូលគណនី';

  @override
  String get createAccountButton => 'បង្កើតគណនី';

  @override
  String get noAccountPrompt => 'មិនទាន់មានគណនីមែនទេ?';

  @override
  String get haveAccountPrompt => 'មានគណនីរួចហើយមែនទេ?';

  @override
  String get goToRegister => 'ចុះឈ្មោះ';

  @override
  String get goToLogin => 'ចូលគណនី';

  @override
  String get validationRequired => 'សូមបំពេញព័ត៌មាននេះ';

  @override
  String get validationInvalidEmail => 'សូមបញ្ចូលអ៊ីមែលដែលត្រឹមត្រូវ';

  @override
  String get validationPasswordLength =>
      'ពាក្យសម្ងាត់ត្រូវមានយ៉ាងតិច ៦ តួអក្សរ';

  @override
  String get validationPasswordMismatch => 'ពាក្យសម្ងាត់មិនដូចគ្នាទេ';

  @override
  String get authErrorInvalidCredentials =>
      'អ៊ីមែល ឬពាក្យសម្ងាត់មិនត្រឹមត្រូវ។';

  @override
  String get authErrorEmailNotConfirmed => 'សូមបញ្ជាក់អ៊ីមែលរបស់អ្នកជាមុនសិន។';

  @override
  String get authErrorUserAlreadyExists =>
      'អ៊ីមែល ឬលេខទូរស័ព្ទនេះមានគណនីរួចហើយ។';

  @override
  String get authErrorNetwork => 'បញ្ហាបណ្តាញ។ សូមពិនិត្យការតភ្ជាប់របស់អ្នក។';

  @override
  String get authErrorPinLocked =>
      'បញ្ចូលលេខកូដ PIN ខុសច្រើនដងពេក។ សូមរង់ចាំ ១៥ នាទី។';

  @override
  String get authErrorPinNotSet => 'គណនីនេះមិនទាន់បានកំណត់លេខកូដ PIN ទេ។';

  @override
  String get authErrorInvalidPinFormat => 'លេខកូដ PIN ត្រូវមាន ៦ ខ្ទង់។';

  @override
  String get authErrorWrongPin =>
      'លេខកូដ PIN មិនត្រឹមត្រូវទេ។ សូមព្យាយាមម្តងទៀត។';

  @override
  String get authErrorNotConfigured =>
      'មិនទាន់បានកំណត់រចនាសម្ព័ន្ធ Supabase ទេ។ សូមបង្កើត .env និងដំណើរការជាមួយ --dart-define-from-file=.env។';

  @override
  String get authErrorUnknown => 'ការផ្ទៀងផ្ទាត់បរាជ័យ។ សូមព្យាយាមម្តងទៀត។';

  @override
  String get registerCheckEmailNotice =>
      'បានបង្កើតគណនី។ សូមពិនិត្យអ៊ីមែលដើម្បីបញ្ជាក់ រួចចូលគណនី។';

  @override
  String get pinSetupTitle => 'បង្កើតលេខកូដ PIN ៦ ខ្ទង់';

  @override
  String get pinSetupSubtitle =>
      'ប្រើសម្រាប់ដោះសោកម្មវិធី និងអនុម័តការផ្ទេរប្រាក់';

  @override
  String get pinConfirmTitle => 'បញ្ជាក់លេខកូដ PIN';

  @override
  String get pinConfirmSubtitle => 'បញ្ចូលលេខកូដ PIN ៦ ខ្ទង់ដដែលម្តងទៀត';

  @override
  String get pinChangeTitle => 'ប្តូរលេខកូដ PIN';

  @override
  String get pinChangeSubtitle => 'បញ្ចូលលេខកូដ PIN ៦ ខ្ទង់ថ្មី';

  @override
  String get pinMismatchError => 'លេខកូដ PIN មិនដូចគ្នាទេ។ សូមព្យាយាមម្តងទៀត។';

  @override
  String get pinSavedSuccess => 'បានរក្សាទុកលេខកូដ PIN ដោយជោគជ័យ។';

  @override
  String get lockScreenTitle => 'ដោះសោធនាគារសាកល្បង';

  @override
  String lockScreenGreeting(String name) {
    return 'សួស្តី, $name';
  }

  @override
  String get lockScreenEnterPin => 'បញ្ចូលលេខកូដ PIN ៦ ខ្ទង់របស់អ្នក';

  @override
  String get biometricPromptReason =>
      'ផ្ទៀងផ្ទាត់អត្តសញ្ញាណរបស់អ្នកដើម្បីដោះសោ';

  @override
  String get useBiometricsButton => 'ប្រើជីវមាត្រ';

  @override
  String get biometricUnavailableNotice =>
      'ជីវមាត្រមិនអាចប្រើបានទេ។ សូមប្រើលេខកូដ PIN។';

  @override
  String get settingsTitle => 'ការកំណត់';

  @override
  String get profileSectionTitle => 'ព័ត៌មានផ្ទាល់ខ្លួន';

  @override
  String get preferencesSectionTitle => 'ចំណូលចិត្ត';

  @override
  String get securitySectionTitle => 'សុវត្ថិភាព';

  @override
  String get biometricUnlockLabel => 'ដោះសោដោយជីវមាត្រ';

  @override
  String get biometricUnlockSubtitle => 'ដោះសោដោយប្រើក្រយៅដៃ ឬ Face ID';

  @override
  String get biometricNotSupportedSubtitle =>
      'ឧបករណ៍នេះមិនគាំទ្រ ឬមិនទាន់បានកំណត់ទេ';

  @override
  String get changePinLabel => 'ប្តូរលេខកូដ PIN ៦ ខ្ទង់';

  @override
  String get logoutButton => 'ចាកចេញ';

  @override
  String get logoutConfirmTitle => 'ចាកចេញពីគណនី?';

  @override
  String get logoutConfirmMessage =>
      'អ្នកនឹងត្រូវបញ្ចូលអ៊ីមែល និងពាក្យសម្ងាត់ដើម្បីចូលម្តងទៀត។';

  @override
  String get cancelButton => 'បោះបង់';

  @override
  String signedInAsLabel(String name) {
    return 'បានចូលជា $name';
  }

  @override
  String get phaseOneHomeTitle => 'គណនីរួចរាល់';

  @override
  String get phaseOneHomeSubtitle =>
      'សម័យប្រើប្រាស់ លេខកូដ PIN ៦ ខ្ទង់ និងជីវមាត្រកំពុងដំណើរការ។';

  @override
  String dashboardGreeting(String name) {
    return 'សួស្តី, $name';
  }

  @override
  String get availableBalanceLabel => 'សមតុល្យដែលអាចប្រើបាន';

  @override
  String accountNumberLabel(String accountNo) {
    return 'លេខគណនី $accountNo';
  }

  @override
  String get accountNumberCopied => 'បានចម្លងលេខគណនី';

  @override
  String get hideBalanceTooltip => 'លាក់សមតុល្យ';

  @override
  String get showBalanceTooltip => 'បង្ហាញសមតុល្យ';

  @override
  String get noAccountsEmpty => 'មិនទាន់មានគណនីសម្រាប់អ្នកប្រើប្រាស់នេះទេ។';

  @override
  String get accountsLoadError => 'មិនអាចផ្ទុកគណនីរបស់អ្នកបានទេ។';

  @override
  String get quickActionsTitle => 'មុខងាររហ័ស';

  @override
  String get yourCardTitle => 'កាតរបស់ខ្ញុំ';

  @override
  String get actionTransfer => 'ផ្ទេរប្រាក់';

  @override
  String get actionScanQr => 'ស្កេន QR';

  @override
  String get actionReceive => 'ទទួលប្រាក់';

  @override
  String get actionMore => 'ច្រើនទៀត';

  @override
  String actionComingSoon(String feature) {
    return 'មុខងារ $feature នឹងបើកដំណើរការនៅដំណាក់កាលបន្ទាប់។';
  }

  @override
  String get recentTransactionsTitle => 'ប្រតិបត្តិការថ្មីៗ';

  @override
  String get recentTransactionsEmpty =>
      'មិនទាន់មានប្រតិបត្តិការសម្រាប់គណនីនេះនៅឡើយទេ។';

  @override
  String get recentTransactionsError => 'មិនអាចផ្ទុកប្រតិបត្តិការថ្មីៗបានទេ។';

  @override
  String get txTypeTransfer => 'ផ្ទេរប្រាក់';

  @override
  String get txTypeQrPayment => 'ទូទាត់ KHQR';

  @override
  String get txStatusFailed => 'បរាជ័យ';

  @override
  String get transferTitle => 'ផ្ទេរប្រាក់';

  @override
  String get fromAccountLabel => 'ពីគណនី';

  @override
  String get toAccountLabel => 'ទៅគណនី';

  @override
  String get toAccountHint => 'លេខគណនី ៩ ខ្ទង់';

  @override
  String get lookupRecipientButton => 'ផ្ទៀងផ្ទាត់';

  @override
  String get recipientVerifiedLabel => 'អ្នកទទួលបានផ្ទៀងផ្ទាត់';

  @override
  String get recipientNotFoundError =>
      'រកមិនឃើញគណនីទេ។ សូមពិនិត្យលេខគណនី ៩ ខ្ទង់។';

  @override
  String currencyMismatchError(String currency) {
    return 'រូបិយប័ណ្ណមិនដូចគ្នា៖ គណនីអ្នកទទួលជារូបិយប័ណ្ណ $currency។';
  }

  @override
  String get sameAccountError => 'មិនអាចផ្ទេរទៅគណនីដូចគ្នាបានទេ។';

  @override
  String get amountLabel => 'ចំនួនទឹកប្រាក់';

  @override
  String get noteLabel => 'កំណត់ចំណាំ (ជាជម្រើស)';

  @override
  String get noteHint => 'អាហារ ថ្លៃផ្ទះ ។ល។';

  @override
  String get reviewTransferButton => 'ពិនិត្យការផ្ទេរប្រាក់';

  @override
  String get reviewTransferTitle => 'បញ្ជាក់ការផ្ទេរប្រាក់';

  @override
  String get confirmAndSendButton => 'បញ្ជាក់ និងផ្ញើ';

  @override
  String get authorizeTransferTitle => 'អនុម័តការផ្ទេរប្រាក់';

  @override
  String authorizeTransferSubtitle(String amount) {
    return 'បញ្ចូលលេខកូដ PIN ៦ ខ្ទង់ ដើម្បីផ្ញើ $amount';
  }

  @override
  String get saveToContactsLabel => 'រក្សាទុកអ្នកទទួលក្នុងបញ្ជីទំនាក់ទំនង';

  @override
  String get savedContactsTitle => 'បញ្ជីទំនាក់ទំនង';

  @override
  String get savedContactsEmpty => 'មិនទាន់មានទំនាក់ទំនងរក្សាទុកទេ។';

  @override
  String get addContactTitle => 'បន្ថែមទំនាក់ទំនង';

  @override
  String get contactNameLabel => 'ឈ្មោះទំនាក់ទំនង';

  @override
  String get saveButton => 'រក្សាទុក';

  @override
  String get deleteContactTooltip => 'លុបទំនាក់ទំនង';

  @override
  String get contactSavedNotice => 'បានរក្សាទុកទំនាក់ទំនង';

  @override
  String get transferErrorInsufficientFunds =>
      'សមតុល្យក្នុងគណនីមិនគ្រប់គ្រាន់ទេ។';

  @override
  String get transferErrorInvalidAmount =>
      'សូមបញ្ចូលចំនួនទឹកប្រាក់ត្រឹមត្រូវ (ខ្ទង់ទសភាគមិនលើស ២)។';

  @override
  String get transferErrorAccountNotFound => 'រកមិនឃើញគណនីដើម ឬគណនីអ្នកទទួលទេ។';

  @override
  String get transferErrorInvalidPin =>
      'លេខកូដ PIN មិនត្រឹមត្រូវទេ។ ការផ្ទេរត្រូវបានបោះបង់។';

  @override
  String get transferErrorCurrencyMismatch =>
      'គណនីទាំងពីរត្រូវតែប្រើរូបិយប័ណ្ណដូចគ្នា។';

  @override
  String get transferErrorSameAccount => 'មិនអាចផ្ទេរទៅគណនីដូចគ្នាបានទេ។';

  @override
  String get transferErrorUnknown => 'ការផ្ទេរប្រាក់បរាជ័យ។ សូមព្យាយាមម្តងទៀត។';

  @override
  String get receiptTitle => 'ផ្ទេរប្រាក់បានជោគជ័យ';

  @override
  String get receiptSubtitle => 'ប្រតិបត្តិការរបស់អ្នកត្រូវបានបញ្ចប់';

  @override
  String get receiptReferenceLabel => 'លេខយោង';

  @override
  String get receiptRecipientLabel => 'អ្នកទទួល';

  @override
  String get receiptToAccountLabel => 'ទៅគណនី';

  @override
  String get receiptFromAccountLabel => 'ពីគណនី';

  @override
  String get receiptDateLabel => 'កាលបរិច្ឆេទ និងម៉ោង';

  @override
  String get receiptNoteLabel => 'កំណត់ចំណាំ';

  @override
  String get shareReceiptButton => 'ចែករំលែកវិក្កយបត្រ';

  @override
  String get copyReceiptButton => 'ចម្លងព័ត៌មាន';

  @override
  String get receiptCopiedNotice => 'បានចម្លងវិក្កយបត្រ';

  @override
  String get doneButton => 'រួចរាល់';

  @override
  String get validationAccountNo => 'សូមបញ្ចូលលេខគណនី ៩ ខ្ទង់';

  @override
  String get validationInvalidAmount => 'សូមបញ្ចូលចំនួនទឹកប្រាក់ធំជាង ០';

  @override
  String get receiveQrTitle => 'KHQR របស់ខ្ញុំ';

  @override
  String get receiveQrSubtitle =>
      'ស្កេនដើម្បីបង់ប្រាក់ចូលគណនី Demo Bank របស់អ្នក';

  @override
  String get optionalAmountLabel => 'ចំនួនទឹកប្រាក់ស្នើសុំ (ជាជម្រើស)';

  @override
  String get staticQrBadge => 'KHQR អចល័ត (ចំនួនណាក៏បាន)';

  @override
  String get dynamicQrBadge => 'KHQR ចល័ត (កំណត់ចំនួន)';

  @override
  String get copyPayloadButton => 'ចម្លងកូដ KHQR';

  @override
  String get sharePayloadButton => 'ចែករំលែក KHQR';

  @override
  String get payloadCopiedNotice => 'បានចម្លងកូដ KHQR';

  @override
  String get scanQrTitle => 'ស្កេន KHQR';

  @override
  String get scanQrInstruction => 'តម្រឹមកូដ KHQR របស់ Demo Bank ក្នុងស៊ុម';

  @override
  String get pasteQrButton => 'បិទភ្ជាប់ KHQR';

  @override
  String get pasteQrDialogTitle => 'បិទភ្ជាប់កូដ KHQR';

  @override
  String get pasteQrHint => 'បិទភ្ជាប់អត្ថបទកូដ KHQR';

  @override
  String get toggleTorchTooltip => 'បើក/បិទភ្លើងពិល';

  @override
  String get qrPayConfirmTitle => 'ការទូទាត់ KHQR';

  @override
  String get qrPayButton => 'បង់ប្រាក់ឥឡូវ';

  @override
  String get qrFixedAmountNote => 'ចំនួនទឹកប្រាក់ត្រូវបានកំណត់ដោយ KHQR';

  @override
  String get qrErrorInvalidFormat => 'កូដ KHQR របស់ Demo Bank មិនត្រឹមត្រូវទេ។';

  @override
  String get qrErrorInvalidChecksum =>
      'ការផ្ទៀងផ្ទាត់ CRC របស់ KHQR មិនត្រឹមត្រូវទេ។';

  @override
  String get qrErrorUnsupportedCurrency =>
      'មិនគាំទ្ររូបិយប័ណ្ណក្នុង KHQR នេះទេ។';

  @override
  String qrErrorNoMatchingAccount(String currency) {
    return 'អ្នកមិនមានគណនី $currency សម្រាប់ទូទាត់ KHQR នេះទេ។';
  }

  @override
  String get qrScannerCameraError =>
      'មិនអាចបើកកាមេរ៉ាបានទេ។ អ្នកអាចបិទភ្ជាប់កូដ KHQR ខាងក្រោមបាន។';

  @override
  String get qrLoginApproveTitle => 'អនុម័តការចូលប្រើ Web Portal?';

  @override
  String qrLoginApproveSubtitle(String name) {
    return 'ចូលប្រើ Demo Bank Web Portal ក្នុងនាមជា $name។';
  }

  @override
  String get qrLoginTokenLabel => 'លេខសម្គាល់សម័យ';

  @override
  String get qrLoginApproveButton => 'អនុម័តការចូល';

  @override
  String get qrLoginSuccessTitle => 'បានអនុម័ត Web Portal';

  @override
  String get qrLoginSuccessSubtitle =>
      'Demo Bank Web Portal បានចូលប្រើដោយជោគជ័យ។';

  @override
  String get qrLoginErrorNotFound => 'រកមិនឃើញសម័យ QR Login នេះទេ។';

  @override
  String get qrLoginErrorExpired =>
      'កូដ QR Login នេះផុតកំណត់ហើយ។ សូមផ្ទុកឡើងវិញលើគេហទំព័រ។';

  @override
  String get qrLoginErrorAlreadyApproved =>
      'កូដ QR Login នេះត្រូវបានប្រើរួចហើយ។';

  @override
  String get webPortalLoginLabel => 'ចូលប្រើ Web Portal តាម QR';

  @override
  String get webPortalLoginSubtitle => 'ស្កេនកូដ QR លើគេហទំព័រដើម្បីចូលប្រើ';

  @override
  String get historyTitle => 'ប្រវត្តិប្រតិបត្តិការ';

  @override
  String get searchTransactionsHint => 'ស្វែងរកតាមចំណាំ, គណនី, ចំនួនប្រាក់...';

  @override
  String get filterAll => 'ទាំងអស់';

  @override
  String get filterToday => 'ថ្ងៃនេះ';

  @override
  String get filterThisWeek => 'សប្តាហ៍នេះ';

  @override
  String get filterThisMonth => 'ខែនេះ';

  @override
  String get filterCustom => 'កំណត់ផ្ទាល់ខ្លួន';

  @override
  String get filterTypeLabel => 'ប្រភេទ';

  @override
  String get filterCurrencyLabel => 'រូបិយប័ណ្ណ';

  @override
  String get filterDateRangeLabel => 'ចន្លោះកាលបរិច្ឆេទ';

  @override
  String get noMatchingTransactions =>
      'មិនមានប្រតិបត្តិការត្រូវនឹងការស្វែងរករបស់អ្នកទេ។';

  @override
  String get clearFiltersButton => 'កំណត់តម្រងឡើងវិញ';

  @override
  String get seeAllTransactions => 'មើលទាំងអស់';

  @override
  String get transactionDetailTitle => 'ព័ត៌មានលម្អិតប្រតិបត្តិការ';

  @override
  String get transactionIdLabel => 'លេខសម្គាល់ប្រតិបត្តិការ';

  @override
  String get transactionTypeLabel => 'ប្រភេទ';

  @override
  String get transactionStatusLabel => 'ស្ថានភាព';

  @override
  String get transactionTimeLabel => 'ពេលវេលា';

  @override
  String get transactionNoteLabel => 'ចំណាំ';

  @override
  String get copyIdTooltip => 'ចម្លងលេខសម្គាល់';

  @override
  String get idCopiedNotice => 'បានចម្លងលេខសម្គាល់ប្រតិបត្តិការ';

  @override
  String get typeTransfer => 'ផ្ទេរប្រាក់';

  @override
  String get typeQrPayment => 'ទូទាត់ QR';

  @override
  String get statusSuccess => 'ជោគជ័យ';

  @override
  String get statusFailed => 'បរាជ័យ';

  @override
  String get analyticsTitle => 'ការចំណាយ និងវិភាគ';

  @override
  String get spendingSummaryTitle => 'សង្ខេបការចំណាយ';

  @override
  String get totalSpentLabel => 'ការចំណាយសរុប';

  @override
  String get totalReceivedLabel => 'ប្រាក់ទទួលបានសរុប';

  @override
  String get netBalanceLabel => 'លំហូរសុទ្ធ';

  @override
  String get monthlyOverviewLabel => 'សកម្មភាពប្រចាំខែ';

  @override
  String get dailyOverviewLabel => 'សកម្មភាពប្រចាំថ្ងៃ';

  @override
  String get noSpendingData => 'មិនមានទិន្នន័យសម្រាប់រយៈពេលនេះទេ។';

  @override
  String get periodThisMonth => 'ខែនេះ';

  @override
  String get periodLast3Months => '៣ ខែចុងក្រោយ';

  @override
  String get periodAllTime => 'គ្រប់ពេលវេលា';

  @override
  String get notificationsTitle => 'ការជូនដំណឹង';

  @override
  String get noNotificationsEmpty => 'មិនទាន់មានការជូនដំណឹងទេ។';

  @override
  String get markAllAsRead => 'សម្គាល់ថាបានអានទាំងអស់';

  @override
  String get notificationTransferReceived => 'ទទួលបានប្រាក់';

  @override
  String incomingTransferNotice(String amount, String account) {
    return 'បានទទួល $amount ពី $account';
  }

  @override
  String get paymentHubTitle => 'ការទូទាត់ និងសេវាកម្ម';

  @override
  String get servicesTitle => 'សេវាកម្ម';

  @override
  String get serviceMobileTopUp => 'បញ្ចូលទូរស័ព្ទ';

  @override
  String get serviceElectricity => 'អគ្គិសនី (EDC)';

  @override
  String get serviceWater => 'រដ្ឋាករទឹក (PPWSA)';

  @override
  String get serviceInternet => 'អ៊ីនធឺណិត និង Wifi';

  @override
  String get phoneTopUpTitle => 'បញ្ចូលទឹកប្រាក់ទូរស័ព្ទ';

  @override
  String get phoneTopUpSubtitle => 'បញ្ចូលទឹកប្រាក់ភ្លាមៗ';

  @override
  String get selectOperatorLabel => 'ជ្រើសរើសប្រព័ន្ធ';

  @override
  String get phoneNumberLabel => 'លេខទូរស័ព្ទ';

  @override
  String get selectAmountLabel => 'ជ្រើសរើសចំនួនប្រាក់';

  @override
  String get topUpSuccessTitle => 'បញ្ចូលទឹកប្រាក់ជោគជ័យ';

  @override
  String get topUpSuccessSubtitle =>
      'ការបញ្ចូលទឹកប្រាក់របស់អ្នកត្រូវបានដំណើរការ';

  @override
  String get topUpButton => 'បញ្ចូលទឹកប្រាក់ឥឡូវនេះ';

  @override
  String get billPaymentTitle => 'ទូទាត់វិក្កយបត្រ';

  @override
  String get billPaymentSubtitle => 'បង់ថ្លៃទឹក ភ្លើង និងអ៊ីនធឺណិត';

  @override
  String get selectBillerLabel => 'ជ្រើសរើសក្រុមហ៊ុន';

  @override
  String get billReferenceLabel => 'លេខសម្គាល់អតិថិជន / គណនី';

  @override
  String get billReferenceHint => 'ឧ. MTR-98213';

  @override
  String get billPaySuccessTitle => 'ទូទាត់វិក្កយបត្រជោគជ័យ';

  @override
  String get billPaySuccessSubtitle => 'ការទូទាត់របស់អ្នកត្រូវបានបញ្ចប់';

  @override
  String get payBillButton => 'បង់ប្រាក់ឥឡូវ';

  @override
  String get authorizePaymentTitle => 'ផ្ទៀងផ្ទាត់ការទូទាត់';

  @override
  String authorizePaymentSubtitle(String amount, String biller) {
    return 'បញ្ចូលលេខកូដសម្ងាត់ ៦ ខ្ទង់ ដើម្បីបង់ $amount ជូន $biller';
  }

  @override
  String get validationPhone => 'សូមបញ្ចូលលេខទូរស័ព្ទត្រឹមត្រូវ';

  @override
  String get validationBillReference => 'សូមបញ្ចូលលេខសម្គាល់វិក្កយបត្រ';

  @override
  String get profileTitle => 'ព័ត៌មានគណនី';

  @override
  String get editNameTitle => 'ព័ត៌មានផ្ទាល់ខ្លួន';

  @override
  String get saveProfileButton => 'រក្សាទុកព័ត៌មាន';

  @override
  String get profileUpdatedSuccess => 'បានកែប្រែព័ត៌មានគណនីដោយជោគជ័យ';

  @override
  String get memberSinceLabel => 'ចូលជាសមាជិកតាំងពី';

  @override
  String get securitySettingsTitle => 'ការកំណត់សុវត្ថិភាព';

  @override
  String get pinStatusSet => 'លេខកូដសម្ងាត់ ៦ ខ្ទង់ (បានកំណត់)';

  @override
  String get biometricStatusLabel => 'ស្កេនក្រយៅដៃ / ផ្ទៃមុខ';

  @override
  String get phoneOrEmailLabel => 'លេខទូរស័ព្ទ ឬ អ៊ីមែល';

  @override
  String get accountsTitle => 'គណនីរបស់ខ្ញុំ';

  @override
  String get openAccountTitle => 'បើកគណនីថ្មី';

  @override
  String get openAccountSubtitle => 'ជ្រើសរើសប្រភេទគណនី និងរូបិយប័ណ្ណ';

  @override
  String get accountTypeLabel => 'ប្រភេទគណនី';

  @override
  String get accountTypeSavings => 'សន្សំ';

  @override
  String get accountTypeCurrent => 'ចរន្ត';

  @override
  String get accountTypeFixed => 'មានកាលកំណត់';

  @override
  String get accountCurrencyLabel => 'រូបិយប័ណ្ណ';

  @override
  String get accountNicknameLabel => 'ឈ្មោះសម្គាល់គណនី (ស្រេចចិត្ត)';

  @override
  String get accountNicknameHint => 'ឧ. មូលនិធិវិស្សមកាល, ទិញទំនិញ';

  @override
  String get openAccountSubmitButton => 'បើកគណនីឥឡូវនេះ';

  @override
  String get openAccountSuccess => 'បានបង្កើតគណនីដោយជោគជ័យ';

  @override
  String get accountDetailTitle => 'ព័ត៌មានលម្អិតគណនី';

  @override
  String get accountStatusActive => 'សកម្ម';

  @override
  String get accountStatusFrozen => 'បានផ្អាក';

  @override
  String get accountStatusClosed => 'បានបិទ';

  @override
  String get primaryAccountBadge => 'ចម្បង';

  @override
  String get setPrimaryAccountButton => 'កំណត់ជាគណនីចម្បង';

  @override
  String get setPrimaryAccountSuccess => 'បានកំណត់ជាគណនីចម្បងដោយជោគជ័យ';

  @override
  String get editNicknameButton => 'កែឈ្មោះសម្គាល់';

  @override
  String get editNicknameTitle => 'កែប្រែឈ្មោះសម្គាល់គណនី';

  @override
  String get nicknameUpdatedSuccess => 'បានកែប្រែឈ្មោះសម្គាល់ជោគជ័យ';

  @override
  String get freezeAccountButton => 'ផ្អាកគណនី';

  @override
  String get freezeAccountConfirmTitle => 'តើអ្នកចង់ផ្អាកគណនីនេះមែនទេ?';

  @override
  String get freezeAccountConfirmMessage =>
      'បញ្ចូលលេខកូដសម្ងាត់ ៦ ខ្ទង់ ដើម្បីផ្អាកគណនីនេះ។ ប្រតិបត្តិការចំណាយនឹងត្រូវបានផ្អាក។';

  @override
  String get accountFrozenSuccess => 'គណនីត្រូវបានផ្អាកដោយជោគជ័យ';

  @override
  String get unfreezeAccountButton => 'ដោះផ្អាកគណនី';

  @override
  String get unfreezeAccountConfirmTitle => 'តើអ្នកចង់ដោះផ្អាកគណនីនេះមែនទេ?';

  @override
  String get unfreezeAccountConfirmMessage =>
      'បញ្ចូលលេខកូដសម្ងាត់ ៦ ខ្ទង់ ដើម្បីដំណើរការគណនីឡើងវិញ។';

  @override
  String get accountUnfrozenSuccess => 'គណនីត្រូវបានដំណើរការឡើងវិញជោគជ័យ';

  @override
  String get closeAccountButton => 'បិទគណនី';

  @override
  String get closeAccountConfirmTitle => 'តើអ្នកពិតជាចង់បិទគណនីនេះមែនទេ?';

  @override
  String get closeAccountConfirmMessage =>
      'បញ្ចូលលេខកូដសម្ងាត់ ៦ ខ្ទង់ ដើម្បីបិទគណនីនេះជាអចិន្ត្រៃយ៍។ សកម្មភាពនេះមិនអាចត្រឡប់វិញបានទេ។';

  @override
  String get accountClosedSuccess => 'គណនីត្រូវបានបិទដោយជោគជ័យ';

  @override
  String get accountErrorPositiveBalance =>
      'មិនអាចបិទគណនីដែលមានសមតុល្យនៅសល់បានទេ។ សូមផ្ទេរប្រាក់ចេញទាំងអស់ជាមុនសិន។';

  @override
  String get accountErrorAlreadyClosed => 'គណនីនេះត្រូវបានបិទរួចហើយ។';

  @override
  String get accountErrorNotActive => 'គណនីមិនស្ថិតក្នុងស្ថានភាពសកម្មទេ។';

  @override
  String get accountErrorNotFrozen => 'គណនីមិនស្ថិតក្នុងស្ថានភាពផ្អាកទេ។';

  @override
  String get accountErrorNotFound => 'រកមិនឃើញគណនីឡើយ។';

  @override
  String get accountErrorUnknown =>
      'ប្រតិបត្តិការគណនីបានបរាជ័យ។ សូមព្យាយាមម្តងទៀត។';

  @override
  String get openedOnLabel => 'កាលបរិច្ឆេទបង្កើត';

  @override
  String get accountSummaryTitle => 'សង្ខេបគណនី';

  @override
  String get accountNumberTitle => 'លេខគណនី';

  @override
  String get noAccountsTitle => 'មិនមានគណនីឡើយ';

  @override
  String get totalBalanceTitle => 'សមតុល្យសរុប';

  @override
  String get currentBalanceLabel => 'សមតុល្យជាក់ស្តែង';

  @override
  String get totalUsdLabel => 'សរុប USD';

  @override
  String get totalKhrLabel => 'សរុប KHR';

  @override
  String get monthlySummaryTitle => 'សង្ខេបប្រចាំខែ';

  @override
  String get incomeLabel => 'ចំណូល';

  @override
  String get expenseLabel => 'ចំណាយ';

  @override
  String weekLabel(int week) {
    return 'សប្តាហ៍ $week';
  }

  @override
  String holdBalanceNotice(String amount) {
    return 'កំពុងផ្អាក៖ $amount';
  }

  @override
  String get typeDeposit => 'ដាក់ប្រាក់';

  @override
  String get typeWithdraw => 'ដកប្រាក់';

  @override
  String get typePayment => 'ការទូទាត់';

  @override
  String get typeFee => 'កម្រៃសេវា';

  @override
  String get typeTransferIn => 'ផ្ទេរចូល';

  @override
  String get typeTransferOut => 'ផ្ទេរចេញ';

  @override
  String get statusPending => 'កំពុងដំណើរការ';

  @override
  String get groupToday => 'ថ្ងៃនេះ';

  @override
  String get groupYesterday => 'ម្សិលមិញ';

  @override
  String get filterBottomSheetTitle => 'តម្រងប្រតិបត្តិការ';

  @override
  String get filterStatusLabel => 'ស្ថានភាព';

  @override
  String get filterAccountLabel => 'គណនី';

  @override
  String get filterAmountRangeLabel => 'ចន្លោះចំនួនទឹកប្រាក់';

  @override
  String get minAmountLabel => 'ចំនួនអប្បបរមា';

  @override
  String get maxAmountLabel => 'ចំនួនអតិបរមា';

  @override
  String get applyFiltersButton => 'អនុវត្តតម្រង';

  @override
  String get resetFiltersButton => 'កំណត់ឡើងវិញ';

  @override
  String get mockActionsTitle => 'សាកល្បងប្រតិបត្តិការ';

  @override
  String get mockDepositButton => 'សាកល្បងដាក់ប្រាក់';

  @override
  String get mockTransferButton => 'សាកល្បងផ្ទេរប្រាក់';

  @override
  String get mockDepositSuccess => 'ដាក់ប្រាក់សាកល្បងជោគជ័យ';

  @override
  String get mockTransferSuccess => 'ផ្ទេរប្រាក់សាកល្បងជោគជ័យ';

  @override
  String get counterpartyLabel => 'ភាគីម្ខាងទៀត';

  @override
  String get referenceLabel => 'លេខយោង';

  @override
  String get balanceAfterLabel => 'សមតុល្យបន្ទាប់ពីប្រតិបត្តិការ';

  @override
  String get downloadPdfReceipt => 'រក្សាទុក / បោះពុម្ព PDF';

  @override
  String get shareReceiptText => 'ចែករំលែកបង្កាន់ដៃ';

  @override
  String get enterDepositAmount => 'ចំនួនទឹកប្រាក់ដាក់';

  @override
  String get enterTransferAmount => 'ចំនួនទឹកប្រាក់ផ្ទេរ';

  @override
  String get recipientAccount => 'គណនីអ្នកទទួល';

  @override
  String get recipientName => 'ឈ្មោះអ្នកទទួល';

  @override
  String get filterCustomRange => 'ជ្រើសរើសចន្លោះកាលបរិច្ឆេទ';

  @override
  String get promotionsTitle => 'ការផ្តល់ជូន និងសេវាកម្ម';

  @override
  String get promoFixedDepositTag => 'ការប្រាក់ខ្ពស់រហូតដល់ 7.5%';

  @override
  String get promoFixedDepositTitle => 'បញ្ញើសន្សំមានកាលកំណត់';

  @override
  String get promoFixedDepositSubtitle =>
      'បង្កើនប្រាក់សន្សំរបស់អ្នកជាមួយអត្រាការប្រាក់ខ្ពស់';

  @override
  String get promoFixedDepositAction => 'បើកឥឡូវនេះ';

  @override
  String get promoVirtualCardTag => 'កាតនិម្មិត Mastercard';

  @override
  String get promoVirtualCardTitle => 'ទូទាត់អនឡាញប្រកបដោយសុវត្ថិភាព';

  @override
  String get promoVirtualCardSubtitle =>
      'ចេញកាតបានភ្លាមៗ ជាមួយប្រព័ន្ធចាក់សោសុវត្ថិភាព 24/7';

  @override
  String get promoVirtualCardAction => 'មើលកាត';

  @override
  String get promoKhqrTag => 'KHQR ស្តង់ដារជាតិ';

  @override
  String get promoKhqrTitle => 'ស្កេនទូទាត់រហ័សទូទាំងប្រទេស';

  @override
  String get promoKhqrSubtitle =>
      'មិនគិតថ្លៃសេវា រហ័ស និងងាយស្រួលគ្រប់ទីកន្លែង';

  @override
  String get promoKhqrAction => 'ស្កេនឥឡូវនេះ';

  @override
  String get personalInfoLink => 'ព័ត៌មានផ្ទាល់ខ្លួន ›';

  @override
  String get bankingServicesTitle => 'សេវាធនាគារ';

  @override
  String get serviceBillPayment => 'បង់ប្រាក់';

  @override
  String get serviceBillPaymentSubtitle => 'ទឹក ភ្លើង និងសេវា';

  @override
  String get serviceTransfer => 'ផ្ទេរប្រាក់';

  @override
  String get serviceTransferSubtitle => 'រហ័ស មិនគិតថ្លៃ';

  @override
  String get serviceCards => 'ប័ណ្ណ';

  @override
  String get serviceTopUp => 'បញ្ចូលលុយ\nទូរសព្ទ';

  @override
  String get serviceQrPay => 'ទូទាត់តាម QR';

  @override
  String get serviceDeposits => 'ប្រាក់បញ្ញើ';

  @override
  String get serviceLoans => 'ប្រាក់កម្ចី';

  @override
  String get serviceQuickCash => 'ដកប្រាក់រហ័ស';

  @override
  String get exchangeRateTitle => 'អត្រាប្តូរប្រាក់';

  @override
  String get exchangeRatePill => '1 USD = 4,115 ៛';

  @override
  String get myPointsTitle => 'ពិន្ទុរបស់ខ្ញុំ';

  @override
  String get myPointsPill => '១,២៥០ ពិន្ទុ';

  @override
  String get quickLoanTitle => 'ប្រាក់កម្ចីរហ័ស';

  @override
  String get quickLoanSubtitle =>
      'កម្ចីអនុម័តរហ័ស ទទួលបានប្រាក់ភ្លាមៗក្នុងគណនី';

  @override
  String get loanAmountLabel => 'ចំនួនទឹកប្រាក់កម្ចី';

  @override
  String get loanTenureLabel => 'រយៈពេលខ្ចី (ខែ)';

  @override
  String get loanMonthlyPaymentLabel => 'ការបង់ប្រចាំខែប៉ាន់ស្មាន';

  @override
  String get loanInterestRateLabel => 'អត្រាការប្រាក់';

  @override
  String get loanDisburseAccount => 'ផ្ទេរចូលគណនី';

  @override
  String get applyLoanButton => 'ស្នើសុំ និងទទួលប្រាក់ភ្លាមៗ';

  @override
  String get loanSuccessMessage =>
      'ប្រាក់កម្ចីត្រូវបានផ្ទេរចូលគណនីរបស់អ្នកជោគជ័យ!';

  @override
  String get cardlessCashTitle => 'ដកប្រាក់រហ័សគ្មានកាត';

  @override
  String get cardlessCashSubtitle =>
      'ដកប្រាក់នៅគ្រប់ទូ ATM ធនាគារសាកល្បងដោយមិនបាច់ប្រើកាត';

  @override
  String get cashCodeLabel => 'លេខកូដដកប្រាក់ ATM';

  @override
  String get cashCodeExpiresNotice => 'លេខកូដមានសុពលភាព ១៥ នាទី';

  @override
  String get cashWithdrawalStep1 => 'ទៅកាន់ទូ ATM ធនាគារសាកល្បងណាមួយ';

  @override
  String get cashWithdrawalStep2 =>
      'ជ្រើសរើស \'ដកប្រាក់គ្មានកាត\' នៅលើអេក្រង់ ATM';

  @override
  String get cashWithdrawalStep3 =>
      'ស្កេនកូដ QR ឬបញ្ចូលលេខកូដ ៦ ខ្ទង់នេះ + PIN';

  @override
  String get simulateAtmCashOut => 'ក្លែងធ្វើការដកប្រាក់នៅ ATM';

  @override
  String get cashOutSuccessMessage => 'បានដកប្រាក់ចេញពីទូ ATM ជោគជ័យ!';

  @override
  String get cardsManagementTitle => 'ការគ្រប់គ្រងប័ណ្ណ';

  @override
  String get cardsManagementSubtitle =>
      'គ្រប់គ្រងសុវត្ថិភាពប័ណ្ណនិម្មិត Mastercard';

  @override
  String get cardFreezeToggle => 'ផ្អាកប័ណ្ណបណ្តោះអាសន្ន';

  @override
  String get cardOnlineShoppingToggle => 'ការទិញទំនិញតាមអនឡាញ';

  @override
  String get cardContactlessToggle => 'ការទូទាត់បែប Contactless';

  @override
  String get cardDailyLimit => 'កម្រិតចំណាយប្រចាំថ្ងៃ';

  @override
  String get showCardDetails => 'បង្ហាញព័ត៌មានប័ណ្ណ';

  @override
  String get hideCardDetails => 'លាក់ព័ត៌មានប័ណ្ណ';

  @override
  String get fixedDepositTitle => 'ប្រាក់បញ្ញើមានកាលកំណត់';

  @override
  String get fixedDepositSubtitle =>
      'ទទួលបានអត្រាការប្រាក់រហូតដល់ 7.5% ក្នុងមួយឆ្នាំ';

  @override
  String get openDepositButton => 'បើកគណនីប្រាក់បញ្ញើថ្មី';

  @override
  String get calculateInterest => 'គណនាការប្រាក់';

  @override
  String get maturityDateLabel => 'កាលបរិច្ឆេទផុតកំណត់';

  @override
  String get projectedInterestLabel => 'ការប្រាក់ប៉ាន់ស្មានទទួលបាន';
}
