import React, { useCallback, useEffect, useState } from 'react';
import {
  AlertCircle,
  CheckCircle2,
  KeyRound,
  Receipt,
  RefreshCw,
  ShieldOff,
  Smartphone,
  Terminal,
} from 'lucide-react';
import { formatDateTime, formatMoney, getErrorMessage } from '../lib/formatters';
import { useI18n } from '../lib/i18n';
import { supabase } from '../lib/supabase';

interface BillPaymentItem {
  id: string;
  type: 'top_up' | 'bill_payment';
  amount: number;
  currency: string;
  note: string;
  counterparty: string;
  owner_name: string;
  owner_email: string | null;
  created_at: string;
}

interface DeviceItem {
  id: string;
  user_id: string;
  owner_name: string;
  owner_email: string | null;
  name: string;
  platform: string;
  model: string;
  status: string;
  is_current_active: boolean;
  last_location: string | null;
  last_seen_at: string;
}

interface MfaItem {
  id: string;
  user_id: string;
  owner_name: string;
  owner_email: string | null;
  type: string;
  is_active: boolean;
  verified_at: string | null;
  failed_attempts: number;
  created_at: string;
}

interface LoginEventItem {
  id: string;
  owner_name: string;
  event_type: string;
  device_name: string | null;
  ip_address: string | null;
  location: string | null;
  created_at: string;
}

