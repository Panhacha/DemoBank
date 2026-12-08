export interface AdminAccountRow {
  id: string;
  user_id: string;
  owner_name: string;
  owner_email: string | null;
  account_no: string;
  nickname: string | null;
  type: string;
  currency: 'USD' | 'KHR' | string;
  balance: number;
  status: 'active' | 'frozen' | 'closed';
  is_primary: boolean;
  kyc_level: number;
  daily_limit_minor: number;
  per_tx_limit_minor: number;
  created_at: string;
}

