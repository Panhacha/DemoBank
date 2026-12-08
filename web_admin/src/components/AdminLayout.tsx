import React, { useState } from 'react';
import { Link, NavLink } from 'react-router-dom';
import {
  Activity,
  ArrowLeftRight,
  Bell,
  CheckCircle2,
  CreditCard,
  FileCheck2,
  Globe,
  Globe2,
  Landmark,
  LayoutDashboard,
  LifeBuoy,
  Loader2,
  LogOut,
  Menu,
  PiggyBank,
  Receipt,
  Rocket,
  ShieldAlert,
  ShieldCheck,
  UserCog,
  Users,
  X,
} from 'lucide-react';
import { useAdminAuth } from '../lib/auth';
import { useBackgroundTask } from '../lib/backgroundTask';
import { useI18n } from '../lib/i18n';

interface NavItem {
  to: string;
  labelKm: string;
  labelEn: string;
  icon: React.ComponentType<{ className?: string }>;
  badge?: string;
}

const NAV_ITEMS: NavItem[] = [
  {
    to: '/',
    labelKm: 'ទិដ្ឋភាពទូទៅ',
    labelEn: 'Dashboard',
    icon: LayoutDashboard,
  },
  {
    to: '/users',
    labelKm: 'អ្នកប្រើប្រាស់ & Lock',
    labelEn: 'Users & Lock',
    icon: Users,
  },
  {
    to: '/transfers',
    labelKm: 'ការផ្ទេរប្រាក់ & Fraud',
    labelEn: 'Transfers & Fraud',
    icon: ArrowLeftRight,
  },
  {
    to: '/kyc',
    labelKm: 'ពិនិត្យ KYC & អត្តសញ្ញាណ',
    labelEn: 'KYC & Identity Queue',
    icon: FileCheck2,
  },
  {
    to: '/accounts',
    labelKm: 'គណនី & កម្រិត Limit',
    labelEn: 'Accounts & Limits',
    icon: Landmark,
  },
  {
    to: '/cards',
    labelKm: 'ការគ្រប់គ្រងកាត',
    labelEn: 'Cards Control',
    icon: CreditCard,
  },
  {
    to: '/savings',
    labelKm: 'ប្រាក់សន្សំ & ថវិកា',
    labelEn: 'Savings & Budgets',
    icon: PiggyBank,
  },
  {
    to: '/fx-intl',
    labelKm: 'FX & ផ្ទេរអន្តរជាតិ',
    labelEn: 'FX & International',
    icon: Globe2,
  },
  {
    to: '/security-bills',
    labelKm: 'វិក្កយបត្រ, 2FA & ឧបករណ៍',
    labelEn: 'Bills, 2FA & Devices',
    icon: Receipt,
  },
  {
    to: '/support',
    labelKm: 'មជ្ឈមណ្ឌលជំនួយ (Support)',
    labelEn: 'Support Desk',
    icon: LifeBuoy,
  },
  {
    to: '/audit',
    labelKm: 'Audit Logs',
    labelEn: 'Audit Logs',
    icon: Activity,
  },
  {
    to: '/notifications',
    labelKm: 'ផ្ញើសារជូនដំណឹង',
    labelEn: 'Notifications',
    icon: Bell,
  },
  {
    to: '/app-releases',
    labelKm: 'អាប់ដេត App (OTA/APK)',
    labelEn: 'App Releases',
    icon: Rocket,
  },
  {
    to: '/team',
    labelKm: 'ក្រុម Admin & សិទ្ធិ',
    labelEn: 'Admin Team & Roles',
    icon: UserCog,
  },
];

