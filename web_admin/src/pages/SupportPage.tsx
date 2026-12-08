import React, { useCallback, useEffect, useState } from 'react';
import {
  AlertCircle,
  CheckCircle2,
  LifeBuoy,
  MessageSquareReply,
  Plus,
  RefreshCw,
  Search,
  X,
} from 'lucide-react';
import { formatDateTime, getErrorMessage } from '../lib/formatters';
import { useI18n } from '../lib/i18n';
import { supabase } from '../lib/supabase';

interface SupportTicketItem {
  id: string;
  ticket_number: string;
  user_id: string;
  user_name: string;
  user_email: string | null;
  category: string;
  priority: 'low' | 'normal' | 'high' | 'urgent';
  subject: string;
  description: string;
  status: 'open' | 'in_progress' | 'resolved' | 'closed';
  admin_reply: string | null;
  resolved_at: string | null;
  created_at: string;
}

interface CustomerOption {
  id: string;
  full_name: string | null;
  email: string | null;
}

const TICKET_STATUS_BADGE: Record<string, string> = {
  open: 'border-rose-500/30 bg-rose-500/15 text-rose-300',
  in_progress: 'border-sky-500/30 bg-sky-500/15 text-sky-300',
  resolved: 'border-emerald-500/30 bg-emerald-500/15 text-emerald-300',
  closed: 'border-slate-600/50 bg-slate-700/30 text-slate-300',
};

const PRIORITY_BADGE: Record<string, string> = {
  urgent: 'border-rose-500/40 bg-rose-500/20 text-rose-200',
  high: 'border-rose-500/30 bg-rose-500/10 text-rose-300',
  normal: 'border-sky-500/30 bg-sky-500/10 text-sky-300',
  low: 'border-slate-700 bg-slate-800/60 text-slate-300',
};

