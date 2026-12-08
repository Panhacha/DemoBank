import { useCallback, useEffect, useState } from 'react';
import {
  AlertTriangle,
  ArrowLeftRight,
  CheckCircle2,
  Flag,
  Lock,
  RefreshCw,
  RotateCcw,
  Search,
  ShieldAlert,
  X,
} from 'lucide-react';
import { formatAmountFromMinor, formatDateTime, getErrorMessage } from '../lib/formatters';
import { useI18n } from '../lib/i18n';
import { supabase } from '../lib/supabase';
import type { AdminFraudAlertRow, AdminTransferRow } from '../types/transfers';

type PageTab = 'transfers' | 'fraud';

export function TransfersPage() {
  const { t } = useI18n();
  const [activeTab, setActiveTab] = useState<PageTab>('transfers');

  // Transfers state
  const [transfers, setTransfers] = useState<AdminTransferRow[]>([]);
  const [totalTransfers, setTotalTransfers] = useState(0);
  const [searchInput, setSearchInput] = useState('');
  const [appliedSearch, setAppliedSearch] = useState('');
  const [currencyFilter, setCurrencyFilter] = useState<'all' | 'USD' | 'KHR'>('all');
  const [statusFilter, setStatusFilter] = useState<'all' | 'success' | 'pending' | 'failed'>('all');
  const [flaggedOnly, setFlaggedOnly] = useState(false);

  // Fraud Alerts state
  const [alerts, setAlerts] = useState<AdminFraudAlertRow[]>([]);
  const [alertStatusFilter, setAlertStatusFilter] = useState<'active' | 'all' | 'resolved_locked' | 'dismissed'>('active');

  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [actionMsg, setActionMsg] = useState<string | null>(null);

  // Modal for Flag / Reverse
  const [txModal, setTxModal] = useState<{
    mode: 'flag' | 'reverse';
    tx: AdminTransferRow;
  } | null>(null);
  const [modalReason, setModalReason] = useState('');
  const [modalBusy, setModalBusy] = useState(false);

  const loadData = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const [txRes, alertRes] = await Promise.all([
        supabase.rpc('admin_list_transfers', {
          p_search: appliedSearch || null,
          p_currency: currencyFilter,
          p_status: statusFilter,
          p_flagged_only: flaggedOnly,
          p_limit: 50,
          p_offset: 0,
        }),
        supabase.rpc('admin_list_fraud_alerts', {
          p_status: alertStatusFilter,
          p_limit: 50,
        }),
      ]);

      if (txRes.error) throw txRes.error;
      if (alertRes.error) throw alertRes.error;

      const parsedTx = txRes.data as { total: number; transfers: AdminTransferRow[] };
      setTotalTransfers(parsedTx.total ?? 0);
      setTransfers(parsedTx.transfers ?? []);
      setAlerts((alertRes.data as AdminFraudAlertRow[]) ?? []);
    } catch (e) {
      setError(getErrorMessage(e, 'Failed to load transfers'));
    } finally {
      setLoading(false);
    }
  }, [appliedSearch, currencyFilter, statusFilter, flaggedOnly, alertStatusFilter]);

  useEffect(() => {
    loadData();
  }, [loadData]);

  const handleResolveAlert = async (
    alertId: string,
    action: 'investigate' | 'dismiss' | 'lock_user',
    note?: string
  ) => {
    setError(null);
    setActionMsg(null);
    try {
      const { error: rpcErr } = await supabase.rpc('admin_resolve_fraud_alert', {
        p_alert_id: alertId,
        p_action: action,
        p_note: note || null,
      });
      if (rpcErr) throw rpcErr;
      setActionMsg(
        action === 'lock_user'
          ? t('បាន Lock គណនីសង្ស័យដោយជោគជ័យ', 'Suspicious user locked successfully')
          : t('បានធ្វើបច្ចុប្បន្នភាព Fraud Alert រួចរាល់', 'Fraud alert updated')
      );
      await loadData();
    } catch (e) {
      setError(getErrorMessage(e, 'Failed to resolve alert'));
    }
  };

  const handleTxModalSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!txModal) return;
    setModalBusy(true);
    setError(null);
    try {
      if (txModal.mode === 'flag') {
        const { error: rpcErr } = await supabase.rpc('admin_flag_transfer', {
          p_transfer_id: txModal.tx.id,
          p_severity: 'high',
          p_reason: modalReason.trim() || 'Flagged by Admin',
        });
        if (rpcErr) throw rpcErr;
        setActionMsg(t('បាន Flag ប្រតិបត្តិការសម្រាប់ត្រួតពិនិត្យ', 'Transfer flagged for review'));
      } else {
        const { error: rpcErr } = await supabase.rpc('admin_reverse_demo_transfer', {
          p_transfer_id: txModal.tx.id,
          p_reason: modalReason.trim() || 'Reversed by Admin (Demo)',
        });
        if (rpcErr) throw rpcErr;
        setActionMsg(t('បានត្រឡប់ប្រតិបត្តិការ (Demo Reversal) រួចរាល់', 'Demo transfer reversed cleanly'));
      }
      setTxModal(null);
      setModalReason('');
      await loadData();
    } catch (err) {
      setError(getErrorMessage(err, 'Operation failed'));
    } finally {
      setModalBusy(false);
    }
  };

  const openAlertsCount = alerts.filter(
    (a) => a.status === 'open' || a.status === 'investigating'
  ).length;

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4">
        <div>
          <h1 className="text-2xl font-bold text-white tracking-tight">
            {t('តាមដានការផ្ទេរប្រាក់ & Fraud Monitoring', 'Transfers & Fraud Monitoring')}
          </h1>
          <p className="text-sm text-slate-400 mt-1">
            {t(
              'ពិនិត្យប្រតិបត្តិការផ្ទេរប្រាក់ទាំងអស់ ចាប់សញ្ញាហានិភ័យ និងចាត់វិធានការភ្លាមៗ',
              'Monitor all transfers, investigate automated fraud triggers & resolve alerts'
            )}
          </p>
        </div>

        <button
          type="button"
          onClick={() => loadData()}
          disabled={loading}
          className="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl bg-[#0E1628] hover:bg-white/10 border border-white/10 text-sm font-semibold text-slate-200 cursor-pointer self-start sm:self-auto"
        >
          <RefreshCw className={`w-4 h-4 ${loading ? 'animate-spin text-sky-400' : ''}`} />
          <span>{t('ផ្ទុកឡើងវិញ', 'Refresh')}</span>
        </button>
      </div>

      {/* Feedback Banners */}
      {error && (
        <div className="p-4 rounded-2xl bg-rose-500/10 border border-rose-500/30 text-rose-200 text-sm flex items-start gap-3">
          <AlertTriangle className="w-5 h-5 text-rose-400 shrink-0 mt-0.5" />
          <div>
            <div className="font-semibold">{t('មានបញ្ហាប្រតិបត្តិការ', 'Error')}</div>
            <div className="text-xs font-mono text-rose-300/80 mt-0.5">{error}</div>
            {error.includes('admin_list_transfers') && (
              <div className="text-xs text-slate-300 mt-1">
                {t(
                  'សូម Run ឯកសារ 00035_web_admin_transfers_and_fraud.sql ក្នុង Supabase SQL Editor ជាមុនសិន។',
                  'Please run supabase/migrations/00035_web_admin_transfers_and_fraud.sql in Supabase SQL Editor first.'
                )}
              </div>
            )}
          </div>
        </div>
      )}

      {actionMsg && (
        <div className="p-3.5 rounded-2xl bg-emerald-500/10 border border-emerald-500/30 text-emerald-200 text-xs flex items-center justify-between">
          <div className="flex items-center gap-2">
            <CheckCircle2 className="w-4 h-4 text-emerald-400" />
            <span>{actionMsg}</span>
          </div>
          <button type="button" onClick={() => setActionMsg(null)} className="text-emerald-300 hover:text-white cursor-pointer">
            <X className="w-4 h-4" />
          </button>
        </div>
      )}

      {/* Tabs */}
      <div className="flex items-center gap-2 border-b border-white/10 pb-3">
        <button
          type="button"
          onClick={() => setActiveTab('transfers')}
          className={`inline-flex items-center gap-2 px-4 py-2 rounded-xl text-xs font-semibold cursor-pointer ${
            activeTab === 'transfers'
              ? 'bg-sky-500 text-white'
              : 'bg-[#0E1628] text-slate-300 border border-white/10 hover:bg-white/5'
          }`}
        >
          <ArrowLeftRight className="w-4 h-4" />
          <span>{t('បញ្ជីផ្ទេរប្រាក់', 'Transfers Explorer')} ({totalTransfers})</span>
        </button>

        <button
          type="button"
          onClick={() => setActiveTab('fraud')}
          className={`inline-flex items-center gap-2 px-4 py-2 rounded-xl text-xs font-semibold cursor-pointer ${
            activeTab === 'fraud'
              ? 'bg-rose-600 text-white'
              : 'bg-[#0E1628] text-slate-300 border border-white/10 hover:bg-white/5'
          }`}
        >
          <ShieldAlert className="w-4 h-4" />
          <span>{t('សញ្ញាហានិភ័យ (Fraud Alerts)', 'Fraud Alerts')}</span>
          {openAlertsCount > 0 && (
            <span className="px-1.5 py-0.5 rounded-md bg-black/30 text-[10px] font-bold">
              {openAlertsCount}
            </span>
          )}
        </button>
      </div>

      {/* Tab 1: Transfers Explorer */}
      {activeTab === 'transfers' && (
        <div className="space-y-4">
          {/* Filters */}
          <div className="flex flex-col xl:flex-row gap-3 items-stretch xl:items-center justify-between">
            <form
              onSubmit={(e) => {
                e.preventDefault();
                setAppliedSearch(searchInput.trim());
              }}
              className="flex gap-2 flex-1 max-w-xl"
            >
              <div className="relative flex-1">
                <Search className="w-4 h-4 text-slate-500 absolute left-3.5 top-1/2 -translate-y-1/2" />
                <input
                  type="text"
                  value={searchInput}
                  onChange={(e) => setSearchInput(e.target.value)}
                  placeholder={t(
                    'ស្វែងរកតាម អ្នកផ្ញើ, អ្នកទទួល, លេខគណនី ឬកំណត់ចំណាំ...',
                    'Search sender, recipient, account number, or note...'
                  )}
                  className="w-full pl-10 pr-4 py-2.5 rounded-xl bg-[#0E1628] border border-white/10 text-sm text-white placeholder:text-slate-500 focus:outline-none focus:border-sky-500"
                />
              </div>
              <button
                type="submit"
                className="px-4 py-2.5 rounded-xl bg-sky-500 hover:bg-sky-400 text-xs font-semibold text-white cursor-pointer"
              >
                {t('ស្វែងរក', 'Search')}
              </button>
            </form>

            <div className="flex flex-wrap items-center gap-2 text-xs">
              <div className="flex bg-[#0E1628] border border-white/10 rounded-xl p-1">
                {(['all', 'USD', 'KHR'] as const).map((c) => (
                  <button
                    key={c}
                    type="button"
                    onClick={() => setCurrencyFilter(c)}
                    className={`px-2.5 py-1 rounded-lg font-semibold cursor-pointer ${
                      currencyFilter === c ? 'bg-sky-500 text-white' : 'text-slate-400 hover:text-white'
                    }`}
                  >
                    {c === 'all' ? t('គ្រប់រូបិយប័ណ្ណ', 'All CCY') : c}
                  </button>
                ))}
              </div>

              <div className="flex bg-[#0E1628] border border-white/10 rounded-xl p-1">
                {(['all', 'success', 'pending', 'failed'] as const).map((s) => (
                  <button
                    key={s}
                    type="button"
                    onClick={() => setStatusFilter(s)}
                    className={`px-2.5 py-1 rounded-lg font-semibold capitalize cursor-pointer ${
                      statusFilter === s ? 'bg-white/15 text-white' : 'text-slate-400 hover:text-white'
                    }`}
                  >
                    {s}
                  </button>
                ))}
              </div>

              <button
                type="button"
                onClick={() => setFlaggedOnly((v) => !v)}
                className={`px-3 py-2 rounded-xl border font-semibold cursor-pointer inline-flex items-center gap-1.5 ${
                  flaggedOnly
                    ? 'bg-rose-500/20 border-rose-500/40 text-rose-300'
                    : 'bg-[#0E1628] border-white/10 text-slate-400 hover:text-white'
                }`}
              >
                <Flag className="w-3.5 h-3.5" />
                <span>{t('មាន Flag', 'Flagged Only')}</span>
              </button>
            </div>
          </div>

          {/* Table */}
          <div className="bg-[#0E1628] border border-white/10 rounded-2xl overflow-hidden">
            <div className="overflow-x-auto">
              <table className="w-full text-left border-collapse">
                <thead>
                  <tr className="border-b border-white/10 text-[11px] font-semibold uppercase tracking-wider text-slate-400 bg-[#0B1220]">
                    <th className="py-3.5 px-5">{t('អ្នកផ្ញើ -> អ្នកទទួល', 'Sender -> Recipient')}</th>
                    <th className="py-3.5 px-4">{t('ប្រភេទ & ពេលវេលា', 'Type & Time')}</th>
                    <th className="py-3.5 px-4">{t('ទឹកប្រាក់', 'Amount')}</th>
                    <th className="py-3.5 px-4">{t('ស្ថានភាព', 'Status')}</th>
                    <th className="py-3.5 px-5 text-right">{t('សកម្មភាព', 'Actions')}</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-white/5 text-sm">
                  {loading && transfers.length === 0 ? (
                    <tr>
                      <td colSpan={5} className="py-12 text-center text-slate-400">
                        {t('កំពុងទាញទិន្នន័យផ្ទេរប្រាក់...', 'Loading transfers...')}
                      </td>
                    </tr>
                  ) : transfers.length === 0 ? (
                    <tr>
                      <td colSpan={5} className="py-12 text-center text-slate-500">
                        {t('មិនមានប្រតិបត្តិការផ្ទេរប្រាក់ទេ', 'No transfers found')}
                      </td>
                    </tr>
                  ) : (
                    transfers.map((tx) => (
                      <tr key={tx.id} className="hover:bg-white/[0.02]">
                        <td className="py-3.5 px-5">
                          <div className="font-semibold text-white">
                            {tx.sender_name} &rarr; {tx.recipient_name}
                          </div>
                          <div className="text-xs text-slate-400 font-mono mt-0.5">
                            {tx.from_account_no} &rarr; {tx.to_account_no}
                          </div>
                          {tx.note && (
                            <div className="text-[11px] text-slate-400 mt-0.5 truncate max-w-xs">
                              {tx.note}
                            </div>
                          )}
                        </td>
                        <td className="py-3.5 px-4 text-xs">
                          <span className="px-2 py-0.5 rounded bg-white/5 text-slate-300 uppercase text-[10px] font-semibold">
                            {tx.transfer_type}
                          </span>
                          <div className="text-slate-400 mt-1">{formatDateTime(tx.created_at)}</div>
                        </td>
                        <td className="py-3.5 px-4 font-bold text-emerald-300 text-sm">
                          {formatAmountFromMinor(tx.amount_minor, tx.currency)}
                        </td>
                        <td className="py-3.5 px-4">
                          <div className="flex flex-col items-start gap-1">
                            <span
                              className={`px-2 py-0.5 rounded-md text-xs font-semibold capitalize ${
                                tx.status === 'success'
                                  ? 'bg-emerald-500/15 text-emerald-300'
                                  : tx.status === 'failed'
                                  ? 'bg-rose-500/15 text-rose-300'
                                  : 'bg-sky-500/15 text-sky-300'
                              }`}
                            >
                              {tx.status}
                            </span>
                            {tx.has_open_flag && (
                              <span className="px-2 py-0.5 rounded text-[10px] font-bold bg-rose-500/20 text-rose-300 border border-rose-500/30">
                                FLAGGED
                              </span>
                            )}
                            {tx.is_reversed && (
                              <span className="px-2 py-0.5 rounded text-[10px] font-bold bg-sky-500/20 text-sky-300">
                                REVERSED
                              </span>
                            )}
                          </div>
                        </td>
                        <td className="py-3.5 px-5 text-right">
                          <div className="inline-flex items-center gap-2">
                            <button
                              type="button"
                              onClick={() => {
                                setModalReason('Suspicious transfer flagged by Admin');
                                setTxModal({ mode: 'flag', tx });
                              }}
                              className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-lg bg-rose-500/15 hover:bg-rose-500/25 border border-rose-500/30 text-xs font-semibold text-rose-300 cursor-pointer"
                            >
                              <Flag className="w-3 h-3" />
                              <span>Flag</span>
                            </button>

                            {tx.transfer_type === 'internal' &&
                              tx.status === 'success' &&
                              !tx.is_reversed && (
                                <button
                                  type="button"
                                  onClick={() => {
                                    setModalReason('Demo reversal approved by Admin');
                                    setTxModal({ mode: 'reverse', tx });
                                  }}
                                  className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-lg bg-sky-500/15 hover:bg-sky-500/25 border border-sky-500/30 text-xs font-semibold text-sky-300 cursor-pointer"
                                >
                                  <RotateCcw className="w-3 h-3" />
                                  <span>Reverse</span>
                                </button>
                              )}
                          </div>
                        </td>
                      </tr>
                    ))
                  )}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      )}

      {/* Tab 2: Fraud Alerts Queue */}
      {activeTab === 'fraud' && (
        <div className="space-y-4">
          <div className="flex flex-wrap gap-1.5 bg-[#0E1628] border border-white/10 rounded-xl p-1 text-xs w-fit">
            {(
              [
                { id: 'active', km: 'កំពុងបើក / ស៊ើបអង្កេត', en: 'Open / Investigating' },
                { id: 'resolved_locked', km: 'បាន Lock User', en: 'Locked User' },
                { id: 'dismissed', km: 'បានបិទ (Dismissed)', en: 'Dismissed' },
                { id: 'all', km: 'ទាំងអស់', en: 'All' },
              ] as const
            ).map((f) => (
              <button
                key={f.id}
                type="button"
                onClick={() => setAlertStatusFilter(f.id)}
                className={`px-3 py-1.5 rounded-lg font-semibold cursor-pointer ${
                  alertStatusFilter === f.id ? 'bg-sky-500 text-white' : 'text-slate-400 hover:text-white'
                }`}
              >
                {t(f.km, f.en)}
              </button>
            ))}
          </div>

          {alerts.length === 0 ? (
            <div className="p-12 rounded-2xl bg-[#0E1628] border border-white/10 text-center text-sm text-slate-400">
              {t('គ្មាន Fraud Alert ក្នុងប្រភេទនេះទេ', 'No fraud alerts in this filter')}
            </div>
          ) : (
            <div className="space-y-3">
              {alerts.map((al) => {
                const isCriticalOrHigh = al.severity === 'critical' || al.severity === 'high';
                const isOpen = al.status === 'open' || al.status === 'investigating';
                return (
                  <div
                    key={al.id}
                    className="p-5 rounded-2xl bg-[#0E1628] border border-white/10 flex flex-col lg:flex-row lg:items-center lg:justify-between gap-4"
                  >
                    <div className="space-y-1.5">
                      <div className="flex flex-wrap items-center gap-2">
                        <span
                          className={`px-2 py-0.5 rounded text-[11px] font-bold uppercase ${
                            isCriticalOrHigh
                              ? 'bg-rose-500/20 text-rose-300 border border-rose-500/30'
                              : 'bg-sky-500/20 text-sky-300 border border-sky-500/30'
                          }`}
                        >
                          {al.severity}
                        </span>
                        <span className="px-2 py-0.5 rounded bg-white/5 text-slate-300 font-mono text-[11px]">
                          {al.rule_code}
                        </span>
                        <span className="text-xs text-slate-400">{formatDateTime(al.created_at)}</span>
                      </div>

                      <div className="text-base font-bold text-white">{al.title}</div>
                      <div className="text-xs text-slate-300">{al.description}</div>

                      <div className="text-xs text-slate-400 pt-1">
                        User: <strong className="text-slate-200">{al.user_name}</strong>{' '}
                        {al.user_email ? `(${al.user_email})` : ''} • Status:{' '}
                        <span className="text-sky-300">{al.account_status}</span> • Risk:{' '}
                        <span className="text-rose-300 font-semibold">{al.risk_score}/100</span>
                      </div>
                    </div>

                    {isOpen ? (
                      <div className="flex flex-wrap items-center gap-2 shrink-0">
                        {al.status === 'open' && (
                          <button
                            type="button"
                            onClick={() => handleResolveAlert(al.id, 'investigate', 'Under admin review')}
                            className="px-3 py-2 rounded-xl bg-sky-500/15 hover:bg-sky-500/25 border border-sky-500/30 text-xs font-semibold text-sky-300 cursor-pointer"
                          >
                            {t('ស៊ើបអង្កេត', 'Investigate')}
                          </button>
                        )}
                        <button
                          type="button"
                          onClick={() => handleResolveAlert(al.id, 'dismiss', 'False positive / verified')}
                          className="px-3 py-2 rounded-xl bg-white/5 hover:bg-white/10 border border-white/10 text-xs font-semibold text-slate-300 cursor-pointer"
                        >
                          {t('បិទ Alert', 'Dismiss')}
                        </button>
                        <button
                          type="button"
                          onClick={() => handleResolveAlert(al.id, 'lock_user', al.title)}
                          className="inline-flex items-center gap-1.5 px-3.5 py-2 rounded-xl bg-rose-600 hover:bg-rose-500 text-xs font-semibold text-white cursor-pointer"
                        >
                          <Lock className="w-3.5 h-3.5" />
                          <span>{t('Lock User ភ្លាម', 'Lock User')}</span>
                        </button>
                      </div>
                    ) : (
                      <div className="text-xs text-slate-400 shrink-0 text-right">
                        <div className="font-semibold uppercase text-slate-300">{al.status}</div>
                        <div>{al.resolution_note || '-'}</div>
                      </div>
                    )}
                  </div>
                );
              })}
            </div>
          )}
        </div>
      )}

      {/* Modal for Flag or Reverse */}
      {txModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/70 backdrop-blur-xs">
          <div className="w-full max-w-md bg-[#0E1628] border border-white/15 rounded-2xl p-6 space-y-4">
            <div className="flex items-center justify-between">
              <h3 className="text-base font-bold text-white">
                {txModal.mode === 'flag'
                  ? t('Flag ប្រតិបត្តិការសង្ស័យ', 'Flag Suspicious Transfer')
                  : t('ត្រឡប់ប្រតិបត្តិការ (Demo Reversal)', 'Reverse Demo Transfer')}
              </h3>
              <button
                type="button"
                onClick={() => setTxModal(null)}
                className="text-slate-400 hover:text-white cursor-pointer"
              >
                <X className="w-5 h-5" />
              </button>
            </div>

            <div className="p-3 rounded-xl bg-[#070B14] border border-white/10 text-xs space-y-1">
              <div className="text-white font-semibold">
                {txModal.tx.sender_name} &rarr; {txModal.tx.recipient_name}
              </div>
              <div className="text-emerald-300 font-bold">
                {formatAmountFromMinor(txModal.tx.amount_minor, txModal.tx.currency)}
              </div>
            </div>

            <form onSubmit={handleTxModalSubmit} className="space-y-4">
              <div>
                <label className="block text-xs font-semibold text-slate-300 mb-1.5">
                  {t('មូលហេតុ', 'Reason')}
                </label>
                <textarea
                  rows={3}
                  required
                  value={modalReason}
                  onChange={(e) => setModalReason(e.target.value)}
                  className="w-full px-3 py-2 rounded-xl bg-[#070B14] border border-white/10 text-sm text-white focus:outline-none focus:border-sky-500"
                />
              </div>

              <div className="flex justify-end gap-2">
                <button
                  type="button"
                  onClick={() => setTxModal(null)}
                  className="px-4 py-2 rounded-xl bg-white/5 text-xs font-semibold text-slate-300 cursor-pointer"
                >
                  {t('បោះបង់', 'Cancel')}
                </button>
                <button
                  type="submit"
                  disabled={modalBusy}
                  className={`px-4 py-2 rounded-xl text-xs font-semibold text-white cursor-pointer ${
                    txModal.mode === 'flag'
                      ? 'bg-rose-600 hover:bg-rose-500'
                      : 'bg-sky-600 hover:bg-sky-500'
                  }`}
                >
                  {modalBusy
                    ? t('កំពុងដំណើរការ...', 'Processing...')
                    : t('បញ្ជាក់', 'Confirm')}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
}

