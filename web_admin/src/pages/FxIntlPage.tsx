import React, { useCallback, useEffect, useState } from 'react';
import {
  AlertCircle,
  ArrowRightLeft,
  CheckCircle2,
  Edit3,
  Globe2,
  RefreshCw,
  Send,
  X,
} from 'lucide-react';
import { formatDateTime, getErrorMessage } from '../lib/formatters';
import { useI18n } from '../lib/i18n';
import { supabase } from '../lib/supabase';

interface FxRateItem {
  id: string;
  base_currency: string;
  quote_currency: string;
  mid_rate_scaled: number;
  buy_spread_bp: number;
  sell_spread_bp: number;
  source: string;
  valid_from: string;
}

interface FxConversionItem {
  id: string;
  owner_name: string;
  from_currency: string;
  to_currency: string;
  sell_amount_minor: number | null;
  buy_amount_minor: number | null;
  rate_scaled: number | null;
  status: string;
  created_at: string;
}

interface IntlTransferItem {
  id: string;
  user_id: string;
  owner_name: string;
  owner_email: string | null;
  swift_reference: string;
  send_amount_minor: number;
  send_currency: string;
  receive_amount_minor: number;
  receive_currency: string;
  fee_minor: number;
  charge_type: string;
  purpose_code: string;
  status: string;
  failure_reason: string | null;
  created_at: string;
}

interface FxIntlPayload {
  fx_rates: FxRateItem[];
  fx_conversions: FxConversionItem[];
  international_transfers: IntlTransferItem[];
}

function formatScaledCurrency(minor: number | null | undefined, currency: string): string {
  const val = Number(minor ?? 0);
  const curr = (currency || 'USD').toUpperCase();
  if (curr === 'KHR' || curr === 'JPY') {
    return `${Math.round(val).toLocaleString('en-US')} ${curr}`;
  }
  return `${(val / 100).toLocaleString('en-US', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  })} ${curr}`;
}

