import React, { useCallback, useEffect, useState } from 'react';
import {
  AlertCircle,
  CheckCircle2,
  PiggyBank,
  RefreshCw,
  Repeat,
  Target,
  WalletCards,
} from 'lucide-react';
import { formatAmountFromMinor, formatDateTime, formatMoney, getErrorMessage } from '../lib/formatters';
import { useI18n } from '../lib/i18n';
import { supabase } from '../lib/supabase';

interface SavingsProductItem {
  id: string;
  code: string;
  name_km: string;
  name_en: string;
  currency: string;
  annual_rate_bp: number;
  min_opening_minor: number;
  min_balance_minor: number;
  interest_payout: string;
  is_active: boolean;
}

interface SavingsAccountItem {
  account_id: string;
  owner_name: string;
  owner_email: string | null;
  account_no: string | null;
  currency: string;
  balance: number;
  status: string;
  product_code: string | null;
  product_name_en: string | null;
  annual_rate_bp: number | null;
  accrued_interest_minor: number;
  opened_at: string;
}

interface SavingsGoalItem {
  id: string;
  user_id: string;
  owner_name: string;
  owner_email: string | null;
  name: string;
  currency: string;
  target_minor: number;
  saved_minor: number;
  status: string;
  deadline: string | null;
  created_at: string;
}

interface AutoSaveRuleItem {
  id: string;
  owner_name: string;
  goal_name: string | null;
  currency: string | null;
  type: string;
  amount_minor: number;
  percent_bp: number;
  frequency: string;
  status: string;
  last_status: string | null;
  next_run_at: string | null;
}

interface BudgetItem {
  id: string;
  owner_name: string;
  category_name: string;
  month: string;
  currency: string;
  limit_minor: number;
  alert_percent: number;
  rollover: boolean;
}

interface SavingsOverviewPayload {
  products: SavingsProductItem[];
  accounts: SavingsAccountItem[];
  goals: SavingsGoalItem[];
  auto_save_rules: AutoSaveRuleItem[];
  budgets: BudgetItem[];
}

type SavingsTab = 'products' | 'accounts' | 'goals' | 'autosave' | 'budgets';

