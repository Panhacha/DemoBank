enum SavingsFailureCode {
  unauthorized,
  invalidPin,
  pinLocked,
  pinNotSet,
  productNotFound,
  sourceAccountNotFound,
  sourceAccountFrozen,
  currencyMismatch,
  belowMinOpeningDeposit,
  belowMinBalance,
  insufficientFunds,
  invalidAmount,
  goalNotFound,
  goalNotActive,
  exceedsAccountBalance,
  insufficientGoalBalance,
  invalidGoalAction,
  invalidGoalName,
  invalidDeadline,
  notASavingsAccount,
  autoSaveRuleNotFound,
  autoSaveRuleNotActive,
  invalidPercent,
  invalidRoundUpStep,
  roundUpRunsOnSpending,
  network,
  unknown,
}

class SavingsFailure implements Exception {
  const SavingsFailure(this.code, {this.details});

  final SavingsFailureCode code;
  final String? details;

  String localizedMessage({required bool isKm}) {
    return switch (code) {
      SavingsFailureCode.unauthorized =>
        isKm ? 'សូមចូលគណនីជាមុនសិន។' : 'Please sign in first.',
      SavingsFailureCode.invalidPin =>
        isKm ? 'លេខកូដ PIN មិនត្រឹមត្រូវទេ។' : 'Incorrect PIN.',
      SavingsFailureCode.pinLocked => isKm
          ? 'លេខកូដ PIN ត្រូវបានចាក់សោ ៥ នាទី។'
          : 'PIN is locked for 5 minutes.',
      SavingsFailureCode.pinNotSet =>
        isKm ? 'សូមកំណត់លេខកូដ PIN ជាមុនសិន។' : 'Please set up a PIN first.',
      SavingsFailureCode.productNotFound =>
        isKm ? 'រកមិនឃើញផលិតផលសន្សំទេ។' : 'Savings product not found.',
      SavingsFailureCode.sourceAccountNotFound =>
        isKm ? 'រកមិនឃើញគណនីប្រភពទេ។' : 'Account not found.',
      SavingsFailureCode.sourceAccountFrozen => isKm
          ? 'គណនីកំពុងផ្អាក មិនអាចប្រើបានទេ។'
          : 'Account is frozen or closed.',
      SavingsFailureCode.currencyMismatch => isKm
          ? 'រូបិយប័ណ្ណគណនីមិនត្រូវគ្នាទេ។'
          : 'Account currency does not match.',
      SavingsFailureCode.belowMinOpeningDeposit => isKm
          ? 'ទឹកប្រាក់ដាក់ដំបូងតិចជាងកម្រិតអប្បបរមាដែលបានកំណត់។'
          : 'Initial deposit is below the product minimum opening amount.',
      SavingsFailureCode.belowMinBalance => isKm
          ? 'សមតុល្យនឹងទាបជាងសមតុល្យអប្បបរមារបស់គណនីសន្សំ មិនអាចធ្វើប្រតិបត្តិការនេះបានទេ។'
          : 'Operation blocked: balance would fall below the savings account minimum balance.',
      SavingsFailureCode.insufficientFunds => isKm
          ? 'សមតុល្យក្នុងគណនីប្រភពមិនគ្រប់គ្រាន់ទេ។'
          : 'Insufficient available balance in source account.',
      SavingsFailureCode.invalidAmount =>
        isKm ? 'ចំនួនទឹកប្រាក់មិនត្រឹមត្រូវទេ។' : 'Invalid amount.',
      SavingsFailureCode.goalNotFound =>
        isKm ? 'រកមិនឃើញគោលដៅសន្សំនេះទេ។' : 'Savings goal not found.',
      SavingsFailureCode.goalNotActive => isKm
          ? 'គោលដៅនេះមិនកំពុងដំណើរការទេ។ សូមបន្តដំណើរការឡើងវិញជាមុន។'
          : 'This goal is not active. Resume it first to deposit.',
      SavingsFailureCode.exceedsAccountBalance => isKm
          ? 'ទឹកប្រាក់សរុបនៃគោលដៅទាំងអស់មិនអាចលើសសមតុល្យគណនីសន្សំបានទេ។'
          : 'Total earmarked goals cannot exceed the linked savings account balance.',
      SavingsFailureCode.insufficientGoalBalance => isKm
          ? 'ទឹកប្រាក់ដកលើសពីចំនួនដែលបានសន្សំក្នុងគោលដៅនេះ។'
          : 'Withdrawal exceeds the amount saved in this goal.',
      SavingsFailureCode.invalidGoalAction => isKm
          ? 'មិនអាចអនុវត្តសកម្មភាពនេះលើស្ថានភាពគោលដៅបច្ចុប្បន្នបានទេ។'
          : 'Action is not allowed for the current goal status.',
      SavingsFailureCode.invalidGoalName =>
        isKm ? 'សូមបញ្ចូលឈ្មោះគោលដៅត្រឹមត្រូវ។' : 'Please enter a valid goal name.',
      SavingsFailureCode.invalidDeadline => isKm
          ? 'កាលបរិច្ឆេទគោលដៅត្រូវតែជាថ្ងៃនេះ ឬថ្ងៃអនាគត។'
          : 'Goal deadline must be today or a future date.',
      SavingsFailureCode.notASavingsAccount => isKm
          ? 'សូមជ្រើសរើសគណនីសន្សំត្រឹមត្រូវ។'
          : 'Please select a valid savings account.',
      SavingsFailureCode.autoSaveRuleNotFound =>
        isKm ? 'រកមិនឃើញក្បួនសន្សំស្វ័យប្រវត្តិនេះទេ។' : 'Auto-save rule not found.',
      SavingsFailureCode.autoSaveRuleNotActive => isKm
          ? 'ក្បួនសន្សំស្វ័យប្រវត្តិនេះមិនកំពុងដំណើរការទេ។'
          : 'This auto-save rule is not active.',
      SavingsFailureCode.invalidPercent => isKm
          ? 'ភាគរយត្រូវតែស្ថិតនៅចន្លោះ 1% ដល់ 100%។'
          : 'Percentage must be between 1% and 100%.',
      SavingsFailureCode.invalidRoundUpStep => isKm
          ? 'កម្រិតបង្គត់ Round-Up មិនត្រឹមត្រូវទេ។'
          : 'Invalid round-up step amount.',
      SavingsFailureCode.roundUpRunsOnSpending => isKm
          ? 'ក្បួន Round-Up ដំណើរការដោយស្វ័យប្រវត្តិរាល់ពេលអ្នកចំណាយ។'
          : 'Round-up rules trigger automatically whenever you spend.',
      SavingsFailureCode.network => isKm
          ? 'មិនមានការភ្ជាប់អ៊ីនធឺណិត។ សូមព្យាយាមម្តងទៀត។'
          : 'No internet connection. Please try again.',
      SavingsFailureCode.unknown => isKm
          ? 'ប្រតិបត្តិការមិនជោគជ័យ${details != null ? ' ($details)' : ''}។'
          : 'Operation failed${details != null ? ' ($details)' : ''}.',
    };
  }

  @override
  String toString() => 'SavingsFailure($code, details: $details)';
}
