import React, { useState } from 'react';
import { AlertCircle, Lock, ShieldAlert, Unlock, X } from 'lucide-react';
import { getErrorMessage } from '../lib/formatters';
import { useI18n } from '../lib/i18n';
import { supabase } from '../lib/supabase';

interface LockUnlockModalProps {
  mode: 'lock' | 'unlock';
  userId: string;
  userName: string;
  userEmail: string | null;
  onClose: () => void;
  onSuccess: () => void;
}

const PRESET_LOCK_REASONS = [
  {
    km: 'សកម្មភាពផ្ទេរប្រាក់ខុសប្រក្រតី ឬគួរឱ្យសង្ស័យ',
    en: 'Abnormal or suspicious transfer activity',
  },
  {
    km: 'សង្ស័យការលួចចូលគណនី (Account Takeover)',
    en: 'Suspected unauthorized account takeover',
  },
  {
    km: 'ព្យាយាម Login / វាយ PIN ខុសច្រើនដង',
    en: 'Repeated failed authentication or PIN attempts',
  },
  {
    km: 'ឯកសារ KYC មិនត្រឹមត្រូវ ឬរង់ចាំការផ្ទៀងផ្ទាត់',
    en: 'KYC discrepancy requiring manual verification',
  },
];

export function LockUnlockModal({
  mode,
  userId,
  userName,
  userEmail,
  onClose,
  onSuccess,
}: LockUnlockModalProps) {
  const { isKm, t } = useI18n();
  const isLock = mode === 'lock';

  const [reason, setReason] = useState(
    isLock
      ? isKm
        ? PRESET_LOCK_REASONS[0].km
        : PRESET_LOCK_REASONS[0].en
      : isKm
      ? 'បានផ្ទៀងផ្ទាត់អត្តសញ្ញាណ និងដោះសោឡើងវិញ'
      : 'Verified identity and cleared security hold'
  );
  const [freezeOrUnfreezeAccounts, setFreezeOrUnfreezeAccounts] = useState(true);
  const [revokeDevices, setRevokeDevices] = useState(true);
  const [resetPinLockout, setResetPinLockout] = useState(true);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!reason.trim()) return;

    setSubmitting(true);
    setError(null);
    try {
      if (isLock) {
        const { error: rpcErr } = await supabase.rpc('admin_lock_user', {
          p_target_user_id: userId,
          p_reason: reason.trim(),
          p_freeze_accounts: freezeOrUnfreezeAccounts,
          p_revoke_devices: revokeDevices,
          p_risk_score: 85,
        });
        if (rpcErr) throw rpcErr;
      } else {
        const { error: rpcErr } = await supabase.rpc('admin_unlock_user', {
          p_target_user_id: userId,
          p_reason: reason.trim(),
          p_unfreeze_accounts: freezeOrUnfreezeAccounts,
          p_reset_pin_lockout: resetPinLockout,
        });
        if (rpcErr) throw rpcErr;
      }

      onSuccess();
    } catch (err) {
      setError(getErrorMessage(err, 'Operation failed'));
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/70 backdrop-blur-xs">
      <div className="w-full max-w-lg bg-[#0E1628] border border-white/15 rounded-2xl shadow-2xl overflow-hidden">
        {/* Header */}
        <div className="px-6 py-4 border-b border-white/10 flex items-center justify-between">
          <div className="flex items-center gap-3">
            <div
              className={`w-10 h-10 rounded-xl flex items-center justify-center ${
                isLock
                  ? 'bg-rose-500/15 text-rose-400 border border-rose-500/30'
                  : 'bg-emerald-500/15 text-emerald-400 border border-emerald-500/30'
              }`}
            >
              {isLock ? <Lock className="w-5 h-5" /> : <Unlock className="w-5 h-5" />}
            </div>
            <div>
              <h2 className="text-base font-bold text-white">
                {isLock
                  ? t('ចាក់សោគណនីអ្នកប្រើប្រាស់ (Lock User)', 'Lock User Account')
                  : t('ដោះសោគណនីអ្នកប្រើប្រាស់ (Unlock User)', 'Unlock User Account')}
              </h2>
              <p className="text-xs text-slate-400">
                {userName} {userEmail ? `(${userEmail})` : ''}
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="p-1.5 rounded-lg text-slate-400 hover:text-white hover:bg-white/5 cursor-pointer"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        <form onSubmit={handleSubmit} className="p-6 space-y-5">
          {isLock && (
            <div className="p-3.5 rounded-xl bg-rose-500/10 border border-rose-500/25 text-xs text-rose-200 flex items-start gap-2.5">
              <ShieldAlert className="w-4 h-4 text-rose-400 shrink-0 mt-0.5" />
              <span>
                {t(
                  'ពេលចាក់សោភ្លាម៖ អ្នកប្រើប្រាស់នេះនឹងមិនអាចផ្ទេរប្រាក់ ឬផ្ទៀងផ្ទាត់ PIN លើ App បានឡើយ ហើយនឹងទទួលបានសារជូនដំណឹងសុវត្ថិភាព។',
                  'Immediate effect: All transfers and PIN verifications on the mobile app will be blocked immediately, and a security notification will be sent.'
                )}
              </span>
            </div>
          )}

          {error && (
            <div className="p-3 rounded-xl bg-rose-500/15 border border-rose-500/30 text-xs text-rose-200 flex items-center gap-2">
              <AlertCircle className="w-4 h-4 text-rose-400 shrink-0" />
              <span>{error}</span>
            </div>
          )}

          {/* Preset chips for Lock */}
          {isLock && (
            <div className="space-y-2">
              <label className="block text-xs font-semibold text-slate-300">
                {t('ជ្រើសរើសមូលហេតុរហ័ស', 'Quick Reason Presets')}
              </label>
              <div className="flex flex-wrap gap-1.5">
                {PRESET_LOCK_REASONS.map((item, idx) => {
                  const text = isKm ? item.km : item.en;
                  return (
                    <button
                      key={idx}
                      type="button"
                      onClick={() => setReason(text)}
                      className={`px-2.5 py-1.5 rounded-lg text-xs border transition-colors cursor-pointer ${
                        reason === text
                          ? 'bg-sky-500/20 border-sky-400 text-sky-200'
                          : 'bg-[#070B14] border-white/10 text-slate-400 hover:text-white'
                      }`}
                    >
                      {text}
                    </button>
                  );
                })}
              </div>
            </div>
          )}

          {/* Reason Input */}
          <div>
            <label className="block text-xs font-semibold text-slate-300 mb-1.5">
              {t('មូលហេតុ (កត់ត្រាក្នុង Audit Log)', 'Reason (Logged in Audit Trail)')}
            </label>
            <textarea
              rows={3}
              required
              value={reason}
              onChange={(e) => setReason(e.target.value)}
              className="w-full px-3.5 py-2.5 rounded-xl bg-[#070B14] border border-white/10 text-sm text-white focus:outline-none focus:border-sky-500"
            />
          </div>

          {/* Action Checkboxes */}
          <div className="space-y-2.5 bg-[#070B14] border border-white/10 rounded-xl p-3.5">
            <label className="flex items-center gap-2.5 text-xs text-slate-200 cursor-pointer">
              <input
                type="checkbox"
                checked={freezeOrUnfreezeAccounts}
                onChange={(e) => setFreezeOrUnfreezeAccounts(e.target.checked)}
                className="rounded border-white/20 bg-slate-900 text-sky-500"
              />
              <span>
                {isLock
                  ? t(
                      'បង្កកគណនីធនាគារ USD/KHR ទាំងអស់របស់ User នេះ',
                      'Also freeze all active USD/KHR bank accounts'
                    )
                  : t(
                      'បើកដំណើរការគណនីធនាគារដែលជាប់ Frozen ឡើងវិញ',
                      'Also unfreeze frozen USD/KHR bank accounts'
                    )}
              </span>
            </label>

            {isLock ? (
              <label className="flex items-center gap-2.5 text-xs text-slate-200 cursor-pointer">
                <input
                  type="checkbox"
                  checked={revokeDevices}
                  onChange={(e) => setRevokeDevices(e.target.checked)}
                  className="rounded border-white/20 bg-slate-900 text-sky-500"
                />
                <span>
                  {t(
                    'ផ្តាច់សិទ្ធិឧបករណ៍ដែលបានទុកចិត្តទាំងអស់ (Revoke Trusted Devices)',
                    'Revoke all trusted devices'
                  )}
                </span>
              </label>
            ) : (
              <label className="flex items-center gap-2.5 text-xs text-slate-200 cursor-pointer">
                <input
                  type="checkbox"
                  checked={resetPinLockout}
                  onChange={(e) => setResetPinLockout(e.target.checked)}
                  className="rounded border-white/20 bg-slate-900 text-sky-500"
                />
                <span>
                  {t(
                    'លុបការជាប់សោ PIN ខុសច្រើនដង (Reset PIN Lockout)',
                    'Clear wrong-PIN attempts and lockout timer'
                  )}
                </span>
              </label>
            )}
          </div>

          {/* Buttons */}
          <div className="flex items-center justify-end gap-2.5 pt-1">
            <button
              type="button"
              onClick={onClose}
              className="px-4 py-2.5 rounded-xl bg-white/5 hover:bg-white/10 text-xs font-semibold text-slate-300 cursor-pointer"
            >
              {t('បោះបង់', 'Cancel')}
            </button>
            <button
              type="submit"
              disabled={submitting || !reason.trim()}
              className={`px-5 py-2.5 rounded-xl text-xs font-semibold text-white cursor-pointer disabled:opacity-50 inline-flex items-center gap-2 ${
                isLock
                  ? 'bg-rose-600 hover:bg-rose-500'
                  : 'bg-emerald-600 hover:bg-emerald-500'
              }`}
            >
              {isLock ? <Lock className="w-3.5 h-3.5" /> : <Unlock className="w-3.5 h-3.5" />}
              <span>
                {submitting
                  ? t('កំពុងដំណើរការ...', 'Processing...')
                  : isLock
                  ? t('បញ្ជាក់ Lock គណនី', 'Confirm Lock User')
                  : t('បញ្ជាក់ Unlock គណនី', 'Confirm Unlock User')}
              </span>
            </button>
          </div>
        </form>
      </div>
    </div>
  );
}

