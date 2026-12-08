enum SpendingFailureCode {
  unauthorized,
  categoryNotFound,
  transactionNotFound,
  invalidCategoryName,
  network,
  unknown,
}

class SpendingFailure implements Exception {
  const SpendingFailure(this.code, {this.details});

  final SpendingFailureCode code;
  final String? details;

  String localizedMessage({required bool isKm}) {
    return switch (code) {
      SpendingFailureCode.unauthorized =>
        isKm ? 'សូមចូលគណនីជាមុនសិន។' : 'Please sign in first.',
      SpendingFailureCode.categoryNotFound =>
        isKm ? 'រកមិនឃើញប្រភេទចំណាយនេះទេ។' : 'Category not found.',
      SpendingFailureCode.transactionNotFound =>
        isKm ? 'រកមិនឃើញប្រតិបត្តិការនេះទេ។' : 'Transaction not found.',
      SpendingFailureCode.invalidCategoryName =>
        isKm ? 'សូមបញ្ចូលឈ្មោះប្រភេទឲ្យបានត្រឹមត្រូវ។' : 'Please enter a valid category name.',
      SpendingFailureCode.network => isKm
          ? 'មិនមានការភ្ជាប់អ៊ីនធឺណិត។ សូមព្យាយាមម្តងទៀត។'
          : 'No internet connection. Please try again.',
      SpendingFailureCode.unknown => isKm
          ? 'ប្រតិបត្តិការមិនជោគជ័យ${details != null ? ' ($details)' : ''}។'
          : 'Operation failed${details != null ? ' ($details)' : ''}.',
    };
  }

  @override
  String toString() => 'SpendingFailure($code, details: $details)';
}

