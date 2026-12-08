import React, { createContext, useContext, useState } from 'react';

export type Locale = 'km' | 'en';

interface I18nContextValue {
  locale: Locale;
  isKm: boolean;
  setLocale: (lang: Locale) => void;
  t: (km: string, en: string) => string;
}

const I18nContext = createContext<I18nContextValue | undefined>(undefined);

const STORAGE_KEY = 'demo_bank_admin_locale';

export function I18nProvider({ children }: { children: React.ReactNode }) {
  const [locale, setLocaleState] = useState<Locale>(() => {
    const saved = localStorage.getItem(STORAGE_KEY);
    return saved === 'en' ? 'en' : 'km';
  });

  const setLocale = (lang: Locale) => {
    localStorage.setItem(STORAGE_KEY, lang);
    setLocaleState(lang);
    document.documentElement.lang = lang;
  };

  const t = (km: string, en: string) => (locale === 'km' ? km : en);

  return (
    <I18nContext.Provider
      value={{ locale, isKm: locale === 'km', setLocale, t }}
    >
      {children}
    </I18nContext.Provider>
  );
}

export function useI18n() {
  const ctx = useContext(I18nContext);
  if (!ctx) {
    throw new Error('useI18n must be used inside I18nProvider');
  }
  return ctx;
}

