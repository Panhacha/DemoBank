import React, { useCallback, useEffect, useState } from 'react';
import {
  AlertCircle,
  Ban,
  CheckCircle2,
  CreditCard,
  Globe,
  Plus,
  RefreshCw,
  Search,
  ShieldCheck,
  ShoppingCart,
  SlidersHorizontal,
  Snowflake,
  X,
} from 'lucide-react';
import { formatMoney, getErrorMessage } from '../lib/formatters';
import { useI18n } from '../lib/i18n';
import { supabase } from '../lib/supabase';

interface BankCardItem {
  id: string;
  user_id: string;
  owner_name: string;
  owner_email: string | null;
  account_id: string | null;
  account_no: string | null;
  card_label: string;
  card_brand: 'VISA' | 'MASTERCARD' | 'CSS';
  card_type: 'virtual' | 'physical';
  card_last4: string;
  expiry_month: number;
  expiry_year: number;
  spending_limit_usd: number;
  online_payments_enabled: boolean;
  international_enabled: boolean;
  status: 'active' | 'frozen' | 'blocked';
  frozen_reason: string | null;
  created_at: string;
}

interface CustomerOption {
  id: string;
  full_name: string | null;
  email: string | null;
}

const STATUS_BADGE: Record<string, string> = {
  active: 'border-emerald-500/30 bg-emerald-500/15 text-emerald-300',
  frozen: 'border-sky-500/30 bg-sky-500/15 text-sky-300',
  blocked: 'border-rose-500/30 bg-rose-500/15 text-rose-300',
};

