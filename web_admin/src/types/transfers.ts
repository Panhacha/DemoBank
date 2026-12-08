export interface AdminTransferRow {
  id: string;
  user_id: string;
  sender_name: string;
  sender_email: string | null;
  from_account_no: string;
  recipient_name: string;
  to_account_no: string;
  transfer_type: string;
  amount_minor: number;
  fee_minor: number;
  currency: string;
  status: string;
  note: string | null;
  created_at: string;
  sender_account_status: string;
  has_open_flag: boolean;
  is_reversed: boolean;
}

export interface AdminFraudAlertRow {
  id: string;
  user_id: string;
  user_name: string;
  user_email: string | null;
  account_status: string;
  risk_score: number;
  transfer_id: string | null;
  rule_code: string;
  severity: 'low' | 'medium' | 'high' | 'critical';
  title: string;
  description: string;
  metadata: Record<string, unknown>;
  status: 'open' | 'investigating' | 'resolved_locked' | 'dismissed';
  resolution_note: string | null;
  resolved_at: string | null;
  created_at: string;
}

