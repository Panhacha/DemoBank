import { useCallback, useEffect, useState } from 'react';
import {
  AlertTriangle,
  Eye,
  Lock,
  RefreshCw,
  Search,
  ShieldAlert,
  Unlock,
} from 'lucide-react';
import { LockUnlockModal } from '../components/LockUnlockModal';
import { UserDetailDrawer } from '../components/UserDetailDrawer';
import { useAdminAuth } from '../lib/auth';
import { formatMoney, getErrorMessage } from '../lib/formatters';
import { useI18n } from '../lib/i18n';
import { supabase } from '../lib/supabase';
import type { AdminUserRow } from '../types/users';

type StatusFilter = 'all' | 'active' | 'locked' | 'pin_locked' | 'admin';

export function UsersPage() {
  const { admin } = useAdminAuth();
  const { t } = useI18n();

  const [users, setUsers] = useState<AdminUserRow[]>([]);
  const [total, setTotal] = useState(0);
  const [searchInput, setSearchInput] = useState('');
  const [appliedSearch, setAppliedSearch] = useState('');
  const [statusFilter, setStatusFilter] = useState<StatusFilter>('all');
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const [inspectUserId, setInspectUserId] = useState<string | null>(null);
  const [modalAction, setModalAction] = useState<{
    mode: 'lock' | 'unlock';
    id: string;
    name: string;
    email: string | null;
  } | null>(null);

  const loadUsers = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const { data, error: rpcErr } = await supabase.rpc('admin_list_users', {
        p_search: appliedSearch || null,
        p_status_filter: statusFilter,
        p_limit: 50,
        p_offset: 0,
      });
      if (rpcErr) throw rpcErr;
      const parsed = data as { total: number; users: AdminUserRow[] };
      setTotal(parsed.total ?? 0);
      setUsers(parsed.users ?? []);
    } catch (e) {
      setError(getErrorMessage(e, 'Failed to load users'));
    } finally {
      setLoading(false);
    }
  }, [appliedSearch, statusFilter]);

  useEffect(() => {
    loadUsers();
  }, [loadUsers]);

  const isUserLocked = (u: AdminUserRow) =>
    u.account_status === 'frozen_by_system' ||
    u.account_status === 'frozen_by_user' ||
    u.account_status === 'closed';

  const isPinLocked = (u: AdminUserRow) =>
    Boolean(u.pin_locked_until && new Date(u.pin_locked_until).getTime() > Date.now());

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4">
        <div>
          <h1 className="text-2xl font-bold text-white tracking-tight">
            {t('ការគ្រប់គ្រងអ្នកប្រើប្រាស់ & Lock / Unlock', 'User Management & Security Lock')}
          </h1>
          <p className="text-sm text-slate-400 mt-1">
            {t(
              'ស្វែងរកអតិថិជន ពិនិត្យសកម្មភាព និងចាក់សោ/ដោះសោគណនីដែលមានសកម្មភាពគួរឱ្យសង្ស័យ',
              'Search customers, inspect 360° telemetry, and lock or unlock suspicious accounts'
            )}
          </p>
        </div>

        <button
          type="button"
          onClick={() => loadUsers()}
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
            <div className="font-semibold">{t('មានបញ្ហាក្នុងការទាញបញ្ជី User', 'Failed to load users')}</div>
            <div className="text-xs font-mono text-rose-300/80 mt-0.5">{error}</div>
            {error.includes('admin_list_users') && (
              <div className="text-xs text-slate-300 mt-1">
                {t(
                  'សូម Run ឯកសារ 00034_web_admin_users_and_lock.sql ក្នុង Supabase SQL Editor ជាមុនសិន។',
                  'Please run supabase/migrations/00034_web_admin_users_and_lock.sql in Supabase SQL Editor first.'
                )}
              </div>
            )}
          </div>
        </div>
      )}

      {/* Search & Filters */}
      <div className="flex flex-col lg:flex-row gap-3 items-stretch lg:items-center justify-between">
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
                'ស្វែងរកតាម ឈ្មោះ, អ៊ីមែល, លេខទូរស័ព្ទ ឬ លេខគណនី...',
                'Search name, email, phone, or account number...'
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

        <div className="flex flex-wrap items-center gap-1.5 bg-[#0E1628] border border-white/10 rounded-xl p-1 text-xs">
          {(
            [
              { id: 'all', km: 'ទាំងអស់', en: 'All' },
              { id: 'active', km: 'Active', en: 'Active' },
              { id: 'locked', km: 'ជាប់សោ (Locked)', en: 'Locked' },
              { id: 'pin_locked', km: 'ជាប់ PIN', en: 'PIN Locked' },
              { id: 'admin', km: 'Admin', en: 'Admins' },
            ] as const
          ).map((f) => (
            <button
              key={f.id}
              type="button"
              onClick={() => setStatusFilter(f.id)}
              className={`px-3 py-1.5 rounded-lg font-semibold cursor-pointer ${
                statusFilter === f.id
                  ? 'bg-sky-500 text-white'
                  : 'text-slate-400 hover:text-white'
              }`}
            >
              {t(f.km, f.en)}
            </button>
          ))}
        </div>
      </div>

      {/* Users Table */}
      <div className="bg-[#0E1628] border border-white/10 rounded-2xl overflow-hidden">
        <div className="px-5 py-3 border-b border-white/10 flex items-center justify-between text-xs text-slate-400">
          <span>
            {t(`បង្ហាញ ${users.length} នៃអ្នកប្រើប្រាស់សរុប ${total} នាក់`, `Showing ${users.length} of ${total} users`)}
          </span>
        </div>

        <div className="overflow-x-auto">
          <table className="w-full text-left border-collapse">
            <thead>
              <tr className="border-b border-white/10 text-[11px] font-semibold uppercase tracking-wider text-slate-400 bg-[#0B1220]">
                <th className="py-3.5 px-5">{t('អ្នកប្រើប្រាស់', 'User')}</th>
                <th className="py-3.5 px-4">{t('ស្ថានភាព', 'Status')}</th>
                <th className="py-3.5 px-4">{t('KYC & ហានិភ័យ', 'KYC & Risk')}</th>
                <th className="py-3.5 px-4">{t('សមតុល្យសរុប', 'Balances')}</th>
                <th className="py-3.5 px-5 text-right">{t('សកម្មភាព', 'Actions')}</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-white/5 text-sm">
              {loading && users.length === 0 ? (
                <tr>
                  <td colSpan={5} className="py-12 text-center text-slate-400">
                    {t('កំពុងទាញទិន្នន័យអ្នកប្រើប្រាស់...', 'Loading users...')}
                  </td>
                </tr>
              ) : users.length === 0 ? (
                <tr>
                  <td colSpan={5} className="py-12 text-center text-slate-500">
                    {t('រកមិនឃើញអ្នកប្រើប្រាស់ទេ', 'No matching users found')}
                  </td>
                </tr>
              ) : (
                users.map((u) => {
                  const locked = isUserLocked(u);
                  const pinLocked = isPinLocked(u);
                  const isSelf = u.id === admin?.id;

                  return (
                    <tr key={u.id} className="hover:bg-white/[0.02] transition-colors">
                      {/* User Info */}
                      <td className="py-4 px-5">
                        <div className="flex items-center gap-3">
                          <div
                            className={`w-9 h-9 rounded-full flex items-center justify-center font-bold text-xs shrink-0 ${
                              locked
                                ? 'bg-rose-500/15 text-rose-300 border border-rose-500/30'
                                : 'bg-sky-500/15 text-sky-300 border border-sky-500/30'
                            }`}
                          >
                            {(u.display_name || u.full_name || 'U').charAt(0).toUpperCase()}
                          </div>
                          <div className="min-w-0">
                            <div className="font-semibold text-white flex items-center gap-2">
                              <span className="truncate">{u.display_name || u.full_name}</span>
                              {u.role !== 'customer' && (
                                <span className="px-1.5 py-0.5 rounded text-[10px] font-bold uppercase bg-indigo-500/20 text-indigo-300 border border-indigo-500/30">
                                  {u.role}
                                </span>
                              )}
                            </div>
                            <div className="text-xs text-slate-400 truncate">
                              {u.email ?? '-'} {u.phone ? `• ${u.phone}` : ''}
                            </div>
                          </div>
                        </div>
                      </td>

                      {/* Status */}
                      <td className="py-4 px-4">
                        <div className="flex flex-col items-start gap-1">
                          {locked ? (
                            <span className="inline-flex items-center gap-1 px-2.5 py-1 rounded-lg text-xs font-semibold bg-rose-500/15 text-rose-300 border border-rose-500/30">
                              <Lock className="w-3 h-3" />
                              {u.account_status === 'frozen_by_system'
                                ? t('Locked by Admin', 'Locked by Admin')
                                : u.account_status}
                            </span>
                          ) : (
                            <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg text-xs font-semibold bg-emerald-500/15 text-emerald-300 border border-emerald-500/30">
                              <span className="w-1.5 h-1.5 rounded-full bg-emerald-400" />
                              Active
                            </span>
                          )}
                          {pinLocked && (
                            <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10px] font-semibold bg-amber-500/15 text-amber-300">
                              <ShieldAlert className="w-3 h-3" />
                              PIN Locked
                            </span>
                          )}
                          {locked && u.frozen_reason && (
                            <span className="text-[11px] text-rose-300/80 max-w-[200px] truncate">
                              {u.frozen_reason}
                            </span>
                          )}
                        </div>
                      </td>

                      {/* KYC & Risk */}
                      <td className="py-4 px-4 text-xs">
                        <div className="text-slate-200 font-medium">
                          KYC L{u.kyc_level}{' '}
                          <span className="text-slate-400">({u.kyc_status})</span>
                        </div>
                        <div className="text-slate-400 mt-0.5">
                          Risk:{' '}
                          <span
                            className={
                              u.risk_score >= 70
                                ? 'text-rose-300 font-bold'
                                : u.risk_score >= 30
                                ? 'text-sky-300 font-semibold'
                                : 'text-emerald-300'
                            }
                          >
                            {u.risk_score}/100
                          </span>
                        </div>
                      </td>

                      {/* Balances */}
                      <td className="py-4 px-4 text-xs">
                        <div className="font-semibold text-white">
                          {formatMoney(u.usd_balance, 'USD')}
                        </div>
                        <div className="text-slate-400 mt-0.5">
                          {formatMoney(u.khr_balance, 'KHR')}
                        </div>
                      </td>

                      {/* Actions */}
                      <td className="py-4 px-5 text-right">
                        <div className="inline-flex items-center gap-2">
                          <button
                            type="button"
                            onClick={() => setInspectUserId(u.id)}
                            className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl bg-white/5 hover:bg-white/10 border border-white/10 text-xs font-semibold text-slate-200 cursor-pointer"
                          >
                            <Eye className="w-3.5 h-3.5 text-sky-400" />
                            <span>{t('មើលលម្អិត', 'Inspect')}</span>
                          </button>

                          {!isSelf &&
                            (locked ? (
                              <button
                                type="button"
                                onClick={() =>
                                  setModalAction({
                                    mode: 'unlock',
                                    id: u.id,
                                    name: u.display_name || u.full_name,
                                    email: u.email,
                                  })
                                }
                                className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl bg-emerald-600/20 hover:bg-emerald-600/35 border border-emerald-500/40 text-xs font-semibold text-emerald-300 cursor-pointer"
                              >
                                <Unlock className="w-3.5 h-3.5" />
                                <span>{t('Unlock', 'Unlock')}</span>
                              </button>
                            ) : (
                              <button
                                type="button"
                                onClick={() =>
                                  setModalAction({
                                    mode: 'lock',
                                    id: u.id,
                                    name: u.display_name || u.full_name,
                                    email: u.email,
                                  })
                                }
                                className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-xl bg-rose-600/20 hover:bg-rose-600/35 border border-rose-500/40 text-xs font-semibold text-rose-300 cursor-pointer"
                              >
                                <Lock className="w-3.5 h-3.5" />
                                <span>{t('Lock', 'Lock')}</span>
                              </button>
                            ))}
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

      {/* 360 Detail Drawer */}
      {inspectUserId && (
        <UserDetailDrawer
          userId={inspectUserId}
          currentAdminId={admin?.id ?? ''}
          onClose={() => setInspectUserId(null)}
          onRequestLock={(target) =>
            setModalAction({ mode: 'lock', ...target })
          }
          onRequestUnlock={(target) =>
            setModalAction({ mode: 'unlock', ...target })
          }
        />
      )}

      {/* Lock / Unlock Confirmation Modal */}
      {modalAction && (
        <LockUnlockModal
          mode={modalAction.mode}
          userId={modalAction.id}
          userName={modalAction.name}
          userEmail={modalAction.email}
          onClose={() => setModalAction(null)}
          onSuccess={() => {
            setModalAction(null);
            setInspectUserId(null);
            loadUsers();
          }}
        />
      )}
    </div>
  );
}

