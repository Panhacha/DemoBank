import React, { useEffect, useState } from 'react';
import { BrowserRouter, Navigate, Route, Routes, useLocation } from 'react-router-dom';
import { AdminLayout } from './components/AdminLayout';
import { AdminAuthProvider, useAdminAuth } from './lib/auth';
import { BackgroundTaskProvider } from './lib/backgroundTask';
import { I18nProvider, useI18n } from './lib/i18n';
import { AccountsPage } from './pages/AccountsPage';
import { AdminTeamPage } from './pages/AdminTeamPage';
import { AppReleasesPage } from './pages/AppReleasesPage';
import { AuditLogsPage } from './pages/AuditLogsPage';
import { BillsSecurityPage } from './pages/BillsSecurityPage';
import { CardsPage } from './pages/CardsPage';
import { DashboardPage } from './pages/DashboardPage';
import { FxIntlPage } from './pages/FxIntlPage';
import { KycPage } from './pages/KycPage';
import { LoginPage } from './pages/LoginPage';
import { NotificationsPage } from './pages/NotificationsPage';
import { SavingsGoalsPage } from './pages/SavingsGoalsPage';
import { SupportPage } from './pages/SupportPage';
import { TransfersPage } from './pages/TransfersPage';
import { UsersPage } from './pages/UsersPage';

const ADMIN_PAGES: Array<{ path: string; element: React.ReactNode }> = [
  { path: '/', element: <DashboardPage /> },
  { path: '/users', element: <UsersPage /> },
  { path: '/transfers', element: <TransfersPage /> },
  { path: '/kyc', element: <KycPage /> },
  { path: '/accounts', element: <AccountsPage /> },
  { path: '/cards', element: <CardsPage /> },
  { path: '/savings', element: <SavingsGoalsPage /> },
  { path: '/fx-intl', element: <FxIntlPage /> },
  { path: '/security-bills', element: <BillsSecurityPage /> },
  { path: '/support', element: <SupportPage /> },
  { path: '/audit', element: <AuditLogsPage /> },
  { path: '/notifications', element: <NotificationsPage /> },
  { path: '/app-releases', element: <AppReleasesPage /> },
  { path: '/team', element: <AdminTeamPage /> },
];

/**
 * Lazily mounts each admin page on first visit and keeps visited pages mounted
 * (hidden when inactive) so in-progress work like APK uploads and filled form
 * state continue running smoothly when switching between pages.
 */
function KeepAliveAdminShell() {
  const location = useLocation();
  const isKnownPath = ADMIN_PAGES.some((p) => p.path === location.pathname);
  const activePath = isKnownPath ? location.pathname : '/';
  const [visitedPaths, setVisitedPaths] = useState<string[]>(() => [activePath]);

  useEffect(() => {
    setVisitedPaths((prev) =>
      prev.includes(activePath) ? prev : [...prev, activePath]
    );
  }, [activePath]);

  if (!isKnownPath) {
    return <Navigate to="/" replace />;
  }

  return (
    <AdminLayout>
      {ADMIN_PAGES.filter((page) => visitedPaths.includes(page.path)).map((page) => {
        const isActive = page.path === activePath;
        return (
          <div
            key={page.path}
            style={{ display: isActive ? 'block' : 'none' }}
            aria-hidden={!isActive}
          >
            {page.element}
          </div>
        );
      })}
    </AdminLayout>
  );
}

function AdminRoutes() {
  const { admin, loading } = useAdminAuth();
  const { t } = useI18n();

  if (loading) {
    return (
      <div className="min-h-screen bg-[#070B14] flex flex-col items-center justify-center gap-3">
        <div className="w-10 h-10 rounded-full border-2 border-sky-500 border-t-transparent animate-spin" />
        <p className="text-sm text-slate-400">
          {t('កំពុងផ្ទៀងផ្ទាត់សិទ្ធិ Admin...', 'Checking Admin Session...')}
        </p>
      </div>
    );
  }

  if (!admin) {
    return (
      <Routes>
        <Route path="/login" element={<LoginPage />} />
        <Route path="*" element={<Navigate to="/login" replace />} />
      </Routes>
    );
  }

  return (
    <BackgroundTaskProvider>
      <KeepAliveAdminShell />
    </BackgroundTaskProvider>
  );
}

export function App() {
  return (
    <I18nProvider>
      <AdminAuthProvider>
        <BrowserRouter>
          <AdminRoutes />
        </BrowserRouter>
      </AdminAuthProvider>
    </I18nProvider>
  );
}

export default App;