export const SupportPage: React.FC = () => {
  const { t } = useI18n();

  const [tickets, setTickets] = useState<SupportTicketItem[]>([]);
  const [customers, setCustomers] = useState<CustomerOption[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

  const [statusFilter, setStatusFilter] = useState('all');
  const [priorityFilter, setPriorityFilter] = useState('all');
  const [searchInput, setSearchInput] = useState('');
  const [searchQuery, setSearchQuery] = useState('');

  const [showCreateModal, setShowCreateModal] = useState(false);
  const [createUserId, setCreateUserId] = useState('');
  const [createCategory, setCreateCategory] = useState('general');
  const [createPriority, setCreatePriority] = useState('normal');
  const [createSubject, setCreateSubject] = useState('');
  const [createDesc, setCreateDesc] = useState('');

  const [replyTicket, setReplyTicket] = useState<SupportTicketItem | null>(null);
  const [replyStatus, setReplyStatus] = useState<'open' | 'in_progress' | 'resolved' | 'closed'>('resolved');
  const [replyText, setReplyText] = useState('');
  const [submitting, setSubmitting] = useState(false);

  const loadTickets = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const { data, error: rpcError } = await supabase.rpc('admin_list_tickets', {
        p_status: statusFilter,
        p_priority: priorityFilter,
        p_search: searchQuery.trim() || null,
        p_limit: 100,
      });
      if (rpcError) throw rpcError;
      setTickets((data ?? []) as SupportTicketItem[]);
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to load support tickets'));
    } finally {
      setLoading(false);
    }
  }, [priorityFilter, searchQuery, statusFilter]);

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
        if (!createUserId && list.length > 0) {
          setCreateUserId(list[0].id);
        }
      }
    } catch {
      // Non-fatal
    }
  }, [createUserId]);

  useEffect(() => {
    void loadTickets();
  }, [loadTickets]);

  useEffect(() => {
    void loadCustomers();
  }, [loadCustomers]);

  const handleCreateTicket = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!createUserId || !createSubject.trim()) return;
    setSubmitting(true);
    setError(null);
    setNotice(null);
    try {
      const { error: rpcError } = await supabase.rpc('admin_create_ticket', {
        p_user_id: createUserId,
        p_category: createCategory,
        p_priority: createPriority,
        p_subject: createSubject.trim(),
        p_description: createDesc.trim() || createSubject.trim(),
      });
      if (rpcError) throw rpcError;
      setNotice(t('បានបង្កើតសំបុត្រជំនួយថ្មីរួចរាល់', 'Support ticket created'));
      setShowCreateModal(false);
      setCreateSubject('');
      setCreateDesc('');
      await loadTickets();
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to create ticket'));
    } finally {
      setSubmitting(false);
    }
  };

  const handleReplySubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!replyTicket || !replyText.trim()) return;
    setSubmitting(true);
    setError(null);
    setNotice(null);
    try {
      const { error: rpcError } = await supabase.rpc('admin_reply_ticket', {
        p_ticket_id: replyTicket.id,
        p_status: replyStatus,
        p_reply: replyText.trim(),
      });
      if (rpcError) throw rpcError;
      setNotice(
        t(
          `បានឆ្លើយតបទៅសំបុត្រ ${replyTicket.ticket_number} និងផ្ញើការជូនដំណឹងរួចរាល់`,
          `Replied to ${replyTicket.ticket_number} and notified user`
        )
      );
      setReplyTicket(null);
      setReplyText('');
      await loadTickets();
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to reply to ticket'));
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h1 className="text-xl font-bold text-white">
            {t('មជ្ឈមណ្ឌលជំនួយអតិថិជន (Support Desk)', 'Customer Support Desk')}
          </h1>
          <p className="mt-1 text-sm text-slate-400">
            {t(
              'តាមដាន បង្កើត និងឆ្លើយតបសំណើជំនួយអតិថិជនព្រមទាំងផ្ញើសារជូនដំណឹងដោយស្វ័យប្រវត្តិ',
              'Track, log and reply to customer support tickets with automatic user notification'
            )}
          </p>
        </div>

        <div className="flex items-center gap-2.5">
          <button
            type="button"
            onClick={() => void loadTickets()}
            disabled={loading}
            className="inline-flex items-center gap-2 rounded-xl border border-slate-700/80 bg-[#0E1628] px-4 py-2 text-xs font-medium text-slate-200 hover:border-sky-500/40 disabled:opacity-50"
          >
            <RefreshCw className={`h-4 w-4 ${loading ? 'animate-spin' : ''}`} />
            {t('ផ្ទុកឡើងវិញ', 'Refresh')}
          </button>

          <button
            type="button"
            onClick={() => setShowCreateModal(true)}
            className="inline-flex items-center gap-2 rounded-xl bg-sky-500 px-4 py-2 text-xs font-semibold text-white hover:bg-sky-400"
          >
            <Plus className="h-4 w-4" />
            {t('បង្កើតសំបុត្រថ្មី', 'New Ticket')}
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

      <div className="flex flex-col gap-3 rounded-2xl border border-slate-800/80 bg-[#0B1220] p-4 lg:flex-row lg:items-center lg:justify-between">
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
              placeholder={t('ស្វែងរកតាមលេខសំបុត្រ ប្រធានបទ ឬឈ្មោះអតិថិជន...', 'Search ticket #, subject, or customer...')}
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

        <div className="flex flex-wrap items-center gap-2">
          <select
            value={statusFilter}
            onChange={(e) => setStatusFilter(e.target.value)}
            className="rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2 text-xs text-white focus:border-sky-500 focus:outline-none"
          >
            <option value="all">{t('ស្ថានភាព៖ ទាំងអស់', 'Status: All')}</option>
            <option value="open">Open</option>
            <option value="in_progress">In Progress</option>
            <option value="resolved">Resolved</option>
            <option value="closed">Closed</option>
          </select>

          <select
            value={priorityFilter}
            onChange={(e) => setPriorityFilter(e.target.value)}
            className="rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2 text-xs text-white focus:border-sky-500 focus:outline-none"
          >
            <option value="all">{t('អាទិភាព៖ ទាំងអស់', 'Priority: All')}</option>
            <option value="urgent">Urgent</option>
            <option value="high">High</option>
            <option value="normal">Normal</option>
            <option value="low">Low</option>
          </select>
        </div>
      </div>

      {loading ? (
        <div className="rounded-2xl border border-slate-800/80 bg-[#0B1220] p-10 text-center text-sm text-slate-400">
          {t('កំពុងទាញយកសំបុត្រជំនួយ...', 'Loading support tickets...')}
        </div>
      ) : tickets.length === 0 ? (
        <div className="rounded-2xl border border-slate-800/80 bg-[#0B1220] p-10 text-center text-sm text-slate-400">
          <LifeBuoy className="mx-auto mb-2 h-8 w-8 text-slate-600" />
          {t('មិនមានសំបុត្រជំនួយតាមលក្ខខណ្ឌនេះទេ', 'No support tickets match the current filter')}
        </div>
      ) : (
        <div className="space-y-3">
          {tickets.map((tk) => (
            <div
              key={tk.id}
              className="rounded-2xl border border-slate-800/80 bg-[#0B1220] p-5 transition hover:border-slate-700"
            >
              <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
                <div className="space-y-1">
                  <div className="flex flex-wrap items-center gap-2">
                    <span className="font-mono text-xs font-semibold text-sky-400">
                      {tk.ticket_number}
                    </span>
                    <span
                      className={`rounded-full border px-2.5 py-0.5 text-[11px] font-semibold uppercase ${
                        TICKET_STATUS_BADGE[tk.status] ?? TICKET_STATUS_BADGE.open
                      }`}
                    >
                      {tk.status.replace('_', ' ')}
                    </span>
                    <span
                      className={`rounded-full border px-2.5 py-0.5 text-[11px] font-medium uppercase ${
                        PRIORITY_BADGE[tk.priority] ?? PRIORITY_BADGE.normal
                      }`}
                    >
                      {tk.priority}
                    </span>
                    <span className="rounded-full bg-slate-800 px-2.5 py-0.5 text-[11px] text-slate-300">
                      {tk.category}
                    </span>
                  </div>

                  <h3 className="text-base font-semibold text-white">{tk.subject}</h3>
                  <p className="text-xs text-slate-400">
                    {tk.user_name} {tk.user_email ? `(${tk.user_email})` : ''} • {formatDateTime(tk.created_at)}
                  </p>
                </div>

                <button
                  type="button"
                  onClick={() => {
                    setReplyTicket(tk);
                    setReplyStatus(tk.status === 'open' ? 'resolved' : tk.status);
                    setReplyText(tk.admin_reply ?? '');
                  }}
                  className="inline-flex shrink-0 items-center gap-1.5 rounded-xl border border-sky-500/40 bg-sky-500/10 px-3.5 py-2 text-xs font-semibold text-sky-300 hover:bg-sky-500/20"
                >
                  <MessageSquareReply className="h-4 w-4" />
                  {t('ឆ្លើយតប / ប្តូរស្ថានភាព', 'Reply & Update')}
                </button>
              </div>

              <p className="mt-3 rounded-xl bg-[#070B14] p-3 text-sm text-slate-300">
                {tk.description}
              </p>

              {tk.admin_reply && (
                <div className="mt-3 rounded-xl border border-emerald-500/20 bg-emerald-500/5 p-3 text-xs text-emerald-200">
                  <span className="font-semibold text-emerald-300">
                    {t('ចម្លើយពី Admin៖ ', 'Admin Reply: ')}
                  </span>
                  {tk.admin_reply}
                </div>
              )}
            </div>
          ))}
        </div>
      )}

      {showCreateModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4">
          <div className="w-full max-w-lg rounded-2xl border border-slate-700/80 bg-[#0B1220] p-6">
            <div className="mb-4 flex items-center justify-between">
              <h2 className="text-base font-semibold text-white">
                {t('បង្កើតសំបុត្រជំនួយជូនអតិថិជន', 'Create Ticket for Customer')}
              </h2>
              <button
                type="button"
                onClick={() => setShowCreateModal(false)}
                className="rounded-lg p-1 text-slate-400 hover:bg-slate-800 hover:text-white"
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            <form onSubmit={(e) => void handleCreateTicket(e)} className="space-y-4">
              <div>
                <label className="mb-1.5 block text-xs font-medium text-slate-300">
                  {t('អតិថិជន', 'Customer')}
                </label>
                <select
                  required
                  value={createUserId}
                  onChange={(e) => setCreateUserId(e.target.value)}
                  className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
                >
                  {customers.map((c) => (
                    <option key={c.id} value={c.id}>
                      {(c.full_name || 'Customer') + (c.email ? ` (${c.email})` : '')}
                    </option>
                  ))}
                </select>
              </div>

              <div className="grid grid-cols-2 gap-3">
                <div>
                  <label className="mb-1.5 block text-xs font-medium text-slate-300">
                    {t('ប្រភេទបញ្ហា', 'Category')}
                  </label>
                  <select
                    value={createCategory}
                    onChange={(e) => setCreateCategory(e.target.value)}
                    className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
                  >
                    <option value="general">General</option>
                    <option value="transfer_issue">Transfer Issue</option>
                    <option value="card_issue">Card Issue</option>
                    <option value="kyc_help">KYC / Identity</option>
                    <option value="account_lock">Account Lock</option>
                    <option value="fraud_report">Fraud Report</option>
                  </select>
                </div>

                <div>
                  <label className="mb-1.5 block text-xs font-medium text-slate-300">
                    {t('អាទិភាព', 'Priority')}
                  </label>
                  <select
                    value={createPriority}
                    onChange={(e) => setCreatePriority(e.target.value)}
                    className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
                  >
                    <option value="low">Low</option>
                    <option value="normal">Normal</option>
                    <option value="high">High</option>
                    <option value="urgent">Urgent</option>
                  </select>
                </div>
              </div>

              <div>
                <label className="mb-1.5 block text-xs font-medium text-slate-300">
                  {t('ប្រធានបទ', 'Subject')}
                </label>
                <input
                  type="text"
                  required
                  value={createSubject}
                  onChange={(e) => setCreateSubject(e.target.value)}
                  placeholder={t('ឧ. ផ្ទេរប្រាក់មិនទាន់ចូលគណនី', 'e.g. Delayed transfer inquiry')}
                  className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
                />
              </div>

              <div>
                <label className="mb-1.5 block text-xs font-medium text-slate-300">
                  {t('ព័ត៌មានលម្អិត', 'Description')}
                </label>
                <textarea
                  rows={3}
                  value={createDesc}
                  onChange={(e) => setCreateDesc(e.target.value)}
                  placeholder={t('បញ្ជាក់បញ្ហា និងកំណត់ត្រារបស់អតិថិជន...', 'Describe the customer issue...')}
                  className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
                />
              </div>

              <div className="flex justify-end gap-2 pt-2">
                <button
                  type="button"
                  onClick={() => setShowCreateModal(false)}
                  className="rounded-xl border border-slate-700/80 px-4 py-2 text-xs font-medium text-slate-300 hover:text-white"
                >
                  {t('បោះបង់', 'Cancel')}
                </button>
                <button
                  type="submit"
                  disabled={submitting || !createUserId || !createSubject.trim()}
                  className="rounded-xl bg-sky-500 px-5 py-2 text-xs font-semibold text-white hover:bg-sky-400 disabled:opacity-50"
                >
                  {submitting ? t('កំពុងបង្កើត...', 'Creating...') : t('បង្កើតសំបុត្រ', 'Create Ticket')}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {replyTicket && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4">
          <div className="w-full max-w-lg rounded-2xl border border-slate-700/80 bg-[#0B1220] p-6">
            <div className="mb-4 flex items-center justify-between">
              <h2 className="text-base font-semibold text-white">
                {t(`ឆ្លើយតបសំបុត្រ ${replyTicket.ticket_number}`, `Reply to ${replyTicket.ticket_number}`)}
              </h2>
              <button
                type="button"
                onClick={() => setReplyTicket(null)}
                className="rounded-lg p-1 text-slate-400 hover:bg-slate-800 hover:text-white"
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            <form onSubmit={(e) => void handleReplySubmit(e)} className="space-y-4">
              <div className="rounded-xl bg-[#070B14] p-3 text-xs text-slate-300">
                <p className="font-semibold text-white">{replyTicket.subject}</p>
                <p className="mt-1 text-slate-400">{replyTicket.description}</p>
              </div>

              <div>
                <label className="mb-1.5 block text-xs font-medium text-slate-300">
                  {t('ស្ថានភាពថ្មី', 'New Status')}
                </label>
                <select
                  value={replyStatus}
                  onChange={(e) =>
                    setReplyStatus(e.target.value as 'open' | 'in_progress' | 'resolved' | 'closed')
                  }
                  className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
                >
                  <option value="open">Open</option>
                  <option value="in_progress">In Progress</option>
                  <option value="resolved">Resolved</option>
                  <option value="closed">Closed</option>
                </select>
              </div>

              <div>
                <label className="mb-1.5 block text-xs font-medium text-slate-300">
                  {t('សារឆ្លើយតបទៅអតិថិជន', 'Reply Message')}
                </label>
                <textarea
                  rows={4}
                  required
                  value={replyText}
                  onChange={(e) => setReplyText(e.target.value)}
                  placeholder={t('សរសេរចម្លើយជូនអតិថិជន...', 'Write response to the customer...')}
                  className="w-full rounded-xl border border-slate-700/80 bg-[#070B14] px-3 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
                />
              </div>

              <div className="flex justify-end gap-2 pt-2">
                <button
                  type="button"
                  onClick={() => setReplyTicket(null)}
                  className="rounded-xl border border-slate-700/80 px-4 py-2 text-xs font-medium text-slate-300 hover:text-white"
                >
                  {t('បោះបង់', 'Cancel')}
                </button>
                <button
                  type="submit"
                  disabled={submitting || !replyText.trim()}
                  className="rounded-xl bg-sky-500 px-5 py-2 text-xs font-semibold text-white hover:bg-sky-400 disabled:opacity-50"
                >
                  {submitting ? t('កំពុងផ្ញើ...', 'Sending...') : t('ផ្ញើចម្លើយ & ជូនដំណឹង', 'Send Reply & Notify')}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
};