export const FxIntlPage: React.FC = () => {
  const { t } = useI18n();
  const [tab, setTab] = useState<'rates' | 'intl' | 'conversions'>('rates');
  const [data, setData] = useState<FxIntlPayload>({
    fx_rates: [],
    fx_conversions: [],
    international_transfers: [],
  });
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState(false);

  // Edit FX rate modal
  const [editRate, setEditRate] = useState<FxRateItem | null>(null);
  const [rateValue, setRateValue] = useState('');
  const [buySpreadBp, setBuySpreadBp] = useState('40');
  const [sellSpreadBp, setSellSpreadBp] = useState('40');

  // Edit international transfer status modal
  const [editTransfer, setEditTransfer] = useState<IntlTransferItem | null>(null);
  const [nextStatus, setNextStatus] = useState('completed');
  const [statusReason, setStatusReason] = useState('');

  const loadData = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const { data: res, error: rpcError } = await supabase.rpc('admin_list_fx_and_intl', {
        p_limit: 60,
      });
      if (rpcError) throw rpcError;
      const payload = (res ?? {}) as Partial<FxIntlPayload>;
      setData({
        fx_rates: payload.fx_rates ?? [],
        fx_conversions: payload.fx_conversions ?? [],
        international_transfers: payload.international_transfers ?? [],
      });
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to load FX & international data'));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void loadData();
  }, [loadData]);

  const handleSaveRate = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!editRate) return;
    const numericRate = Number(rateValue);
    if (!Number.isFinite(numericRate) || numericRate <= 0) {
      setError(t('សូមបញ្ចូលអត្រាប្តូរប្រាក់ត្រឹមត្រូវ', 'Please enter a valid positive rate'));
      return;
    }
    setSubmitting(true);
    setError(null);
    setNotice(null);
    try {
      const scaled = Math.round(numericRate * 1_000_000);
      const { error: rpcError } = await supabase.rpc('admin_upsert_fx_rate', {
        p_base_currency: editRate.base_currency,
        p_quote_currency: editRate.quote_currency,
        p_mid_rate_scaled: scaled,
        p_buy_spread_bp: Number(buySpreadBp) || 40,
        p_sell_spread_bp: Number(sellSpreadBp) || 40,
      });
      if (rpcError) throw rpcError;
      setNotice(
        t(
          `បានធ្វើបច្ចុប្បន្នភាពអត្រា ${editRate.base_currency}/${editRate.quote_currency} រួចរាល់`,
          `Updated FX rate ${editRate.base_currency}/${editRate.quote_currency}`
        )
      );
      setEditRate(null);
      await loadData();
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to update FX rate'));
    } finally {
      setSubmitting(false);
    }
  };

  const handleSaveTransferStatus = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!editTransfer) return;
    setSubmitting(true);
    setError(null);
    setNotice(null);
    try {
      const { error: rpcError } = await supabase.rpc('admin_update_intl_transfer_status', {
        p_transfer_id: editTransfer.id,
        p_status: nextStatus,
        p_reason: statusReason.trim() || null,
      });
      if (rpcError) throw rpcError;
      setNotice(
        t(
          `បានប្តូរស្ថានភាព SWIFT ${editTransfer.swift_reference} ទៅជា ${nextStatus} និងផ្ញើដំណឹងរួចរាល់`,
          `Updated ${editTransfer.swift_reference} to ${nextStatus}`
        )
      );
      setEditTransfer(null);
      setStatusReason('');
      await loadData();
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to update international transfer status'));
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h1 className="text-xl font-bold text-white">
            {t('អត្រាប្តូរប្រាក់ & ផ្ទេរប្រាក់អន្តរជាតិ (FX & SWIFT)', 'FX Rates & International Transfers')}
          </h1>
          <p className="mt-1 text-sm text-slate-400">
            {t(
              'កំណត់អត្រាប្តូរប្រាក់ Spread តាមដានការប្តូរប្រាក់ និងអនុម័ត/ប្តូរស្ថានភាពផ្ទេរប្រាក់អន្តរជាតិ',
              'Manage live FX mid-rates, spreads, conversions, and SWIFT transfer statuses'
            )}
          </p>
        </div>

        <button
          type="button"
          onClick={() => void loadData()}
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
          { key: 'rates' as const, labelKm: `អត្រាប្តូរប្រាក់ (${data.fx_rates.length})`, labelEn: `FX Rates (${data.fx_rates.length})`, icon: Globe2 },
          { key: 'intl' as const, labelKm: `ផ្ទេរប្រាក់អន្តរជាតិ (${data.international_transfers.length})`, labelEn: `International Transfers (${data.international_transfers.length})`, icon: Send },
          { key: 'conversions' as const, labelKm: `ប្រវត្តិប្តូរប្រាក់ (${data.fx_conversions.length})`, labelEn: `FX Conversions (${data.fx_conversions.length})`, icon: ArrowRightLeft },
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
            {t('កំពុងទាញយកទិន្នន័យ FX...', 'Loading FX & SWIFT data...')}
          </div>
        ) : tab === 'rates' ? (
          data.fx_rates.length === 0 ? (
            <div className="p-10 text-center text-sm text-slate-400">
              {t('មិនមានទិន្នន័យ fx_rates នៅក្នុង Database ទេ', 'No active FX rates found')}
            </div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-left text-sm">
                <thead className="border-b border-slate-800/80 bg-[#0E1628] text-xs uppercase text-slate-400">
                  <tr>
                    <th className="px-5 py-3">{t('គូរូបិយប័ណ្ណ', 'Pair')}</th>
                    <th className="px-5 py-3">{t('អត្រាកណ្តាល (Mid Rate)', 'Mid Rate')}</th>
                    <th className="px-5 py-3">{t('Buy / Sell Spread', 'Buy / Sell Spread')}</th>
                    <th className="px-5 py-3">{t('ប្រភព', 'Source')}</th>
                    <th className="px-5 py-3">{t('ចាប់ផ្តើម', 'Valid From')}</th>
                    <th className="px-5 py-3 text-right">{t('កែប្រែ', 'Edit')}</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-800/60">
                  {data.fx_rates.map((r) => (
                    <tr key={r.id} className="hover:bg-[#0E1628]/70">
                      <td className="px-5 py-3.5 font-semibold text-white">
                        {r.base_currency} / {r.quote_currency}
                      </td>
                      <td className="px-5 py-3.5 font-mono text-sky-300">
                        {(r.mid_rate_scaled / 1_000_000).toLocaleString('en-US', {
                          maximumFractionDigits: 6,
                        })}
                      </td>
                      <td className="px-5 py-3.5 text-xs text-slate-300">
                        {(r.buy_spread_bp / 100).toFixed(2)}% / {(r.sell_spread_bp / 100).toFixed(2)}%
                      </td>
                      <td className="px-5 py-3.5 text-xs uppercase text-slate-400">{r.source}</td>
                      <td className="px-5 py-3.5 text-xs text-slate-400">
                        {formatDateTime(r.valid_from)}
                      </td>
                      <td className="px-5 py-3.5 text-right">
                        <button
                          type="button"
                          onClick={() => {
                            setEditRate(r);
                            setRateValue(String(r.mid_rate_scaled / 1_000_000));
                            setBuySpreadBp(String(r.buy_spread_bp));
                            setSellSpreadBp(String(r.sell_spread_bp));
                          }}
                          className="inline-flex items-center gap-1 rounded-lg border border-sky-500/40 bg-sky-500/10 px-3 py-1 text-xs font-medium text-sky-300 hover:bg-sky-500/20"
                        >
                          <Edit3 className="h-3.5 w-3.5" />
                          {t('កែអត្រា', 'Update Rate')}
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )
        ) : tab === 'intl' ? (
          data.international_transfers.length === 0 ? (
            <div className="p-10 text-center text-sm text-slate-400">
              {t('មិនមានការផ្ទេរប្រាក់អន្តរជាតិទេ', 'No international transfers found')}
            </div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-left text-sm">
                <thead className="border-b border-slate-800/80 bg-[#0E1628] text-xs uppercase text-slate-400">
                  <tr>
                    <th className="px-5 py-3">{t('SWIFT Ref & អតិថិជន', 'SWIFT Ref & Sender')}</th>
                    <th className="px-5 py-3">{t('ចំនួនផ្ញើ → ទទួល', 'Send → Receive')}</th>
                    <th className="px-5 py-3">{t('ថ្លៃសេវា', 'Charge')}</th>
                    <th className="px-5 py-3">{t('ស្ថានភាព', 'Status')}</th>
                    <th className="px-5 py-3">{t('ថ្ងៃបង្កើត', 'Created')}</th>
                    <th className="px-5 py-3 text-right">{t('សកម្មភាព', 'Action')}</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-800/60">
                  {data.international_transfers.map((it) => (
                    <tr key={it.id} className="hover:bg-[#0E1628]/70">
                      <td className="px-5 py-3.5">
                        <div className="font-mono text-xs font-semibold text-sky-300">
                          {it.swift_reference}
                        </div>
                        <div className="text-sm font-medium text-white">{it.owner_name}</div>
                        <div className="text-xs text-slate-400">{it.owner_email ?? '-'}</div>
                      </td>
                      <td className="px-5 py-3.5 text-xs">
                        <div className="font-semibold text-white">
                          {formatScaledCurrency(it.send_amount_minor, it.send_currency)}
                        </div>
                        <div className="text-emerald-300">
                          → {formatScaledCurrency(it.receive_amount_minor, it.receive_currency)}
                        </div>
                      </td>
                      <td className="px-5 py-3.5 text-xs text-slate-300">
                        {it.charge_type} • {it.purpose_code}
                      </td>
                      <td className="px-5 py-3.5">
                        <span className="rounded-full border border-sky-500/30 bg-sky-500/15 px-2.5 py-0.5 text-[11px] font-semibold uppercase text-sky-300">
                          {it.status}
                        </span>
                      </td>
                      <td className="px-5 py-3.5 text-xs text-slate-400">
                        {formatDateTime(it.created_at)}
                      </td>
                      <td className="px-5 py-3.5 text-right">
                        <button
                          type="button"
                          onClick={() => {
                            setEditTransfer(it);
                            setNextStatus(it.status);
                            setStatusReason(it.failure_reason ?? '');
                          }}
                          className="rounded-lg border border-sky-500/40 bg-sky-500/10 px-3 py-1 text-xs font-medium text-sky-300 hover:bg-sky-500/20"
                        >
                          {t('ប្តូរស្ថានភាព', 'Update Status')}
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )
        ) : data.fx_conversions.length === 0 ? (
          <div className="p-10 text-center text-sm text-slate-400">
            {t('មិនមានប្រវត្តិប្តូរប្រាក់ទេ', 'No FX conversions found')}
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left text-sm">
              <thead className="border-b border-slate-800/80 bg-[#0E1628] text-xs uppercase text-slate-400">
                <tr>
                  <th className="px-5 py-3">{t('អតិថិជន', 'Owner')}</th>
                  <th className="px-5 py-3">{t('លក់ → ទិញ', 'From → To')}</th>
                  <th className="px-5 py-3">{t('អត្រា', 'Rate')}</th>
                  <th className="px-5 py-3">{t('ស្ថានភាព', 'Status')}</th>
                  <th className="px-5 py-3">{t('ពេលវេលា', 'Time')}</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-800/60">
                {data.fx_conversions.map((fc) => (
                  <tr key={fc.id} className="hover:bg-[#0E1628]/70">
                    <td className="px-5 py-3.5 font-medium text-white">{fc.owner_name}</td>
                    <td className="px-5 py-3.5 text-xs">
                      <span className="text-slate-200">
                        {formatScaledCurrency(fc.sell_amount_minor, fc.from_currency)}
                      </span>{' '}
                      <span className="text-emerald-300">
                        → {formatScaledCurrency(fc.buy_amount_minor, fc.to_currency)}
                      </span>
                    </td>
                    <td className="px-5 py-3.5 font-mono text-xs text-sky-300">
                      {fc.rate_scaled ? (fc.rate_scaled / 1_000_000).toFixed(4) : '-'}
                    </td>
                    <td className="px-5 py-3.5 uppercase text-xs text-emerald-300">{fc.status}</td>
                    <td className="px-5 py-3.5 text-xs text-slate-400">
                      {formatDateTime(fc.created_at)}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {editRate && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4">
          <div className="w-full max-w-md rounded-2xl border border-slate-700/80 bg-[#0B1220] p-6">
            <div className="mb-4 flex items-center justify-between">
              <h2 className="text-base font-semibold text-white">
                {t(
                  `កែអត្រា ${editRate.base_currency}/${editRate.quote_currency}`,
                  `Update ${editRate.base_currency}/${editRate.quote_currency} Rate`
                )}
              </h2>
              <button
                type="button"
                onClick={() => setEditRate(null)}
                className="rounded-lg p-1 text-slate-400 hover:bg-slate-800 hover:text-white"
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            <form onSubmit={(e) => void handleSaveRate(e)} className="space-y-4">
              <div>
                <label className="mb-1.5 block text-xs font-medium text-slate-300">
                  {t('អត្រាកណ្តាល (Mid Rate)', 'Mid Rate (e.g. 4050 for USD/KHR)')}
                </label>
                <input
                  type="number"
                  step="0.000001"
                  required
                  value={rateValue}
                  onChange={(e) => setRateValue(e.target.value)}
                  className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
                />
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="mb-1.5 block text-xs font-medium text-slate-300">
                    Buy Spread (bps)
                  </label>
                  <input
                    type="number"
                    min={0}
                    max={1000}
                    required
                    value={buySpreadBp}
                    onChange={(e) => setBuySpreadBp(e.target.value)}
                    className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
                  />
                </div>
                <div>
                  <label className="mb-1.5 block text-xs font-medium text-slate-300">
                    Sell Spread (bps)
                  </label>
                  <input
                    type="number"
                    min={0}
                    max={1000}
                    required
                    value={sellSpreadBp}
                    onChange={(e) => setSellSpreadBp(e.target.value)}
                    className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
                  />
                </div>
              </div>

              <div className="flex justify-end gap-2">
                <button
                  type="button"
                  onClick={() => setEditRate(null)}
                  className="rounded-xl border border-slate-700/80 px-4 py-2 text-xs font-medium text-slate-300 hover:text-white"
                >
                  {t('បោះបង់', 'Cancel')}
                </button>
                <button
                  type="submit"
                  disabled={submitting}
                  className="rounded-xl bg-sky-500 px-5 py-2 text-xs font-semibold text-white hover:bg-sky-400 disabled:opacity-50"
                >
                  {submitting ? t('កំពុងរក្សាទុក...', 'Saving...') : t('បោះពុម្ពអត្រាថ្មី', 'Publish Rate')}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {editTransfer && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4">
          <div className="w-full max-w-md rounded-2xl border border-slate-700/80 bg-[#0B1220] p-6">
            <div className="mb-4 flex items-center justify-between">
              <h2 className="text-base font-semibold text-white">
                {t(`គ្រប់គ្រង ${editTransfer.swift_reference}`, `Update ${editTransfer.swift_reference}`)}
              </h2>
              <button
                type="button"
                onClick={() => setEditTransfer(null)}
                className="rounded-lg p-1 text-slate-400 hover:bg-slate-800 hover:text-white"
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            <form onSubmit={(e) => void handleSaveTransferStatus(e)} className="space-y-4">
              <div>
                <label className="mb-1.5 block text-xs font-medium text-slate-300">
                  {t('ស្ថានភាពថ្មី', 'New Status')}
                </label>
                <select
                  value={nextStatus}
                  onChange={(e) => setNextStatus(e.target.value)}
                  className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
                >
                  <option value="screening">Screening</option>
                  <option value="held">Held (Compliance)</option>
                  <option value="in_transit">In Transit</option>
                  <option value="completed">Completed</option>
                  <option value="failed">Failed</option>
                  <option value="returned">Returned</option>
                </select>
              </div>

              <div>
                <label className="mb-1.5 block text-xs font-medium text-slate-300">
                  {t('មូលហេតុ / កំណត់សម្គាល់', 'Reason / Note')}
                </label>
                <textarea
                  rows={3}
                  value={statusReason}
                  onChange={(e) => setStatusReason(e.target.value)}
                  className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
                />
              </div>

              <div className="flex justify-end gap-2">
                <button
                  type="button"
                  onClick={() => setEditTransfer(null)}
                  className="rounded-xl border border-slate-700/80 px-4 py-2 text-xs font-medium text-slate-300 hover:text-white"
                >
                  {t('បោះបង់', 'Cancel')}
                </button>
                <button
                  type="submit"
                  disabled={submitting}
                  className="rounded-xl bg-sky-500 px-5 py-2 text-xs font-semibold text-white hover:bg-sky-400 disabled:opacity-50"
                >
                  {t('រក្សាទុក & ជូនដំណឹង', 'Save & Notify')}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
};

