import { useCallback, useEffect, useState } from 'react';
import {
  AlertTriangle,
  CheckCircle2,
  Flame,
  Lock,
  RefreshCw,
  Search,
  SlidersHorizontal,
  Unlock,
  X,
} from 'lucide-react';
import { formatAmountFromMinor, formatMoney, getErrorMessage } from '../lib/formatters';
import { useI18n } from '../lib/i18n';
import { supabase } from '../lib/supabase';
import type { AdminAccountRow } from '../types/accounts';

export function AccountsPage() {
  const { t } = useI18n();
  const [accounts, setAccounts] = useState<AdminAccountRow[]>([]);
  const [total, setTotal] = useState(0);
  const [searchInput, setSearchInput] = useState('');
  const [appliedSearch, setAppliedSearch] = useState('');
  const [currencyFilter, setCurrencyFilter] = useState<'all' | 'USD' | 'KHR'>('all');
  const [statusFilter, setStatusFilter] = useState<'all' | 'active' | 'frozen' | 'closed'>('all');

  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

  // Limits modal
  const [limitsModal, setLimitsModal] = useState<AdminAccountRow | null>(null);
  const [dailyMajor, setDailyMajor] = useState('');
  const [perTxMajor, setPerTxMajor] = useState('');
  const [busy, setBusy] = useState(false);

  const loadAccounts = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const { data, error: rpcErr } = await supabase.rpc('admin_list_accounts', {
        p_search: appliedSearch || null,
        p_currency: currencyFilter,
        p_status: statusFilter,
        p_limit: 60,
        p_offset: 0,
      });
      if (rpcErr) throw rpcErr;
      const parsed = data as { total: number; accounts: AdminAccountRow[] };
      setTotal(parsed.total ?? 0);
      setAccounts(parsed.accounts ?? []);
    } catch (e) {
      setError(getErrorMessage(e, 'Failed to load accounts'));
    } finally {
      setLoading(false);
    }
  }, [appliedSearch, currencyFilter, statusFilter]);

  useEffect(() => {
    loadAccounts();
  }, [loadAccounts]);

  const handleToggleFreeze = async (acc: AdminAccountRow) => {
    const freeze = acc.status !== 'frozen';
    setError(null);
    setNotice(null);
    try {
      const { error: rpcErr } = await supabase.rpc('admin_toggle_account_freeze', {
        p_account_id: acc.id,
        p_freeze: freeze,
        p_reason: freeze ? 'Frozen by Admin from Accounts Control' : 'Unfrozen by Admin',
      });
      if (rpcErr) throw rpcErr;
      setNotice(
        freeze
          ? t(`បានបង្កកគណនី ${acc.account_no}`, `Account ${acc.account_no} frozen`)
          : t(`បានបើកដំណើរការគណនី ${acc.account_no} វិញ`, `Account ${acc.account_no} unfrozen`)
      );
      await loadAccounts();
    } catch (e) {
      setError(getErrorMessage(e, 'Failed to update account status'));
    }
  };

  const openLimitsEditor = (acc: AdminAccountRow) => {
    const isKhr = acc.currency.toUpperCase() === 'KHR';
    setDailyMajor(
      String(isKhr ? acc.daily_limit_minor : acc.daily_limit_minor / 100)
    );
    setPerTxMajor(
      String(isKhr ? acc.per_tx_limit_minor : acc.per_tx_limit_minor / 100)
    );
    setLimitsModal(acc);
  };

  const handleSaveLimits = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!limitsModal) return;
    const isKhr = limitsModal.currency.toUpperCase() === 'KHR';
    const dailyVal = Number(dailyMajor);
    const perTxVal = Number(perTxMajor);
    if (!Number.isFinite(dailyVal) || !Number.isFinite(perTxVal) || dailyVal <= 0 || perTxVal <= 0) {
      setError(t('សូមបញ្ចូលតម្លៃកំណត់ត្រឹមត្រូវ', 'Please enter valid positive limit amounts'));
      return;
    }

    setBusy(true);
    setError(null);
    setNotice(null);
    try {
      const { error: rpcErr } = await supabase.rpc('admin_update_user_limits', {
        p_user_id: limitsModal.user_id,
        p_currency: limitsModal.currency,
        p_daily_limit_minor: isKhr ? Math.round(dailyVal) : Math.round(dailyVal * 100),
        p_per_tx_limit_minor: isKhr ? Math.round(perTxVal) : Math.round(perTxVal * 100),
      });
      if (rpcErr) throw rpcErr;
      setNotice(t('បានកែប្រែកម្រិតផ្ទេរប្រាក់ដោយជោគជ័យ', 'Transfer limits updated successfully'));
      setLimitsModal(null);
      await loadAccounts();
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to update limits'));
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4">
        <div>
          <h1 className="text-2xl font-bold text-white tracking-tight">
            {t('ការគ្រប់គ្រងគណនីធនាគារ & កម្រិត Limit', 'Accounts & Transfer Limits Control')}
          </h1>
          <p className="text-sm text-slate-400 mt-1">
            {t(
              'មើលគណនី USD/KHR ទាំងអស់ បង្កកគណនីនីមួយៗ និងកំណត់កម្រិតផ្ទេរប្រាក់ប្រចាំថ្ងៃ',
              'Inspect USD/KHR accounts, freeze individual accounts, and adjust user transfer limits'
            )}
          </p>
        </div>

        <button
          type="button"
          onClick={() => loadAccounts()}
          disabled={loading}
          className="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl bg-[#0E1628] hover:bg-white/10 border border-white/10 text-sm font-semibold text-slate-200 cursor-pointer self-start sm:self-auto"
        >
          <RefreshCw className={`w-4 h-4 ${loading ? 'animate-spin text-sky-400' : ''}`} />
          <span>{t('ផ្ទុកឡើងវិញ', 'Refresh')}</span>
        </button>
      </div>

      {error && (
        <div className="p-4 rounded-2xl bg-rose-500/10 border border-rose-500/30 text-rose-200 text-sm flex items-start gap-3">
          <AlertTriangle className="w-5 h-5 text-rose-400 shrink-0 mt-0.5" />
          <div>
            <div className="font-semibold">{t('មានបញ្ហា', 'Error')}</div>
            <div className="text-xs font-mono text-rose-300/80 mt-0.5">{error}</div>
            {error.includes('admin_list_accounts') && (
              <div className="text-xs text-slate-300 mt-1">
                {t(
                  'សូម Run ឯកសារ 00036_web_admin_kyc_and_accounts.sql ក្នុង Supabase SQL Editor ជាមុនសិន។',
                  'Please run supabase/migrations/00036_web_admin_kyc_and_accounts.sql in Supabase SQL Editor first.'
                )}
              </div>
            )}
          </div>
        </div>
      )}

      {notice && (
        <div className="p-3.5 rounded-2xl bg-emerald-500/10 border border-emerald-500/30 text-emerald-200 text-xs flex items-center justify-between">
          <div className="flex items-center gap-2">
            <CheckCircle2 className="w-4 h-4 text-emerald-400" />
            <span>{notice}</span>
          </div>
          <button type="button" onClick={() => setNotice(null)} className="text-emerald-300 hover:text-white cursor-pointer">
            <X className="w-4 h-4" />
          </button>
        </div>
      )}

      {/* Search & Filters */}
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
                'ស្វែងរកតាម លេខគណនី, ម្ចាស់គណនី, អ៊ីមែល...',
                'Search account number, owner name, email...'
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

        <div className="flex flex-wrap gap-2 text-xs">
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
                {c === 'all' ? t('គ្រប់ CCY', 'All CCY') : c}
              </button>
            ))}
          </div>

          <div className="flex bg-[#0E1628] border border-white/10 rounded-xl p-1">
            {(['all', 'active', 'frozen', 'closed'] as const).map((s) => (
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
        </div>
      </div>

      {/* Table */}
      <div className="bg-[#0E1628] border border-white/10 rounded-2xl overflow-hidden">
        <div className="px-5 py-3 border-b border-white/10 text-xs text-slate-400">
          {t(`បង្ហាញ ${accounts.length} នៃគណនីសរុប ${total}`, `Showing ${accounts.length} of ${total} accounts`)}
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-left border-collapse">
            <thead>
              <tr className="border-b border-white/10 text-[11px] font-semibold uppercase tracking-wider text-slate-400 bg-[#0B1220]">
                <th className="py-3.5 px-5">{t('លេខគណនី & ម្ចាស់', 'Account & Owner')}</th>
                <th className="py-3.5 px-4">{t('ប្រភេទ & ស្ថានភាព', 'Type & Status')}</th>
                <th className="py-3.5 px-4">{t('សមតុល្យ', 'Balance')}</th>
                <th className="py-3.5 px-4">{t('កម្រិតប្រចាំថ្ងៃ / ១លើក', 'Daily / Per-Tx Limit')}</th>
                <th className="py-3.5 px-5 text-right">{t('សកម្មភាព', 'Actions')}</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-white/5 text-sm">
              {accounts.length === 0 ? (
                <tr>
                  <td colSpan={5} className="py-12 text-center text-slate-500">
                    {loading ? t('កំពុងទាញទិន្នន័យ...', 'Loading accounts...') : t('មិនមានគណនីទេ', 'No accounts found')}
                  </td>
                </tr>
              ) : (
                accounts.map((acc) => {
                  const isFrozen = acc.status === 'frozen';
                  const isClosed = acc.status === 'closed';
                  return (
                    <tr key={acc.id} className="hover:bg-white/[0.02]">
                      <td className="py-3.5 px-5">
                        <div className="font-bold text-white font-mono flex items-center gap-2">
                          <span>{acc.account_no}</span>
                          {acc.is_primary && (
                            <span className="px-1.5 py-0.5 rounded text-[10px] font-sans bg-sky-500/15 text-sky-300">
                              Primary
                            </span>
                          )}
                        </div>
                        <div className="text-xs text-slate-400 mt-0.5">
                          {acc.owner_name} • {acc.owner_email ?? '-'}
                        </div>
                      </td>

                      <td className="py-3.5 px-4 text-xs">
                        <div className="text-slate-200 uppercase font-semibold">
                          {acc.currency} • {acc.type}
                        </div>
                        <span
                          className={`inline-block mt-1 px-2 py-0.5 rounded text-[11px] font-semibold ${
                            isFrozen
                              ? 'bg-rose-500/15 text-rose-300'
                              : isClosed
                              ? 'bg-slate-500/20 text-slate-400'
                              : 'bg-emerald-500/15 text-emerald-300'
                          }`}
                        >
                          {acc.status}
                        </span>
                      </td>

                      <td className="py-3.5 px-4 font-bold text-white">
                        {formatMoney(acc.balance, acc.currency)}
                      </td>

                      <td className="py-3.5 px-4 text-xs text-slate-300">
                        <div>Daily: {formatAmountFromMinor(acc.daily_limit_minor, acc.currency)}</div>
                        <div className="text-slate-400 mt-0.5">
                          Per-Tx: {formatAmountFromMinor(acc.per_tx_limit_minor, acc.currency)}
                        </div>
                      </td>

                      <td className="py-3.5 px-5 text-right">
                        <div className="inline-flex items-center gap-2">
                          <button
                            type="button"
                            onClick={() => openLimitsEditor(acc)}
                            className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-lg bg-white/5 hover:bg-white/10 border border-white/10 text-xs font-semibold text-sky-300 cursor-pointer"
                          >
                            <SlidersHorizontal className="w-3.5 h-3.5" />
                            <span>Limits</span>
                          </button>

                          {!isClosed && (
                            <button
                              type="button"
                              onClick={() => handleToggleFreeze(acc)}
                              className={`inline-flex items-center gap-1 px-2.5 py-1.5 rounded-lg text-xs font-semibold cursor-pointer border ${
                                isFrozen
                                  ? 'bg-emerald-600/20 hover:bg-emerald-600/35 border-emerald-500/40 text-emerald-300'
                                  : 'bg-rose-600/20 hover:bg-rose-600/35 border-rose-500/40 text-rose-300'
                              }`}
                            >
                              {isFrozen ? <Unlock className="w-3.5 h-3.5" /> : <Lock className="w-3.5 h-3.5" />}
                              <span>{isFrozen ? 'Unfreeze' : 'Freeze'}</span>
                            </button>
                          )}
                        </div>
                      </td>
                    </tr>
                  );
                })
              )}
            </tbody>
          </table>
        </div>
      </div>

      {/* Limits Modal */}
      {limitsModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/75 backdrop-blur-xs">
          <div className="w-full max-w-md bg-[#0E1628] border border-white/15 rounded-2xl p-6 space-y-4">
            <div className="flex items-center justify-between">
              <div className="flex items-center gap-2">
                <Flame className="w-4 h-4 text-sky-400" />
                <h3 className="text-base font-bold text-white">
                  {t('កំណត់កម្រិតផ្ទេរប្រាក់', 'Adjust Transfer Limits')} ({limitsModal.currency})
                </h3>
              </div>
              <button type="button" onClick={() => setLimitsModal(null)} className="text-slate-400 hover:text-white cursor-pointer">
                <X className="w-5 h-5" />
              </button>
            </div>

            <div className="text-xs text-slate-400">
              {limitsModal.owner_name} • {limitsModal.account_no}
            </div>

            <form onSubmit={handleSaveLimits} className="space-y-4">
              <div>
                <label className="block text-xs font-semibold text-slate-300 mb-1">
                  {t(`កម្រិតប្រចាំថ្ងៃ (${limitsModal.currency})`, `Daily Limit (${limitsModal.currency})`)}
                </label>
                <input
                  type="number"
                  step="any"
                  required
                  value={dailyMajor}
                  onChange={(e) => setDailyMajor(e.target.value)}
                  className="w-full px-3.5 py-2.5 rounded-xl bg-[#070B14] border border-white/10 text-sm text-white focus:outline-none focus:border-sky-500"
                />
              </div>

              <div>
                <label className="block text-xs font-semibold text-slate-300 mb-1">
                  {t(`កម្រិតក្នុងមួយលើក (${limitsModal.currency})`, `Per-Transaction Limit (${limitsModal.currency})`)}
                </label>
                <input
                  type="number"
                  step="any"
                  required
                  value={perTxMajor}
                  onChange={(e) => setPerTxMajor(e.target.value)}
                  className="w-full px-3.5 py-2.5 rounded-xl bg-[#070B14] border border-white/10 text-sm text-white focus:outline-none focus:border-sky-500"
                />
              </div>

              <div className="flex justify-end gap-2">
                <button
                  type="button"
                  onClick={() => setLimitsModal(null)}
                  className="px-4 py-2 rounded-xl bg-white/5 text-xs font-semibold text-slate-300 cursor-pointer"
                >
                  {t('បោះបង់', 'Cancel')}
                </button>
                <button
                  type="submit"
                  disabled={busy}
                  className="px-4 py-2 rounded-xl bg-sky-500 hover:bg-sky-400 text-xs font-semibold text-white cursor-pointer"
                >
                  {busy ? t('កំពុងរក្សាទុក...', 'Saving...') : t('រក្សាទុក', 'Save Limits')}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
}

