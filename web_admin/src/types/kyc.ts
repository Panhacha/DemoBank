export interface KycDocumentItem {
  id: string;
  type: string;
  storage_path: string;
  status: string;
  created_at: string;
}

export interface AdminKycQueueRow {
  user_id: string;
  email: string | null;
  profile_name: string;
  level: number;
  status: 'not_started' | 'in_progress' | 'pending_review' | 'verified' | 'rejected' | 'expired';
  document_type: string | null;
  full_name_km: string | null;
  full_name_en: string | null;
  date_of_birth: string | null;
  id_number: string | null;
  id_expiry_date: string | null;
  nationality: string | null;
  address: string | null;
  occupation: string | null;
  source_of_funds: string | null;
  risk_rating: string;
  liveness_score: number | null;
  pep_screening_flag: boolean;
  submitted_at: string | null;
  reviewed_at: string | null;
  rejection_reason: string | null;
  documents: KycDocumentItem[];
}

export interface AdminIdentityRequestRow {
  id: string;
  user_id: string;
  user_name: string;
  user_email: string | null;
  field_group: string;
  old_value_masked: string | null;
  new_value_encrypted: string;
  reason: string | null;
  supporting_doc_path: string | null;
  status: 'pending_verification' | 'pending_review' | 'approved' | 'rejected' | 'cancelled';
  rejection_reason: string | null;
  created_at: string;
  resolved_at: string | null;
}

