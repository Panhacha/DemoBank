import React, { useCallback, useEffect, useState } from 'react';
import {
  AlertCircle,
  CheckCircle2,
  RefreshCw,
  Shield,
  ShieldAlert,
  UserCheck,
  UserCog,
} from 'lucide-react';
import { useAdminAuth } from '../lib/auth';
import { formatDateTime, getErrorMessage } from '../lib/formatters';
import { useI18n } from '../lib/i18n';
import { supabase } from '../lib/supabase';

interface TeamMember {
  id: string;
  email: string | null;
  full_name: string;
  role: 'admin' | 'super_admin';
  last_sign_in_at: string | null;
  created_at: string;
}

type AssignableRole = 'customer' | 'admin' | 'super_admin';

export const AdminTeamPage: React.FC = () => {
  const { t } = useI18n();
  const { admin } = useAdminAuth();
  const isSuperAdmin = admin?.role === 'super_admin';

  const [members, setMembers] = useState<TeamMember[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [successMsg, setSuccessMsg] = useState<string | null>(null);

  const [targetEmail, setTargetEmail] = useState('');
  const [newRole, setNewRole] = useState<AssignableRole>('admin');
  const [submitting, setSubmitting] = useState(false);

  const loadTeam = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const { data, error: rpcError } = await supabase.rpc('admin_list_team');
      if (rpcError) throw rpcError;
      setMembers((data ?? []) as TeamMember[]);
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to load admin team'));
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void loadTeam();
  }, [loadTeam]);

  const handleSetRole = async (email: string, role: AssignableRole) => {
    const cleanEmail = email.trim().toLowerCase();
    if (!cleanEmail) return;
    setSubmitting(true);
    setError(null);
    setSuccessMsg(null);
    try {
      const { error: rpcError } = await supabase.rpc('admin_set_user_role', {
        p_target_email: cleanEmail,
        p_new_role: role,
      });
      if (rpcError) throw rpcError;
      setSuccessMsg(
        t(
          `បានប្តូរតួនាទីរបស់ ${cleanEmail} ទៅជា ${role} រួចរាល់`,
          `Updated role for ${cleanEmail} to ${role}`
        )
      );
      setTargetEmail('');
      await loadTeam();
    } catch (err) {
      setError(getErrorMessage(err, 'Failed to update user role'));
    } finally {
      setSubmitting(false);
    }
  };

  const handleFormSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    void handleSetRole(targetEmail, newRole);
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h1 className="text-xl font-bold text-white">
            {t('ក្រុមការងារ Admin & សិទ្ធិប្រើប្រាស់', 'Admin Team & Roles')}
          </h1>
          <p className="mt-1 text-sm text-slate-400">
            {t(
              'គ្រប់គ្រងគណនីបុគ្គលិក Admin និងកំណត់កម្រិតសិទ្ធិ Super Admin',
              'Manage administrator staff accounts and Super Admin role assignments'
            )}
          </p>
        </div>

        <button
          type="button"
          onClick={() => void loadTeam()}
          disabled={loading}
          className="inline-flex items-center gap-2 rounded-xl border border-slate-700/80 bg-[#0E1628] px-4 py-2 text-xs font-medium text-slate-200 hover:border-sky-500/40 hover:text-white disabled:opacity-50"
        >
          <RefreshCw className={`h-4 w-4 ${loading ? 'animate-spin' : ''}`} />
          {t('ផ្ទុកឡើងវិញ', 'Refresh')}
        </button>
      </div>

      {!isSuperAdmin && (
        <div className="flex items-start gap-3 rounded-2xl border border-sky-500/30 bg-sky-500/10 p-4 text-sm text-sky-200">
          <ShieldAlert className="mt-0.5 h-5 w-5 shrink-0 text-sky-400" />
          <div>
            <p className="font-semibold">
              {t('សិទ្ធិមើលប៉ុណ្ណោះ (Read-Only)', 'Read-Only Access')}
            </p>
            <p className="mt-0.5 text-xs text-sky-200/80">
              {t(
                'មានតែគណនី Super Admin ប៉ុណ្ណោះទើបអាចដំឡើង ឬដកតួនាទី Admin បាន។',
                'Only Super Admin accounts can promote or demote administrator roles.'
              )}
            </p>
          </div>
        </div>
      )}

      {error && (
        <div className="flex items-start gap-2.5 rounded-2xl border border-rose-500/30 bg-rose-500/10 p-4 text-sm text-rose-200">
          <AlertCircle className="mt-0.5 h-5 w-5 shrink-0 text-rose-400" />
          <p>{error}</p>
        </div>
      )}

      {successMsg && (
        <div className="flex items-start gap-2.5 rounded-2xl border border-emerald-500/30 bg-emerald-500/10 p-4 text-sm text-emerald-200">
          <CheckCircle2 className="mt-0.5 h-5 w-5 shrink-0 text-emerald-400" />
          <p>{successMsg}</p>
        </div>
      )}

      {isSuperAdmin && (
        <form
          onSubmit={handleFormSubmit}
          className="rounded-2xl border border-slate-800/80 bg-[#0B1220] p-5"
        >
          <div className="mb-4 flex items-center gap-2 text-sm font-semibold text-white">
            <UserCog className="h-4 w-4 text-sky-400" />
            <span>{t('កំណត់តួនាទីអ្នកប្រើប្រាស់', 'Assign or Update Role')}</span>
          </div>

          <div className="grid gap-3 md:grid-cols-[1fr_200px_auto]">
            <input
              type="email"
              required
              value={targetEmail}
              onChange={(e) => setTargetEmail(e.target.value)}
              placeholder={t('អ៊ីមែលអ្នកប្រើប្រាស់ (ឧ. staff@example.com)', 'User email (e.g. staff@example.com)')}
              className="rounded-xl border border-slate-700/80 bg-[#070B14] px-3.5 py-2.5 text-sm text-white placeholder-slate-500 focus:border-sky-500 focus:outline-none"
            />
            <select
              value={newRole}
              onChange={(e) => setNewRole(e.target.value as AssignableRole)}
              className="rounded-xl border border-slate-700/80 bg-[#070B14] px-3.5 py-2.5 text-sm text-white focus:border-sky-500 focus:outline-none"
            >
              <option value="admin">Admin</option>
              <option value="super_admin">Super Admin</option>
              <option value="customer">{t('Customer (ដកសិទ្ធិ Admin)', 'Customer (Demote)')}</option>
            </select>
            <button
              type="submit"
              disabled={submitting || !targetEmail.trim()}
              className="inline-flex items-center justify-center gap-2 rounded-xl bg-sky-500 px-5 py-2.5 text-sm font-semibold text-white hover:bg-sky-400 disabled:opacity-50"
            >
              <UserCheck className="h-4 w-4" />
              {submitting ? t('កំពុងរក្សាទុក...', 'Saving...') : t('អនុវត្តតួនាទី', 'Apply Role')}
            </button>
          </div>
        </form>
      )}

      <div className="overflow-hidden rounded-2xl border border-slate-800/80 bg-[#0B1220]">
        <div className="border-b border-slate-800/80 px-5 py-3.5">
          <h2 className="text-sm font-semibold text-white">
            {t(`បញ្ជីបុគ្គលិក Admin (${members.length})`, `Admin Staff Directory (${members.length})`)}
          </h2>
        </div>

        {loading ? (
          <div className="p-8 text-center text-sm text-slate-400">
            {t('កំពុងទាញយកទិន្នន័យ...', 'Loading team members...')}
          </div>
        ) : members.length === 0 ? (
          <div className="p-8 text-center text-sm text-slate-400">
            {t('មិនមានបុគ្គលិក Admin ទេ', 'No admin members found')}
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-left text-sm">
              <thead className="border-b border-slate-800/80 bg-[#0E1628] text-xs uppercase text-slate-400">
                <tr>
                  <th className="px-5 py-3">{t('ឈ្មោះ & អ៊ីមែល', 'Name & Email')}</th>
                  <th className="px-5 py-3">{t('តួនាទី', 'Role')}</th>
                  <th className="px-5 py-3">{t('ចូលប្រើចុងក្រោយ', 'Last Sign In')}</th>
                  <th className="px-5 py-3">{t('ថ្ងៃបង្កើត', 'Created')}</th>
                  {isSuperAdmin && <th className="px-5 py-3 text-right">{t('សកម្មភាព', 'Actions')}</th>}
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-800/60">
                {members.map((m) => {
                  const isSelf = m.id === admin?.id;
                  return (
                    <tr key={m.id} className="hover:bg-[#0E1628]/70">
                      <td className="px-5 py-3.5">
                        <div className="font-medium text-white">
                          {m.full_name}
                          {isSelf && (
                            <span className="ml-2 rounded-full bg-sky-500/20 px-2 py-0.5 text-[11px] font-medium text-sky-300">
                              {t('អ្នក', 'You')}
                            </span>
                          )}
                        </div>
                        <div className="text-xs text-slate-400">{m.email ?? '-'}</div>
                      </td>
                      <td className="px-5 py-3.5">
                        <span
                          className={`inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 text-xs font-medium ${
                            m.role === 'super_admin'
                              ? 'border border-emerald-500/30 bg-emerald-500/15 text-emerald-300'
                              : 'border border-sky-500/30 bg-sky-500/15 text-sky-300'
                          }`}
                        >
                          <Shield className="h-3.5 w-3.5" />
                          {m.role === 'super_admin' ? 'Super Admin' : 'Admin'}
                        </span>
                      </td>
                      <td className="px-5 py-3.5 text-xs text-slate-300">
                        {formatDateTime(m.last_sign_in_at)}
                      </td>
                      <td className="px-5 py-3.5 text-xs text-slate-400">
                        {formatDateTime(m.created_at)}
                      </td>
                      {isSuperAdmin && (
                        <td className="px-5 py-3.5 text-right">
                          {!isSelf && m.email ? (
                            <div className="inline-flex items-center gap-2">
                              {m.role === 'admin' ? (
                                <button
                                  type="button"
                                  disabled={submitting}
                                  onClick={() => void handleSetRole(m.email!, 'super_admin')}
                                  className="rounded-lg border border-emerald-500/40 bg-emerald-500/10 px-2.5 py-1 text-xs font-medium text-emerald-300 hover:bg-emerald-500/20 disabled:opacity-50"
                                >
                                  {t('ដំឡើង Super Admin', 'Make Super')}
                                </button>
                              ) : (
                                <button
                                  type="button"
                                  disabled={submitting}
                                  onClick={() => void handleSetRole(m.email!, 'admin')}
                                  className="rounded-lg border border-sky-500/40 bg-sky-500/10 px-2.5 py-1 text-xs font-medium text-sky-300 hover:bg-sky-500/20 disabled:opacity-50"
                                >
                                  {t('បន្ថយមក Admin', 'Set Admin')}
                                </button>
                              )}
                              <button
                                type="button"
                                disabled={submitting}
                                onClick={() => void handleSetRole(m.email!, 'customer')}
                                className="rounded-lg border border-rose-500/40 bg-rose-500/10 px-2.5 py-1 text-xs font-medium text-rose-300 hover:bg-rose-500/20 disabled:opacity-50"
                              >
                                {t('ដកសិទ្ធិ', 'Revoke')}
                              </button>
                            </div>
                          ) : (
                            <span className="text-xs text-slate-500">-</span>
                          )}
                        </td>
                      )}
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
};

