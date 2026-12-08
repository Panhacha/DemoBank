export type AccountStatus = 'active' | 'frozen_by_system' | 'frozen_by_user' | 'closed';

export interface AdminUserRow {
  id: string;
  email: string | null;
  full_name: string;
  display_name: string | null;
  phone: string | null;
  role: 'customer' | 'admin' | 'super_admin';
  customer_id: string | null;
  account_status: AccountStatus;
  frozen_reason: string | null;
  frozen_at: string | null;
  risk_score: number;
  fraud_flags_count: number;
  pin_locked_until: string | null;
  kyc_level: number;
  kyc_status: string;
  usd_balance: number;
  khr_balance: number;
  accounts_count: number;
  created_at: string;
}

export interface AdminUserDetail {
  profile: {
    id: string;
    email: string | null;
    full_name: string;
    display_name: string | null;
    phone: string | null;
    role: string;
    language: string;
    customer_id: string | null;
    created_at: string;
    email_confirmed_at: string | null;
    last_sign_in_at: string | null;
  };
  security: {
    account_status: AccountStatus;
    frozen_at: string | null;
    frozen_reason: string | null;
    frozen_by: string | null;
    pin_set: boolean;
    pin_attempts: number;
    pin_lockout_level: number;
    pin_locked_until: string | null;
    biometric_enabled: boolean;
    mfa_enabled: boolean;
    security_level: number;
    risk_score: number;
    fraud_flags_count: number;
  };
  kyc: {
    level: number;
    status: string;
    risk_rating: string;
    document_type?: string | null;
    submitted_at?: string | null;
    reviewed_at?: string | null;
  };
  accounts: Array<{
    id: string;
    account_no: string;
    currency: string;
    type: string;
    nickname: string | null;
    balance: number;
    status: string;
    is_primary: boolean;
    created_at: string;
  }>;
  devices: Array<{
    id: string;
    device_id?: string;
    device_name?: string;
    name?: string;
    model?: string;
    platform?: string;
    os_version?: string;
    app_version?: string;
    status?: string;
    is_active?: boolean;
    is_current_active?: boolean;
    is_trusted?: boolean;
    last_active_at?: string;
    last_seen_at?: string;
    last_location?: string | null;
    revoked_reason?: string | null;
  }>;
  login_events: Array<{
    id: string;
    event_type?: string;
    ip_address?: string;
    coarse_location?: string | null;
    device_name?: string;
    created_at: string;
  }>;
  recent_transfers: Array<{
    id: string;
    recipient_name: string;
    to_account: string;
    transfer_type: string;
    amount_minor: number;
    currency: string;
    status: string;
    note: string | null;
    created_at: string;
  }>;
  audit_logs: Array<{
    id: string;
    action: string;
    entity_type: string | null;
    details: Record<string, unknown>;
    created_at: string;
  }>;
}

