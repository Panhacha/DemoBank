import { useCallback, useEffect, useState } from 'react';
import {
  AlertTriangle,
  Bell,
  CheckCircle2,
  Megaphone,
  RefreshCw,
  Send,
  User,
  X,
} from 'lucide-react';
import { formatDateTime, getErrorMessage } from '../lib/formatters';
import { useI18n } from '../lib/i18n';
import { supabase } from '../lib/supabase';
import type { AdminUserRow } from '../types/users';

interface SentNotificationRow {
  id: string;
  action: string;
  target_user_id: string | null;
  target_name: string;
  title: string;
  body: string;
  priority: string;
  category: string;
  sent_count: number;
  created_at: string;
}

export function NotificationsPage() {
  const { isKm, t } = useI18n();
  const [audience, setAudience] = useState<'broadcast' | 'single'>('broadcast');
  const [targetUserId, setTargetUserId] = useState('');
  const [title, setTitle] = useState('');
  const [body, setBody] = useState('');
  const [priority, setPriority] = useState<'normal' | 'high' | 'critical'>('normal');
  const [category, setCategory] = useState<'system' | 'security' | 'promotion'>('system');
  const [deepLinkTarget, setDeepLinkTarget] = useState<
    'admin_notification' | 'bank_cards' | 'support_tickets' | 'transaction' | 'security'
  >('admin_notification');

  const [users, setUsers] = useState<AdminUserRow[]>([]);
  const [history, setHistory] = useState<SentNotificationRow[]>([]);
  const [loading, setLoading] = useState(true);
  const [sending, setSending] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [successMsg, setSuccessMsg] = useState<string | null>(null);

  const loadData = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const [histRes, usersRes] = await Promise.all([
        supabase.rpc('admin_list_sent_notifications', { p_limit: 30 }),
        supabase.rpc('admin_list_users', {
          p_search: null,
          p_status_filter: 'all',
          p_limit: 100,
          p_offset: 0,
        }),
      ]);
      if (histRes.error) throw histRes.error;
      setHistory((histRes.data as SentNotificationRow[]) ?? []);
      if (!usersRes.error && usersRes.data) {
        const parsed = usersRes.data as { users: AdminUserRow[] };
        setUsers(parsed.users ?? []);
      }
    } catch (e) {
      setError(getErrorMessage(e, 'Failed to load notification data'));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    loadData();
  }, [loadData]);

  const handleSend = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!title.trim() || !body.trim()) return;
    if (audience === 'single' && !targetUserId) {
      setError(t('សូមជ្រើសរើសអ្នកប្រើប្រាស់គោលដៅ', 'Please select a target user'));
      return;
    }

    setSending(true);
    setError(null);
    setSuccessMsg(null);
    try {
      const { data, error: rpcErr } = await supabase.rpc('admin_send_notification', {
        p_target_user_id: audience === 'single' ? targetUserId : null,
        p_title: title.trim(),
        p_body: body.trim(),
        p_priority: priority,
        p_category: category,
        p_related_entity_type: deepLinkTarget,
      });
      if (rpcErr) throw rpcErr;
      const res = data as { sent_count: number; delivered_to_notifications_table: boolean };
      setSuccessMsg(
        t(
          `បានផ្ញើសារជូនដំណឹងទៅ ${res.sent_count} គណនីដោយជោគជ័យ!`,
          `Notification dispatched to ${res.sent_count} account(s)!`
        )
      );
      setTitle('');
      setBody('');
      await loadData();
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to send notification'));
    } finally {
      setSending(false);
    }
  };

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4">
        <div>
          <h1 className="text-2xl font-bold text-white tracking-tight">
            {t('ផ្ញើសារជូនដំណឹង (Admin Notifications)', 'Admin Notifications Center')}
          </h1>
          <p className="text-sm text-slate-400 mt-1">
            {t(
              'ផ្ញើការដាស់តឿនសុវត្ថិភាព ឬសេចក្តីជូនដំណឹងទូទៅទៅកាន់អ្នកប្រើប្រាស់ Mobile App',
              'Send targeted security alerts or broadcast system announcements to mobile users'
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

      {error && (
        <div className="p-4 rounded-2xl bg-rose-500/10 border border-rose-500/30 text-rose-200 text-sm flex items-start gap-3">
          <AlertTriangle className="w-5 h-5 text-rose-400 shrink-0 mt-0.5" />
          <div>
            <div className="font-semibold">{t('មានបញ្ហា', 'Error')}</div>
            <div className="text-xs font-mono text-rose-300/80 mt-0.5">{error}</div>
          </div>
        </div>
      )}

      {successMsg && (
        <div className="p-3.5 rounded-2xl bg-emerald-500/10 border border-emerald-500/30 text-emerald-200 text-xs flex items-center justify-between">
          <div className="flex items-center gap-2">
            <CheckCircle2 className="w-4 h-4 text-emerald-400" />
            <span>{successMsg}</span>
          </div>
          <button type="button" onClick={() => setSuccessMsg(null)} className="text-emerald-300 hover:text-white cursor-pointer">
            <X className="w-4 h-4" />
          </button>
        </div>
      )}

      <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
        {/* Composer */}
        <div className="lg:col-span-5 bg-[#0E1628] border border-white/10 rounded-2xl p-6 space-y-5">
          <div className="flex items-center gap-2.5 text-base font-bold text-white">
            <Bell className="w-5 h-5 text-sky-400" />
            <span>{t('បង្កើតសារជូនដំណឹងថ្មី', 'Compose Notification')}</span>
          </div>

          <form onSubmit={handleSend} className="space-y-4">
            {/* Audience Switch */}
            <div className="grid grid-cols-2 gap-2 bg-[#070B14] p-1 rounded-xl border border-white/10 text-xs">
              <button
                type="button"
                onClick={() => setAudience('broadcast')}
                className={`py-2 rounded-lg font-semibold inline-flex items-center justify-center gap-1.5 cursor-pointer ${
                  audience === 'broadcast' ? 'bg-sky-500 text-white' : 'text-slate-400 hover:text-white'
                }`}
              >
                <Megaphone className="w-3.5 h-3.5" />
                <span>{t('Broadcast ទាំងអស់', 'All Customers')}</span>
              </button>
              <button
                type="button"
                onClick={() => setAudience('single')}
                className={`py-2 rounded-lg font-semibold inline-flex items-center justify-center gap-1.5 cursor-pointer ${
                  audience === 'single' ? 'bg-sky-500 text-white' : 'text-slate-400 hover:text-white'
                }`}
              >
                <User className="w-3.5 h-3.5" />
                <span>{t('អ្នកប្រើប្រាស់ ១ នាក់', 'Single User')}</span>
              </button>
            </div>

            {audience === 'single' && (
              <div>
                <label className="block text-xs font-semibold text-slate-300 mb-1.5">
                  {t('ជ្រើសរើសអ្នកទទួល', 'Recipient User')}
                </label>
                <select
                  required
                  value={targetUserId}
                  onChange={(e) => setTargetUserId(e.target.value)}
                  className="w-full px-3.5 py-2.5 rounded-xl bg-[#070B14] border border-white/10 text-sm text-white focus:outline-none focus:border-sky-500"
                >
                  <option value="">{t('-- ជ្រើសរើស User --', '-- Select User --')}</option>
                  {users.map((u) => (
                    <option key={u.id} value={u.id}>
                      {u.display_name || u.full_name} ({u.email ?? u.id.slice(0, 6)})
                    </option>
                  ))}
                </select>
              </div>
            )}

            <div className="grid grid-cols-2 gap-3">
              <div>
                <label className="block text-xs font-semibold text-slate-300 mb-1.5">
                  {t('ប្រភេទ', 'Category')}
                </label>
                <select
                  value={category}
                  onChange={(e) => setCategory(e.target.value as 'system' | 'security' | 'promotion')}
                  className="w-full px-3 py-2.5 rounded-xl bg-[#070B14] border border-white/10 text-xs text-white"
                >
                  <option value="system">System</option>
                  <option value="security">Security</option>
                  <option value="promotion">Promotion</option>
                </select>
              </div>
              <div>
                <label className="block text-xs font-semibold text-slate-300 mb-1.5">
                  {t('អាទិភាព', 'Priority')}
                </label>
                <select
                  value={priority}
                  onChange={(e) => setPriority(e.target.value as 'normal' | 'high' | 'critical')}
                  className="w-full px-3 py-2.5 rounded-xl bg-[#070B14] border border-white/10 text-xs text-white"
                >
                  <option value="normal">Normal</option>
                  <option value="high">High</option>
                  <option value="critical">Critical</option>
                </select>
              </div>
            </div>

            {/* Deep Link Destination */}
            <div>
              <label className="block text-xs font-medium text-slate-400 mb-1.5">
                {t('ទំព័រគោលដៅពេលចុចលើសារ (Deep Link)', 'Tap Destination (Deep Link)')}
              </label>
              <select
                value={deepLinkTarget}
                onChange={(e) =>
                  setDeepLinkTarget(
                    e.target.value as
                      | 'admin_notification'
                      | 'bank_cards'
                      | 'support_tickets'
                      | 'transaction'
                      | 'security'
                  )
                }
                className="w-full rounded-xl bg-[#0B1220] border border-white/10 px-3.5 py-2.5 text-sm text-white focus:outline-none focus:border-sky-400"
              >
                <option value="admin_notification">
                  {t('មជ្ឈមណ្ឌលសារជូនដំណឹង (Notification Center)', 'Notification Center')}
                </option>
                <option value="bank_cards">
                  {t('កាតធនាគារ (Cards Screen)', 'Cards Screen')}
                </option>
                <option value="support_tickets">
                  {t('ជំនួយអតិថិជន (Support Tickets)', 'Support Tickets')}
                </option>
                <option value="transaction">
                  {t('ប្រវត្តិប្រតិបត្តិការ (Transfers / Activity)', 'Transfers / Activity')}
                </option>
                <option value="security">
                  {t('សុវត្ថិភាពគណនី (Security Settings)', 'Security Settings')}
                </option>
              </select>
            </div>

            {/* Quick Template Buttons */}
            <div className="flex flex-wrap items-center gap-2 pt-1">
              <button
                type="button"
                onClick={() => {
                  setCategory('security');
                  setPriority('high');
                  setDeepLinkTarget('security');
                  setTitle(
                    isKm
                      ? 'សេចក្តីជូនដំណឹងសុវត្ថិភាពពី Demo Bank'
                      : 'Security Notice from Demo Bank'
                  );
                  setBody(
                    isKm
                      ? 'សូមកុំចែករំលែកលេខកូដ PIN ឬ OTP របស់អ្នកទៅកាន់អ្នកដទៃជាដាច់ខាត។'
                      : 'Never share your 6-digit PIN or OTP code with anyone claiming to be bank staff.'
                  );
                }}
                className="rounded-lg border border-sky-500/20 bg-sky-500/10 px-2.5 py-1 text-xs text-sky-400 hover:bg-sky-500/20 hover:text-sky-300 cursor-pointer"
              >
                + {t('គំរូសារដាស់តឿនសុវត្ថិភាព', 'Security Reminder')}
              </button>
              <button
                type="button"
                onClick={() => {
                  setCategory('system');
                  setPriority('normal');
                  setDeepLinkTarget('admin_notification');
                  setTitle(
                    isKm
                      ? 'ការធ្វើបច្ចុប្បន្នភាពប្រព័ន្ធ Demo Bank'
                      : 'Demo Bank App Update & Maintenance'
                  );
                  setBody(
                    isKm
                      ? 'ប្រព័ន្ធ Demo Bank បានធ្វើបច្ចុប្បន្នភាពមុខងារថ្មីៗដើម្បីបង្កើនល្បឿន និងសុវត្ថិភាព។'
                      : 'Demo Bank has been updated with performance and realtime notification improvements.'
                  );
                }}
                className="rounded-lg border border-emerald-500/20 bg-emerald-500/10 px-2.5 py-1 text-xs text-emerald-400 hover:bg-emerald-500/20 hover:text-emerald-300 cursor-pointer"
              >
                + {t('គំរូអាប់ដេត / ថែទាំប្រព័ន្ធ', 'App Update / Maintenance')}
              </button>
              <button
                type="button"
                onClick={() => {
                  setCategory('promotion');
                  setPriority('normal');
                  setDeepLinkTarget('bank_cards');
                  setTitle(
                    isKm
                      ? 'ស្នើសុំកាត Virtual Visa ថ្មីថ្ងៃនេះ'
                      : 'Activate Your Virtual Visa Card Today'
                  );
                  setBody(
                    isKm
                      ? 'បង្កើតកាតនិម្មិតដោយឥតគិតថ្លៃសម្រាប់ការទូទាត់អនឡាញប្រកបដោយសុវត្ថិភាព។'
                      : 'Open the Cards screen to manage or activate your Virtual Visa card with instant controls.'
                  );
                }}
                className="rounded-lg border border-indigo-500/20 bg-indigo-500/10 px-2.5 py-1 text-xs text-indigo-300 hover:bg-indigo-500/20 hover:text-indigo-200 cursor-pointer"
              >
                + {t('គំរូផ្សព្វផ្សាយកាត', 'Card Promotion')}
              </button>
            </div>

            <div>
              <label className="block text-xs font-semibold text-slate-300 mb-1.5">
                {t('ចំណងជើង', 'Title')}
              </label>
              <input
                type="text"
                required
                value={title}
                onChange={(e) => setTitle(e.target.value)}
                placeholder={t('ឧ. ជូនដំណឹងអំពីប្រព័ន្ធ...', 'e.g. Scheduled Maintenance Notice')}
                className="w-full px-3.5 py-2.5 rounded-xl bg-[#070B14] border border-white/10 text-sm text-white focus:outline-none focus:border-sky-500"
              />
            </div>

            <div>
              <label className="block text-xs font-semibold text-slate-300 mb-1.5">
                {t('ខ្លឹមសារសារ', 'Message Body')}
              </label>
              <textarea
                rows={4}
                required
                value={body}
                onChange={(e) => setBody(e.target.value)}
                placeholder={t('សរសេរខ្លឹមសារជូនដំណឹង...', 'Write message for mobile users...')}
                className="w-full px-3.5 py-2.5 rounded-xl bg-[#070B14] border border-white/10 text-sm text-white focus:outline-none focus:border-sky-500"
              />
            </div>

            <button
              type="submit"
              disabled={sending}
              className="w-full py-3 rounded-xl bg-sky-500 hover:bg-sky-400 disabled:opacity-50 text-white font-semibold text-sm inline-flex items-center justify-center gap-2 cursor-pointer"
            >
              <Send className="w-4 h-4" />
              <span>
                {sending
                  ? t('កំពុងផ្ញើ...', 'Sending...')
                  : audience === 'broadcast'
                  ? t('ផ្ញើ Broadcast ទៅទាំងអស់', 'Send Broadcast')
                  : t('ផ្ញើទៅអ្នកប្រើប្រាស់', 'Send Notification')}
              </span>
            </button>
          </form>
        </div>

        {/* Sent History */}
        <div className="lg:col-span-7 bg-[#0E1628] border border-white/10 rounded-2xl p-6 space-y-4">
          <h2 className="text-base font-bold text-white">
            {t('ប្រវត្តិសារដែលបានផ្ញើ', 'Sent Notification History')} ({history.length})
          </h2>

          {history.length === 0 ? (
            <div className="py-12 text-center text-sm text-slate-500">
              {t('មិនទាន់មានប្រវត្តិផ្ញើសារជូនដំណឹងទេ', 'No admin notifications sent yet')}
            </div>
          ) : (
            <div className="space-y-3">
              {history.map((item) => (
                <div
                  key={item.id}
                  className="p-4 rounded-xl bg-[#070B14] border border-white/10 space-y-1.5"
                >
                  <div className="flex items-center justify-between gap-2">
                    <span className="text-sm font-bold text-white">{item.title}</span>
                    <span className="px-2 py-0.5 rounded bg-sky-500/15 text-sky-300 text-[10px] font-bold uppercase">
                      {item.category} • {item.priority}
                    </span>
                  </div>
                  <p className="text-xs text-slate-300">{item.body}</p>
                  <div className="text-[11px] text-slate-400 flex justify-between pt-1">
                    <span>
                      {item.target_name} ({item.sent_count} recipients)
                    </span>
                    <span>{formatDateTime(item.created_at)}</span>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

