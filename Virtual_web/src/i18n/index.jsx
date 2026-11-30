import { createContext, useContext, useEffect, useMemo, useState } from 'react';
import zh from './zh';
import en from './en';
import ja from './ja';

const DICTIONARIES = { zh, en, ja };

export const SUPPORTED_LOCALES = [
  { code: 'zh', name: '简体中文', short: '中' },
  { code: 'en', name: 'English', short: 'EN' },
  { code: 'ja', name: '日本語', short: '日' },
];

const I18nContext = createContext(null);

function detectDefaultLocale() {
  try {
    const saved = localStorage.getItem('virtual_web_locale');
    if (saved && DICTIONARIES[saved]) return saved;

    const navLang = (navigator.language || '').toLowerCase();
    if (navLang.startsWith('zh')) return 'zh';
    if (navLang.startsWith('ja')) return 'ja';
    return 'en';
  } catch {
    return 'zh';
  }
}

export function I18nProvider({ children }) {
  const [locale, setLocaleState] = useState(detectDefaultLocale);

  const setLocale = (newLocale) => {
    if (!DICTIONARIES[newLocale]) return;
    setLocaleState(newLocale);
    try {
      localStorage.setItem('virtual_web_locale', newLocale);
      document.documentElement.lang = newLocale;
    } catch {
      // ignore storage error
    }
  };

  useEffect(() => {
    try {
      document.documentElement.lang = locale;
    } catch {
      // ignore
    }
  }, [locale]);

  const dict = useMemo(() => DICTIONARIES[locale] || DICTIONARIES.zh, [locale]);

  /**
   * 翻译函数 t('nav.home') 或 t('auth.resendCode', { sec: 60 })
   */
  const t = useMemo(() => {
    return (key, params = {}) => {
      const keys = (key || '').split('.');
      let val = dict;
      for (const k of keys) {
        if (val && typeof val === 'object' && k in val) {
          val = val[k];
        } else {
          // 降级回退到中文
          let fallback = DICTIONARIES.zh;
          for (const fk of keys) {
            if (fallback && typeof fallback === 'object' && fk in fallback) {
              fallback = fallback[fk];
            } else {
              fallback = null;
              break;
            }
          }
          val = fallback;
          break;
        }
      }

      if (typeof val !== 'string') {
        return key;
      }

      if (params && typeof params === 'object') {
        return val.replace(/\{(\w+)\}/g, (_, varName) => {
          return params[varName] !== undefined ? params[varName] : `{${varName}}`;
        });
      }

      return val;
    };
  }, [dict]);

  const value = useMemo(
    () => ({
      locale,
      setLocale,
      t,
      supportedLocales: SUPPORTED_LOCALES,
    }),
    [locale, t],
  );

  return <I18nContext.Provider value={value}>{children}</I18nContext.Provider>;
}

export function useI18n() {
  const ctx = useContext(I18nContext);
  if (!ctx) {
    throw new Error('useI18n must be used within an I18nProvider');
  }
  return ctx;
}

export const useTranslation = useI18n;

