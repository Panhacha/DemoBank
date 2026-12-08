import { useCallback, useEffect, useState } from 'react';
import {
  AlertTriangle,
  CheckCircle2,
  Eye,
  FileCheck2,
  RefreshCw,
  UserCheck,
  X,
  XCircle,
} from 'lucide-react';
import { formatDateTime, getErrorMessage } from '../lib/formatters';
import { useI18n } from '../lib/i18n';
import { supabase } from '../lib/supabase';
import type { AdminIdentityRequestRow, AdminKycQueueRow } from '../types/kyc';

type KycTab = 'kyc' | 'identity';

export function KycPage() {
  const { t } = useI18n();
  const [tab, setTab] = useState<KycTab>('kyc');
  const [statusFilter, setStatusFilter] = useState<'pending_review' | 'verified' | 'rejected' | 'all'>('pending_review');
  const [idStatusFilter, setIdStatusFilter] = useState<'pending_review' | 'approved' | 'rejected' | 'all'>('pending_review');

  const [kycRows, setKycRows] = useState<AdminKycQueueRow[]>([]);
  const [identityRows, setIdentityRows] = useState<AdminIdentityRequestRow[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

  // Document preview modal
  const [docPreview, setDocPreview] = useState<{ title: string; url: string } | null>(null);
  // Reject reason modal
  const [rejectModal, setRejectModal] = useState<{
    kind: 'kyc' | 'identity';
    targetId: string;
    name: string;
  } | null>(null);
  const [rejectReason, setRejectReason] = useState('');
  const [busy, setBusy] = useState(false);

  const loadQueues = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const [kycRes, idRes] = await Promise.all([
        supabase.rpc('admin_list_kyc_queue', {
          p_status: statusFilter,
          p_limit: 50,
        }),
        supabase.rpc('admin_list_identity_requests', {
          p_status: idStatusFilter,
          p_limit: 50,
        }),
      ]);

      if (kycRes.error) throw kycRes.error;
      if (idRes.error) throw idRes.error;

      setKycRows((kycRes.data as AdminKycQueueRow[]) ?? []);
      setIdentityRows((idRes.data as AdminIdentityRequestRow[]) ?? []);
    } catch (e) {
      setError(getErrorMessage(e, 'Failed to load KYC queues'));
    } finally {
      setLoading(false);
    }
  }, [statusFilter, idStatusFilter]);

  useEffect(() => {
    loadQueues();
  }, [loadQueues]);

  const handleOpenDocument = async (bucket: string, path: string, title: string) => {
    setError(null);
    try {
      const { data, error: signErr } = await supabase.storage
        .from(bucket)
        .createSignedUrl(path, 300);
      if (signErr || !data?.signedUrl) {
        throw signErr ?? new Error('Could not create signed URL');
      }
      setDocPreview({ title, url: data.signedUrl });
    } catch (e) {
      setError(getErrorMessage(e, 'Failed to load document preview'));
    }
  };

  const handleApproveKyc = async (userId: string, level: 1 | 2) => {
    setBusy(true);
    setError(null);
    setNotice(null);
    try {
      const { error: rpcErr } = await supabase.rpc('admin_review_kyc', {
        p_target_user_id: userId,
        p_decision: 'approve',
        p_approved_level: level,
        p_reason: null,
      });
      if (rpcErr) throw rpcErr;
      setNotice(t(`បានអនុម័ត KYC Level ${level} ដោយជោគជ័យ`, `Approved KYC Level ${level}`));
      await loadQueues();
    } catch (e) {
      setError(getErrorMessage(e, 'Failed to approve KYC'));
    } finally {
      setBusy(false);
    }
  };

  const handleApproveIdentity = async (requestId: string) => {
    setBusy(true);
    setError(null);
    setNotice(null);
    try {
      const { error: rpcErr } = await supabase.rpc('admin_review_identity_change', {
        p_request_id: requestId,
        p_decision: 'approve',
        p_reason: null,
      });
      if (rpcErr) throw rpcErr;
      setNotice(t('បានអនុម័តសំណើប្តូរព័ត៌មានអត្តសញ្ញាណរួចរាល់', 'Identity change request approved'));
      await loadQueues();
    } catch (e) {
      setError(getErrorMessage(e, 'Failed to approve identity request'));
    } finally {
      setBusy(false);
    }
  };

  const handleConfirmReject = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!rejectModal) return;
    setBusy(true);
    setError(null);
    setNotice(null);
    try {
      if (rejectModal.kind === 'kyc') {
        const { error: rpcErr } = await supabase.rpc('admin_review_kyc', {
          p_target_user_id: rejectModal.targetId,
          p_decision: 'reject',
          p_approved_level: 0,
          p_reason: rejectReason.trim() || 'Unclear or mismatched document',
        });
        if (rpcErr) throw rpcErr;
        setNotice(t('បានបដិសេធសំណើ KYC', 'KYC submission rejected'));
      } else {
        const { error: rpcErr } = await supabase.rpc('admin_review_identity_change', {
          p_request_id: rejectModal.targetId,
          p_decision: 'reject',
          p_reason: rejectReason.trim() || 'Supporting document insufficient',
        });
        if (rpcErr) throw rpcErr;
        setNotice(t('បានបដិសេធសំណើប្តូរអត្តសញ្ញាណ', 'Identity request rejected'));
      }
      setRejectModal(null);
      setRejectReason('');
      await loadQueues();
    } catch (err) {
      setError(getErrorMessage(err, 'Reject failed'));
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4">
        <div>
          <h1 className="text-2xl font-bold text-white tracking-tight">
            {t('ពិនិត្យ KYC & សំណើប្តូរព័ត៌មានអត្តសញ្ញាណ', 'KYC & Identity Review Queue')}
          </h1>
          <p className="text-sm text-slate-400 mt-1">
            {t(
              'ពិនិត្យឯកសារអត្តសញ្ញាណប័ណ្ណ និងអនុម័តការដំឡើងកម្រិតប្រើប្រាស់ App',
              'Verify submitted ID documents and approve KYC tiers or identity update requests'
            )}
          </p>
        </div>

        <button
          type="button"
          onClick={() => loadQueues()}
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
            {error.includes('admin_list_kyc_queue') && (
              <div className="text-xs text-slate-300 mt-1">
                {t(
                  'សូម Run ឯកសារ 00036_web_admin_kyc_and_accounts.sql ក្នុង Supabase SQL Editor ជាមុនសិន។',
                  'Please run supabase/migrations/00036_web_admin_kyc_and_accounts.sql in Supabase SQL Editor first.'
                )}
              </div>
            )}
          </div>
        </div>
      )}

      {notice && (
        <div className="p-3.5 rounded-2xl bg-emerald-500/10 border border-emerald-500/30 text-emerald-200 text-xs flex items-center justify-between">
          <div className="flex items-center gap-2">
            <CheckCircle2 className="w-4 h-4 text-emerald-400" />
            <span>{notice}</span>
          </div>
          <button type="button" onClick={() => setNotice(null)} className="text-emerald-300 hover:text-white cursor-pointer">
            <X className="w-4 h-4" />
          </button>
        </div>
      )}

      {/* Tabs */}
      <div className="flex flex-wrap items-center gap-2 border-b border-white/10 pb-3">
        <button
          type="button"
          onClick={() => setTab('kyc')}
          className={`inline-flex items-center gap-2 px-4 py-2 rounded-xl text-xs font-semibold cursor-pointer ${
            tab === 'kyc'
              ? 'bg-sky-500 text-white'
              : 'bg-[#0E1628] text-slate-300 border border-white/10 hover:bg-white/5'
          }`}
        >
          <FileCheck2 className="w-4 h-4" />
          <span>{t('ការផ្ទៀងផ្ទាត់ KYC', 'KYC Submissions')} ({kycRows.length})</span>
        </button>

        <button
          type="button"
          onClick={() => setTab('identity')}
          className={`inline-flex items-center gap-2 px-4 py-2 rounded-xl text-xs font-semibold cursor-pointer ${
            tab === 'identity'
              ? 'bg-sky-500 text-white'
              : 'bg-[#0E1628] text-slate-300 border border-white/10 hover:bg-white/5'
          }`}
        >
          <UserCheck className="w-4 h-4" />
          <span>{t('សំណើប្តូរអត្តសញ្ញាណ (Module 11)', 'Identity Change Requests')} ({identityRows.length})</span>
        </button>
      </div>

      {/* Tab 1: KYC Submissions */}
      {tab === 'kyc' && (
        <div className="space-y-4">
          <div className="flex flex-wrap gap-1.5 bg-[#0E1628] border border-white/10 rounded-xl p-1 text-xs w-fit">
            {(
              [
                { id: 'pending_review', km: 'កំពុងរង់ចាំ', en: 'Pending Review' },
                { id: 'verified', km: 'បានអនុម័ត', en: 'Verified' },
                { id: 'rejected', km: 'បានបដិសេធ', en: 'Rejected' },
                { id: 'all', km: 'ទាំងអស់', en: 'All' },
              ] as const
            ).map((f) => (
              <button
                key={f.id}
                type="button"
                onClick={() => setStatusFilter(f.id)}
                className={`px-3 py-1.5 rounded-lg font-semibold cursor-pointer ${
                  statusFilter === f.id ? 'bg-sky-500 text-white' : 'text-slate-400 hover:text-white'
                }`}
              >
                {t(f.km, f.en)}
              </button>
            ))}
          </div>

          {kycRows.length === 0 ? (
            <div className="p-12 rounded-2xl bg-[#0E1628] border border-white/10 text-center text-sm text-slate-400">
              {t('គ្មានសំណើ KYC ក្នុងប្រភេទនេះទេ', 'No KYC submissions in this status')}
            </div>
          ) : (
            <div className="space-y-4">
              {kycRows.map((k) => (
                <div
                  key={k.user_id}
                  className="p-5 rounded-2xl bg-[#0E1628] border border-white/10 space-y-4"
                >
                  <div className="flex flex-col lg:flex-row lg:items-start lg:justify-between gap-4">
                    <div className="space-y-1.5">
                      <div className="flex flex-wrap items-center gap-2">
                        <span className="text-base font-bold text-white">
                          {k.full_name_en || k.profile_name}
                          {k.full_name_km ? ` (${k.full_name_km})` : ''}
                        </span>
                        <span
                          className={`px-2 py-0.5 rounded-md text-xs font-semibold ${
                            k.status === 'verified'
                              ? 'bg-emerald-500/15 text-emerald-300'
                              : k.status === 'rejected'
                              ? 'bg-rose-500/15 text-rose-300'
                              : 'bg-sky-500/15 text-sky-300'
                          }`}
                        >
                          {k.status} • L{k.level}
                        </span>
                      </div>

                      <div className="text-xs text-slate-400">
                        {k.email ?? '-'} • {t('ដាក់ស្នើ', 'Submitted')}: {formatDateTime(k.submitted_at)}
                      </div>

                      <div className="grid grid-cols-2 sm:grid-cols-4 gap-3 pt-2 text-xs">
                        <div>
                          <div className="text-slate-500">Doc Type</div>
                          <div className="text-slate-200 font-medium">{k.document_type ?? '-'}</div>
                        </div>
                        <div>
                          <div className="text-slate-500">ID Number</div>
                          <div className="text-slate-200 font-mono">{k.id_number ?? '-'}</div>
                        </div>
                        <div>
                          <div className="text-slate-500">DOB / Nationality</div>
                          <div className="text-slate-200">{k.date_of_birth ?? '-'} • {k.nationality ?? '-'}</div>
                        </div>
                        <div>
                          <div className="text-slate-500">Risk / Liveness</div>
                          <div className="text-slate-200">
                            {k.risk_rating} • {k.liveness_score ?? 0}%
                          </div>
                        </div>
                      </div>
                    </div>

                    {k.status === 'pending_review' && (
                      <div className="flex flex-wrap items-center gap-2 shrink-0">
                        <button
                          type="button"
                          disabled={busy}
                          onClick={() => handleApproveKyc(k.user_id, 1)}
                          className="px-3.5 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-xs font-semibold text-white cursor-pointer disabled:opacity-50"
                        >
                          {t('អនុម័ត Level 1', 'Approve L1')}
                        </button>
                        <button
                          type="button"
                          disabled={busy}
                          onClick={() => handleApproveKyc(k.user_id, 2)}
                          className="px-3.5 py-2 rounded-xl bg-sky-600 hover:bg-sky-500 text-xs font-semibold text-white cursor-pointer disabled:opacity-50"
                        >
                          {t('អនុម័ត Level 2', 'Approve L2')}
                        </button>
                        <button
                          type="button"
                          disabled={busy}
                          onClick={() => {
                            setRejectReason('');
                            setRejectModal({
                              kind: 'kyc',
                              targetId: k.user_id,
                              name: k.full_name_en || k.profile_name,
                            });
                          }}
                          className="px-3.5 py-2 rounded-xl bg-rose-600/20 hover:bg-rose-600/35 border border-rose-500/40 text-xs font-semibold text-rose-300 cursor-pointer disabled:opacity-50"
                        >
                          {t('បដិសេធ', 'Reject')}
                        </button>
                      </div>
                    )}
                  </div>

                  {/* Documents */}
                  {k.documents && k.documents.length > 0 && (
                    <div className="pt-3 border-t border-white/10 flex flex-wrap gap-2">
                      {k.documents.map((doc) => (
                        <button
                          key={doc.id}
                          type="button"
                          onClick={() =>
                            handleOpenDocument('kyc-documents', doc.storage_path, `${doc.type} — ${k.profile_name}`)
                          }
                          className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-[#070B14] border border-white/10 hover:border-sky-500/40 text-xs text-sky-300 cursor-pointer"
                        >
                          <Eye className="w-3.5 h-3.5" />
                          <span>{doc.type}</span>
                        </button>
                      ))}
                    </div>
                  )}
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {/* Tab 2: Identity Change Requests */}
      {tab === 'identity' && (
        <div className="space-y-4">
          <div className="flex flex-wrap gap-1.5 bg-[#0E1628] border border-white/10 rounded-xl p-1 text-xs w-fit">
            {(
              [
                { id: 'pending_review', km: 'កំពុងរង់ចាំ', en: 'Pending Review' },
                { id: 'approved', km: 'បានអនុម័ត', en: 'Approved' },
                { id: 'rejected', km: 'បានបដិសេធ', en: 'Rejected' },
                { id: 'all', km: 'ទាំងអស់', en: 'All' },
              ] as const
            ).map((f) => (
              <button
                key={f.id}
                type="button"
                onClick={() => setIdStatusFilter(f.id)}
                className={`px-3 py-1.5 rounded-lg font-semibold cursor-pointer ${
                  idStatusFilter === f.id ? 'bg-sky-500 text-white' : 'text-slate-400 hover:text-white'
                }`}
              >
                {t(f.km, f.en)}
              </button>
            ))}
          </div>

          {identityRows.length === 0 ? (
            <div className="p-12 rounded-2xl bg-[#0E1628] border border-white/10 text-center text-sm text-slate-400">
              {t('គ្មានសំណើប្តូរព័ត៌មានអត្តសញ្ញាណទេ', 'No identity change requests in this filter')}
            </div>
          ) : (
            <div className="space-y-4">
              {identityRows.map((req) => (
                <div
                  key={req.id}
                  className="p-5 rounded-2xl bg-[#0E1628] border border-white/10 flex flex-col lg:flex-row lg:items-center lg:justify-between gap-4"
                >
                  <div className="space-y-2 flex-1">
                    <div className="flex items-center gap-2">
                      <span className="text-base font-bold text-white">{req.user_name}</span>
                      <span className="px-2 py-0.5 rounded bg-sky-500/15 text-sky-300 text-xs font-semibold">
                        {req.status}
                      </span>
                    </div>
                    <div className="text-xs text-slate-400">
                      {req.user_email ?? '-'} • {formatDateTime(req.created_at)}
                    </div>
                    <div className="p-3 rounded-xl bg-[#070B14] border border-white/10 text-xs space-y-1">
                      <div className="text-slate-400">
                        Old: <span className="text-slate-200">{req.old_value_masked || '-'}</span>
                      </div>
                      <div className="text-slate-400">
                        Requested New: <span className="text-emerald-300 font-mono">{req.new_value_encrypted}</span>
                      </div>
                      <div className="text-slate-400">
                        Reason: <span className="text-slate-200">{req.reason || '-'}</span>
                      </div>
                    </div>
                  </div>

                  <div className="flex flex-wrap items-center gap-2 shrink-0">
                    {req.supporting_doc_path && (
                      <button
                        type="button"
                        onClick={() =>
                          handleOpenDocument(
                            'kyc-documents',
                            req.supporting_doc_path!,
                            `Supporting Doc — ${req.user_name}`
                          )
                        }
                        className="inline-flex items-center gap-1.5 px-3 py-2 rounded-xl bg-white/5 border border-white/10 text-xs text-sky-300 cursor-pointer"
                      >
                        <Eye className="w-3.5 h-3.5" />
                        <span>{t('មើលឯកសារ', 'View Doc')}</span>
                      </button>
                    )}

                    {req.status === 'pending_review' && (
                      <>
                        <button
                          type="button"
                          disabled={busy}
                          onClick={() => handleApproveIdentity(req.id)}
                          className="inline-flex items-center gap-1.5 px-3.5 py-2 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-xs font-semibold text-white cursor-pointer"
                        >
                          <CheckCircle2 className="w-3.5 h-3.5" />
                          <span>{t('អនុម័ត', 'Approve')}</span>
                        </button>
                        <button
                          type="button"
                          disabled={busy}
                          onClick={() => {
                            setRejectReason('');
                            setRejectModal({
                              kind: 'identity',
                              targetId: req.id,
                              name: req.user_name,
                            });
                          }}
                          className="inline-flex items-center gap-1.5 px-3.5 py-2 rounded-xl bg-rose-600/20 hover:bg-rose-600/35 border border-rose-500/40 text-xs font-semibold text-rose-300 cursor-pointer"
                        >
                          <XCircle className="w-3.5 h-3.5" />
                          <span>{t('បដិសេធ', 'Reject')}</span>
                        </button>
                      </>
                    )}
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {/* Signed URL Document Preview Modal */}
      {docPreview && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/80 backdrop-blur-xs">
          <div className="w-full max-w-2xl bg-[#0E1628] border border-white/15 rounded-2xl overflow-hidden">
            <div className="px-5 py-3.5 border-b border-white/10 flex items-center justify-between">
              <div className="text-sm font-bold text-white">{docPreview.title}</div>
              <button type="button" onClick={() => setDocPreview(null)} className="text-slate-400 hover:text-white cursor-pointer">
                <X className="w-5 h-5" />
              </button>
            </div>
            <div className="p-4 bg-[#070B14] flex justify-center max-h-[75vh] overflow-auto">
              <img src={docPreview.url} alt={docPreview.title} className="max-w-full rounded-xl object-contain" />
            </div>
          </div>
        </div>
      )}

      {/* Reject Reason Modal */}
      {rejectModal && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/75 backdrop-blur-xs">
          <div className="w-full max-w-md bg-[#0E1628] border border-white/15 rounded-2xl p-6 space-y-4">
            <div className="flex items-center justify-between">
              <h3 className="text-base font-bold text-white">
                {t('បដិសេធសំណើ', 'Reject Submission')} — {rejectModal.name}
              </h3>
              <button type="button" onClick={() => setRejectModal(null)} className="text-slate-400 hover:text-white cursor-pointer">
                <X className="w-5 h-5" />
              </button>
            </div>
            <form onSubmit={handleConfirmReject} className="space-y-4">
              <textarea
                rows={3}
                required
                value={rejectReason}
                onChange={(e) => setRejectReason(e.target.value)}
                placeholder={t('សូមបញ្ជាក់មូលហេតុនៃការបដិសេធ...', 'Enter rejection reason...')}
                className="w-full px-3.5 py-2.5 rounded-xl bg-[#070B14] border border-white/10 text-sm text-white focus:outline-none focus:border-rose-500"
              />
              <div className="flex justify-end gap-2">
                <button
                  type="button"
                  onClick={() => setRejectModal(null)}
                  className="px-4 py-2 rounded-xl bg-white/5 text-xs font-semibold text-slate-300 cursor-pointer"
                >
                  {t('បោះបង់', 'Cancel')}
                </button>
                <button
                  type="submit"
                  disabled={busy}
                  className="px-4 py-2 rounded-xl bg-rose-600 hover:bg-rose-500 text-xs font-semibold text-white cursor-pointer"
                >
                  {busy ? t('កំពុងបញ្ជូន...', 'Submitting...') : t('បញ្ជាក់ការបដិសេធ', 'Confirm Reject')}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
}

