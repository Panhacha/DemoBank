import 'package:demo_bank_app/core/utils/money.dart';

/// Shared currency code mapped to `BankingFeaturesSuite#/definitions/CurrencyCode`.
enum SuiteCurrencyCode {
  usd('USD'),
  khr('KHR');

  const SuiteCurrencyCode(this.wireValue);
  final String wireValue;

  CurrencyCode toMoneyCurrency() =>
      this == SuiteCurrencyCode.khr ? CurrencyCode.khr : CurrencyCode.usd;

  static SuiteCurrencyCode fromMoneyCurrency(CurrencyCode code) =>
      code == CurrencyCode.khr ? SuiteCurrencyCode.khr : SuiteCurrencyCode.usd;

  static SuiteCurrencyCode fromWire(String raw) =>
      raw.toUpperCase() == 'KHR' ? SuiteCurrencyCode.khr : SuiteCurrencyCode.usd;
}

class SuiteMoneyAmount {
  const SuiteMoneyAmount({
    required this.amount,
    required this.currency,
    this.formatted,
  });

  final double amount;
  final SuiteCurrencyCode currency;
  final String? formatted;

  factory SuiteMoneyAmount.fromMoney(Money money, {String locale = 'km'}) {
    final major = double.tryParse(money.toDecimalString()) ?? 0.0;
    return SuiteMoneyAmount(
      amount: major,
      currency: SuiteCurrencyCode.fromMoneyCurrency(money.currency),
      formatted: money.formatBanking(locale: locale),
    );
  }

