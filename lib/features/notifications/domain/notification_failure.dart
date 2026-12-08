enum NotificationFailureCode {
  network,
  unauthenticated,
  securityCannotBeDeleted,
  notFound,
  unknown,
}

class NotificationFailure implements Exception {
  const NotificationFailure(this.code, {this.details});

  final NotificationFailureCode code;
  final String? details;

  String localizedMessage({required bool isKm}) {
    return switch (code) {
      NotificationFailureCode.network => isKm
          ? 'មិនមានការភ្ជាប់អ៊ីនធឺណិតទេ។ សូមពិនិត្យបណ្តាញ ហើយសាកល្បងម្តងទៀត។'
          : 'No internet connection. Please check your network and try again.',
      NotificationFailureCode.unauthenticated => isKm
          ? 'សូមចូលគណនីម្តងទៀតដើម្បីមើលការជូនដំណឹង។'
          : 'Please sign in again to view notifications.',
      NotificationFailureCode.securityCannotBeDeleted => isKm
          ? 'ការជូនដំណឹងសុវត្ថិភាពមិនអាចលុប ឬលាក់បានទេ។'
          : 'Security alerts cannot be hidden or deleted.',
      NotificationFailureCode.notFound => isKm
          ? 'រកមិនឃើញការជូនដំណឹងនេះទេ។'
          : 'Notification not found.',
      NotificationFailureCode.unknown => isKm
          ? 'មានបញ្ហាក្នុងការផ្ទុកការជូនដំណឹង។ សូមព្យាយាមម្តងទៀត។'
          : 'Could not load notifications. Please try again.',
    };
  }

  @override
  String toString() => 'NotificationFailure($code)';
}