export function AdminLayout({ children }: { children?: React.ReactNode }) {
  const { admin, signOut } = useAdminAuth();
  const { locale, setLocale, t } = useI18n();
  const { apkUpload } = useBackgroundTask();
  const [sidebarOpen, setSidebarOpen] = useState(false);

  return (
    <div className="min-h-screen bg-[#070B14] text-slate-100 flex">
      {/* Mobile Sidebar Backdrop */}
      {sidebarOpen && (
        <div
          className="fixed inset-0 z-40 bg-black/60 backdrop-blur-xs lg:hidden"
          onClick={() => setSidebarOpen(false)}
        />
      )}

      {/* Sidebar */}
      <aside
        className={`fixed inset-y-0 left-0 z-50 w-72 bg-[#0B1220] border-r border-white/10 flex flex-col shrink-0 transition-transform duration-200 lg:sticky lg:top-0 lg:h-screen lg:translate-x-0 ${
          sidebarOpen ? 'translate-x-0' : '-translate-x-full'
        }`}
      >
        {/* Brand */}
        <div className="h-16 px-5 flex items-center justify-between border-b border-white/10">
          <div className="flex items-center gap-3">
            <div className="w-9 h-9 rounded-xl bg-sky-500/15 border border-sky-400/30 flex items-center justify-center text-sky-400">
              <ShieldCheck className="w-5 h-5" />
            </div>
            <div>
              <div className="font-bold text-sm tracking-tight text-white">
                Demo Bank Admin
              </div>
              <div className="text-[11px] text-slate-400">
                {t('មជ្ឈមណ្ឌលគ្រប់គ្រងប្រព័ន្ធ', 'Operations & Risk Console')}
              </div>
            </div>
          </div>
          <button
            type="button"
            onClick={() => setSidebarOpen(false)}
            className="lg:hidden p-1.5 rounded-lg text-slate-400 hover:text-white hover:bg-white/5"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        {/* Demo Sandbox Pill */}
        <div className="mx-4 mt-4 px-3 py-2 rounded-xl bg-sky-500/10 border border-sky-500/20 flex items-center gap-2 text-xs text-sky-300">
          <ShieldAlert className="w-4 h-4 shrink-0" />
          <span>{t('បរិយាកាស Demo / ការសិក្សា', 'Demo Environment Only')}</span>
        </div>

        {/* Navigation Links */}
        <nav className="flex-1 px-3 py-3 space-y-0.5 overflow-y-auto">
          {NAV_ITEMS.map((item) => {
            const Icon = item.icon;
            return (
              <NavLink
                key={item.to}
                to={item.to}
                end={item.to === '/'}
                onClick={() => setSidebarOpen(false)}
                className={({ isActive }) =>
                  `flex items-center gap-3 px-3.5 py-2 rounded-xl text-sm font-medium transition-colors ${
                    isActive
                      ? 'bg-sky-500/15 text-sky-300 border border-sky-500/30'
                      : 'text-slate-400 hover:text-slate-100 hover:bg-white/5 border border-transparent'
                  }`
                }
              >
                <Icon className="w-4.5 h-4.5 shrink-0" />
                <span className="truncate">{t(item.labelKm, item.labelEn)}</span>
              </NavLink>
            );
          })}
        </nav>

        {/* Admin Account Footer */}
        <div className="p-4 border-t border-white/10 space-y-3">
          <div className="flex items-center gap-3">
            <div className="w-9 h-9 rounded-full bg-emerald-500/15 border border-emerald-500/30 flex items-center justify-center text-emerald-300 font-bold text-sm">
              {admin?.full_name?.charAt(0)?.toUpperCase() ?? 'A'}
            </div>
            <div className="min-w-0 flex-1">
              <div className="text-sm font-semibold text-white truncate">
                {admin?.full_name ?? 'Admin'}
              </div>
              <div className="text-xs text-slate-400 truncate">
                {admin?.email ?? ''}
              </div>
            </div>
            <span className="px-2 py-0.5 rounded-md text-[10px] font-semibold uppercase tracking-wide bg-emerald-500/15 text-emerald-300 border border-emerald-500/30">
              {admin?.role === 'super_admin' ? 'Super' : 'Admin'}
            </span>
          </div>

          <button
            type="button"
            onClick={() => signOut()}
            className="w-full flex items-center justify-center gap-2 px-3 py-2 rounded-xl text-xs font-semibold text-rose-300 bg-rose-500/10 hover:bg-rose-500/20 border border-rose-500/20 transition-colors cursor-pointer"
          >
            <LogOut className="w-4 h-4" />
            <span>{t('ចាកចេញ (Sign Out)', 'Sign Out')}</span>
          </button>
        </div>
      </aside>

      {/* Main Content Area */}
      <div className="flex-1 flex flex-col min-w-0">
        {/* Top Bar */}
        <header className="h-16 px-4 sm:px-6 bg-[#0B1220]/80 backdrop-blur-md border-b border-white/10 flex items-center justify-between sticky top-0 z-30">
          <div className="flex items-center gap-3">
            <button
              type="button"
              onClick={() => setSidebarOpen(true)}
              className="lg:hidden p-2 rounded-xl text-slate-300 hover:bg-white/5"
            >
              <Menu className="w-5 h-5" />
            </button>
            <div className="text-sm text-slate-300 font-medium hidden sm:block">
              {t(
                'គ្រប់គ្រងអ្នកប្រើប្រាស់ ប្រតិបត្តិការ និងសុវត្ថិភាពប្រព័ន្ធ',
                'System Operations, Fraud Control & User Security'
              )}
            </div>
          </div>

          {/* Language Switcher & Background Upload Status */}
          <div className="flex items-center gap-2.5">
            {apkUpload.status === 'uploading' && (
              <Link
                to="/app-releases"
                className="inline-flex items-center gap-2 rounded-xl border border-sky-500/35 bg-sky-500/15 px-3 py-1.5 text-xs font-medium text-sky-300 hover:bg-sky-500/25 transition-colors"
              >
                <Loader2 className="w-3.5 h-3.5 animate-spin" />
                <span className="hidden md:inline">
                  {t('កំពុង Upload APK', 'Uploading APK')}
                  {apkUpload.sizeMb ? ` (${apkUpload.sizeMb} MB)` : '...'}
                </span>
              </Link>
            )}
            {apkUpload.status === 'done' && (
              <Link
                to="/app-releases"
                className="inline-flex items-center gap-2 rounded-xl border border-emerald-500/35 bg-emerald-500/15 px-3 py-1.5 text-xs font-medium text-emerald-300 hover:bg-emerald-500/25 transition-colors"
              >
                <CheckCircle2 className="w-3.5 h-3.5" />
                <span className="hidden md:inline">
                  {t('Upload APK រួចរាល់', 'APK Ready')}
                </span>
              </Link>
            )}
            <div className="flex items-center bg-[#0F172A] border border-white/10 rounded-xl p-1">
              <Globe className="w-3.5 h-3.5 text-slate-400 mx-2" />
              <button
                type="button"
                onClick={() => setLocale('km')}
                className={`px-2.5 py-1 rounded-lg text-xs font-semibold transition-colors cursor-pointer ${
                  locale === 'km'
                    ? 'bg-sky-500 text-white'
                    : 'text-slate-400 hover:text-white'
                }`}
              >
                ខ្មែរ
              </button>
              <button
                type="button"
                onClick={() => setLocale('en')}
                className={`px-2.5 py-1 rounded-lg text-xs font-semibold transition-colors cursor-pointer ${
                  locale === 'en'
                    ? 'bg-sky-500 text-white'
                    : 'text-slate-400 hover:text-white'
                }`}
              >
                EN
              </button>
            </div>
          </div>
        </header>

        {/* Page View */}
        <main className="flex-1 p-4 sm:p-6 lg:p-8 max-w-7xl w-full mx-auto">
          {children}
        </main>
      </div>
    </div>
  );
}

