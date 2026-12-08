import { useCallback, useEffect, useState } from 'react';
import {
  Activity,
  AlertTriangle,
  Download,
  RefreshCw,
  Search,
  X,
} from 'lucide-react';
import { formatDateTime, getErrorMessage } from '../lib/formatters';
import { useI18n } from '../lib/i18n';
import { supabase } from '../lib/supabase';

interface AuditLogRow {
  id: string;
  user_id: string | null;
  user_name: string;
  user_email: string | null;
  action: string;
  entity_type: string | null;
  entity_id: string | null;
  details: Record<string, unknown>;
  ip_address: string | null;
  created_at: string;
}

export function AuditLogsPage() {
  const { t } = useI18n();
  const [logs, setLogs] = useState<AuditLogRow[]>([]);
  const [total, setTotal] = useState(0);
  const [actions, setActions] = useState<string[]>([]);
  const [searchInput, setSearchInput] = useState('');
  const [appliedSearch, setAppliedSearch] = useState('');
  const [selectedAction, setSelectedAction] = useState('all');

  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [inspectLog, setInspectLog] = useState<AuditLogRow | null>(null);

  const loadLogs = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const { data, error: rpcErr } = await supabase.rpc('admin_list_audit_logs', {
        p_search: appliedSearch || null,
        p_action: selectedAction,
        p_limit: 100,
        p_offset: 0,
      });
      if (rpcErr) throw rpcErr;
      const parsed = data as {
        total: number;
        actions: string[];
        logs: AuditLogRow[];
      };
      setTotal(parsed.total ?? 0);
      setActions(parsed.actions ?? []);
      setLogs(parsed.logs ?? []);
    } catch (e) {
      setError(getErrorMessage(e, 'Failed to load audit logs'));
    } finally {
      setLoading(false);
    }
  }, [appliedSearch, selectedAction]);

  useEffect(() => {
    loadLogs();
  }, [loadLogs]);

  const handleExportCsv = () => {
    const headers = ['id', 'created_at', 'action', 'user_name', 'user_email', 'entity_type', 'entity_id', 'details'];
    const escape = (val: unknown) => `"${String(val ?? '').replace(/"/g, '""')}"`;
    const rows = logs.map((l) =>
      [
        l.id,
        l.created_at,
        l.action,
        l.user_name,
        l.user_email ?? '',
        l.entity_type ?? '',
        l.entity_id ?? '',
        JSON.stringify(l.details),
      ]
        .map(escape)
        .join(',')
    );
    const csv = [headers.join(','), ...rows].join('\n');
    const blob = new Blob([csv], { type: 'text/csv;charset=utf-8;' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `demo-bank-audit-logs-${new Date().toISOString().slice(0, 10)}.csv`;
    a.click();
    URL.revokeObjectURL(url);
  };

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4">
        <div>
          <h1 className="text-2xl font-bold text-white tracking-tight">
            {t('កំណត់ត្រាសកម្មភាពប្រព័ន្ធ (Audit Logs)', 'Global System Audit Logs')}
          </h1>
          <p className="text-sm text-slate-400 mt-1">
            {t(
              'តាមដានរាល់សកម្មភាពសំខាន់ៗទាំងអស់ក្នុង App និង Admin Console',
              'Immutable telemetry of money movement, security events & admin interventions'
            )}
          </p>
        </div>

        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={handleExportCsv}
            disabled={logs.length === 0}
            className="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl bg-sky-500/15 hover:bg-sky-500/25 border border-sky-500/30 text-sm font-semibold text-sky-300 cursor-pointer disabled:opacity-40"
          >
            <Download className="w-4 h-4" />
            <span>{t('ទាញយក CSV', 'Export CSV')}</span>
          </button>

          <button
            type="button"
            onClick={() => loadLogs()}
            disabled={loading}
            className="inline-flex items-center gap-2 px-4 py-2.5 rounded-xl bg-[#0E1628] hover:bg-white/10 border border-white/10 text-sm font-semibold text-slate-200 cursor-pointer"
          >
            <RefreshCw className={`w-4 h-4 ${loading ? 'animate-spin text-sky-400' : ''}`} />
            <span>{t('ផ្ទុកឡើងវិញ', 'Refresh')}</span>
          </button>
        </div>
      </div>

      {error && (
        <div className="p-4 rounded-2xl bg-rose-500/10 border border-rose-500/30 text-rose-200 text-sm flex items-start gap-3">
          <AlertTriangle className="w-5 h-5 text-rose-400 shrink-0 mt-0.5" />
          <div>
            <div className="font-semibold">{t('មានបញ្ហា', 'Error')}</div>
            <div className="text-xs font-mono text-rose-300/80 mt-0.5">{error}</div>
            {error.includes('admin_list_audit_logs') && (
              <div className="text-xs text-slate-300 mt-1">
                {t(
                  'សូម Run ឯកសារ RUN_ALL_WEB_ADMIN_SQL.sql ក្នុង Supabase SQL Editor ជាមុនសិន។',
                  'Please run RUN_ALL_WEB_ADMIN_SQL.sql in Supabase SQL Editor first.'
                )}
              </div>
            )}
          </div>
        </div>
      )}

      {/* Search & Action Filter */}
      <div className="flex flex-col md:flex-row gap-3 items-stretch md:items-center justify-between">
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
                'ស្វែងរកតាម Action, User, Entity ឬ JSON details...',
                'Search action, user, entity or JSON details...'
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

        <select
          value={selectedAction}
          onChange={(e) => setSelectedAction(e.target.value)}
          className="px-3.5 py-2.5 rounded-xl bg-[#0E1628] border border-white/10 text-xs font-semibold text-slate-200 focus:outline-none focus:border-sky-500"
        >
          <option value="all">{t('គ្រប់សកម្មភាព (All Actions)', 'All Actions')}</option>
          {actions.map((act) => (
            <option key={act} value={act}>
              {act}
            </option>
          ))}
        </select>
      </div>

      {/* Table */}
      <div className="bg-[#0E1628] border border-white/10 rounded-2xl overflow-hidden">
        <div className="px-5 py-3 border-b border-white/10 text-xs text-slate-400">
          {t(`បង្ហាញ ${logs.length} នៃកំណត់ត្រាសរុប ${total}`, `Showing ${logs.length} of ${total} audit records`)}
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-left border-collapse">
            <thead>
              <tr className="border-b border-white/10 text-[11px] font-semibold uppercase tracking-wider text-slate-400 bg-[#0B1220]">
                <th className="py-3.5 px-5">{t('សកម្មភាព (Action)', 'Action')}</th>
                <th className="py-3.5 px-4">{t('អ្នកប្រើប្រាស់', 'User')}</th>
                <th className="py-3.5 px-4">{t('គោលដៅ (Entity)', 'Entity')}</th>
                <th className="py-3.5 px-4">{t('ពេលវេលា', 'Timestamp')}</th>
                <th className="py-3.5 px-5 text-right">{t('JSON', 'Inspect')}</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-white/5 text-sm">
              {logs.length === 0 ? (
                <tr>
                  <td colSpan={5} className="py-12 text-center text-slate-500">
                    {loading ? t('កំពុងទាញទិន្នន័យ...', 'Loading logs...') : t('មិនមានកំណត់ត្រាទេ', 'No audit logs found')}
                  </td>
                </tr>
              ) : (
                logs.map((log) => (
                  <tr key={log.id} className="hover:bg-white/[0.02]">
                    <td className="py-3.5 px-5">
                      <span className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg text-xs font-mono font-semibold bg-sky-500/15 text-sky-300 border border-sky-500/25">
                        <Activity className="w-3 h-3" />
                        {log.action}
                      </span>
                    </td>
                    <td className="py-3.5 px-4 text-xs">
                      <div className="font-semibold text-white">{log.user_name}</div>
                      <div className="text-slate-400">{log.user_email ?? '-'}</div>
                    </td>
                    <td className="py-3.5 px-4 text-xs text-slate-300 font-mono">
                      {log.entity_type ?? '-'}
                      {log.entity_id ? ` (${log.entity_id.slice(0, 8)}...)` : ''}
                    </td>
                    <td className="py-3.5 px-4 text-xs text-slate-400">
                      {formatDateTime(log.created_at)}
                    </td>
                    <td className="py-3.5 px-5 text-right">
                      <button
                        type="button"
                        onClick={() => setInspectLog(log)}
                        className="px-3 py-1.5 rounded-lg bg-white/5 hover:bg-white/10 border border-white/10 text-xs font-semibold text-slate-200 cursor-pointer"
                      >
                        {t('មើល JSON', 'Details')}
                      </button>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </div>

      {/* JSON Detail Modal */}
      {inspectLog && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/75 backdrop-blur-xs">
          <div className="w-full max-w-lg bg-[#0E1628] border border-white/15 rounded-2xl overflow-hidden">
            <div className="px-5 py-3.5 border-b border-white/10 flex items-center justify-between">
              <div className="text-sm font-bold text-white font-mono">{inspectLog.action}</div>
              <button type="button" onClick={() => setInspectLog(null)} className="text-slate-400 hover:text-white cursor-pointer">
                <X className="w-5 h-5" />
              </button>
            </div>
            <div className="p-5 space-y-3 text-xs">
              <div className="text-slate-400">
                User: <span className="text-white">{inspectLog.user_name}</span> ({inspectLog.user_email ?? '-'})
              </div>
              <div className="text-slate-400">
                Timestamp: <span className="text-slate-200">{formatDateTime(inspectLog.created_at)}</span>
              </div>
              <pre className="p-3.5 rounded-xl bg-[#070B14] border border-white/10 text-emerald-300 overflow-auto max-h-80 font-mono">
                {JSON.stringify(inspectLog.details, null, 2)}
              </pre>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