export const SavingsGoalsPage: React.FC = () => {
  const { t, locale } = useI18n();
  const [tab, setTab] = useState<SavingsTab>('products');
  const [data, setData] = useState<SavingsOverviewPayload>({
    products: [],
    accounts: [],
    goals: [],
    auto_save_rules: [],
    budgets: [],
  });
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const [busyId, setBusyId] = useState<string | null>(null);

  const loadData = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const { data: res, error: rpcError } = await supabase.rpc('admin_list_savings_overview');
      if (rpcError) throw rpcError;
      const payload = (res ?? {}) as Partial<SavingsOverviewPayload>;
      setData({
        products: payload.products ?? [],
        accounts: payload.accounts ?? [],
        goals: payload.goals ?? [],
        auto_save_rules: payload.auto_save_rules ?? [],
        budgets: payload.budgets ?? [],
      });
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to load savings overview'));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void loadData();
  }, [loadData]);

  const handleToggleProduct = async (product: SavingsProductItem) => {
    setBusyId(product.id);
    setError(null);
    setNotice(null);
    try {
      const { error: rpcError } = await supabase.rpc('admin_toggle_savings_product', {
        p_product_id: product.id,
        p_is_active: !product.is_active,
      });
      if (rpcError) throw rpcError;
      setNotice(
        t(
          `បានកែប្រែស្ថានភាពផលិតផលសន្សំ ${product.code} រួចរាល់`,
          `Updated savings product ${product.code}`
        )
      );
      await loadData();
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to update product'));
    } finally {
      setBusyId(null);
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h1 className="text-xl font-bold text-white">
            {t('ប្រាក់សន្សំ គោលដៅ & ថវិកា (Savings & Budgets)', 'Savings, Goals & Budgets')}
          </h1>
          <p className="mt-1 text-sm text-slate-400">
            {t(
              'គ្រប់គ្រងផលិតផលប្រាក់សន្សំ គណនីសន្សំ គោលដៅ Auto-Save និងកញ្ចប់ថវិការបស់អតិថិជន',
              'Manage savings products, accounts, goals, auto-save rules and customer budgets'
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

      {/* Summary strip */}
      <div className="grid grid-cols-2 gap-3 lg:grid-cols-5">
        {[
          { key: 'products' as const, labelKm: 'ផលិតផលសន្សំ', labelEn: 'Products', count: data.products.length, icon: PiggyBank },
          { key: 'accounts' as const, labelKm: 'គណនីសន្សំ', labelEn: 'Savings Accounts', count: data.accounts.length, icon: WalletCards },
          { key: 'goals' as const, labelKm: 'គោលដៅសន្សំ', labelEn: 'Savings Goals', count: data.goals.length, icon: Target },
          { key: 'autosave' as const, labelKm: 'Auto-Save Rules', labelEn: 'Auto-Save Rules', count: data.auto_save_rules.length, icon: Repeat },
          { key: 'budgets' as const, labelKm: 'កញ្ចប់ថវិកា', labelEn: 'Budgets', count: data.budgets.length, icon: WalletCards },
        ].map((item) => {
          const Icon = item.icon;
          const active = tab === item.key;
          return (
            <button
              key={item.key}
              type="button"
              onClick={() => setTab(item.key)}
              className={`rounded-2xl border p-4 text-left transition ${
                active
                  ? 'border-sky-500/50 bg-sky-500/15'
                  : 'border-slate-800/80 bg-[#0B1220] hover:border-slate-700'
              }`}
            >
              <div className="flex items-center justify-between text-xs text-slate-400">
                <span>{t(item.labelKm, item.labelEn)}</span>
                <Icon className={`h-4 w-4 ${active ? 'text-sky-400' : 'text-slate-500'}`} />
              </div>
              <div className="mt-2 text-2xl font-bold text-white">{item.count}</div>
            </button>
          );
        })}
      </div>

      {/* Active tab table */}
      <div className="overflow-hidden rounded-2xl border border-slate-800/80 bg-[#0B1220]">
        {loading ? (
          <div className="p-10 text-center text-sm text-slate-400">
            {t('កំពុងទាញយកទិន្នន័យ...', 'Loading savings & budget data...')}
          </div>
        ) : tab === 'products' ? (
          data.products.length === 0 ? (
            <div className="p-10 text-center text-sm text-slate-400">
              {t('មិនទាន់មានតារាង savings_products នៅក្នុង Database ទេ', 'No savings products found in database.')}
            </div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-left text-sm">
                <thead className="border-b border-slate-800/80 bg-[#0E1628] text-xs uppercase text-slate-400">
                  <tr>
                    <th className="px-5 py-3">{t('កូដ & ឈ្មោះ', 'Code & Name')}</th>
                    <th className="px-5 py-3">{t('រូបិយប័ណ្ណ', 'Currency')}</th>
                    <th className="px-5 py-3">{t('ការប្រាក់ប្រចាំឆ្នាំ', 'APR')}</th>
                    <th className="px-5 py-3">{t('ទូទាត់ការប្រាក់', 'Payout')}</th>
                    <th className="px-5 py-3">{t('ស្ថានភាព', 'Status')}</th>
                    <th className="px-5 py-3 text-right">{t('សកម្មភាព', 'Action')}</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-800/60">
                  {data.products.map((p) => (
                    <tr key={p.id} className="hover:bg-[#0E1628]/70">
                      <td className="px-5 py-3.5">
                        <div className="font-medium text-white">
                          {locale === 'km' ? p.name_km : p.name_en}
                        </div>
                        <div className="font-mono text-xs text-slate-400">{p.code}</div>
                      </td>
                      <td className="px-5 py-3.5 text-slate-300">{p.currency}</td>
                      <td className="px-5 py-3.5 font-semibold text-emerald-300">
                        {(p.annual_rate_bp / 100).toFixed(2)}%
                      </td>
                      <td className="px-5 py-3.5 capitalize text-slate-300">{p.interest_payout}</td>
                      <td className="px-5 py-3.5">
                        <span
                          className={`rounded-full px-2.5 py-0.5 text-xs font-medium ${
                            p.is_active
                              ? 'border border-emerald-500/30 bg-emerald-500/15 text-emerald-300'
                              : 'border border-rose-500/30 bg-rose-500/15 text-rose-300'
                          }`}
                        >
                          {p.is_active ? 'Active' : 'Inactive'}
                        </span>
                      </td>
                      <td className="px-5 py-3.5 text-right">
                        <button
                          type="button"
                          disabled={busyId === p.id}
                          onClick={() => void handleToggleProduct(p)}
                          className="rounded-lg border border-sky-500/40 bg-sky-500/10 px-3 py-1 text-xs font-medium text-sky-300 hover:bg-sky-500/20 disabled:opacity-50"
                        >
                          {p.is_active ? t('បិទ', 'Disable') : t('បើក', 'Enable')}
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )
        ) : tab === 'accounts' ? (
          data.accounts.length === 0 ? (
            <div className="p-10 text-center text-sm text-slate-400">
              {t('មិនមានគណនីសន្សំទេ', 'No savings accounts found')}
            </div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-left text-sm">
                <thead className="border-b border-slate-800/80 bg-[#0E1628] text-xs uppercase text-slate-400">
                  <tr>
                    <th className="px-5 py-3">{t('អតិថិជន', 'Owner')}</th>
                    <th className="px-5 py-3">{t('គណនី & ផលិតផល', 'Account & Product')}</th>
                    <th className="px-5 py-3">{t('សមតុល្យ', 'Balance')}</th>
                    <th className="px-5 py-3">{t('ការប្រាក់កើនឡើង', 'Accrued Interest')}</th>
                    <th className="px-5 py-3">{t('ថ្ងៃបើក', 'Opened')}</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-800/60">
                  {data.accounts.map((a) => (
                    <tr key={a.account_id} className="hover:bg-[#0E1628]/70">
                      <td className="px-5 py-3.5">
                        <div className="font-medium text-white">{a.owner_name}</div>
                        <div className="text-xs text-slate-400">{a.owner_email ?? '-'}</div>
                      </td>
                      <td className="px-5 py-3.5">
                        <div className="font-mono text-xs text-sky-300">{a.account_no ?? '-'}</div>
                        <div className="text-xs text-slate-400">
                          {a.product_name_en ?? a.product_code ?? '-'}
                        </div>
                      </td>
                      <td className="px-5 py-3.5 font-semibold text-white">
                        {formatMoney(a.balance, a.currency)}
                      </td>
                      <td className="px-5 py-3.5 text-emerald-300">
                        {formatAmountFromMinor(a.accrued_interest_minor || 0, a.currency)}
                      </td>
                      <td className="px-5 py-3.5 text-xs text-slate-400">
                        {formatDateTime(a.opened_at)}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )
        ) : tab === 'goals' ? (
          data.goals.length === 0 ? (
            <div className="p-10 text-center text-sm text-slate-400">
              {t('មិនមានគោលដៅសន្សំទេ', 'No savings goals found')}
            </div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-left text-sm">
                <thead className="border-b border-slate-800/80 bg-[#0E1628] text-xs uppercase text-slate-400">
                  <tr>
                    <th className="px-5 py-3">{t('គោលដៅ', 'Goal')}</th>
                    <th className="px-5 py-3">{t('អតិថិជន', 'Owner')}</th>
                    <th className="px-5 py-3">{t('សន្សំបាន / គោលដៅ', 'Saved / Target')}</th>
                    <th className="px-5 py-3">{t('ស្ថានភាព', 'Status')}</th>
                    <th className="px-5 py-3">{t('កាលបរិច្ឆេទ', 'Deadline')}</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-800/60">
                  {data.goals.map((g) => (
                    <tr key={g.id} className="hover:bg-[#0E1628]/70">
                      <td className="px-5 py-3.5 font-medium text-white">{g.name}</td>
                      <td className="px-5 py-3.5">
                        <div className="text-slate-200">{g.owner_name}</div>
                        <div className="text-xs text-slate-400">{g.owner_email ?? '-'}</div>
                      </td>
                      <td className="px-5 py-3.5 text-xs">
                        <span className="font-semibold text-emerald-300">
                          {formatAmountFromMinor(g.saved_minor, g.currency)}
                        </span>{' '}
                        <span className="text-slate-400">
                          / {formatAmountFromMinor(g.target_minor, g.currency)}
                        </span>
                      </td>
                      <td className="px-5 py-3.5 uppercase text-xs text-sky-300">{g.status}</td>
                      <td className="px-5 py-3.5 text-xs text-slate-400">{g.deadline ?? '-'}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )
        ) : tab === 'autosave' ? (
          data.auto_save_rules.length === 0 ? (
            <div className="p-10 text-center text-sm text-slate-400">
              {t('មិនមាន Auto-Save rules ទេ', 'No auto-save rules found')}
            </div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full text-left text-sm">
                <thead className="border-b border-slate-800/80 bg-[#0E1628] text-xs uppercase text-slate-400">
                  <tr>
                    <th className="px-5 py-3">{t('អតិថិជន & គោលដៅ', 'Owner & Goal')}</th>
                    <th className="px-5 py-3">{t('ប្រភេទ', 'Type')}</th>
                    <th className="px-5 py-3">{t('ចំនួន / %', 'Amount / %')}</th>
                    <th className="px-5 py-3">{t('ភាពញឹកញាប់', 'Frequency')}</th>
                    <th className="px-5 py-3">{t('ស្ថានភាព', 'Status')}</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-800/60">
                  {data.auto_save_rules.map((r) => (
                    <tr key={r.id} className="hover:bg-[#0E1628]/70">
                      <td className="px-5 py-3.5">
                        <div className="font-medium text-white">{r.owner_name}</div>
                        <div className="text-xs text-slate-400">{r.goal_name ?? '-'}</div>
                      </td>
                      <td className="px-5 py-3.5 text-xs uppercase text-sky-300">{r.type}</td>
                      <td className="px-5 py-3.5 text-slate-200">
                        {r.type === 'percent_of_income'
                          ? `${(r.percent_bp / 100).toFixed(2)}%`
                          : formatAmountFromMinor(r.amount_minor, r.currency ?? 'USD')}
                      </td>
                      <td className="px-5 py-3.5 capitalize text-slate-300">{r.frequency}</td>
                      <td className="px-5 py-3.5 uppercase text-xs text-emerald-300">{r.status}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )
        ) : data.budgets.length === 0 ? (
          <div className="p-10 text-center text-sm text-slate-400">
            {t('មិនមានកញ្ចប់ថវិកាទេ', 'No budgets found')}
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left text-sm">
              <thead className="border-b border-slate-800/80 bg-[#0E1628] text-xs uppercase text-slate-400">
                <tr>
                  <th className="px-5 py-3">{t('អតិថិជន', 'Owner')}</th>
                  <th className="px-5 py-3">{t('ប្រភេទចំណាយ', 'Category')}</th>
                  <th className="px-5 py-3">{t('ខែ', 'Month')}</th>
                  <th className="px-5 py-3">{t('កម្រិតកំណត់', 'Limit')}</th>
                  <th className="px-5 py-3">{t('ដាស់តឿន %', 'Alert %')}</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-800/60">
                {data.budgets.map((b) => (
                  <tr key={b.id} className="hover:bg-[#0E1628]/70">
                    <td className="px-5 py-3.5 font-medium text-white">{b.owner_name}</td>
                    <td className="px-5 py-3.5 text-slate-300">{b.category_name}</td>
                    <td className="px-5 py-3.5 font-mono text-xs text-slate-400">{b.month}</td>
                    <td className="px-5 py-3.5 font-semibold text-white">
                      {formatAmountFromMinor(b.limit_minor, b.currency)}
                    </td>
                    <td className="px-5 py-3.5 text-sky-300">{b.alert_percent}%</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
};

