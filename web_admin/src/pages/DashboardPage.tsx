import { useCallback, useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import {
  AlertTriangle,
  ArrowLeftRight,
  CheckCircle2,
  FileCheck2,
  Landmark,
  Lock,
  RefreshCw,
  ShieldAlert,
  TrendingUp,
  Users,
} from 'lucide-react';
import {
  Area,
  AreaChart,
  CartesianGrid,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from 'recharts';
import { formatAmountFromMinor, formatDateTime, formatMoney, getErrorMessage } from '../lib/formatters';
import { useI18n } from '../lib/i18n';
import { supabase } from '../lib/supabase';

interface DashboardMetrics {
  kpis: {
    total_users: number;
    active_users: number;
    locked_users: number;
    new_users_7d: number;
    total_usd: number;
    total_khr: number;
    active_accounts: number;
    frozen_accounts: number;
    today_tx_count: number;
    today_usd: number;
    today_khr: number;
    period_tx_count: number;
    period_usd: number;
    period_khr: number;
  };
  queues: {
    pending_kyc: number;
    pending_identity_changes: number;
    open_fraud_alerts: number;
  };
  daily_series: Array<{
    date: string;
    label: string;
    tx_count: number;
    usd_volume: number;
    khr_volume: number;
  }>;
  recent_transfers: Array<{
    id: string;
    user_id: string;
    sender_name: string;
    recipient_name: string;
    transfer_type: string;
    amount_minor: number;
    currency: string;
    status: string;
    created_at: string;
  }>;
  recent_security: Array<{
    id: string;
    source: string;
    user_id: string | null;
    user_name: string;
    title: string;
    severity: string;
    status: string;
    created_at: string;
  }>;
}

type ChartMetric = 'usd_volume' | 'khr_volume' | 'tx_count';

export function DashboardPage() {
  const { t } = useI18n();
  const [days, setDays] = useState<7 | 14 | 30>(14);
  const [chartMetric, setChartMetric] = useState<ChartMetric>('usd_volume');
  const [data, setData] = useState<DashboardMetrics | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const loadMetrics = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const { data: rpcData, error: rpcErr } = await supabase.rpc(
        'admin_get_dashboard_metrics',
        { p_days: days }
      );
      if (rpcErr) throw rpcErr;
      setData(rpcData as DashboardMetrics);
    } catch (e) {
      setError(getErrorMessage(e, 'Failed to load dashboard metrics'));
    } finally {
      setLoading(false);
    }
  }, [days]);

  useEffect(() => {
    loadMetrics();
  }, [loadMetrics]);

  const totalPendingQueues = data
    ? data.queues.pending_kyc +
      data.queues.pending_identity_changes +
      data.queues.open_fraud_alerts
    : 0;

  return (
    <div className="space-y-6">
      {/* Header Row */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4">
        <div>
          <h1 className="text-2xl font-bold text-white tracking-tight">
            {t('ទិដ្ឋភាពទូទៅនៃប្រព័ន្ធ (Dashboard)', 'System Command Overview')}
          </h1>
          <p className="text-sm text-slate-400 mt-1">
            {t(
              'តាមដានស្ថានភាពអ្នកប្រើប្រាស់ សមតុល្យសាច់ប្រាក់ ប្រតិបត្តិការ និងសញ្ញាហានិភ័យ',
              'Real-time visibility into users, liquidity, transfer volume & risk queues'
            )}
          </p>
        </div>

        <button
          type="button"
          onClick={() => loadMetrics()}
          disabled={loading}
          className="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl bg-[#0E1628] hover:bg-white/10 border border-white/10 text-sm font-semibold text-slate-200 transition-colors cursor-pointer disabled:opacity-50 self-start sm:self-auto"
        >
          <RefreshCw className={`w-4 h-4 ${loading ? 'animate-spin text-sky-400' : ''}`} />
          <span>{t('ផ្ទុកទិន្នន័យឡើងវិញ', 'Refresh')}</span>
        </button>
      </div>

      {/* Error State */}
      {error && (
        <div className="p-4 rounded-2xl bg-rose-500/10 border border-rose-500/30 text-rose-200 text-sm flex items-start gap-3">
          <AlertTriangle className="w-5 h-5 text-rose-400 shrink-0 mt-0.5" />
          <div className="space-y-1">
            <div className="font-semibold">
              {t('មិនអាចទាញទិន្នន័យ Dashboard បានទេ', 'Could not load dashboard metrics')}
            </div>
            <div className="text-xs text-rose-300/80 font-mono">{error}</div>
            {error.includes('admin_get_dashboard_metrics') && (
              <div className="text-xs text-slate-300 pt-1">
                {t(
                  'សូម Run ឯកសារ 00033_web_admin_dashboard_metrics.sql ក្នុង Supabase SQL Editor ជាមុនសិន។',
                  'Please run supabase/migrations/00033_web_admin_dashboard_metrics.sql in Supabase SQL Editor first.'
                )}
              </div>
            )}
          </div>
        </div>
      )}

      {/* Urgent Action / Queue Banner */}
      {data && (
        <div
          className={`p-4 rounded-2xl border flex flex-col md:flex-row md:items-center md:justify-between gap-4 ${
            totalPendingQueues > 0
              ? 'bg-sky-500/10 border-sky-500/30'
              : 'bg-emerald-500/10 border-emerald-500/25'
          }`}
        >
          <div className="flex items-center gap-3">
            {totalPendingQueues > 0 ? (
              <ShieldAlert className="w-5 h-5 text-sky-400 shrink-0" />
            ) : (
              <CheckCircle2 className="w-5 h-5 text-emerald-400 shrink-0" />
            )}
            <div className="text-sm">
              {totalPendingQueues > 0 ? (
                <span className="text-slate-100 font-medium">
                  {t(
                    `មានកិច្ចការរង់ចាំត្រួតពិនិត្យចំនួន ${totalPendingQueues} ករណី`,
                    `${totalPendingQueues} pending items require admin review`
                  )}
                </span>
              ) : (
                <span className="text-emerald-200 font-medium">
                  {t(
                    'ប្រព័ន្ធមានស្ថិរភាពល្អ — គ្មានសំណើ KYC ឬ Fraud Alert កកស្ទះទេ',
                    'All queues clear — No pending KYC reviews or open fraud alerts'
                  )}
                </span>
              )}
            </div>
          </div>

          <div className="flex flex-wrap items-center gap-2">
            <Link
              to="/kyc"
              className="px-3 py-1.5 rounded-lg bg-[#0B1220] border border-white/10 text-xs font-semibold text-slate-200 hover:border-sky-500/40"
            >
              {t('KYC រង់ចាំ', 'Pending KYC')}: {data.queues.pending_kyc}
            </Link>
            <Link
              to="/kyc"
              className="px-3 py-1.5 rounded-lg bg-[#0B1220] border border-white/10 text-xs font-semibold text-slate-200 hover:border-sky-500/40"
            >
              {t('ប្តូរអត្តសញ្ញាណ', 'Identity Requests')}: {data.queues.pending_identity_changes}
            </Link>
            <Link
              to="/transfers"
              className="px-3 py-1.5 rounded-lg bg-[#0B1220] border border-white/10 text-xs font-semibold text-rose-300 hover:border-rose-500/40"
            >
              {t('Fraud Alerts', 'Fraud Alerts')}: {data.queues.open_fraud_alerts}
            </Link>
          </div>
        </div>
      )}

      {/* 4 Primary KPI Cards */}
      <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-4">
        {/* Card 1: Users */}
        <div className="bg-[#0E1628] border border-white/10 rounded-2xl p-5 space-y-3">
          <div className="flex items-center justify-between">
            <span className="text-xs font-semibold uppercase tracking-wider text-slate-400">
              {t('អ្នកប្រើប្រាស់សរុប', 'Total Users')}
            </span>
            <div className="w-9 h-9 rounded-xl bg-sky-500/15 text-sky-400 flex items-center justify-center">
              <Users className="w-4.5 h-4.5" />
            </div>
          </div>
          <div className="text-3xl font-bold text-white">
            {loading && !data ? '—' : data?.kpis.total_users ?? 0}
          </div>
          <div className="flex items-center justify-between text-xs pt-1 border-t border-white/5">
            <span className="text-emerald-300">
              {t('Active', 'Active')}: {data?.kpis.active_users ?? 0}
            </span>
            <span className="text-rose-300 inline-flex items-center gap-1">
              <Lock className="w-3 h-3" />
              {t('Locked', 'Locked')}: {data?.kpis.locked_users ?? 0}
            </span>
          </div>
        </div>

        {/* Card 2: Total Liquidity */}
        <div className="bg-[#0E1628] border border-white/10 rounded-2xl p-5 space-y-3">
          <div className="flex items-center justify-between">
            <span className="text-xs font-semibold uppercase tracking-wider text-slate-400">
              {t('សមតុល្យសរុបក្នុងប្រព័ន្ធ', 'Total Liquidity')}
            </span>
            <div className="w-9 h-9 rounded-xl bg-emerald-500/15 text-emerald-400 flex items-center justify-center">
              <Landmark className="w-4.5 h-4.5" />
            </div>
          </div>
          <div className="space-y-0.5">
            <div className="text-2xl font-bold text-white">
              {loading && !data ? '—' : formatMoney(data?.kpis.total_usd ?? 0, 'USD')}
            </div>
            <div className="text-sm font-semibold text-slate-300">
              {loading && !data ? '—' : formatMoney(data?.kpis.total_khr ?? 0, 'KHR')}
            </div>
          </div>
          <div className="flex items-center justify-between text-xs pt-1 border-t border-white/5 text-slate-400">
            <span>
              {t('គណនី Active', 'Active Accounts')}: {data?.kpis.active_accounts ?? 0}
            </span>
            <span>
              {t('Frozen', 'Frozen')}: {data?.kpis.frozen_accounts ?? 0}
            </span>
          </div>
        </div>

        {/* Card 3: Today's Transfers */}
        <div className="bg-[#0E1628] border border-white/10 rounded-2xl p-5 space-y-3">
          <div className="flex items-center justify-between">
            <span className="text-xs font-semibold uppercase tracking-wider text-slate-400">
              {t('ការផ្ទេរប្រាក់ថ្ងៃនេះ', "Today's Transfers")}
            </span>
            <div className="w-9 h-9 rounded-xl bg-indigo-500/15 text-indigo-400 flex items-center justify-center">
              <ArrowLeftRight className="w-4.5 h-4.5" />
            </div>
          </div>
          <div className="space-y-0.5">
            <div className="text-3xl font-bold text-white">
              {loading && !data ? '—' : data?.kpis.today_tx_count ?? 0}
            </div>
            <div className="text-xs text-slate-300">
              {formatMoney(data?.kpis.today_usd ?? 0, 'USD')} •{' '}
              {formatMoney(data?.kpis.today_khr ?? 0, 'KHR')}
            </div>
          </div>
          <div className="text-xs pt-1 border-t border-white/5 text-slate-400">
            {t(`${days} ថ្ងៃចុងក្រោយ`, `Last ${days}d`)}: {data?.kpis.period_tx_count ?? 0}{' '}
            {t('ប្រតិបត្តិការ', 'txns')}
          </div>
        </div>

        {/* Card 4: Pending KYC & Risk */}
        <div className="bg-[#0E1628] border border-white/10 rounded-2xl p-5 space-y-3">
          <div className="flex items-center justify-between">
            <span className="text-xs font-semibold uppercase tracking-wider text-slate-400">
              {t('ការត្រួតពិនិត្យ & ហានិភ័យ', 'Risk & Review Queue')}
            </span>
            <div className="w-9 h-9 rounded-xl bg-rose-500/15 text-rose-400 flex items-center justify-center">
              <FileCheck2 className="w-4.5 h-4.5" />
            </div>
          </div>
          <div className="text-3xl font-bold text-white">
            {loading && !data ? '—' : totalPendingQueues}
          </div>
          <div className="flex items-center justify-between text-xs pt-1 border-t border-white/5">
            <span className="text-sky-300">
              KYC: {data?.queues.pending_kyc ?? 0}
            </span>
            <span className="text-rose-300">
              Fraud: {data?.queues.open_fraud_alerts ?? 0}
            </span>
          </div>
        </div>
      </div>

      {/* Volume Chart Section */}
      <div className="bg-[#0E1628] border border-white/10 rounded-2xl p-5 sm:p-6 space-y-5">
        <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3">
          <div className="flex items-center gap-2.5">
            <TrendingUp className="w-5 h-5 text-sky-400" />
            <div>
              <h2 className="text-base font-bold text-white">
                {t('ទំហំប្រតិបត្តិការផ្ទេរប្រាក់ប្រចាំថ្ងៃ', 'Daily Transfer Volume')}
              </h2>
              <p className="text-xs text-slate-400">
                {t(
                  `សរុប ${days} ថ្ងៃ: ${formatMoney(data?.kpis.period_usd ?? 0, 'USD')} និង ${formatMoney(data?.kpis.period_khr ?? 0, 'KHR')}`,
                  `${days}d total: ${formatMoney(data?.kpis.period_usd ?? 0, 'USD')} • ${formatMoney(data?.kpis.period_khr ?? 0, 'KHR')}`
                )}
              </p>
            </div>
          </div>

          <div className="flex flex-wrap items-center gap-2">
            {/* Metric Toggle */}
            <div className="flex items-center bg-[#070B14] border border-white/10 rounded-xl p-1 text-xs">
              <button
                type="button"
                onClick={() => setChartMetric('usd_volume')}
                className={`px-2.5 py-1 rounded-lg font-semibold cursor-pointer ${
                  chartMetric === 'usd_volume'
                    ? 'bg-sky-500 text-white'
                    : 'text-slate-400 hover:text-white'
                }`}
              >
                USD
              </button>
              <button
                type="button"
                onClick={() => setChartMetric('khr_volume')}
                className={`px-2.5 py-1 rounded-lg font-semibold cursor-pointer ${
                  chartMetric === 'khr_volume'
                    ? 'bg-sky-500 text-white'
                    : 'text-slate-400 hover:text-white'
                }`}
              >
                KHR
              </button>
              <button
                type="button"
                onClick={() => setChartMetric('tx_count')}
                className={`px-2.5 py-1 rounded-lg font-semibold cursor-pointer ${
                  chartMetric === 'tx_count'
                    ? 'bg-sky-500 text-white'
                    : 'text-slate-400 hover:text-white'
                }`}
              >
                {t('ចំនួនដង', 'Count')}
              </button>
            </div>

            {/* Days Range Toggle */}
            <div className="flex items-center bg-[#070B14] border border-white/10 rounded-xl p-1 text-xs">
              {([7, 14, 30] as const).map((d) => (
                <button
                  key={d}
                  type="button"
                  onClick={() => setDays(d)}
                  className={`px-2.5 py-1 rounded-lg font-semibold cursor-pointer ${
                    days === d
                      ? 'bg-white/15 text-white'
                      : 'text-slate-400 hover:text-white'
                  }`}
                >
                  {d}D
                </button>
              ))}
            </div>
          </div>
        </div>

        <div className="h-64 w-full">
          <ResponsiveContainer width="100%" height="100%">
            <AreaChart
              data={data?.daily_series ?? []}
              margin={{ top: 10, right: 12, left: 0, bottom: 0 }}
            >
              <defs>
                <linearGradient id="adminChartGrad" x1="0" y1="0" x2="0" y2="1">
                  <stop offset="5%" stopColor="#38BDF8" stopOpacity={0.35} />
                  <stop offset="95%" stopColor="#38BDF8" stopOpacity={0.0} />
                </linearGradient>
              </defs>
              <CartesianGrid strokeDasharray="3 3" stroke="rgba(255,255,255,0.06)" />
              <XAxis
                dataKey="label"
                stroke="#64748B"
                fontSize={11}
                tickLine={false}
                axisLine={false}
              />
              <YAxis
                stroke="#64748B"
                fontSize={11}
                tickLine={false}
                axisLine={false}
                width={56}
              />
              <Tooltip
                contentStyle={{
                  backgroundColor: '#0B1220',
                  border: '1px solid rgba(255,255,255,0.12)',
                  borderRadius: '12px',
                  fontSize: '12px',
                  color: '#F1F5F9',
                }}
                formatter={(val: number) => {
                  if (chartMetric === 'usd_volume') return [formatMoney(val, 'USD'), 'USD'];
                  if (chartMetric === 'khr_volume') return [formatMoney(val, 'KHR'), 'KHR'];
                  return [val, t('ចំនួនប្រតិបត្តិការ', 'Transfers')];
                }}
              />
              <Area
                type="monotone"
                dataKey={chartMetric}
                stroke="#38BDF8"
                strokeWidth={2.5}
                fillOpacity={1}
                fill="url(#adminChartGrad)"
              />
            </AreaChart>
          </ResponsiveContainer>
        </div>
      </div>

      {/* Bottom Two Columns: Recent Transfers + Recent Security Telemetry */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        {/* Recent Transfers */}
        <div className="bg-[#0E1628] border border-white/10 rounded-2xl p-5 space-y-4">
          <div className="flex items-center justify-between">
            <h2 className="text-base font-bold text-white">
              {t('ការផ្ទេរប្រាក់ចុងក្រោយ', 'Latest Transfers')}
            </h2>
            <Link
              to="/transfers"
              className="text-xs font-semibold text-sky-400 hover:text-sky-300"
            >
              {t('មើលទាំងអស់', 'View all')} &rarr;
            </Link>
          </div>

          {!data?.recent_transfers?.length ? (
            <div className="py-10 text-center text-sm text-slate-500">
              {t('មិនទាន់មានប្រតិបត្តិការផ្ទេរប្រាក់នៅឡើយទេ', 'No transfers recorded yet')}
            </div>
          ) : (
            <div className="divide-y divide-white/5">
              {data.recent_transfers.map((tx) => (
                <div
                  key={tx.id}
                  className="py-3 flex items-center justify-between gap-3"
                >
                  <div className="min-w-0">
                    <div className="text-sm font-semibold text-white truncate">
                      {tx.sender_name} &rarr; {tx.recipient_name}
                    </div>
                    <div className="text-xs text-slate-400 flex items-center gap-2 mt-0.5">
                      <span className="uppercase text-[10px] px-1.5 py-0.5 rounded bg-white/5 text-slate-300">
                        {tx.transfer_type}
                      </span>
                      <span>{formatDateTime(tx.created_at)}</span>
                    </div>
                  </div>
                  <div className="text-right shrink-0">
                    <div className="text-sm font-bold text-emerald-300">
                      {formatAmountFromMinor(tx.amount_minor, tx.currency)}
                    </div>
                    <div className="text-[11px] text-slate-400 capitalize">{tx.status}</div>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>

        {/* Security & Fraud Feed */}
        <div className="bg-[#0E1628] border border-white/10 rounded-2xl p-5 space-y-4">
          <div className="flex items-center justify-between">
            <h2 className="text-base font-bold text-white">
              {t('សកម្មភាពសុវត្ថិភាព និងការដាស់តឿន', 'Security & Fraud Telemetry')}
            </h2>
            <Link
              to="/audit"
              className="text-xs font-semibold text-sky-400 hover:text-sky-300"
            >
              {t('មើល Audit Logs', 'Audit Logs')} &rarr;
            </Link>
          </div>

          {!data?.recent_security?.length ? (
            <div className="py-10 text-center text-sm text-slate-500">
              {t('គ្មានព្រឹត្តិការណ៍សុវត្ថិភាពគួរឱ្យសង្ស័យទេ', 'No security events yet')}
            </div>
          ) : (
            <div className="divide-y divide-white/5">
              {data.recent_security.map((ev) => {
                const isHigh = ev.severity === 'high' || ev.severity === 'critical';
                return (
                  <div
                    key={`${ev.source}-${ev.id}`}
                    className="py-3 flex items-center justify-between gap-3"
                  >
                    <div className="min-w-0">
                      <div className="text-sm font-semibold text-white truncate">
                        {ev.title}
                      </div>
                      <div className="text-xs text-slate-400 mt-0.5 truncate">
                        {ev.user_name} • {formatDateTime(ev.created_at)}
                      </div>
                    </div>
                    <span
                      className={`px-2 py-0.5 rounded-lg text-[11px] font-semibold uppercase shrink-0 ${
                        isHigh
                          ? 'bg-rose-500/15 text-rose-300 border border-rose-500/30'
                          : 'bg-sky-500/15 text-sky-300 border border-sky-500/30'
                      }`}
                    >
                      {ev.severity}
                    </span>
                  </div>
                );
              })}
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

