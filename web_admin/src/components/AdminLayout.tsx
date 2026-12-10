import React, { useMemo, useState } from 'react';
import { Link, NavLink, useLocation, useNavigate } from 'react-router-dom';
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
  Search,
  ShieldAlert,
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
  group: 'overview' | 'banking' | 'security' | 'system';
}

const NAV_ITEMS: NavItem[] = [
  {
    to: '/',
    labelKm: 'ទិដ្ឋភាពទូទៅ',
    labelEn: 'Dashboard',
    icon: LayoutDashboard,
    group: 'overview',
  },
  {
    to: '/users',
    labelKm: 'អ្នកប្រើប្រាស់ & Lock',
    labelEn: 'Users & Lock',
    icon: Users,
    group: 'security',
  },
  {
    to: '/transfers',
    labelKm: 'ការផ្ទេរប្រាក់ & Fraud',
    labelEn: 'Transfers & Fraud',
    icon: ArrowLeftRight,
    group: 'banking',
  },
  {
    to: '/kyc',
    labelKm: 'ពិនិត្យ KYC & អត្តសញ្ញាណ',
    labelEn: 'KYC & Identity Queue',
    icon: FileCheck2,
    group: 'security',
  },
  {
    to: '/accounts',
    labelKm: 'គណនី & កម្រិត Limit',
    labelEn: 'Accounts & Limits',
    icon: Landmark,
    group: 'banking',
  },
  {
    to: '/cards',
    labelKm: 'ការគ្រប់គ្រងកាត',
    labelEn: 'Cards Control',
    icon: CreditCard,
    group: 'banking',
  },
  {
    to: '/savings',
    labelKm: 'ប្រាក់សន្សំ & ថវិកា',
    labelEn: 'Savings & Budgets',
    icon: PiggyBank,
    group: 'banking',
  },
  {
    to: '/fx-intl',
    labelKm: 'FX & ផ្ទេរអន្តរជាតិ',
    labelEn: 'FX & International',
    icon: Globe2,
    group: 'banking',
  },
  {
    to: '/security-bills',
    labelKm: 'វិក្កយបត្រ, 2FA & ឧបករណ៍',
    labelEn: 'Bills, 2FA & Devices',
    icon: Receipt,
    group: 'security',
  },
  {
    to: '/support',
    labelKm: 'មជ្ឈមណ្ឌលជំនួយ (Support)',
    labelEn: 'Support Desk',
    icon: LifeBuoy,
    group: 'system',
  },
  {
    to: '/audit',
    labelKm: 'Audit Logs',
    labelEn: 'Audit Logs',
    icon: Activity,
    group: 'security',
  },
  {
    to: '/notifications',
    labelKm: 'ផ្ញើសារជូនដំណឹង',
    labelEn: 'Notifications',
    icon: Bell,
    group: 'system',
  },
  {
    to: '/app-releases',
    labelKm: 'អាប់ដេត App (OTA/APK)',
    labelEn: 'App Releases',
    icon: Rocket,
    group: 'system',
  },
  {
    to: '/team',
    labelKm: 'ក្រុម Admin & សិទ្ធិ',
    labelEn: 'Admin Team & Roles',
    icon: UserCog,
    group: 'system',
  },
];

const GROUP_LABELS: Record<NavItem['group'], { km: string; en: string }> = {
  overview: { km: 'ទិដ្ឋភាពរួម', en: 'Overview' },
  banking: { km: 'ធនាគារ និងប្រតិបត្តិការ', en: 'Banking & Treasury' },
  security: { km: 'សុវត្ថិភាព និង KYC', en: 'Risk & Security' },
  system: { km: 'ប្រព័ន្ធ និងការគ្រប់គ្រង', en: 'Platform & Team' },
};