  factory SuiteMoneyAmount.fromJson(Map<String, dynamic> json) {
    return SuiteMoneyAmount(
      amount: (json['amount'] as num).toDouble(),
      currency: SuiteCurrencyCode.fromWire(json['currency'] as String),
      formatted: json['formatted'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'amount': amount,
        'currency': currency.wireValue,
        if (formatted != null) 'formatted': formatted,
      };
}

// ============================================================================
// 1. AnalyticsState
// ============================================================================

enum SuiteAnalyticsStatus {
  idle('idle'),
  loading('loading'),
  success('success'),
  error('error');

  const SuiteAnalyticsStatus(this.wireValue);
  final String wireValue;
}

enum SuiteAnalyticsPeriod {
  thisMonth('THIS_MONTH'),
  last3Months('LAST_3_MONTHS'),
  allTime('ALL_TIME');

  const SuiteAnalyticsPeriod(this.wireValue);
  final String wireValue;
}

enum SuiteTxFlowType {
  income('INCOME'),
  expense('EXPENSE');

  const SuiteTxFlowType(this.wireValue);
  final String wireValue;
}

enum SuiteTxStatus {
  completed('COMPLETED'),
  pending('PENDING'),
  failed('FAILED');

  const SuiteTxStatus(this.wireValue);
  final String wireValue;
}

enum SuiteExportFormat {
  pdf('PDF'),
  csv('CSV');

  const SuiteExportFormat(this.wireValue);
  final String wireValue;
}

enum SuiteExportJobStatus {
  idle('IDLE'),
  generating('GENERATING'),
  ready('READY'),
  failed('FAILED');

  const SuiteExportJobStatus(this.wireValue);
  final String wireValue;
}

class AnalyticsFiltersModel {
  const AnalyticsFiltersModel({
    required this.period,
    required this.currency,
    required this.year,
    this.selectedWeek,
    this.selectedCategoryId,
  });

  final SuiteAnalyticsPeriod period;
  final SuiteCurrencyCode currency;
  final int year;
  final String? selectedWeek; // W1..W5
  final String? selectedCategoryId;

  Map<String, dynamic> toJson() => {
        'period': period.wireValue,
        'currency': currency.wireValue,
        'year': year,
        'selectedWeek': selectedWeek,
        'selectedCategoryId': selectedCategoryId,
      };
}

class MonthlyBudgetSnapshot {
  const MonthlyBudgetSnapshot({
    required this.limit,
    required this.spent,
    required this.remainingPercent,
  });

  final SuiteMoneyAmount limit;
  final SuiteMoneyAmount spent;
  final double remainingPercent;

  Map<String, dynamic> toJson() => {
        'limit': limit.toJson(),
        'spent': spent.toJson(),
        'remainingPercent': remainingPercent.clamp(0.0, 100.0),
      };
}

class AnalyticsSummaryModel {
  const AnalyticsSummaryModel({
    required this.totalExpense,
    required this.totalIncome,
    required this.netFlow,
    this.expenseChangePercentVsPrev,
    this.monthlyBudget,
  });

  final SuiteMoneyAmount totalExpense;
  final SuiteMoneyAmount totalIncome;
  final SuiteMoneyAmount netFlow;
  final double? expenseChangePercentVsPrev;
  final MonthlyBudgetSnapshot? monthlyBudget;

  Map<String, dynamic> toJson() => {
        'totalExpense': totalExpense.toJson(),
        'totalIncome': totalIncome.toJson(),
        'netFlow': netFlow.toJson(),
        'expenseChangePercentVsPrev': expenseChangePercentVsPrev,
        'monthlyBudget': monthlyBudget?.toJson(),
      };
}

class WeeklySeriesPoint {
  const WeeklySeriesPoint({
    required this.weekLabel,
    required this.income,
    required this.expense,
    required this.netFlow,
    this.startDate,
    this.endDate,
  });

  final String weekLabel; // W1..W5
  final String? startDate; // YYYY-MM-DD
  final String? endDate;
  final double income;
  final double expense;
  final double netFlow;

  Map<String, dynamic> toJson() => {
        'weekLabel': weekLabel,
        if (startDate != null) 'startDate': startDate,
        if (endDate != null) 'endDate': endDate,
        'income': income,
        'expense': expense,
        'netFlow': netFlow,
      };
}

class MonthlyBreakdownModel {
  const MonthlyBreakdownModel({
    required this.currency,
    required this.year,
    required this.weeklySeries,
    this.periodIncome,
    this.periodExpense,
    this.periodNetFlow,
  });

  final SuiteCurrencyCode currency;
  final int year;
  final SuiteMoneyAmount? periodIncome;
  final SuiteMoneyAmount? periodExpense;
  final SuiteMoneyAmount? periodNetFlow;
  final List<WeeklySeriesPoint> weeklySeries;

  Map<String, dynamic> toJson() => {
        'currency': currency.wireValue,
        'year': year,
        if (periodIncome != null) 'periodIncome': periodIncome!.toJson(),
        if (periodExpense != null) 'periodExpense': periodExpense!.toJson(),
        if (periodNetFlow != null) 'periodNetFlow': periodNetFlow!.toJson(),
        'weeklySeries': weeklySeries.map((e) => e.toJson()).toList(),
      };
}

class AnalyticsCategoryBreakdown {
  const AnalyticsCategoryBreakdown({
    required this.id,
    required this.nameKh,
    required this.nameEn,
    required this.iconKey,
    required this.colorHex,
    required this.amount,
    required this.percentage,
    required this.transactionCount,
  });

  final String id;
  final String nameKh;
  final String nameEn;
  final String iconKey;
  final String colorHex;
  final SuiteMoneyAmount amount;
  final double percentage;
  final int transactionCount;

  Map<String, dynamic> toJson() => {
        'id': id,
        'nameKh': nameKh,
        'nameEn': nameEn,
        'iconKey': iconKey,
        'colorHex': colorHex,
        'amount': amount.toJson(),
        'percentage': percentage.clamp(0.0, 100.0),
        'transactionCount': transactionCount,
      };
}

class AnalyticsTransactionItem {
  const AnalyticsTransactionItem({
    required this.id,
    required this.title,
    required this.type,
    required this.amount,
    required this.occurredAt,
    required this.status,
    this.referenceId,
    this.subtitle,
    this.categoryId,
    this.weekLabel,
  });

  final String id;
  final String? referenceId;
  final String title;
  final String? subtitle;
  final SuiteTxFlowType type;
  final String? categoryId;
  final SuiteMoneyAmount amount;
  final DateTime occurredAt;
  final String? weekLabel;
  final SuiteTxStatus status;

  Map<String, dynamic> toJson() => {
        'id': id,
        if (referenceId != null) 'referenceId': referenceId,
        'title': title,
        'subtitle': subtitle,
        'type': type.wireValue,
        'categoryId': categoryId,
        'amount': amount.toJson(),
        'occurredAt': occurredAt.toUtc().toIso8601String(),
        'weekLabel': weekLabel,
        'status': status.wireValue,
      };
}

class ExportJobState {
  const ExportJobState({
    required this.format,
    required this.status,
    this.downloadUrl,
  });

  final SuiteExportFormat format;
  final SuiteExportJobStatus status;
  final String? downloadUrl;

  Map<String, dynamic> toJson() => {
        'format': format.wireValue,
        'status': status.wireValue,
        'downloadUrl': downloadUrl,
      };
}

class AnalyticsStateModel {
  const AnalyticsStateModel({
    required this.status,
    required this.filters,
    required this.summary,
    required this.monthlyBreakdown,
    required this.categories,
    required this.transactions,
    this.errorMessage,
    this.exportJob,
  });

  final SuiteAnalyticsStatus status;
  final String? errorMessage;
  final AnalyticsFiltersModel filters;
  final AnalyticsSummaryModel summary;
  final MonthlyBreakdownModel monthlyBreakdown;
  final List<AnalyticsCategoryBreakdown> categories;
  final List<AnalyticsTransactionItem> transactions;
  final ExportJobState? exportJob;

  Map<String, dynamic> toJson() => {
        'status': status.wireValue,
        'errorMessage': errorMessage,
        'filters': filters.toJson(),
        'summary': summary.toJson(),
        'monthlyBreakdown': monthlyBreakdown.toJson(),
        'categories': categories.map((e) => e.toJson()).toList(),
        'transactions': transactions.map((e) => e.toJson()).toList(),
        'exportJob': exportJob?.toJson(),
      };
}

// ============================================================================
// 2. KhqrScannerState
// ============================================================================

enum KhqrMode {
  scanQr('SCAN_QR'),
  myQr('MY_QR');

  const KhqrMode(this.wireValue);
  final String wireValue;
}

enum KhqrScanStatus {
  scanning('SCANNING'),
  decoding('DECODING'),
  confirmationRequired('CONFIRMATION_REQUIRED'),
  authorizing('AUTHORIZING'),
  success('SUCCESS'),
  error('ERROR');

  const KhqrScanStatus(this.wireValue);
  final String wireValue;
}

enum KhqrErrorCode {
  cameraPermissionDenied('CAMERA_PERMISSION_DENIED'),
  invalidKhqr('INVALID_KHQR'),
  expiredQr('EXPIRED_QR'),
  unsupportedQr('UNSUPPORTED_QR'),
  insufficientBalance('INSUFFICIENT_BALANCE'),
  networkError('NETWORK_ERROR');

  const KhqrErrorCode(this.wireValue);
  final String wireValue;
}

enum CameraPermissionState {
  granted('GRANTED'),
  denied('DENIED'),
  restricted('RESTRICTED'),
  undetermined('UNDETERMINED');

  const CameraPermissionState(this.wireValue);
  final String wireValue;
}

enum KhqrSourceType {
  camera('CAMERA'),
  gallery('GALLERY'),
  pastedText('PASTED_TEXT');

  const KhqrSourceType(this.wireValue);
  final String wireValue;
}

enum KhqrScheme {
  khqr('KHQR'),
  bakong('BAKONG'),
  unknown('UNKNOWN');

  const KhqrScheme(this.wireValue);
  final String wireValue;
}

enum PaymentAuthMethod {
  pin('PIN'),
  biometric('BIOMETRIC');

  const PaymentAuthMethod(this.wireValue);
  final String wireValue;
}

class KhqrScannerError {
  const KhqrScannerError({
    required this.code,
    required this.messageKh,
    required this.messageEn,
  });

  final KhqrErrorCode code;
  final String messageKh;
  final String messageEn;

  String localizedMessage(String localeCode) =>
      localeCode == 'km' ? messageKh : messageEn;

  Map<String, dynamic> toJson() => {
        'code': code.wireValue,
        'messageKh': messageKh,
        'messageEn': messageEn,
      };
}

class KhqrCameraState {
  const KhqrCameraState({
    required this.permissionStatus,
    required this.torchEnabled,
    required this.isPaused,
  });

  final CameraPermissionState permissionStatus;
  final bool torchEnabled;
  final bool isPaused;

  KhqrCameraState copyWith({
    CameraPermissionState? permissionStatus,
    bool? torchEnabled,
    bool? isPaused,
  }) {
    return KhqrCameraState(
      permissionStatus: permissionStatus ?? this.permissionStatus,
      torchEnabled: torchEnabled ?? this.torchEnabled,
      isPaused: isPaused ?? this.isPaused,
    );
  }

  Map<String, dynamic> toJson() => {
        'permissionStatus': permissionStatus.wireValue,
        'torchEnabled': torchEnabled,
        'isPaused': isPaused,
      };
}

class MyKhqrModel {
  const MyKhqrModel({
    required this.accountNumber,
    required this.accountHolderName,
    required this.currency,
    required this.qrString,
    this.amount,
  });

  final String accountNumber;
  final String accountHolderName;
  final SuiteCurrencyCode currency;
  final String qrString;
  final double? amount;

  Map<String, dynamic> toJson() => {
        'accountNumber': accountNumber,
        'accountHolderName': accountHolderName,
        'currency': currency.wireValue,
        'qrString': qrString,
        'amount': amount,
      };
}

class DecodedKhqrPayloadModel {
  const DecodedKhqrPayloadModel({
    required this.rawPayload,
    required this.sourceType,
    required this.scheme,
    required this.merchantName,
    required this.currency,
    required this.isAmountEditable,
    this.merchantCity,
    this.accountOrMerchantId,
    this.qrAmount,
    this.expiresAt,
  });

  final String rawPayload;
  final KhqrSourceType sourceType;
  final KhqrScheme scheme;
  final String merchantName;
  final String? merchantCity;
  final String? accountOrMerchantId;
  final SuiteCurrencyCode currency;
  final double? qrAmount;
  final bool isAmountEditable;
  final DateTime? expiresAt;

  Map<String, dynamic> toJson() => {
        'rawPayload': rawPayload,
        'sourceType': sourceType.wireValue,
        'scheme': scheme.wireValue,
        'merchantName': merchantName,
        'merchantCity': merchantCity,
        'accountOrMerchantId': accountOrMerchantId,
        'currency': currency.wireValue,
        'qrAmount': qrAmount,
        'isAmountEditable': isAmountEditable,
        'expiresAt': expiresAt?.toUtc().toIso8601String(),
      };
}

class KhqrPaymentDraftModel {
  const KhqrPaymentDraftModel({
    required this.sourceAccountId,
    required this.amount,
    required this.currency,
    required this.feeAmount,
    this.remark,
    this.authMethod = PaymentAuthMethod.pin,
  });

  final String sourceAccountId;
  final double amount;
  final SuiteCurrencyCode currency;
  final double feeAmount;
  final String? remark;
  final PaymentAuthMethod authMethod;

  Map<String, dynamic> toJson() => {
        'sourceAccountId': sourceAccountId,
        'amount': amount,
        'currency': currency.wireValue,
        'feeAmount': feeAmount,
        'remark': remark,
        'authMethod': authMethod.wireValue,
      };
}

class KhqrReceiptModel {
  const KhqrReceiptModel({
    required this.transactionId,
    required this.referenceId,
    required this.status,
    required this.merchantName,
    required this.amount,
    required this.paidAt,
    this.fee,
  });

  final String transactionId;
  final String referenceId;
  final SuiteTxStatus status;
  final String merchantName;
  final SuiteMoneyAmount amount;
  final SuiteMoneyAmount? fee;
  final DateTime paidAt;

  Map<String, dynamic> toJson() => {
        'transactionId': transactionId,
        'referenceId': referenceId,
        'status': status.wireValue,
        'merchantName': merchantName,
        'amount': amount.toJson(),
        if (fee != null) 'fee': fee!.toJson(),
        'paidAt': paidAt.toUtc().toIso8601String(),
      };
}

class KhqrScannerStateModel {
  const KhqrScannerStateModel({
    required this.mode,
    required this.status,
    required this.camera,
    this.error,
    this.myKhqr,
    this.decodedPayload,
    this.paymentDraft,
    this.receipt,
  });

  const KhqrScannerStateModel.initial()
      : mode = KhqrMode.scanQr,
        status = KhqrScanStatus.scanning,
        error = null,
        camera = const KhqrCameraState(
          permissionStatus: CameraPermissionState.undetermined,
          torchEnabled: false,
          isPaused: false,
        ),
        myKhqr = null,
        decodedPayload = null,
        paymentDraft = null,
        receipt = null;

  final KhqrMode mode;
  final KhqrScanStatus status;
  final KhqrScannerError? error;
  final KhqrCameraState camera;
  final MyKhqrModel? myKhqr;
  final DecodedKhqrPayloadModel? decodedPayload;
  final KhqrPaymentDraftModel? paymentDraft;
  final KhqrReceiptModel? receipt;

  KhqrScannerStateModel copyWith({
    KhqrMode? mode,
    KhqrScanStatus? status,
    KhqrScannerError? error,
    bool clearError = false,
    KhqrCameraState? camera,
    MyKhqrModel? myKhqr,
    DecodedKhqrPayloadModel? decodedPayload,
    bool clearDecoded = false,
    KhqrPaymentDraftModel? paymentDraft,
    bool clearDraft = false,
    KhqrReceiptModel? receipt,
  }) {
    return KhqrScannerStateModel(
      mode: mode ?? this.mode,
      status: status ?? this.status,
      error: clearError ? null : (error ?? this.error),
      camera: camera ?? this.camera,
      myKhqr: myKhqr ?? this.myKhqr,
      decodedPayload:
          clearDecoded ? null : (decodedPayload ?? this.decodedPayload),
      paymentDraft: clearDraft ? null : (paymentDraft ?? this.paymentDraft),
      receipt: receipt ?? this.receipt,
    );
  }

  Map<String, dynamic> toJson() => {
        'mode': mode.wireValue,
        'status': status.wireValue,
        'error': error?.toJson(),
        'camera': camera.toJson(),
        'myKhqr': myKhqr?.toJson(),
        'decodedPayload': decodedPayload?.toJson(),
        'paymentDraft': paymentDraft?.toJson(),
        'receipt': receipt?.toJson(),
      };
}

// ============================================================================
// 3. BillPaymentState
// ============================================================================

enum BillPaymentStatus {
  idle('IDLE'),
  loadingBillers('LOADING_BILLERS'),
  inquiring('INQUIRING'),
  readyToPay('READY_TO_PAY'),
  paying('PAYING'),
  success('SUCCESS'),
  error('ERROR');

  const BillPaymentStatus(this.wireValue);
  final String wireValue;
}

enum BillerCategoryFilter {
  all('ALL'),
  electricity('ELECTRICITY'),
  water('WATER'),
  internet('INTERNET'),
  mobile('MOBILE'),
  other('OTHER');

  const BillerCategoryFilter(this.wireValue);
  final String wireValue;
}

class BillInquiryModel {
  const BillInquiryModel({
    required this.isVerified,
    required this.customerName,
    required this.dueAmount,
    this.billReference,
    this.dueDate,
    this.billingPeriod,
  });

  final bool isVerified;
  final String? billReference;
  final String customerName;
  final SuiteMoneyAmount dueAmount;
  final String? dueDate; // YYYY-MM-DD
  final String? billingPeriod;

  Map<String, dynamic> toJson() => {
        'isVerified': isVerified,
        'billReference': billReference,
        'customerName': customerName,
        'dueAmount': dueAmount.toJson(),
        'dueDate': dueDate,
        'billingPeriod': billingPeriod,
      };
}

class SavedBillerFavorite {
  const SavedBillerFavorite({
    required this.id,
    required this.billerId,
    required this.billerCode,
    required this.nickname,
    required this.customerNumber,
  });

  final String id;
  final String billerId;
  final String billerCode;
  final String nickname;
  final String customerNumber;

  factory SavedBillerFavorite.fromJson(Map<String, dynamic> json) {
    return SavedBillerFavorite(
      id: json['id'] as String,
      billerId: json['billerId'] as String,
      billerCode: json['billerCode'] as String,
      nickname: json['nickname'] as String,
      customerNumber: json['customerNumber'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'billerId': billerId,
        'billerCode': billerCode,
        'nickname': nickname,
        'customerNumber': customerNumber,
      };
}

class BillSourceAccountSnapshot {
  const BillSourceAccountSnapshot({
    required this.id,
    required this.label,
    required this.accountNumber,
    required this.balance,
    required this.isActive,
  });

  final String id;
  final String label;
  final String accountNumber;
  final SuiteMoneyAmount balance;
  final bool isActive;

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'accountNumber': accountNumber,
        'balance': balance.toJson(),
        'isActive': isActive,
      };
}

class BillPaymentFormModel {
  const BillPaymentFormModel({
    required this.selectedBillerId,
    required this.customerNumber,
    required this.sourceAccountId,
    required this.currency,
    required this.saveAsFavorite,
    this.amount,
    this.favoriteNickname,
    this.authMethod = PaymentAuthMethod.pin,
  });

  final String? selectedBillerId;
  final String customerNumber;
  final String? sourceAccountId;
  final SuiteCurrencyCode currency;
  final double? amount;
  final bool saveAsFavorite;
  final String? favoriteNickname;
  final PaymentAuthMethod authMethod;

  Map<String, dynamic> toJson() => {
        'selectedBillerId': selectedBillerId,
        'customerNumber': customerNumber,
        'sourceAccountId': sourceAccountId,
        'currency': currency.wireValue,
        'amount': amount,
        'saveAsFavorite': saveAsFavorite,
        'favoriteNickname': favoriteNickname,
        'authMethod': authMethod.wireValue,
      };
}

class BillPaymentReceiptModel {
  const BillPaymentReceiptModel({
    required this.transactionId,
    required this.referenceId,
    required this.status,
    required this.billerName,
    required this.customerNumber,
    required this.amountPaid,
    required this.paidAt,
    this.customerName,
    this.fee,
  });

  final String transactionId;
  final String referenceId;
  final SuiteTxStatus status;
  final String billerName;
  final String customerNumber;
  final String? customerName;
  final SuiteMoneyAmount amountPaid;
  final SuiteMoneyAmount? fee;
  final DateTime paidAt;

  Map<String, dynamic> toJson() => {
        'transactionId': transactionId,
        'referenceId': referenceId,
        'status': status.wireValue,
        'billerName': billerName,
        'customerNumber': customerNumber,
        'customerName': customerName,
        'amountPaid': amountPaid.toJson(),
        if (fee != null) 'fee': fee!.toJson(),
        'paidAt': paidAt.toUtc().toIso8601String(),
      };
}

class BillPaymentStateModel {
  const BillPaymentStateModel({
    required this.status,
    required this.billers,
    required this.savedBillers,
    required this.sourceAccounts,
    required this.form,
    this.errorMessage,
    this.searchQuery = '',
    this.selectedCategory = BillerCategoryFilter.all,
    this.inquiry,
    this.receipt,
  });

  final BillPaymentStatus status;
  final String? errorMessage;
  final String searchQuery;
  final BillerCategoryFilter selectedCategory;
  final List<Map<String, dynamic>> billers;
  final List<SavedBillerFavorite> savedBillers;
  final List<BillSourceAccountSnapshot> sourceAccounts;
  final BillPaymentFormModel form;
  final BillInquiryModel? inquiry;
  final BillPaymentReceiptModel? receipt;

  Map<String, dynamic> toJson() => {
        'status': status.wireValue,
        'errorMessage': errorMessage,
        'searchQuery': searchQuery,
        'selectedCategory': selectedCategory.wireValue,
        'billers': billers,
        'savedBillers': savedBillers.map((e) => e.toJson()).toList(),
        'sourceAccounts': sourceAccounts.map((e) => e.toJson()).toList(),
        'form': form.toJson(),
        'inquiry': inquiry?.toJson(),
        'receipt': receipt?.toJson(),
      };
}

class BankingFeaturesSuite {
  const BankingFeaturesSuite({
    required this.analytics,
    required this.khqr,
    required this.billPayment,
  });

  final AnalyticsStateModel analytics;
  final KhqrScannerStateModel khqr;
  final BillPaymentStateModel billPayment;

  Map<String, dynamic> toJson() => {
        'analytics': analytics.toJson(),
        'khqr': khqr.toJson(),
        'billPayment': billPayment.toJson(),
      };
}

