enum ChangeRequestStatus {
  pendingVerification,
  pendingReview,
  approved,
  rejected,
  cancelled;

  static ChangeRequestStatus fromString(String? val) {
    switch (val?.toLowerCase().trim()) {
      case 'pending_verification':
        return ChangeRequestStatus.pendingVerification;
      case 'pending_review':
        return ChangeRequestStatus.pendingReview;
      case 'approved':
        return ChangeRequestStatus.approved;
      case 'rejected':
        return ChangeRequestStatus.rejected;
      case 'cancelled':
        return ChangeRequestStatus.cancelled;
      default:
        return ChangeRequestStatus.pendingReview;
    }
  }

  String get code {
    switch (this) {
      case ChangeRequestStatus.pendingVerification:
        return 'pending_verification';
      case ChangeRequestStatus.pendingReview:
        return 'pending_review';
      case ChangeRequestStatus.approved:
        return 'approved';
      case ChangeRequestStatus.rejected:
        return 'rejected';
      case ChangeRequestStatus.cancelled:
        return 'cancelled';
    }
  }

  String label(bool isKhmer) {
    switch (this) {
      case ChangeRequestStatus.pendingVerification:
        return isKhmer ? 'រង់ចាំផ្ទៀងផ្ទាត់ OTP' : 'Pending Verification';
      case ChangeRequestStatus.pendingReview:
        return isKhmer ? 'កំពុងរង់ចាំការពិនិត្យ' : 'Pending Review';
      case ChangeRequestStatus.approved:
        return isKhmer ? 'បានអនុម័ត' : 'Approved';
      case ChangeRequestStatus.rejected:
        return isKhmer ? 'ត្រូវបានបដិសេធ' : 'Rejected';
      case ChangeRequestStatus.cancelled:
        return isKhmer ? 'បានបោះបង់' : 'Cancelled';
    }
  }
}

class ProfileChangeRequest {
  final String id;
  final String userId;
  final String fieldGroup;
  final String? oldValueMasked;
  final String? newValueMasked;
  final String? reason;
  final String? supportingDocPath;
  final ChangeRequestStatus status;
  final String? rejectionReason;
  final String verificationMethod;
  final String? reviewedBy;
  final DateTime createdAt;
  final DateTime? resolvedAt;

  const ProfileChangeRequest({
    required this.id,
    required this.userId,
    required this.fieldGroup,
    this.oldValueMasked,
    this.newValueMasked,
    this.reason,
    this.supportingDocPath,
    required this.status,
    this.rejectionReason,
    this.verificationMethod = 'admin',
    this.reviewedBy,
    required this.createdAt,
    this.resolvedAt,
  });

  factory ProfileChangeRequest.fromJson(Map<String, dynamic> json) {
    return ProfileChangeRequest(
      id: json['id'] as String? ?? '',
      userId: json['user_id'] as String? ?? '',
      fieldGroup: json['field_group'] as String? ?? 'identity',
      oldValueMasked: json['old_value_masked'] as String?,
      newValueMasked: json['new_value_encrypted'] as String? ?? json['new_value_masked'] as String?,
      reason: json['reason'] as String?,
      supportingDocPath: json['supporting_doc_path'] as String?,
      status: ChangeRequestStatus.fromString(json['status'] as String?),
      rejectionReason: json['rejection_reason'] as String?,
      verificationMethod: json['verification_method'] as String? ?? 'admin',
      reviewedBy: json['reviewed_by'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      resolvedAt: json['resolved_at'] != null
          ? DateTime.tryParse(json['resolved_at'].toString())
          : null,
    );
  }

  String fieldGroupLabel(bool isKhmer) {
    switch (fieldGroup.toLowerCase()) {
      case 'identity':
        return isKhmer ? 'អត្តសញ្ញាណ (ឈ្មោះ/ថ្ងៃខែ/សញ្ជាតិ)' : 'Identity (Name/DOB/Nationality)';
      case 'contact':
        return isKhmer ? 'ទំនាក់ទំនង (ទូរស័ព្ទ/អ៊ីមែល)' : 'Contact (Phone/Email)';
      case 'address':
        return isKhmer ? 'អាសយដ្ឋាន' : 'Address';
      default:
        return fieldGroup;
    }
  }
}