export function AdminLayout({ children }: { children?: React.ReactNode }) {
  const { admin, signOut } = useAdminAuth();
  const { locale, setLocale, t } = useI18n();
  const { apkUpload } = useBackgroundTask();
  const [sidebarOpen, setSidebarOpen] = useState(false);
  const [quickQuery, setQuickQuery] = useState('');
  const [searchFocused, setSearchFocused] = useState(false);
  const location = useLocation();
  const navigate = useNavigate();

  const currentNav = NAV_ITEMS.find((item) => item.to === location.pathname);

  const quickMatches = useMemo(() => {
    const q = quickQuery.trim().toLowerCase();
    if (!q) return [];
    return NAV_ITEMS.filter(
      (item) =>
        item.labelEn.toLowerCase().includes(q) ||
        item.labelKm.toLowerCase().includes(q) ||
        item.to.toLowerCase().includes(q)
    ).slice(0, 6);
  }, [quickQuery]);

  const groups: NavItem['group'][] = ['overview', 'banking', 'security', 'system'];

  return (
    <div className="min-h-screen bg-transparent text-[#F5F5F7] flex">
      {/* Mobile Sidebar Backdrop */}
      {sidebarOpen && (
        <div
          className="fixed inset-0 z-40 bg-black/60 backdrop-blur-sm lg:hidden"
          onClick={() => setSidebarOpen(false)}
        />
      )}

      {/* Floating macOS Glass Window Sidebar */}
      <aside
        className={`fixed inset-y-0 left-0 z-50 w-72 apple-glass-bar border-r lg:border border-white/[0.11] lg:my-3.5 lg:ml-3.5 lg:h-[calc(100vh-1.75rem)] lg:rounded-[28px] lg:shadow-[0_24px_60px_-15px_rgba(0,0,0,0.85)] flex flex-col shrink-0 transition-transform duration-200 lg:sticky lg:top-3.5 lg:translate-x-0 overflow-hidden ${
          sidebarOpen ? 'translate-x-0' : '-translate-x-full'
        }`}
      >
        {/* macOS Window Traffic Lights & Brand */}
        <div className="px-5 pt-4 pb-3.5 border-b border-white/[0.07] space-y-3">
          <div className="flex items-center justify-between">
            <div className="flex items-center gap-1.5">
              <span className="w-2.5 h-2.5 rounded-full bg-[#FF5F57] inline-block" />
              <span className="w-2.5 h-2.5 rounded-full bg-[#FEBC2E] inline-block" />
              <span className="w-2.5 h-2.5 rounded-full bg-[#28C840] inline-block" />
            </div>
            <span className="px-2 py-0.5 rounded-full bg-[#F96332]/15 border border-[#F96332]/30 text-[10px] font-medium text-[#FF8A5B] inline-flex items-center gap-1">
              <ShieldAlert className="w-3 h-3" />
              {t('Demo', 'Demo')}
            </span>
          </div>

          <div className="flex items-center justify-between gap-2">
            <div className="flex items-center gap-3 min-w-0">
              <div className="w-10 h-10 rounded-[13px] overflow-hidden border border-white/15 shadow-md shadow-black/40 shrink-0">
                <img
                  src="/bank_logo.png"
                  alt="Two Banking Logo"
                  className="w-full h-full object-cover"
                />
              </div>
              <div className="min-w-0">
                <div className="font-semibold text-[14px] tracking-tight text-white truncate">
                  Demo Bank Admin
                </div>
                <div className="text-[11px] text-[#7D97AD] truncate">
                  {t('មជ្ឈមណ្ឌលគ្រប់គ្រងប្រព័ន្ធ', 'Operations & Risk Console')}
                </div>
              </div>
            </div>
            <button
              type="button"
              onClick={() => setSidebarOpen(false)}
              className="lg:hidden p-1.5 rounded-full text-[#8E8E93] hover:text-white hover:bg-white/10"
            >
              <X className="w-5 h-5" />
            </button>
          </div>
        </div>

        {/* Grouped Apple Navigation Links */}
        <nav className="flex-1 px-3 py-3 space-y-4 overflow-y-auto">
          {groups.map((group) => {
            const items = NAV_ITEMS.filter((i) => i.group === group);
            return (
              <div key={group} className="space-y-1">
                <div className="px-3 text-[10px] font-semibold uppercase tracking-[0.08em] text-[#5C768D]">
                  {t(GROUP_LABELS[group].km, GROUP_LABELS[group].en)}
                </div>
                {items.map((item) => {
                  const Icon = item.icon;
                  return (
                    <NavLink
                      key={item.to}
                      to={item.to}
                      end={item.to === '/'}
                      onClick={() => setSidebarOpen(false)}
                      className={({ isActive }) =>
                        `flex items-center gap-3 px-3 py-2 rounded-[12px] text-[13px] font-medium transition-all ${
                          isActive
                            ? 'bg-[#F96332] text-white shadow-[0_6px_18px_-4px_rgba(249,99,50,0.52)]'
                            : 'text-[#8FA8BE] hover:text-white hover:bg-[#192D42]/70'
                        }`
                      }
                    >
                      <Icon className="w-[16px] h-[16px] shrink-0" />
                      <span className="truncate">{t(item.labelKm, item.labelEn)}</span>
                    </NavLink>
                  );
                })}
              </div>
            );
          })}
        </nav>

        {/* Admin Account Card */}
        <div className="p-3.5 border-t border-white/[0.07] space-y-2.5 bg-[#0A131C]/50">
          <div className="flex items-center gap-3 p-2.5 rounded-2xl bg-[#142537]/70 border border-[#91C2E8]/[0.12]">
            <div className="w-9 h-9 rounded-full bg-[#22C55E]/15 border border-[#22C55E]/35 flex items-center justify-center text-[#4ADE80] font-semibold text-sm shrink-0">
              {admin?.full_name?.charAt(0)?.toUpperCase() ?? 'A'}
            </div>
            <div className="min-w-0 flex-1">
              <div className="text-[13px] font-semibold text-white truncate">
                {admin?.full_name ?? 'Admin'}
              </div>
              <div className="text-[11px] text-[#7D97AD] truncate">
                {admin?.email ?? ''}
              </div>
            </div>
            <span className="px-2 py-0.5 rounded-full text-[10px] font-semibold uppercase tracking-wide bg-[#22C55E]/15 text-[#4ADE80] border border-[#22C55E]/30">
              {admin?.role === 'super_admin' ? 'Super' : 'Admin'}
            </span>
          </div>

          <button
            type="button"
            onClick={() => signOut()}
            className="w-full flex items-center justify-center gap-2 px-3 py-2 rounded-xl text-xs font-semibold text-[#FF7A6B] bg-[#EF4444]/10 hover:bg-[#EF4444]/20 border border-[#EF4444]/25 transition-colors cursor-pointer"
          >
            <LogOut className="w-3.5 h-3.5" />
            <span>{t('ចាកចេញ (Sign Out)', 'Sign Out')}</span>
          </button>
        </div>
      </aside>

      {/* Main Content Area */}
      <div className="flex-1 flex flex-col min-w-0">
        {/* Floating Glass Top Bar + Spotlight Quick Jump */}
        <header className="h-15 px-4 sm:px-6 lg:mx-6 lg:mt-3.5 lg:rounded-[20px] apple-glass-bar border-b lg:border border-white/[0.09] flex items-center justify-between gap-3 sticky top-0 lg:top-3.5 z-30 lg:shadow-[0_12px_32px_-12px_rgba(0,0,0,0.6)]">
          <div className="flex items-center gap-3 min-w-0">
            <button
              type="button"
              onClick={() => setSidebarOpen(true)}
              className="lg:hidden p-2 rounded-full text-[#A1A1A6] hover:text-white hover:bg-white/[0.08]"
            >
              <Menu className="w-5 h-5" />
            </button>
            <div className="hidden md:flex items-center gap-2 text-[13px] font-medium text-white truncate">
              <span className="text-[#7D97AD]">Console</span>
              <span className="text-[#5C768D]">/</span>
              <span className="truncate">
                {currentNav ? t(currentNav.labelKm, currentNav.labelEn) : 'Overview'}
              </span>
            </div>
          </div>

          {/* Spotlight Quick Search Pill */}
          <div className="relative flex-1 max-w-xs hidden sm:block">
            <div className="flex items-center gap-2 px-3.5 py-1.5 rounded-full bg-[#152638]/80 border border-[#91C2E8]/[0.14] focus-within:border-[#F96332]/65 focus-within:bg-[#182D42] transition-all">
              <input
                type="text"
                value={quickQuery}
                onFocus={() => setSearchFocused(true)}
                onBlur={() => setTimeout(() => setSearchFocused(false), 160)}
                onChange={(e) => setQuickQuery(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter' && quickMatches.length > 0) {
                    navigate(quickMatches[0].to);
                    setQuickQuery('');
                  }
                }}
                placeholder={t('ស្វែងរកទំព័រ...', 'Search console...')}
                className="w-full bg-transparent text-xs text-white placeholder-[#7D97AD] focus:outline-none"
              />
              <Search className="w-3.5 h-3.5 text-[#F96332] shrink-0" />
            </div>

            {searchFocused && quickMatches.length > 0 && (
              <div className="absolute left-0 right-0 mt-2 rounded-2xl apple-surface p-1.5 shadow-2xl z-50">
                {quickMatches.map((m) => {
                  const Icon = m.icon;
                  return (
                    <button
                      key={m.to}
                      type="button"
                      onMouseDown={() => {
                        navigate(m.to);
                        setQuickQuery('');
                      }}
                      className="w-full flex items-center gap-2.5 px-3 py-2 rounded-xl text-xs font-medium text-[#D6E6F2] hover:bg-[#F96332] hover:text-white transition-colors text-left cursor-pointer"
                    >
                      <Icon className="w-3.5 h-3.5 shrink-0" />
                      <span className="truncate">{t(m.labelKm, m.labelEn)}</span>
                    </button>
                  );
                })}
              </div>
            )}
          </div>

          {/* Language Segmented Control & Background Upload Status */}
          <div className="flex items-center gap-2.5 shrink-0">
            {apkUpload.status === 'uploading' && (
              <Link
                to="/app-releases"
                className="inline-flex items-center gap-2 rounded-full border border-[#29B6F6]/35 bg-[#29B6F6]/15 px-3.5 py-1.5 text-xs font-medium text-[#67D3FF] hover:bg-[#29B6F6]/25 transition-colors"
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
                className="inline-flex items-center gap-2 rounded-full border border-[#22C55E]/35 bg-[#22C55E]/15 px-3.5 py-1.5 text-xs font-medium text-[#4ADE80] hover:bg-[#22C55E]/25 transition-colors"
              >
                <CheckCircle2 className="w-3.5 h-3.5" />
                <span className="hidden md:inline">
                  {t('Upload APK រួចរាល់', 'APK Ready')}
                </span>
              </Link>
            )}
            <div className="flex items-center bg-[#152638]/85 border border-[#91C2E8]/[0.14] rounded-full p-0.5">
              <Globe className="w-3.5 h-3.5 text-[#7D97AD] mx-2" />
              <button
                type="button"
                onClick={() => setLocale('km')}
                className={`px-3 py-1 rounded-full text-xs font-semibold transition-all cursor-pointer ${
                  locale === 'km'
                    ? 'bg-[#F96332] text-white shadow-xs'
                    : 'text-[#8FA8BE] hover:text-white'
                }`}
              >
                ខ្មែរ
              </button>
              <button
                type="button"
                onClick={() => setLocale('en')}
                className={`px-3 py-1 rounded-full text-xs font-semibold transition-all cursor-pointer ${
                  locale === 'en'
                    ? 'bg-[#F96332] text-white shadow-xs'
                    : 'text-[#8FA8BE] hover:text-white'
                }`}
              >
                EN
              </button>
            </div>
          </div>
        </header>

        {/* Page View */}
        <main className="flex-1 p-4 sm:p-6 lg:px-7 lg:py-6 max-w-7xl w-full mx-auto">
          {children}
        </main>
      </div>
    </div>
  );
}
