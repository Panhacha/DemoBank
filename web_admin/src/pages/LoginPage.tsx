import React, { useState } from 'react';
import {
  AlertCircle,
  Eye,
  EyeOff,
  Globe,
  Lock,
  Mail,
  Terminal,
} from 'lucide-react';
import { useAdminAuth } from '../lib/auth';
import { useI18n } from '../lib/i18n';
import { isSupabaseConfigured } from '../lib/supabase';

export function LoginPage() {
  const { signIn, loading, error, clearError } = useAdminAuth();
  const { locale, setLocale, t } = useI18n();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [showBootstrapHelp, setShowBootstrapHelp] = useState(false);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!email.trim() || !password) return;
    setSubmitting(true);
    try {
      await signIn(email, password);
    } catch {
      // Handled via auth context error
    } finally {
      setSubmitting(false);
    }
  };

  const renderErrorText = (errCode: string) => {
    if (errCode === 'FORBIDDEN_ADMIN_ONLY') {
      return t(
        'គណនីនេះមិនមានសិទ្ធិជា Admin ទេ! សូមប្រើគណនី Admin ឬដំឡើង Role = super_admin ក្នុង Supabase ជាមុនសិន។',
        'Access denied: This account does not have Admin privileges (role must be admin or super_admin).'
      );
    }
    if (errCode === 'MIGRATION_MISSING') {
      return t(
        'មិនទាន់បាន Run Migration 00032_web_admin_rbac_and_lock.sql នៅលើ Supabase ទេ។',
        'Supabase migration 00032_web_admin_rbac_and_lock.sql has not been applied yet.'
      );
    }
    return errCode;
  };

  return (
    <div className="min-h-screen bg-[#070B14] flex flex-col justify-center items-center p-4 relative overflow-hidden">
      {/* Subtle Background Glow */}
      <div className="pointer-events-none absolute -top-40 left-1/2 -translate-x-1/2 w-[560px] h-[560px] rounded-full bg-sky-500/10 blur-[120px]" />

      {/* Top Language Toggle */}
      <div className="absolute top-5 right-5 flex items-center bg-[#0E1628] border border-white/10 rounded-xl p-1 z-10">
        <Globe className="w-3.5 h-3.5 text-slate-400 mx-2" />
        <button
          type="button"
          onClick={() => setLocale('km')}
          className={`px-2.5 py-1 rounded-lg text-xs font-semibold cursor-pointer ${
            locale === 'km' ? 'bg-sky-500 text-white' : 'text-slate-400 hover:text-white'
          }`}
        >
          ខ្មែរ
        </button>
        <button
          type="button"
          onClick={() => setLocale('en')}
          className={`px-2.5 py-1 rounded-lg text-xs font-semibold cursor-pointer ${
            locale === 'en' ? 'bg-sky-500 text-white' : 'text-slate-400 hover:text-white'
          }`}
        >
          EN
        </button>
      </div>

      {/* Main Login Card */}
      <div className="w-full max-w-md bg-[#0E1628]/90 backdrop-blur-xl border border-white/10 rounded-3xl p-7 sm:p-8 shadow-2xl relative z-10">
        <div className="flex flex-col items-center text-center mb-7">
          <div className="w-16 h-16 rounded-2xl overflow-hidden border border-purple-400/35 shadow-lg shadow-purple-500/20 mb-4">
            <img
              src="/bank_logo.png"
              alt="Two Banking Logo"
              className="w-full h-full object-cover"
            />
          </div>
          <h1 className="text-2xl font-bold text-white tracking-tight">
            {t('ចូលប្រព័ន្ធ Demo Bank Admin', 'Demo Bank Web Admin')}
          </h1>
          <p className="text-sm text-slate-400 mt-1.5">
            {t(
              'សម្រាប់តែបុគ្គលិក និងអ្នកគ្រប់គ្រងប្រព័ន្ធប៉ុណ្ណោះ',
              'Authorized bank administrators only'
            )}
          </p>
        </div>

        {!isSupabaseConfigured && (
          <div className="mb-5 p-3.5 rounded-2xl bg-rose-500/10 border border-rose-500/30 text-rose-200 text-xs flex items-start gap-2.5">
            <AlertCircle className="w-4 h-4 shrink-0 mt-0.5 text-rose-400" />
            <span>
              {t(
                'សូមកំណត់ VITE_SUPABASE_URL និង VITE_SUPABASE_ANON_KEY ក្នុងឯកសារ web_admin/.env',
                'Please configure VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY in web_admin/.env'
              )}
            </span>
          </div>
        )}

        {error && (
          <div className="mb-5 p-3.5 rounded-2xl bg-rose-500/10 border border-rose-500/30 text-rose-200 text-xs flex items-start gap-2.5">
            <AlertCircle className="w-4 h-4 shrink-0 mt-0.5 text-rose-400" />
            <span className="flex-1 leading-relaxed">{renderErrorText(error)}</span>
          </div>
        )}

        <form onSubmit={handleSubmit} className="space-y-4">
          <div>
            <label className="block text-xs font-semibold text-slate-300 mb-1.5">
              {t('អ៊ីមែល Admin', 'Admin Email')}
            </label>
            <div className="relative">
              <Mail className="w-4 h-4 text-slate-500 absolute left-3.5 top-1/2 -translate-y-1/2" />
              <input
                type="email"
                required
                value={email}
                onChange={(e) => {
                  clearError();
                  setEmail(e.target.value);
                }}
                placeholder="admin@demobank.com"
                className="w-full pl-10 pr-4 py-3 rounded-xl bg-[#070B14] border border-white/10 text-sm text-white placeholder:text-slate-600 focus:outline-none focus:border-sky-500"
              />
            </div>
          </div>

          <div>
            <label className="block text-xs font-semibold text-slate-300 mb-1.5">
              {t('ពាក្យសម្ងាត់', 'Password')}
            </label>
            <div className="relative">
              <Lock className="w-4 h-4 text-slate-500 absolute left-3.5 top-1/2 -translate-y-1/2" />
              <input
                type={showPassword ? 'text' : 'password'}
                required
                value={password}
                onChange={(e) => {
                  clearError();
                  setPassword(e.target.value);
                }}
                placeholder="••••••••••••"
                className="w-full pl-10 pr-11 py-3 rounded-xl bg-[#070B14] border border-white/10 text-sm text-white placeholder:text-slate-600 focus:outline-none focus:border-sky-500"
              />
              <button
                type="button"
                onClick={() => setShowPassword((v) => !v)}
                className="absolute right-3 top-1/2 -translate-y-1/2 text-slate-500 hover:text-slate-300 cursor-pointer"
              >
                {showPassword ? <EyeOff className="w-4 h-4" /> : <Eye className="w-4 h-4" />}
              </button>
            </div>
          </div>

          <button
            type="submit"
            disabled={submitting || loading || !isSupabaseConfigured}
            className="w-full py-3 rounded-xl bg-sky-500 hover:bg-sky-400 disabled:opacity-50 text-white font-semibold text-sm transition-colors cursor-pointer"
          >
            {submitting || loading
              ? t('កំពុងផ្ទៀងផ្ទាត់សិទ្ធិ Admin...', 'Verifying Admin Session...')
              : t('ចូលប្រើប្រាស់ Web Admin', 'Sign In to Admin Console')}
          </button>
        </form>

        {/* Admin Bootstrap Helper */}
        <div className="mt-6 pt-5 border-t border-white/10">
          <button
            type="button"
            onClick={() => setShowBootstrapHelp((v) => !v)}
            className="w-full flex items-center justify-center gap-2 text-xs text-slate-400 hover:text-sky-300 transition-colors cursor-pointer"
          >
            <Terminal className="w-3.5 h-3.5" />
            <span>
              {t(
                'របៀបកំណត់គណនី Admin ដំបូង (SQL Setup)',
                'How to grant first Admin role (SQL Setup)'
              )}
            </span>
          </button>

          {showBootstrapHelp && (
            <div className="mt-3 p-3.5 rounded-xl bg-[#070B14] border border-white/10 text-[11px] text-slate-300 space-y-2">
              <p className="text-slate-400">
                {t(
                  '១. Run ឯកសារ 00032_web_admin_rbac_and_lock.sql ក្នុង Supabase SQL Editor\n២. ដំឡើងគណនីណាមួយជា super_admin ដោយ Run កូដ SQL ខាងក្រោម៖',
                  '1. Run 00032_web_admin_rbac_and_lock.sql in Supabase SQL Editor.\n2. Promote your admin account with:'
                )}
              </p>
              <pre className="p-2.5 rounded-lg bg-black/50 text-emerald-300 overflow-x-auto font-mono">
{`UPDATE public.profiles
SET role = 'super_admin'
WHERE id = (
  SELECT id FROM auth.users
  WHERE email = 'panha@gmail.com'
);`}
              </pre>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