export const CardsPage: React.FC = () => {
  const { t } = useI18n();

  const [cards, setCards] = useState<BankCardItem[]>([]);
  const [customers, setCustomers] = useState<CustomerOption[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

  const [searchInput, setSearchInput] = useState('');
  const [searchQuery, setSearchQuery] = useState('');
  const [statusFilter, setStatusFilter] = useState<'all' | 'active' | 'frozen' | 'blocked'>('all');

  const [showIssueModal, setShowIssueModal] = useState(false);
  const [issueUserId, setIssueUserId] = useState('');
  const [issueLabel, setIssueLabel] = useState('Demo Virtual Card');
  const [issueBrand, setIssueBrand] = useState<'VISA' | 'MASTERCARD' | 'CSS'>('VISA');
  const [issueType, setIssueType] = useState<'virtual' | 'physical'>('virtual');
  const [issueLimit, setIssueLimit] = useState('2000');
  const [submitting, setSubmitting] = useState(false);

  const [limitCard, setLimitCard] = useState<BankCardItem | null>(null);
  const [limitInput, setLimitInput] = useState('');

  const loadCards = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const { data, error: rpcError } = await supabase.rpc('admin_list_cards', {
        p_search: searchQuery.trim() || null,
        p_status: statusFilter,
        p_limit: 100,
      });
      if (rpcError) throw rpcError;
      setCards((data ?? []) as BankCardItem[]);
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to load cards'));
    } finally {
      setLoading(false);
    }
  }, [searchQuery, statusFilter]);

  const loadCustomers = useCallback(async () => {
    try {
      const { data } = await supabase.rpc('admin_list_users', {
        p_search: null,
        p_status_filter: 'all',
        p_limit: 100,
        p_offset: 0,
      });
      const list = (data as { users?: CustomerOption[] } | null)?.users ?? [];
      if (Array.isArray(list)) {
        setCustomers(list);
        if (!issueUserId && list.length > 0) {
          setIssueUserId(list[0].id);
        }
      }
    } catch {
      // Non-fatal: customer picker falls back if admin_list_users fails
    }
  }, [issueUserId]);

  useEffect(() => {
    void loadCards();
  }, [loadCards]);

  useEffect(() => {
    void loadCustomers();
  }, [loadCustomers]);

  const handleIssueCard = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!issueUserId) return;
    setSubmitting(true);
    setError(null);
    setNotice(null);
    try {
      const parsedLimit = Number(issueLimit);
      const { error: rpcError } = await supabase.rpc('admin_issue_demo_card', {
        p_user_id: issueUserId,
        p_card_label: issueLabel.trim() || 'Demo Card',
        p_card_brand: issueBrand,
        p_card_type: issueType,
        p_spending_limit_usd: Number.isFinite(parsedLimit) && parsedLimit > 0 ? parsedLimit : 2000,
      });
      if (rpcError) throw rpcError;
      setNotice(t('បានចេញកាត Demo ថ្មីរួចរាល់', 'Demo card issued successfully'));
      setShowIssueModal(false);
      await loadCards();
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to issue demo card'));
    } finally {
      setSubmitting(false);
    }
  };

  const handleUpdateCard = async (
    card: BankCardItem,
    patch: {
      p_status?: 'active' | 'frozen' | 'blocked';
      p_reason?: string;
      p_online_enabled?: boolean;
      p_intl_enabled?: boolean;
      p_spending_limit_usd?: number;
    }
  ) => {
    setSubmitting(true);
    setError(null);
    setNotice(null);
    try {
      const { error: rpcError } = await supabase.rpc('admin_update_card_control', {
        p_card_id: card.id,
        p_status: patch.p_status ?? null,
        p_reason: patch.p_reason ?? null,
        p_online_enabled: patch.p_online_enabled ?? null,
        p_intl_enabled: patch.p_intl_enabled ?? null,
        p_spending_limit_usd: patch.p_spending_limit_usd ?? null,
      });
      if (rpcError) throw rpcError;
      setNotice(
        t(
          `បានធ្វើបច្ចុប្បន្នភាពកាត **** ${card.card_last4} រួចរាល់`,
          `Updated card **** ${card.card_last4}`
        )
      );
      await loadCards();
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to update card control'));
    } finally {
      setSubmitting(false);
    }
  };

  const handleSaveLimit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!limitCard) return;
    const val = Number(limitInput);
    if (!Number.isFinite(val) || val <= 0) {
      setError(t('សូមបញ្ចូលកម្រិតចំណាយត្រឹមត្រូវ (> 0)', 'Please enter a valid spending limit (> 0)'));
      return;
    }
    await handleUpdateCard(limitCard, { p_spending_limit_usd: val });
    setLimitCard(null);
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h1 className="text-xl font-bold text-white">
            {t('ការគ្រប់គ្រងកាតធនាគារ (Card Control)', 'Bank Cards Control')}
          </h1>
          <p className="mt-1 text-sm text-slate-400">
            {t(
              'ចេញកាត Demo VISA/Mastercard/CSS, បង្កក (Freeze), បិទកាត និងកំណត់កម្រិតចំណាយ',
              'Issue demo VISA/Mastercard/CSS cards, freeze/block cards, toggle channels and adjust limits'
            )}
          </p>
        </div>

        <div className="flex items-center gap-2.5">
          <button
            type="button"
            onClick={() => void loadCards()}
            disabled={loading}
            className="inline-flex items-center gap-2 rounded-xl border border-slate-700/80 bg-[#0E1628] px-4 py-2 text-xs font-medium text-slate-200 hover:border-sky-500/40 disabled:opacity-50"
          >
            <RefreshCw className={`h-4 w-4 ${loading ? 'animate-spin' : ''}`} />
            {t('ផ្ទុកឡើងវិញ', 'Refresh')}
          </button>

          <button
            type="button"
            onClick={() => setShowIssueModal(true)}
            className="inline-flex items-center gap-2 rounded-xl bg-sky-500 px-4 py-2 text-xs font-semibold text-white hover:bg-sky-400"
          >
            <Plus className="h-4 w-4" />
            {t('ចេញកាត Demo ថ្មី', 'Issue Demo Card')}
          </button>
        </div>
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

      <div className="flex flex-col gap-3 rounded-2xl border border-slate-800/80 bg-[#0B1220] p-4 sm:flex-row sm:items-center sm:justify-between">
        <form
          onSubmit={(e) => {
            e.preventDefault();
            setSearchQuery(searchInput);
          }}
          className="flex flex-1 items-center gap-2"
        >
          <div className="relative flex-1">
            <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-400" />
            <input
              type="text"
              value={searchInput}
              onChange={(e) => setSearchInput(e.target.value)}
              placeholder={t('ស្វែងរកតាមឈ្មោះម្ចាស់ អ៊ីមែល ឬលេខ 4 ខ្ទង់ចុងក្រោយ...', 'Search owner name, email, or last 4 digits...')}
              className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] py-2 pl-9 pr-3 text-sm text-white placeholder-slate-500 focus:border-sky-500 focus:outline-none"
            />
          </div>
          <button
            type="submit"
            className="rounded-xl bg-sky-500/20 px-4 py-2 text-xs font-semibold text-sky-300 hover:bg-sky-500/30"
          >
            {t('ស្វែងរក', 'Search')}
          </button>
        </form>

        <div className="flex flex-wrap items-center gap-1.5">
          {(['all', 'active', 'frozen', 'blocked'] as const).map((st) => (
            <button
              key={st}
              type="button"
              onClick={() => setStatusFilter(st)}
              className={`rounded-xl px-3 py-1.5 text-xs font-medium capitalize transition ${
                statusFilter === st
                  ? 'bg-sky-500 text-white'
                  : 'border border-slate-700/80 bg-[#070B14] text-slate-300 hover:text-white'
              }`}
            >
              {st === 'all' ? t('ទាំងអស់', 'All') : st}
            </button>
          ))}
        </div>
      </div>

      {loading ? (
        <div className="rounded-2xl border border-slate-800/80 bg-[#0B1220] p-10 text-center text-sm text-slate-400">
          {t('កំពុងទាញយកបញ្ជីកាត...', 'Loading cards...')}
        </div>
      ) : cards.length === 0 ? (
        <div className="rounded-2xl border border-slate-800/80 bg-[#0B1220] p-10 text-center text-sm text-slate-400">
          {t('មិនទាន់មានកាតទេ — ចុច "ចេញកាត Demo ថ្មី" ដើម្បីបង្កើត', 'No cards yet — click "Issue Demo Card" to create one.')}
        </div>
      ) : (
        <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-3">
          {cards.map((card) => (
            <div
              key={card.id}
              className="flex flex-col justify-between rounded-2xl border border-slate-800/80 bg-[#0B1220] p-5"
            >
              <div>
                <div className="flex items-start justify-between gap-2">
                  <div>
                    <div className="flex items-center gap-2">
                      <CreditCard className="h-4 w-4 text-sky-400" />
                      <span className="text-xs font-bold tracking-wider text-sky-300">
                        {card.card_brand} • {card.card_type.toUpperCase()}
                      </span>
                    </div>
                    <h3 className="mt-1 text-base font-semibold text-white">{card.card_label}</h3>
                  </div>

                  <span
                    className={`rounded-full border px-2.5 py-0.5 text-[11px] font-semibold uppercase ${
                      STATUS_BADGE[card.status] ?? STATUS_BADGE.frozen
                    }`}
                  >
                    {card.status}
                  </span>
                </div>

                <div className="mt-4 rounded-xl border border-slate-800 bg-[#070B14] p-3.5">
                  <div className="font-mono text-lg font-semibold tracking-widest text-white">
                    •••• •••• •••• {card.card_last4}
                  </div>
                  <div className="mt-2 flex items-center justify-between text-xs text-slate-400">
                    <span>{card.owner_name}</span>
                    <span>
                      EXP {String(card.expiry_month).padStart(2, '0')}/{String(card.expiry_year).slice(-2)}
                    </span>
                  </div>
                  <div className="mt-1 truncate text-[11px] text-slate-500">
                    {card.owner_email ?? '-'} {card.account_no ? `• ${card.account_no}` : ''}
                  </div>
                </div>

                <div className="mt-3 flex items-center justify-between text-xs">
                  <span className="text-slate-400">{t('កម្រិតចំណាយប្រចាំថ្ងៃ', 'Daily Spending Limit')}</span>
                  <button
                    type="button"
                    onClick={() => {
                      setLimitCard(card);
                      setLimitInput(String(card.spending_limit_usd));
                    }}
                    className="inline-flex items-center gap-1 font-semibold text-sky-300 hover:text-sky-200"
                  >
                    {formatMoney(card.spending_limit_usd, 'USD')}
                    <SlidersHorizontal className="h-3.5 w-3.5" />
                  </button>
                </div>

                <div className="mt-3 grid grid-cols-2 gap-2">
                  <button
                    type="button"
                    disabled={submitting}
                    onClick={() =>
                      void handleUpdateCard(card, {
                        p_online_enabled: !card.online_payments_enabled,
                      })
                    }
                    className={`flex items-center justify-center gap-1.5 rounded-xl border px-2.5 py-2 text-xs font-medium ${
                      card.online_payments_enabled
                        ? 'border-emerald-500/30 bg-emerald-500/10 text-emerald-300'
                        : 'border-slate-700/80 bg-[#070B14] text-slate-400'
                    }`}
                  >
                    <ShoppingCart className="h-3.5 w-3.5" />
                    {t('អនឡាញ', 'Online')}: {card.online_payments_enabled ? 'ON' : 'OFF'}
                  </button>

                  <button
                    type="button"
                    disabled={submitting}
                    onClick={() =>
                      void handleUpdateCard(card, {
                        p_intl_enabled: !card.international_enabled,
                      })
                    }
                    className={`flex items-center justify-center gap-1.5 rounded-xl border px-2.5 py-2 text-xs font-medium ${
                      card.international_enabled
                        ? 'border-emerald-500/30 bg-emerald-500/10 text-emerald-300'
                        : 'border-slate-700/80 bg-[#070B14] text-slate-400'
                    }`}
                  >
                    <Globe className="h-3.5 w-3.5" />
                    {t('អន្តរជាតិ', 'Intl')}: {card.international_enabled ? 'ON' : 'OFF'}
                  </button>
                </div>
              </div>

              <div className="mt-4 flex items-center gap-2 border-t border-slate-800/80 pt-3">
                {card.status !== 'active' && (
                  <button
                    type="button"
                    disabled={submitting}
                    onClick={() => void handleUpdateCard(card, { p_status: 'active' })}
                    className="inline-flex flex-1 items-center justify-center gap-1.5 rounded-xl border border-emerald-500/40 bg-emerald-500/10 px-3 py-2 text-xs font-semibold text-emerald-300 hover:bg-emerald-500/20 disabled:opacity-50"
                  >
                    <ShieldCheck className="h-3.5 w-3.5" />
                    {t('បើកដំណើរការ', 'Activate')}
                  </button>
                )}
                {card.status !== 'frozen' && (
                  <button
                    type="button"
                    disabled={submitting}
                    onClick={() =>
                      void handleUpdateCard(card, {
                        p_status: 'frozen',
                        p_reason: 'Frozen by Web Admin',
                      })
                    }
                    className="inline-flex flex-1 items-center justify-center gap-1.5 rounded-xl border border-sky-500/40 bg-sky-500/10 px-3 py-2 text-xs font-semibold text-sky-300 hover:bg-sky-500/20 disabled:opacity-50"
                  >
                    <Snowflake className="h-3.5 w-3.5" />
                    {t('បង្កក', 'Freeze')}
                  </button>
                )}
                {card.status !== 'blocked' && (
                  <button
                    type="button"
                    disabled={submitting}
                    onClick={() =>
                      void handleUpdateCard(card, {
                        p_status: 'blocked',
                        p_reason: 'Blocked by Web Admin',
                      })
                    }
                    className="inline-flex flex-1 items-center justify-center gap-1.5 rounded-xl border border-rose-500/40 bg-rose-500/10 px-3 py-2 text-xs font-semibold text-rose-300 hover:bg-rose-500/20 disabled:opacity-50"
                  >
                    <Ban className="h-3.5 w-3.5" />
                    {t('បិទកាត', 'Block')}
                  </button>
                )}
              </div>
            </div>
          ))}
        </div>
      )}

      {showIssueModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4">
          <div className="w-full max-w-md rounded-2xl border border-slate-700/80 bg-[#0B1220] p-6">
            <div className="mb-4 flex items-center justify-between">
              <h2 className="text-base font-semibold text-white">
                {t('ចេញកាត Demo ថ្មី', 'Issue New Demo Card')}
              </h2>
              <button
                type="button"
                onClick={() => setShowIssueModal(false)}
                className="rounded-lg p-1 text-slate-400 hover:bg-slate-800 hover:text-white"
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            <form onSubmit={(e) => void handleIssueCard(e)} className="space-y-4">
              <div>
                <label className="mb-1.5 block text-xs font-medium text-slate-300">
                  {t('ជ្រើសរើសអតិថិជន', 'Select Customer')}
                </label>
                <select
                  required
                  value={issueUserId}
                  onChange={(e) => setIssueUserId(e.target.value)}
                  className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
                >
                  {customers.map((c) => (
                    <option key={c.id} value={c.id}>
                      {(c.full_name || 'Customer') + (c.email ? ` (${c.email})` : '')}
                    </option>
                  ))}
                </select>
              </div>

              <div>
                <label className="mb-1.5 block text-xs font-medium text-slate-300">
                  {t('ឈ្មោះសម្គាល់កាត', 'Card Label')}
                </label>
                <input
                  type="text"
                  required
                  value={issueLabel}
                  onChange={(e) => setIssueLabel(e.target.value)}
                  className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
                />
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="mb-1.5 block text-xs font-medium text-slate-300">
                    {t('ម៉ាកកាត', 'Brand')}
                  </label>
                  <select
                    value={issueBrand}
                    onChange={(e) => setIssueBrand(e.target.value as 'VISA' | 'MASTERCARD' | 'CSS')}
                    className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
                  >
                    <option value="VISA">VISA</option>
                    <option value="MASTERCARD">MASTERCARD</option>
                    <option value="CSS">CSS</option>
                  </select>
                </div>

                <div>
                  <label className="mb-1.5 block text-xs font-medium text-slate-300">
                    {t('ប្រភេទ', 'Type')}
                  </label>
                  <select
                    value={issueType}
                    onChange={(e) => setIssueType(e.target.value as 'virtual' | 'physical')}
                    className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
                  >
                    <option value="virtual">Virtual</option>
                    <option value="physical">Physical</option>
                  </select>
                </div>
              </div>

              <div>
                <label className="mb-1.5 block text-xs font-medium text-slate-300">
                  {t('កម្រិតចំណាយ (USD)', 'Spending Limit (USD)')}
                </label>
                <input
                  type="number"
                  min={1}
                  step="1"
                  required
                  value={issueLimit}
                  onChange={(e) => setIssueLimit(e.target.value)}
                  className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
                />
              </div>

              <div className="flex justify-end gap-2 pt-2">
                <button
                  type="button"
                  onClick={() => setShowIssueModal(false)}
                  className="rounded-xl border border-slate-700/80 px-4 py-2 text-xs font-medium text-slate-300 hover:text-white"
                >
                  {t('បោះបង់', 'Cancel')}
                </button>
                <button
                  type="submit"
                  disabled={submitting || !issueUserId}
                  className="rounded-xl bg-sky-500 px-5 py-2 text-xs font-semibold text-white hover:bg-sky-400 disabled:opacity-50"
                >
                  {submitting ? t('កំពុងចេញកាត...', 'Issuing...') : t('ចេញកាតឥឡូវ', 'Issue Card')}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {limitCard && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4">
          <div className="w-full max-w-sm rounded-2xl border border-slate-700/80 bg-[#0B1220] p-6">
            <div className="mb-4 flex items-center justify-between">
              <h2 className="text-base font-semibold text-white">
                {t('កែប្រែកម្រិតចំណាយ', 'Update Spending Limit')}
              </h2>
              <button
                type="button"
                onClick={() => setLimitCard(null)}
                className="rounded-lg p-1 text-slate-400 hover:bg-slate-800 hover:text-white"
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            <form onSubmit={(e) => void handleSaveLimit(e)} className="space-y-4">
              <p className="text-xs text-slate-400">
                {limitCard.card_label} (•••• {limitCard.card_last4})
              </p>
              <input
                type="number"
                min={1}
                step="1"
                required
                value={limitInput}
                onChange={(e) => setLimitInput(e.target.value)}
                className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3.5 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
              />
              <div className="flex justify-end gap-2">
                <button
                  type="button"
                  onClick={() => setLimitCard(null)}
                  className="rounded-xl border border-slate-700/80 px-4 py-2 text-xs font-medium text-slate-300 hover:text-white"
                >
                  {t('បោះបង់', 'Cancel')}
                </button>
                <button
                  type="submit"
                  disabled={submitting}
                  className="rounded-xl bg-sky-500 px-5 py-2 text-xs font-semibold text-white hover:bg-sky-400 disabled:opacity-50"
                >
                  {t('រក្សាទុក', 'Save')}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
};

