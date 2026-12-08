import { useCallback, useEffect, useState } from 'react';
import {
  Activity,
  ArrowLeftRight,
  Landmark,
  Lock,
  ShieldCheck,
  Smartphone,
  Unlock,
  X,
} from 'lucide-react';
import { formatAmountFromMinor, formatDateTime, formatMoney, getErrorMessage } from '../lib/formatters';
import { useI18n } from '../lib/i18n';
import { supabase } from '../lib/supabase';
import type { AdminUserDetail } from '../types/users';

interface UserDetailDrawerProps {
  userId: string;
  currentAdminId: string;
  onClose: () => void;
  onRequestLock: (user: { id: string; name: string; email: string | null }) => void;
  onRequestUnlock: (user: { id: string; name: string; email: string | null }) => void;
}

type DetailTab = 'overview' | 'devices' | 'transfers' | 'audit';

export function UserDetailDrawer({
  userId,
  currentAdminId,
  onClose,
  onRequestLock,
  onRequestUnlock,
}: UserDetailDrawerProps) {
  const { t } = useI18n();
  const [detail, setDetail] = useState<AdminUserDetail | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [tab, setTab] = useState<DetailTab>('overview');

  const fetchDetail = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const { data, error: rpcErr } = await supabase.rpc('admin_get_user_detail', {
        p_user_id: userId,
      });
      if (rpcErr) throw rpcErr;
      setDetail(data as AdminUserDetail);
    } catch (e) {
      setError(getErrorMessage(e, 'Failed to load user details'));
    } finally {
      setLoading(false);
    }
  }, [userId]);

  useEffect(() => {
    fetchDetail();
  }, [fetchDetail]);

  const isLocked =
    detail?.security.account_status === 'frozen_by_system' ||
    detail?.security.account_status === 'frozen_by_user' ||
    detail?.security.account_status === 'closed';

  const isSelf = detail?.profile.id === currentAdminId;

  return (
    <div className="fixed inset-0 z-40 flex justify-end bg-black/65 backdrop-blur-xs">
      <div className="w-full max-w-2xl bg-[#0B1220] border-l border-white/10 h-full flex flex-col shadow-2xl">
        {/* Header */}
        <div className="px-6 py-4 border-b border-white/10 flex items-center justify-between bg-[#0E1628]">
          <div className="min-w-0">
            <h2 className="text-lg font-bold text-white truncate">
              {detail?.profile.full_name ?? t('ព័ត៌មានលម្អិតអ្នកប្រើប្រាស់', 'User 360° Details')}
            </h2>
            <p className="text-xs text-slate-400 truncate">
              {detail?.profile.email ?? userId}
            </p>
          </div>

          <div className="flex items-center gap-2 shrink-0">
            {detail && !isSelf && (
              isLocked ? (
                <button
                  type="button"
                  onClick={() =>
                    onRequestUnlock({
                      id: detail.profile.id,
                      name: detail.profile.full_name,
                      email: detail.profile.email,
                    })
                  }
                  className="inline-flex items-center gap-1.5 px-3.5 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-xs font-semibold text-white cursor-pointer"
                >
                  <Unlock className="w-3.5 h-3.5" />
                  <span>{t('ដោះសោ (Unlock)', 'Unlock User')}</span>
                </button>
              ) : (
                <button
                  type="button"
                  onClick={() =>
                    onRequestLock({
                      id: detail.profile.id,
                      name: detail.profile.full_name,
                      email: detail.profile.email,
                    })
                  }
                  className="inline-flex items-center gap-1.5 px-3.5 py-2 rounded-xl bg-rose-600 hover:bg-rose-500 text-xs font-semibold text-white cursor-pointer"
                >
                  <Lock className="w-3.5 h-3.5" />
                  <span>{t('ចាក់សោ (Lock)', 'Lock User')}</span>
                </button>
              )
            )}
            <button
              type="button"
              onClick={onClose}
              className="p-2 rounded-xl text-slate-400 hover:text-white hover:bg-white/5 cursor-pointer"
            >
              <X className="w-5 h-5" />
            </button>
          </div>
        </div>

        {/* Tab Bar */}
        <div className="px-6 pt-3 border-b border-white/10 flex gap-4 overflow-x-auto bg-[#0E1628]/50">
          {(
            [
              { id: 'overview', km: 'ទិដ្ឋភាព & គណនី', en: 'Overview & Accounts', icon: Landmark },
              { id: 'devices', km: 'ឧបករណ៍ & Login', en: 'Devices & Logins', icon: Smartphone },
              { id: 'transfers', km: 'ការផ្ទេរប្រាក់', en: 'Transfers', icon: ArrowLeftRight },
              { id: 'audit', km: 'ប្រវត្តិ Audit', en: 'Audit Trail', icon: Activity },
            ] as const
          ).map((item) => {
            const Icon = item.icon;
            const active = tab === item.id;
            return (
              <button
                key={item.id}
                type="button"
                onClick={() => setTab(item.id)}
                className={`pb-3 inline-flex items-center gap-2 text-xs font-semibold border-b-2 transition-colors whitespace-nowrap cursor-pointer ${
                  active
                    ? 'border-sky-400 text-sky-300'
                    : 'border-transparent text-slate-400 hover:text-slate-200'
                }`}
              >
                <Icon className="w-3.5 h-3.5" />
                <span>{t(item.km, item.en)}</span>
              </button>
            );
          })}
        </div>

        {/* Body */}
        <div className="flex-1 overflow-y-auto p-6 space-y-5">
          {loading ? (
            <div className="py-16 flex flex-col items-center justify-center gap-3">
              <div className="w-8 h-8 rounded-full border-2 border-sky-500 border-t-transparent animate-spin" />
              <span className="text-xs text-slate-400">{t('កំពុងទាញទិន្នន័យ...', 'Loading profile...')}</span>
            </div>
          ) : error ? (
            <div className="p-4 rounded-xl bg-rose-500/10 border border-rose-500/30 text-xs text-rose-200">
              {error}
            </div>
          ) : detail ? (
            <>
              {tab === 'overview' && (
                <div className="space-y-5">
                  {/* Lock Banner if locked */}
                  {isLocked && (
                    <div className="p-4 rounded-xl bg-rose-500/10 border border-rose-500/30 space-y-1">
                      <div className="text-xs font-bold text-rose-300 uppercase">
                        {t('គណនីកំពុងជាប់សោ', 'Account Locked')}: {detail.security.account_status}
                      </div>
                      <div className="text-sm text-rose-100">
                        {detail.security.frozen_reason ?? '-'}
                      </div>
                      <div className="text-[11px] text-rose-300/80">
                        {formatDateTime(detail.security.frozen_at)}
                      </div>
                    </div>
                  )}

                  {/* Profile & Security Posture Cards */}
                  <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                    <div className="p-4 rounded-2xl bg-[#0E1628] border border-white/10 space-y-2.5 text-xs">
                      <div className="font-bold text-slate-200 flex items-center gap-2">
                        <ShieldCheck className="w-4 h-4 text-sky-400" />
                        <span>{t('ព័ត៌មានសុវត្ថិភាព', 'Security Posture')}</span>
                      </div>
                      <div className="flex justify-between">
                        <span className="text-slate-400">Account Status</span>
                        <span className={isLocked ? 'text-rose-300 font-semibold' : 'text-emerald-300 font-semibold'}>
                          {detail.security.account_status}
                        </span>
                      </div>
                      <div className="flex justify-between">
                        <span className="text-slate-400">Risk Score</span>
                        <span className="text-white font-semibold">{detail.security.risk_score} / 100</span>
                      </div>
                      <div className="flex justify-between">
                        <span className="text-slate-400">PIN / 2FA / Biometric</span>
                        <span className="text-slate-200">
                          {detail.security.pin_set ? 'PIN ✓' : 'No PIN'} •{' '}
                          {detail.security.mfa_enabled ? '2FA ✓' : 'No 2FA'}
                        </span>
                      </div>
                      <div className="flex justify-between">
                        <span className="text-slate-400">Wrong PIN Attempts</span>
                        <span className="text-slate-200">{detail.security.pin_attempts} / 5</span>
                      </div>
                    </div>

                    <div className="p-4 rounded-2xl bg-[#0E1628] border border-white/10 space-y-2.5 text-xs">
                      <div className="font-bold text-slate-200">
                        {t('ព័ត៌មានទូទៅ & KYC', 'Identity & KYC')}
                      </div>
                      <div className="flex justify-between">
                        <span className="text-slate-400">Phone</span>
                        <span className="text-white">{detail.profile.phone ?? '-'}</span>
                      </div>
                      <div className="flex justify-between">
                        <span className="text-slate-400">Customer ID</span>
                        <span className="text-white font-mono">{detail.profile.customer_id ?? '-'}</span>
                      </div>
                      <div className="flex justify-between">
                        <span className="text-slate-400">KYC Tier</span>
                        <span className="text-sky-300 font-semibold">
                          Level {detail.kyc.level} ({detail.kyc.status})
                        </span>
                      </div>
                      <div className="flex justify-between">
                        <span className="text-slate-400">Last Sign In</span>
                        <span className="text-slate-200">{formatDateTime(detail.profile.last_sign_in_at)}</span>
                      </div>
                    </div>
                  </div>

                  {/* Bank Accounts List */}
                  <div className="space-y-3">
                    <h3 className="text-xs font-bold uppercase tracking-wider text-slate-400">
                      {t('គណនីធនាគាររបស់អ្នកប្រើប្រាស់', 'Bank Accounts')} ({detail.accounts.length})
                    </h3>
                    {detail.accounts.length === 0 ? (
                      <div className="p-4 rounded-xl bg-[#0E1628] border border-white/10 text-xs text-slate-400">
                        {t('មិនទាន់មានគណនីធនាគារទេ', 'No accounts found')}
                      </div>
                    ) : (
                      <div className="space-y-2.5">
                        {detail.accounts.map((acc) => (
                          <div
                            key={acc.id}
                            className="p-4 rounded-xl bg-[#0E1628] border border-white/10 flex items-center justify-between gap-3"
                          >
                            <div>
                              <div className="text-sm font-bold text-white flex items-center gap-2">
                                <span>{acc.account_no}</span>
                                <span className="px-1.5 py-0.5 rounded text-[10px] bg-white/10 text-slate-300 uppercase">
                                  {acc.currency} • {acc.type}
                                </span>
                                {acc.is_primary && (
                                  <span className="px-1.5 py-0.5 rounded text-[10px] bg-sky-500/20 text-sky-300">
                                    Primary
                                  </span>
                                )}
                              </div>
                              <div className="text-xs text-slate-400 mt-0.5">
                                {acc.nickname || '-'} • Status:{' '}
                                <span
                                  className={
                                    acc.status === 'active' ? 'text-emerald-300' : 'text-rose-300'
                                  }
                                >
                                  {acc.status}
                                </span>
                              </div>
                            </div>
                            <div className="text-right font-bold text-white text-sm">
                              {formatMoney(acc.balance, acc.currency)}
                            </div>
                          </div>
                        ))}
                      </div>
                    )}
                  </div>
                </div>
              )}

              {tab === 'devices' && (
                <div className="space-y-5">
                  <div className="space-y-2.5">
                    <h3 className="text-xs font-bold uppercase tracking-wider text-slate-400">
                      {t('ឧបករណ៍', 'Registered Devices')} ({detail.devices.length})
                    </h3>
                    {detail.devices.length === 0 ? (
                      <div className="p-4 rounded-xl bg-[#0E1628] border border-white/10 text-xs text-slate-500">
                        {t('មិនទាន់មានឧបករណ៍ចុះបញ្ជីទេ', 'No registered devices recorded')}
                      </div>
                    ) : (
                      detail.devices.map((d) => {
                        const displayName =
                          d.device_name ||
                          d.name ||
                          d.model ||
                          d.platform ||
                          'Mobile Device';
                        const isActive = d.is_active ?? d.is_current_active ?? false;
                        const lastSeen = d.last_active_at || d.last_seen_at;
                        const metaParts = [
                          d.model && d.model !== displayName ? d.model : null,
                          d.os_version || d.platform?.toUpperCase(),
                          d.app_version ? `v${d.app_version}` : null,
                          d.last_location,
                        ].filter(Boolean);

                        return (
                          <div
                            key={d.id}
                            className="p-3.5 rounded-xl bg-[#0E1628] border border-white/10 flex items-center justify-between gap-3 text-xs"
                          >
                            <div className="min-w-0">
                              <div className="font-semibold text-white truncate">
                                {displayName}
                              </div>
                              {metaParts.length > 0 && (
                                <div className="text-sky-300/90 mt-0.5 truncate">
                                  {metaParts.join(' • ')}
                                </div>
                              )}
                              <div className="text-slate-400 mt-0.5">
                                Last active: {formatDateTime(lastSeen)}
                              </div>
                            </div>
                            <div className="flex flex-col items-end gap-1 shrink-0">
                              <span
                                className={`px-2 py-0.5 rounded-md font-semibold ${
                                  d.status === 'blocked'
                                    ? 'bg-rose-500/15 text-rose-300'
                                    : isActive
                                      ? 'bg-emerald-500/15 text-emerald-300'
                                      : 'bg-slate-700/60 text-slate-300'
                                }`}
                              >
                                {d.status === 'blocked'
                                  ? 'Blocked'
                                  : isActive
                                    ? 'Active'
                                    : 'Inactive'}
                              </span>
                              {d.status && d.status !== 'blocked' && (
                                <span className="text-[10px] uppercase text-slate-400">
                                  {d.status}
                                </span>
                              )}
                            </div>
                          </div>
                        );
                      })
                    )}
                  </div>

                  <div className="space-y-2.5">
                    <h3 className="text-xs font-bold uppercase tracking-wider text-slate-400">
                      {t('ប្រវត្តិ Login ចុងក្រោយ', 'Recent Login Events')}
                    </h3>
                    {detail.login_events.length === 0 ? (
                      <div className="p-4 rounded-xl bg-[#0E1628] border border-white/10 text-xs text-slate-500">
                        {t('មិនទាន់មានកំណត់ត្រា Login ទេ', 'No login events recorded')}
                      </div>
                    ) : (
                      detail.login_events.map((ev) => (
                        <div
                          key={ev.id}
                          className="p-3 rounded-xl bg-[#0E1628] border border-white/10 flex justify-between gap-3 text-xs"
                        >
                          <div className="min-w-0">
                            <div className="font-semibold text-white truncate">
                              {ev.device_name || ev.event_type || 'login'}
                            </div>
                            <div className="text-slate-400 mt-0.5 truncate">
                              {ev.event_type ?? 'login'} •{' '}
                              {ev.coarse_location || ev.ip_address || '-'}
                            </div>
                          </div>
                          <div className="text-slate-400 shrink-0">
                            {formatDateTime(ev.created_at)}
                          </div>
                        </div>
                      ))
                    )}
                  </div>
                </div>
              )}

              {tab === 'transfers' && (
                <div className="space-y-2.5">
                  <h3 className="text-xs font-bold uppercase tracking-wider text-slate-400">
                    {t('ប្រវត្តិផ្ទេរប្រាក់ចុងក្រោយ', 'Recent Transfers')}
                  </h3>
                  {detail.recent_transfers.length === 0 ? (
                    <div className="p-6 rounded-xl bg-[#0E1628] border border-white/10 text-center text-xs text-slate-500">
                      {t('មិនទាន់មានការផ្ទេរប្រាក់ទេ', 'No transfers yet')}
                    </div>
                  ) : (
                    detail.recent_transfers.map((tx) => (
                      <div
                        key={tx.id}
                        className="p-3.5 rounded-xl bg-[#0E1628] border border-white/10 flex items-center justify-between gap-3 text-xs"
                      >
                        <div className="min-w-0">
                          <div className="font-semibold text-white truncate">
                            &rarr; {tx.recipient_name} ({tx.to_account})
                          </div>
                          <div className="text-slate-400 mt-0.5">
                            {tx.transfer_type.toUpperCase()} • {formatDateTime(tx.created_at)}
                          </div>
                        </div>
                        <div className="text-right shrink-0">
                          <div className="font-bold text-emerald-300">
                            {formatAmountFromMinor(tx.amount_minor, tx.currency)}
                          </div>
                          <div className="text-[11px] text-slate-400">{tx.status}</div>
                        </div>
                      </div>
                    ))
                  )}
                </div>
              )}

              {tab === 'audit' && (
                <div className="space-y-2.5">
                  <h3 className="text-xs font-bold uppercase tracking-wider text-slate-400">
                    {t('កំណត់ត្រាសកម្មភាព (Audit Logs)', 'User Audit Trail')}
                  </h3>
                  {detail.audit_logs.length === 0 ? (
                    <div className="p-6 rounded-xl bg-[#0E1628] border border-white/10 text-center text-xs text-slate-500">
                      {t('មិនទាន់មានកំណត់ត្រា Audit ទេ', 'No audit logs')}
                    </div>
                  ) : (
                    detail.audit_logs.map((log) => (
                      <div
                        key={log.id}
                        className="p-3.5 rounded-xl bg-[#0E1628] border border-white/10 space-y-1.5 text-xs"
                      >
                        <div className="flex justify-between">
                          <span className="font-bold text-sky-300">{log.action}</span>
                          <span className="text-slate-400">{formatDateTime(log.created_at)}</span>
                        </div>
                        <pre className="text-[11px] text-slate-300 bg-[#070B14] p-2 rounded-lg overflow-x-auto">
                          {JSON.stringify(log.details, null, 2)}
                        </pre>
                      </div>
                    ))
                  )}
                </div>
              )}
            </>
          ) : null}
        </div>
      </div>
    </div>
  );
}

