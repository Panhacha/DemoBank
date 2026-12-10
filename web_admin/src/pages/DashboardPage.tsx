import { useCallback, useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import {
  Activity,
  AlertTriangle,
  ArrowLeftRight,
  ArrowUpRight,
  CheckCircle2,
  FileCheck2,
  Landmark,
  Lock,
  RefreshCw,
  Rocket,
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

  const totalUsers = data?.kpis.total_users ?? 0;
  const activeUsers = data?.kpis.active_users ?? 0;
  const activeUserPct = totalUsers > 0 ? Math.round((activeUsers / totalUsers) * 100) : 100;
  const queueClearPct = totalPendingQueues === 0 ? 100 : Math.max(18, 100 - totalPendingQueues * 12);

  // Concentric Apple Activity Rings math
  const outerR = 46;
  const outerC = 2 * Math.PI * outerR;
  const outerOffset = outerC - (outerC * activeUserPct) / 100;
  const innerR = 33;
  const innerC = 2 * Math.PI * innerR;
  const innerOffset = innerC - (innerC * queueClearPct) / 100;

  return (
    <div className="space-y-6">
      {/* Editorial Header Row */}
      <div className="flex flex-col sm:flex-row sm:items-end sm:justify-between gap-4">
        <div>
          <div className="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-[#15283B]/80 border border-[#91C2E8]/[0.16] text-[11px] font-medium text-[#97B4CC] mb-2.5">
            <span className="w-1.5 h-1.5 rounded-full bg-[#22C55E] animate-pulse" />
            <span>{t('ប្រព័ន្ធកំពុងដំណើរការ', 'Live Telemetry')}</span>
          </div>
          <h1 className="text-[28px] sm:text-[34px] font-semibold text-white tracking-[-0.03em] leading-tight">
            {t('ទិដ្ឋភាពទូទៅនៃប្រព័ន្ធ (Dashboard)', 'System Command Overview')}
          </h1>
          <p className="text-[13px] sm:text-sm text-[#7D97AD] mt-1">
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
          className="inline-flex items-center gap-2 px-5 py-2.5 rounded-full bg-[#F96332] hover:bg-[#FF7849] text-white text-[13px] font-semibold transition-all cursor-pointer disabled:opacity-50 self-start sm:self-auto shadow-lg shadow-[#F96332]/25"
        >
          <RefreshCw className={`w-3.5 h-3.5 ${loading ? 'animate-spin' : ''}`} />
          <span>{t('ផ្ទុកទិន្នន័យឡើងវិញ', 'Refresh')}</span>
        </button>
      </div>

      {/* Error State */}
      {error && (
        <div className="p-4 rounded-[22px] bg-[#EF4444]/12 border border-[#EF4444]/30 text-[#FECACA] text-sm flex items-start gap-3 backdrop-blur-xl">
          <AlertTriangle className="w-5 h-5 text-[#F87171] shrink-0 mt-0.5" />
          <div className="space-y-1">
            <div className="font-semibold">
              {t('មិនអាចទាញទិន្នន័យ Dashboard បានទេ', 'Could not load dashboard metrics')}
            </div>
            <div className="text-xs text-[#FCA5A5] font-mono">{error}</div>
            {error.includes('admin_get_dashboard_metrics') && (
              <div className="text-xs text-[#CBD5E1] pt-1">
                {t(
                  'សូម Run ឯកសារ 00033_web_admin_dashboard_metrics.sql ក្នុង Supabase SQL Editor ជាមុនសិន។',
                  'Please run supabase/migrations/00033_web_admin_dashboard_metrics.sql in Supabase SQL Editor first.'
                )}
              </div>
            )}
          </div>
        </div>
      )}

      {/* BENTO ROW 1: Asymmetric Hero Liquidity Card (7 cols) + Activity Rings Health (5 cols) */}
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-5">
        {/* Hero Liquidity Card */}
        <div className="lg:col-span-7 apple-hero-card rounded-[28px] p-6 sm:p-7 flex flex-col justify-between gap-6 relative overflow-hidden">
          <div className="flex items-start justify-between gap-4">
            <div className="flex items-center gap-3">
              <div className="w-11 h-11 rounded-[14px] overflow-hidden border border-[#91C2E8]/25 shadow-lg shrink-0">
                <img
                  src="/bank_logo.png"
                  alt="Two Banking"
                  className="w-full h-full object-cover"
                />
              </div>
              <div>
                <div className="text-xs font-semibold uppercase tracking-[0.08em] text-[#8FA8BE]">
                  {t('សមតុល្យសរុបក្នុងប្រព័ន្ធ', 'Total Liquidity')}
                </div>
                <div className="text-[11px] text-[#647D94]">
                  Two Banking Treasury Reserve
                </div>
              </div>
            </div>

            <Link
              to="/accounts"
              className="inline-flex items-center gap-1.5 px-3.5 py-1.5 rounded-full bg-[#193046]/80 hover:bg-[#22425F] border border-[#91C2E8]/20 text-xs font-medium text-[#D6E6F2] transition-all"
            >
              <span>{t('គណនី', 'Accounts')}</span>
              <ArrowUpRight className="w-3.5 h-3.5 text-[#F96332]" />
            </Link>
          </div>

          <div className="space-y-2 tabular-nums">
            <div className="text-[36px] sm:text-[44px] font-semibold tracking-[-0.035em] text-white leading-none">
              {loading && !data ? '—' : formatMoney(data?.kpis.total_usd ?? 0, 'USD')}
            </div>
            <div className="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-[#162B3F]/85 border border-[#91C2E8]/15 text-sm font-medium text-[#CBE0F0]">
              <span>
                {loading && !data ? '—' : formatMoney(data?.kpis.total_khr ?? 0, 'KHR')}
              </span>
            </div>
          </div>

          <div className="flex flex-wrap items-center justify-between gap-3 pt-4 border-t border-[#91C2E8]/[0.12] text-xs tabular-nums">
            <div className="flex items-center gap-4">
              <span className="inline-flex items-center gap-1.5 text-[#4ADE80] font-medium">
                <Landmark className="w-3.5 h-3.5" />
                {t('គណនី Active', 'Active Accounts')}: {data?.kpis.active_accounts ?? 0}
              </span>
              <span className="inline-flex items-center gap-1.5 text-[#8FA8BE]">
                <Lock className="w-3.5 h-3.5 text-[#F96332]" />
                {t('Frozen', 'Frozen')}: {data?.kpis.frozen_accounts ?? 0}
              </span>
            </div>
            <span className="text-[#7D97AD]">
              {t(`+${data?.kpis.new_users_7d ?? 0} អ្នកប្រើថ្មី 7d`, `+${data?.kpis.new_users_7d ?? 0} new users (7d)`)}
            </span>
          </div>
        </div>

        {/* Activity Rings System Health & Queue Card */}
        <div className="lg:col-span-5 apple-surface rounded-[28px] p-6 flex flex-col justify-between gap-5">
          <div className="flex items-center justify-between">
            <div>
              <div className="text-xs font-semibold uppercase tracking-[0.08em] text-[#7D97AD]">
                {t('ការត្រួតពិនិត្យ & ហានិភ័យ', 'Risk & System Health')}
              </div>
              <div className="text-[15px] font-semibold text-white mt-0.5">
                {totalPendingQueues > 0
                  ? t(`រង់ចាំត្រួតពិនិត្យ ${totalPendingQueues} ករណី`, `${totalPendingQueues} items need review`)
                  : t('ស្ថានភាពល្អប្រសើរ', 'All queues clear')}
              </div>
            </div>
            <div
              className={`w-9 h-9 rounded-full flex items-center justify-center ${
                totalPendingQueues > 0
                  ? 'bg-[#F96332]/15 text-[#F96332]'
                  : 'bg-[#22C55E]/15 text-[#4ADE80]'
              }`}
            >
              {totalPendingQueues > 0 ? (
                <ShieldAlert className="w-4 h-4" />
              ) : (
                <CheckCircle2 className="w-4 h-4" />
              )}
            </div>
          </div>

          <div className="flex items-center gap-5">
            {/* Concentric SVG Activity Rings */}
            <div className="relative w-28 h-28 shrink-0 flex items-center justify-center">
              <svg className="w-28 h-28 -rotate-90" viewBox="0 0 112 112">
                <circle
                  cx="56"
                  cy="56"
                  r={outerR}
                  fill="none"
                  stroke="rgba(34, 197, 94, 0.16)"
                  strokeWidth="9"
                />
                <circle
                  cx="56"
                  cy="56"
                  r={outerR}
                  fill="none"
                  stroke="#22C55E"
                  strokeWidth="9"
                  strokeLinecap="round"
                  strokeDasharray={outerC}
                  strokeDashoffset={outerOffset}
                  className="transition-all duration-700"
                />
                <circle
                  cx="56"
                  cy="56"
                  r={innerR}
                  fill="none"
                  stroke="rgba(249, 99, 50, 0.18)"
                  strokeWidth="9"
                />
                <circle
                  cx="56"
                  cy="56"
                  r={innerR}
                  fill="none"
                  stroke="#F96332"
                  strokeWidth="9"
                  strokeLinecap="round"
                  strokeDasharray={innerC}
                  strokeDashoffset={innerOffset}
                  className="transition-all duration-700"
                />
              </svg>
              <div className="absolute inset-0 flex flex-col items-center justify-center tabular-nums">
                <span className="text-lg font-semibold text-white leading-none">
                  {totalPendingQueues}
                </span>
                <span className="text-[10px] text-[#7D97AD] mt-0.5">
                  {t('រង់ចាំ', 'Pending')}
                </span>
              </div>
            </div>

            {/* Interactive Queue Chips */}
            <div className="flex-1 space-y-2">
              <Link
                to="/kyc"
                className="flex items-center justify-between px-3 py-2 rounded-xl bg-[#16293D]/80 hover:bg-[#1D354E] border border-[#91C2E8]/12 text-xs transition-colors tabular-nums"
              >
                <span className="text-[#CBDCEB]">{t('KYC រង់ចាំ', 'Pending KYC')}</span>
                <span className="font-semibold text-[#38BDF8]">{data?.queues.pending_kyc ?? 0}</span>
              </Link>
              <Link
                to="/kyc"
                className="flex items-center justify-between px-3 py-2 rounded-xl bg-[#16293D]/80 hover:bg-[#1D354E] border border-[#91C2E8]/12 text-xs transition-colors tabular-nums"
              >
                <span className="text-[#CBDCEB]">{t('ប្តូរអត្តសញ្ញាណ', 'Identity Requests')}</span>
                <span className="font-semibold text-[#4ADE80]">
                  {data?.queues.pending_identity_changes ?? 0}
                </span>
              </Link>
              <Link
                to="/transfers"
                className="flex items-center justify-between px-3 py-2 rounded-xl bg-[#F96332]/12 hover:bg-[#F96332]/20 border border-[#F96332]/25 text-xs transition-colors tabular-nums"
              >
                <span className="text-[#FFD2C2]">{t('Fraud Alerts', 'Fraud Alerts')}</span>
                <span className="font-semibold text-[#FF8A5B]">
                  {data?.queues.open_fraud_alerts ?? 0}
                </span>
              </Link>
            </div>
          </div>
        </div>
      </div>

      {/* BENTO ROW 2: Control Center Trio (Users Ratio + Today's Transfers + 2x2 Quick Actions) */}
      <div className="grid grid-cols-1 md:grid-cols-12 gap-5">
        {/* Total Users + Visual Active Ratio */}
        <div className="md:col-span-4 apple-surface rounded-[26px] p-5 flex flex-col justify-between gap-4">
          <div className="flex items-center justify-between">
            <span className="text-[11px] font-semibold uppercase tracking-[0.06em] text-[#7D97AD]">
              {t('អ្នកប្រើប្រាស់សរុប', 'Total Users')}
            </span>
            <div className="w-9 h-9 rounded-full bg-[#29B6F6]/15 text-[#38BDF8] flex items-center justify-center">
              <Users className="w-[17px] h-[17px]" />
            </div>
          </div>

          <div className="space-y-3">
            <div className="flex items-baseline justify-between tabular-nums">
              <span className="text-[36px] font-semibold tracking-[-0.03em] text-white leading-none">
                {loading && !data ? '—' : totalUsers}
              </span>
              <span className="text-xs font-medium text-[#4ADE80]">{activeUserPct}% active</span>
            </div>
            <div className="h-2 rounded-full bg-[#193045] overflow-hidden flex">
              <div
                className="h-full bg-[#22C55E] rounded-full transition-all duration-700"
                style={{ width: `${activeUserPct}%` }}
              />
            </div>
          </div>

          <div className="flex items-center justify-between text-xs pt-2 border-t border-[#91C2E8]/[0.1] tabular-nums">
            <span className="text-[#4ADE80] font-medium">
              {t('Active', 'Active')}: {activeUsers}
            </span>
            <span className="text-[#FF8A5B] inline-flex items-center gap-1 font-medium">
              <Lock className="w-3 h-3" />
              {t('Locked', 'Locked')}: {data?.kpis.locked_users ?? 0}
            </span>
          </div>
        </div>

        {/* Today's Transfers */}
        <div className="md:col-span-4 apple-surface rounded-[26px] p-5 flex flex-col justify-between gap-4">
          <div className="flex items-center justify-between">
            <span className="text-[11px] font-semibold uppercase tracking-[0.06em] text-[#7D97AD]">
              {t('ការផ្ទេរប្រាក់ថ្ងៃនេះ', "Today's Transfers")}
            </span>
            <div className="w-9 h-9 rounded-full bg-[#F96332]/15 text-[#FF8A5B] flex items-center justify-center">
              <ArrowLeftRight className="w-[17px] h-[17px]" />
            </div>
          </div>

          <div className="space-y-1.5 tabular-nums">
            <div className="text-[36px] font-semibold tracking-[-0.03em] text-white leading-none">
              {loading && !data ? '—' : data?.kpis.today_tx_count ?? 0}
            </div>
            <div className="text-xs text-[#97AFC4]">
              {formatMoney(data?.kpis.today_usd ?? 0, 'USD')} •{' '}
              {formatMoney(data?.kpis.today_khr ?? 0, 'KHR')}
            </div>
          </div>

          <div className="flex items-center justify-between text-xs pt-2 border-t border-[#91C2E8]/[0.1] text-[#7D97AD] tabular-nums">
            <span>
              {t(`${days} ថ្ងៃចុងក្រោយ`, `Last ${days}d`)}: {data?.kpis.period_tx_count ?? 0}{' '}
              {t('ប្រតិបត្តិការ', 'txns')}
            </span>
            <Link to="/transfers" className="text-[#F96332] font-semibold hover:underline">
              {t('បើក', 'Open')}
            </Link>
          </div>
        </div>

        {/* Control Center 2x2 Quick Shortcuts */}
        <div className="md:col-span-4 apple-surface rounded-[26px] p-4 grid grid-cols-2 gap-2.5">
          <Link
            to="/users"
            className="rounded-[18px] bg-[#16293D]/75 hover:bg-[#29B6F6]/15 border border-[#91C2E8]/12 hover:border-[#29B6F6]/40 p-3 flex flex-col justify-between transition-all group"
          >
            <div className="w-8 h-8 rounded-full bg-[#29B6F6]/18 text-[#38BDF8] flex items-center justify-center">
              <Users className="w-4 h-4" />
            </div>
            <div className="text-xs font-semibold text-white mt-2 group-hover:text-[#67D3FF] truncate">
              {t('អ្នកប្រើប្រាស់', 'Users & Lock')}
            </div>
          </Link>

          <Link
            to="/kyc"
            className="rounded-[18px] bg-[#16293D]/75 hover:bg-[#22C55E]/15 border border-[#91C2E8]/12 hover:border-[#22C55E]/40 p-3 flex flex-col justify-between transition-all group"
          >
            <div className="w-8 h-8 rounded-full bg-[#22C55E]/18 text-[#4ADE80] flex items-center justify-center">
              <FileCheck2 className="w-4 h-4" />
            </div>
            <div className="text-xs font-semibold text-white mt-2 group-hover:text-[#86EFAC] truncate">
              {t('ពិនិត្យ KYC', 'KYC Queue')}
            </div>
          </Link>

          <Link
            to="/app-releases"
            className="rounded-[18px] bg-[#16293D]/75 hover:bg-[#F96332]/15 border border-[#91C2E8]/12 hover:border-[#F96332]/40 p-3 flex flex-col justify-between transition-all group"
          >
            <div className="w-8 h-8 rounded-full bg-[#F96332]/18 text-[#FF8A5B] flex items-center justify-center">
              <Rocket className="w-4 h-4" />
            </div>
            <div className="text-xs font-semibold text-white mt-2 group-hover:text-[#FFA480] truncate">
              {t('អាប់ដេត App', 'App Releases')}
            </div>
          </Link>

          <Link
            to="/audit"
            className="rounded-[18px] bg-[#16293D]/75 hover:bg-[#F59E0B]/15 border border-[#91C2E8]/12 hover:border-[#F59E0B]/40 p-3 flex flex-col justify-between transition-all group"
          >
            <div className="w-8 h-8 rounded-full bg-[#F59E0B]/18 text-[#FBBF24] flex items-center justify-center">
              <Activity className="w-4 h-4" />
            </div>
            <div className="text-xs font-semibold text-white mt-2 group-hover:text-[#FDE68A] truncate">
              {t('Audit Logs', 'Audit Logs')}
            </div>
          </Link>
        </div>
      </div>

      {/* BENTO ROW 3: Volume Analytics Chart */}
      <div className="apple-surface rounded-[28px] p-5 sm:p-6 space-y-5">
        <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3">
          <div className="flex items-center gap-3">
            <div className="w-9 h-9 rounded-full bg-[#29B6F6]/15 text-[#38BDF8] flex items-center justify-center shrink-0">
              <TrendingUp className="w-[18px] h-[18px]" />
            </div>
            <div>
              <h2 className="text-[16px] font-semibold tracking-tight text-white">
                {t('ទំហំប្រតិបត្តិការផ្ទេរប្រាក់ប្រចាំថ្ងៃ', 'Daily Transfer Volume')}
              </h2>
              <p className="text-xs text-[#7D97AD] tabular-nums mt-0.5">
                {t(
                  `សរុប ${days} ថ្ងៃ: ${formatMoney(data?.kpis.period_usd ?? 0, 'USD')} និង ${formatMoney(data?.kpis.period_khr ?? 0, 'KHR')}`,
                  `${days}d total: ${formatMoney(data?.kpis.period_usd ?? 0, 'USD')} • ${formatMoney(data?.kpis.period_khr ?? 0, 'KHR')}`
                )}
              </p>
            </div>
          </div>

          <div className="flex flex-wrap items-center gap-2">
            {/* Segmented Metric Control */}
            <div className="flex items-center bg-[#0B141E]/85 border border-[#91C2E8]/[0.14] rounded-full p-0.5 text-xs">
              <button
                type="button"
                onClick={() => setChartMetric('usd_volume')}
                className={`px-3 py-1 rounded-full font-semibold transition-all cursor-pointer ${
                  chartMetric === 'usd_volume'
                    ? 'bg-[#F96332] text-white shadow-xs'
                    : 'text-[#8FA8BE] hover:text-white'
                }`}
              >
                USD
              </button>
              <button
                type="button"
                onClick={() => setChartMetric('khr_volume')}
                className={`px-3 py-1 rounded-full font-semibold transition-all cursor-pointer ${
                  chartMetric === 'khr_volume'
                    ? 'bg-[#F96332] text-white shadow-xs'
                    : 'text-[#8FA8BE] hover:text-white'
                }`}
              >
                KHR
              </button>
              <button
                type="button"
                onClick={() => setChartMetric('tx_count')}
                className={`px-3 py-1 rounded-full font-semibold transition-all cursor-pointer ${
                  chartMetric === 'tx_count'
                    ? 'bg-[#F96332] text-white shadow-xs'
                    : 'text-[#8FA8BE] hover:text-white'
                }`}
              >
                {t('ចំនួនដង', 'Count')}
              </button>
            </div>

            {/* Segmented Range Control */}
            <div className="flex items-center bg-[#0B141E]/85 border border-[#91C2E8]/[0.14] rounded-full p-0.5 text-xs">
              {([7, 14, 30] as const).map((d) => (
                <button
                  key={d}
                  type="button"
                  onClick={() => setDays(d)}
                  className={`px-3 py-1 rounded-full font-semibold transition-all cursor-pointer ${
                    days === d
                      ? 'bg-[#1D354E] text-white'
                      : 'text-[#8FA8BE] hover:text-white'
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
                  <stop offset="5%" stopColor="#29B6F6" stopOpacity={0.38} />
                  <stop offset="95%" stopColor="#29B6F6" stopOpacity={0.0} />
                </linearGradient>
              </defs>
              <CartesianGrid strokeDasharray="3 3" vertical={false} stroke="rgba(145,194,232,0.08)" />
              <XAxis
                dataKey="label"
                stroke="#7D97AD"
                fontSize={11}
                tickLine={false}
                axisLine={false}
              />
              <YAxis
                stroke="#7D97AD"
                fontSize={11}
                tickLine={false}
                axisLine={false}
                width={56}
              />
              <Tooltip
                contentStyle={{
                  backgroundColor: 'rgba(13, 25, 38, 0.94)',
                  backdropFilter: 'blur(16px)',
                  border: '1px solid rgba(145, 194, 232, 0.18)',
                  borderRadius: '14px',
                  fontSize: '12px',
                  color: '#ECF3F9',
                  boxShadow: '0 12px 32px rgba(0,0,0,0.45)',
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
                stroke="#29B6F6"
                strokeWidth={3}
                fillOpacity={1}
                fill="url(#adminChartGrad)"
              />
            </AreaChart>
          </ResponsiveContainer>
        </div>
      </div>

      {/* BENTO ROW 4: Latest Transfers + Security Telemetry */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-5">
        {/* Recent Transfers */}
        <div className="apple-surface rounded-[26px] p-5 sm:p-6 space-y-4">
          <div className="flex items-center justify-between">
            <h2 className="text-[16px] font-semibold tracking-tight text-white">
              {t('ការផ្ទេរប្រាក់ចុងក្រោយ', 'Latest Transfers')}
            </h2>
            <Link
              to="/transfers"
              className="text-xs font-semibold text-[#F96332] hover:text-[#FF8A5B] transition-colors"
            >
              {t('មើលទាំងអស់', 'View all')} &rarr;
            </Link>
          </div>

          {!data?.recent_transfers?.length ? (
            <div className="py-10 text-center text-sm text-[#7D97AD]">
              {t('មិនទាន់មានប្រតិបត្តិការផ្ទេរប្រាក់នៅឡើយទេ', 'No transfers recorded yet')}
            </div>
          ) : (
            <div className="divide-y divide-[#91C2E8]/[0.08]">
              {data.recent_transfers.map((tx) => (
                <div
                  key={tx.id}
                  className="py-3 px-2.5 -mx-2.5 rounded-xl hover:bg-[#193046]/50 transition-colors flex items-center justify-between gap-3"
                >
                  <div className="min-w-0 flex items-center gap-3">
                    <div className="w-9 h-9 rounded-full bg-[#29B6F6]/15 border border-[#29B6F6]/25 flex items-center justify-center text-[#38BDF8] shrink-0">
                      <ArrowLeftRight className="w-4 h-4" />
                    </div>
                    <div className="min-w-0">
                      <div className="text-[13.5px] font-semibold text-white truncate">
                        {tx.sender_name} &rarr; {tx.recipient_name}
                      </div>
                      <div className="text-xs text-[#7D97AD] flex items-center gap-2 mt-0.5">
                        <span className="uppercase text-[10px] font-medium px-2 py-0.5 rounded-full bg-[#1A3147] text-[#CBE0F0]">
                          {tx.transfer_type}
                        </span>
                        <span className="truncate">{formatDateTime(tx.created_at)}</span>
                      </div>
                    </div>
                  </div>
                  <div className="text-right shrink-0 tabular-nums">
                    <div className="text-[14px] font-semibold text-[#4ADE80]">
                      {formatAmountFromMinor(tx.amount_minor, tx.currency)}
                    </div>
                    <div className="text-[11px] text-[#7D97AD] capitalize">{tx.status}</div>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>

        {/* Security & Fraud Feed */}
        <div className="apple-surface rounded-[26px] p-5 sm:p-6 space-y-4">
          <div className="flex items-center justify-between">
            <h2 className="text-[16px] font-semibold tracking-tight text-white">
              {t('សកម្មភាពសុវត្ថិភាព និងការដាស់តឿន', 'Security & Fraud Telemetry')}
            </h2>
            <Link
              to="/audit"
              className="text-xs font-semibold text-[#F96332] hover:text-[#FF8A5B] transition-colors"
            >
              {t('មើល Audit Logs', 'Audit Logs')} &rarr;
            </Link>
          </div>

          {!data?.recent_security?.length ? (
            <div className="py-10 text-center text-sm text-[#7D97AD]">
              {t('គ្មានព្រឹត្តិការណ៍សុវត្ថិភាពគួរឱ្យសង្ស័យទេ', 'No security events yet')}
            </div>
          ) : (
            <div className="divide-y divide-[#91C2E8]/[0.08]">
              {data.recent_security.map((ev) => {
                const isHigh = ev.severity === 'high' || ev.severity === 'critical';
                return (
                  <div
                    key={`${ev.source}-${ev.id}`}
                    className="py-3 px-2.5 -mx-2.5 rounded-xl hover:bg-[#193046]/50 transition-colors flex items-center justify-between gap-3"
                  >
                    <div className="min-w-0 flex items-center gap-3">
                      <span
                        className={`w-2.5 h-2.5 rounded-full shrink-0 ${
                          isHigh ? 'bg-[#F96332]' : 'bg-[#29B6F6]'
                        }`}
                      />
                      <div className="min-w-0">
                        <div className="text-[13.5px] font-semibold text-white truncate">
                          {ev.title}
                        </div>
                        <div className="text-xs text-[#7D97AD] mt-0.5 truncate">
                          {ev.user_name} • {formatDateTime(ev.created_at)}
                        </div>
                      </div>
                    </div>
                    <span
                      className={`px-2.5 py-0.5 rounded-full text-[10px] font-semibold uppercase tracking-wide shrink-0 ${
                        isHigh
                          ? 'bg-[#F96332]/15 text-[#FF8A5B] border border-[#F96332]/30'
                          : 'bg-[#29B6F6]/15 text-[#67D3FF] border border-[#29B6F6]/30'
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