export const BillsSecurityPage: React.FC = () => {
  const { t } = useI18n();
  const [tab, setTab] = useState<'bills' | 'devices' | 'mfa'>('bills');

  const [bills, setBills] = useState<BillPaymentItem[]>([]);
  const [devices, setDevices] = useState<DeviceItem[]>([]);
  const [mfaFactors, setMfaFactors] = useState<MfaItem[]>([]);
  const [loginEvents, setLoginEvents] = useState<LoginEventItem[]>([]);

  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [busyId, setBusyId] = useState<string | null>(null);

  const loadAll = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const [billsRes, secRes] = await Promise.all([
        supabase.rpc('admin_list_bill_payments', { p_limit: 60 }),
        supabase.rpc('admin_list_security_telemetry', { p_limit: 60 }),
      ]);
      if (billsRes.error) throw billsRes.error;
      if (secRes.error) throw secRes.error;

      setBills((billsRes.data ?? []) as BillPaymentItem[]);
      const sec = (secRes.data ?? {}) as {
        devices?: DeviceItem[];
        mfa_factors?: MfaItem[];
        login_events?: LoginEventItem[];
      };
      setDevices(sec.devices ?? []);
      setMfaFactors(sec.mfa_factors ?? []);
      setLoginEvents(sec.login_events ?? []);
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to load bills & security telemetry'));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void loadAll();
  }, [loadAll]);

  const handleRevokeDevice = async (device: DeviceItem, block: boolean) => {
    setBusyId(device.id);
    setError(null);
    setNotice(null);
    try {
      const { error: rpcError } = await supabase.rpc('admin_revoke_user_device', {
        p_device_row_id: device.id,
        p_block: block,
      });
      if (rpcError) throw rpcError;
      setNotice(
        t(
          `បាន${block ? 'បិទ (Block)' : 'ផ្តាច់'} ឧបករណ៍ ${device.name} របស់ ${device.owner_name} រួចរាល់`,
          `${block ? 'Blocked' : 'Revoked'} device ${device.name}`
        )
      );
      await loadAll();
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to revoke device'));
    } finally {
      setBusyId(null);
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h1 className="text-xl font-bold text-white">
            {t('បង់វិក្កយបត្រ, 2FA & ឧបករណ៍សុវត្ថិភាព', 'Bills, 2FA & Devices Telemetry')}
          </h1>
          <p className="mt-1 text-sm text-slate-400">
            {t(
              'តាមដានការបង់វិក្កយបត្រ/បញ្ចូលកាតទូរស័ព្ទ ឧបករណ៍ Login សកម្ម និង 2FA Factors',
              'Monitor bill payments, mobile top-ups, active user devices, 2FA and login events'
            )}
          </p>
        </div>

        <button
          type="button"
          onClick={() => void loadAll()}
          disabled={loading}
          className="inline-flex items-center gap-2 rounded-xl border border-slate-700/80 bg-[#0E1628] px-4 py-2 text-xs font-medium text-slate-200 hover:border-sky-500/40 disabled:opacity-50"
        >
          <RefreshCw className={`h-4 w-4 ${loading ? 'animate-spin' : ''}`} />
          {t('ផ្ទុកឡើងវិញ', 'Refresh')}
        </button>
      </div>

      {error && (
        <div className="flex items-start gap-2.5 rounded-2xl border border-rose-500/30 bg-rose-500/10 p-4 text-sm text-rose-200">
          <AlertCircle className="mt-0.5 h-5 w-5 shrink-0 text-rose-400" />
          <p>{error}</p>
        </div>
      )}

      {notice && (
        <div className="flex items-start gap-2.5 rounded-2xl border border-emerald-500/30 bg-emerald-500/10 p-4 text-sm text-emerald-200">
          <CheckCircle2 className="mt-0.5 h-5 w-5 shrink-0 text-emerald-400" />
          <p>{notice}</p>
        </div>
      )}

      <div className="flex flex-wrap gap-2">
        {[
          { key: 'bills' as const, labelKm: `វិក្កយបត្រ & Top-Up (${bills.length})`, labelEn: `Bills & Top-Ups (${bills.length})`, icon: Receipt },
          { key: 'devices' as const, labelKm: `ឧបករណ៍ & Sessions (${devices.length})`, labelEn: `Devices & Sessions (${devices.length})`, icon: Smartphone },
          { key: 'mfa' as const, labelKm: `2FA & Login Events (${mfaFactors.length})`, labelEn: `2FA & Login Activity (${mfaFactors.length})`, icon: KeyRound },
        ].map((item) => {
          const Icon = item.icon;
          const active = tab === item.key;
          return (
            <button
              key={item.key}
              type="button"
              onClick={() => setTab(item.key)}
              className={`inline-flex items-center gap-2 rounded-xl px-4 py-2 text-xs font-semibold transition ${
                active
                  ? 'bg-sky-500 text-white'
                  : 'border border-slate-800 bg-[#0B1220] text-slate-300 hover:text-white'
              }`}
            >
              <Icon className="h-4 w-4" />
              {t(item.labelKm, item.labelEn)}
            </button>
          );
        })}
      </div>

      <div className="overflow-hidden rounded-2xl border border-slate-800/80 bg-[#0B1220]">
        {loading ? (
          <div className="p-10 text-center text-sm text-slate-400">
            {t('កំពុងទាញយកទិន្នន័យ...', 'Loading telemetry...')}
          </div>
        ) : tab === 'bills' ? (
          bills.length === 0 ? (
            <div className="p-10 text-center text-sm text-slate-400">
              {t('មិនមានប្រតិបត្តិការបង់វិក្កយបត្រ ឬបញ្ចូលកាតទូរស័ព្ទទេ', 'No bill payments or top-ups found')}
            </div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-left text-sm">
                <thead className="border-b border-slate-800/80 bg-[#0E1628] text-xs uppercase text-slate-400">
                  <tr>
                    <th className="px-5 py-3">{t('អតិថិជន', 'Customer')}</th>
                    <th className="px-5 py-3">{t('ប្រភេទ', 'Type')}</th>
                    <th className="px-5 py-3">{t('សេវា / លេខយោង', 'Biller / Reference')}</th>
                    <th className="px-5 py-3">{t('ទឹកប្រាក់', 'Amount')}</th>
                    <th className="px-5 py-3">{t('កាលបរិច្ឆេទ', 'Date')}</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-800/60">
                  {bills.map((b) => (
                    <tr key={b.id} className="hover:bg-[#0E1628]/70">
                      <td className="px-5 py-3.5">
                        <div className="font-medium text-white">{b.owner_name}</div>
                        <div className="text-xs text-slate-400">{b.owner_email ?? '-'}</div>
                      </td>
                      <td className="px-5 py-3.5">
                        <span className="rounded-full border border-sky-500/30 bg-sky-500/15 px-2.5 py-0.5 text-[11px] font-semibold uppercase text-sky-300">
                          {b.type === 'top_up' ? 'Top-Up' : 'Bill Pay'}
                        </span>
                      </td>
                      <td className="px-5 py-3.5">
                        <div className="text-slate-200">{b.counterparty}</div>
                        <div className="text-xs text-slate-400">{b.note || '-'}</div>
                      </td>
                      <td className="px-5 py-3.5 font-semibold text-white">
                        {formatMoney(Math.abs(b.amount), b.currency)}
                      </td>
                      <td className="px-5 py-3.5 text-xs text-slate-400">
                        {formatDateTime(b.created_at)}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )
        ) : tab === 'devices' ? (
          devices.length === 0 ? (
            <div className="p-10 text-center text-sm text-slate-400">
              {t('មិនមានឧបករណ៍ដែលបានភ្ជាប់ទេ', 'No registered devices found')}
            </div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-left text-sm">
                <thead className="border-b border-slate-800/80 bg-[#0E1628] text-xs uppercase text-slate-400">
                  <tr>
                    <th className="px-5 py-3">{t('អតិថិជន', 'Owner')}</th>
                    <th className="px-5 py-3">{t('ឧបករណ៍', 'Device')}</th>
                    <th className="px-5 py-3">{t('ស្ថានភាព', 'Status')}</th>
                    <th className="px-5 py-3">{t('ទីតាំង & ចុងក្រោយ', 'Location & Seen')}</th>
                    <th className="px-5 py-3 text-right">{t('សកម្មភាព', 'Control')}</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-800/60">
                  {devices.map((d) => (
                    <tr key={d.id} className="hover:bg-[#0E1628]/70">
                      <td className="px-5 py-3.5">
                        <div className="font-medium text-white">{d.owner_name}</div>
                        <div className="text-xs text-slate-400">{d.owner_email ?? '-'}</div>
                      </td>
                      <td className="px-5 py-3.5">
                        <div className="font-medium text-slate-200">{d.name}</div>
                        <div className="text-xs uppercase text-slate-400">
                          {d.platform} {d.model ? `• ${d.model}` : ''}
                        </div>
                      </td>
                      <td className="px-5 py-3.5">
                        <div className="flex items-center gap-1.5">
                          <span
                            className={`rounded-full px-2.5 py-0.5 text-[11px] font-semibold uppercase ${
                              d.status === 'blocked'
                                ? 'border border-rose-500/30 bg-rose-500/15 text-rose-300'
                                : d.status === 'trusted'
                                  ? 'border border-emerald-500/30 bg-emerald-500/15 text-emerald-300'
                                  : 'border border-slate-600/50 bg-slate-700/40 text-slate-300'
                            }`}
                          >
                            {d.status}
                          </span>
                          {d.is_current_active && (
                            <span className="rounded-full bg-sky-500/20 px-2 py-0.5 text-[10px] font-semibold text-sky-300">
                              ACTIVE
                            </span>
                          )}
                        </div>
                      </td>
                      <td className="px-5 py-3.5 text-xs text-slate-400">
                        <div>{d.last_location ?? '-'}</div>
                        <div>{formatDateTime(d.last_seen_at)}</div>
                      </td>
                      <td className="px-5 py-3.5 text-right">
                        {d.status !== 'blocked' && d.status !== 'removed' ? (
                          <div className="inline-flex gap-2">
                            <button
                              type="button"
                              disabled={busyId === d.id}
                              onClick={() => void handleRevokeDevice(d, false)}
                              className="rounded-lg border border-sky-500/40 bg-sky-500/10 px-2.5 py-1 text-xs font-medium text-sky-300 hover:bg-sky-500/20 disabled:opacity-50"
                            >
                              {t('ផ្តាច់ Session', 'Kick')}
                            </button>
                            <button
                              type="button"
                              disabled={busyId === d.id}
                              onClick={() => void handleRevokeDevice(d, true)}
                              className="inline-flex items-center gap-1 rounded-lg border border-rose-500/40 bg-rose-500/10 px-2.5 py-1 text-xs font-medium text-rose-300 hover:bg-rose-500/20 disabled:opacity-50"
                            >
                              <ShieldOff className="h-3.5 w-3.5" />
                              {t('បិទ', 'Block')}
                            </button>
                          </div>
                        ) : (
                          <span className="text-xs text-slate-500">-</span>
                        )}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )
        ) : (
          <div className="divide-y divide-slate-800/80">
            <div className="p-5">
              <h2 className="mb-3 text-sm font-semibold text-white">
                {t('2FA Factors ដែលបានបើកប្រើ', 'Enrolled 2FA Factors')}
              </h2>
              {mfaFactors.length === 0 ? (
                <p className="text-xs text-slate-400">
                  {t('មិនមាន 2FA factors ទេ', 'No enrolled 2FA factors found')}
                </p>
              ) : (
                <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
                  {mfaFactors.map((m) => (
                    <div
                      key={m.id}
                      className="rounded-xl border border-slate-800 bg-[#070B14] p-3.5 text-xs"
                    >
                      <div className="flex items-center justify-between">
                        <span className="font-semibold text-white">{m.owner_name}</span>
                        <span
                          className={`rounded-full px-2 py-0.5 text-[10px] font-semibold uppercase ${
                            m.is_active
                              ? 'bg-emerald-500/15 text-emerald-300'
                              : 'bg-slate-800 text-slate-400'
                          }`}
                        >
                          {m.type} • {m.is_active ? 'ON' : 'OFF'}
                        </span>
                      </div>
                      <p className="mt-1 text-slate-400">{m.owner_email ?? '-'}</p>
                      <p className="mt-1 text-slate-500">
                        {t('បរាជ័យ៖', 'Failed attempts:')} {m.failed_attempts}
                      </p>
                    </div>
                  ))}
                </div>
              )}
            </div>

            <div className="p-5">
              <div className="mb-3 flex items-center gap-2 text-sm font-semibold text-white">
                <Terminal className="h-4 w-4 text-sky-400" />
                <span>{t('ព្រឹត្តិការណ៍ Login ចុងក្រោយ', 'Recent Login Events')}</span>
              </div>
              {loginEvents.length === 0 ? (
                <p className="text-xs text-slate-400">
                  {t('មិនមានប្រវត្តិ Login events ទេ', 'No login events recorded')}
                </p>
              ) : (
                <div className="space-y-2">
                  {loginEvents.slice(0, 20).map((ev) => (
                    <div
                      key={ev.id}
                      className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-slate-800/80 bg-[#070B14] px-3.5 py-2.5 text-xs"
                    >
                      <div>
                        <span className="font-semibold text-white">{ev.owner_name}</span>
                        <span className="mx-2 text-sky-400">{ev.event_type}</span>
                        <span className="text-slate-400">{ev.device_name ?? '-'}</span>
                      </div>
                      <span className="text-slate-500">{formatDateTime(ev.created_at)}</span>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </div>
        )}
      </div>
    </div>
  );
};

