import { useEffect, useRef, useState } from 'react';
import { BrowserRouter, Routes, Route, Link } from 'react-router-dom';
import Home from './pages/Home';
import Characters from './pages/Characters';
import Orders from './pages/Orders';
import Account from './pages/Account';
import UserProfile from './pages/UserProfile';
import Studio from './pages/Studio';
import { I18nProvider, useI18n } from './i18n';
import { AuthProvider, useAuth } from './state/auth';
import { AuthDialogProvider, useAuthDialog } from './components/AuthDialog';
import { ConfirmProvider } from './components/ConfirmDialog';
import { OrderComposerProvider, useOrderComposer } from './components/OrderComposer';
import appIcon from './assets/app_icon_grad.png';
import './App.css';

/// 品牌 mark 统一资源：签名渐变透明底图标（导航/页脚/图标/favicon 同源）
export { default as brandMarkUrl } from './assets/app_icon_grad.png';

/** 品牌 mark：与「畅所欲言」同款签名渐变，透明底 */
export function BrandMark({ size = 30 }) {
  return (
    <img
      className="brand-mark-img"
      src={appIcon}
      width={size}
      height={size}
      alt=""
      aria-hidden="true"
      draggable={false}
    />
  );
}

/** 语言切换下拉框组件 */
function NavLangSelector() {
  const { locale, setLocale, supportedLocales } = useI18n();
  const [open, setOpen] = useState(false);
  const ref = useRef(null);

  useEffect(() => {
    if (!open) return undefined;
    const close = (e) => {
      if (ref.current && !ref.current.contains(e.target)) setOpen(false);
    };
    document.addEventListener('click', close);
    return () => document.removeEventListener('click', close);
  }, [open]);

  const current = supportedLocales.find((l) => l.code === locale) || supportedLocales[0];

  return (
    <div className="nav-lang" ref={ref}>
      <button
        type="button"
        className="nav-lang-btn"
        onClick={() => setOpen((v) => !v)}
        aria-expanded={open}
        title={current.name}
      >
        <svg
          viewBox="0 0 24 24"
          width="15"
          height="15"
          fill="none"
          stroke="currentColor"
          strokeWidth="2"
          strokeLinecap="round"
          strokeLinejoin="round"
          aria-hidden="true"
        >
          <circle cx="12" cy="12" r="10" />
          <path d="M12 2a15.3 15.3 0 0 1 4 10 15.3 15.3 0 0 1-4 10 15.3 15.3 0 0 1-4-10 15.3 15.3 0 0 1 4-10z" />
          <path d="M2 12h20" />
        </svg>
        <span className="nav-lang-label">{current.short}</span>
        <svg
          viewBox="0 0 24 24"
          width="11"
          height="11"
          fill="none"
          stroke="currentColor"
          strokeWidth="2.4"
          strokeLinecap="round"
          strokeLinejoin="round"
          aria-hidden="true"
          className={open ? 'chev up' : 'chev'}
        >
          <path d="M6 9l6 6 6-6" />
        </svg>
      </button>
      {open && (
        <div className="nav-lang-menu">
          {supportedLocales.map((item) => {
            const active = item.code === locale;
            return (
              <button
                key={item.code}
                type="button"
                className={`nav-lang-item ${active ? 'active' : ''}`}
                onClick={() => {
                  setLocale(item.code);
                  setOpen(false);
                }}
              >
                <span>{item.name}</span>
                {active && (
                  <svg
                    viewBox="0 0 24 24"
                    width="14"
                    height="14"
                    fill="none"
                    stroke="currentColor"
                    strokeWidth="2.4"
                    strokeLinecap="round"
                    strokeLinejoin="round"
                  >
                    <polyline points="20 6 9 17 4 12" />
                  </svg>
                )}
              </button>
            );
          })}
        </div>
      )}
    </div>
  );
}

/** 顶栏登录态：未登录只显示「登录」按钮（弹窗内可切注册/忘记密码）；已登录显示头像下拉 */
function NavAuth() {
  const { user, ready, logout } = useAuth();
  const { openAuth } = useAuthDialog();
  const { t } = useI18n();
  const [open, setOpen] = useState(false);
  const ref = useRef(null);

  useEffect(() => {
    if (!open) return undefined;
    const close = (e) => {
      if (ref.current && !ref.current.contains(e.target)) setOpen(false);
    };
    document.addEventListener('click', close);
    return () => document.removeEventListener('click', close);
  }, [open]);

  if (!ready) return null;

  if (!user) {
    return (
      <div className="nav-auth">
        <button
          type="button"
          className="nav-cta"
          onClick={() => openAuth('login')}
        >
          {t('nav.login')}
        </button>
      </div>
    );
  }

  const name = user.nickname || (user.email || '').split('@')[0] || '我';
  return (
    <div className="nav-user" ref={ref}>
      <button
        type="button"
        className="nav-user-btn"
        onClick={() => setOpen((v) => !v)}
        aria-expanded={open}
        title={user.email}
      >
        <span className="bubble-avatar sm">
          <span>{name.charAt(0).toUpperCase()}</span>
        </span>
        <span className="nav-user-name">{name}</span>
        <svg
          viewBox="0 0 24 24"
          width="12"
          height="12"
          fill="none"
          stroke="currentColor"
          strokeWidth="2.4"
          strokeLinecap="round"
          strokeLinejoin="round"
          aria-hidden="true"
          className={open ? 'chev up' : 'chev'}
        >
          <path d="M6 9l6 6 6-6" />
        </svg>
      </button>
      {open && (
        <div className="nav-user-menu">
          <div className="nav-user-head">
            <span className="bubble-avatar sm">
              <span>{name.charAt(0).toUpperCase()}</span>
            </span>
            <div className="nav-user-headmeta">
              <div className="nav-user-nick">{name}</div>
              <div className="nav-user-handle mono">{user.email}</div>
              <div className="nav-user-coin mono">
                {t('nav.coin')} {user.coinBalance ?? 0}
                {(user.coinFrozen ?? 0) > 0 ? ` · ${t('nav.frozen')} ${user.coinFrozen}` : ''}
              </div>
            </div>
          </div>
          <Link to="/account" onClick={() => setOpen(false)}>
            {t('nav.account')}
          </Link>
          <Link to="/studio" onClick={() => setOpen(false)}>
            {t('nav.studio')}
          </Link>
          <Link to="/account?tab=settings" onClick={() => setOpen(false)}>
            {t('nav.accountSettings')}
          </Link>
          <div className="nav-user-sep" />
          <button
            type="button"
            className="nav-user-logout"
            onClick={() => {
              setOpen(false);
              logout();
            }}
          >
            {t('nav.logout')}
          </button>
        </div>
      )}
    </div>
  );
}

/** 顶栏「发布委托」：未登录先弹登录，已登录弹发布表单（全局 OrderComposer） */
function NavPublishOrder() {
  const { user } = useAuth();
  const { openAuth } = useAuthDialog();
  const { openComposer } = useOrderComposer();
  const { t } = useI18n();

  return (
    <button
      type="button"
      className="nav-order-btn"
      onClick={() => (user ? openComposer() : openAuth('login'))}
      title={user ? t('nav.publishOrderTip') : t('nav.publishOrderLoginTip')}
    >
      <svg
        viewBox="0 0 24 24"
        width="15"
        height="15"
        fill="none"
        stroke="currentColor"
        strokeWidth="2.2"
        strokeLinecap="round"
        strokeLinejoin="round"
        aria-hidden="true"
      >
        <path d="M12 5v14M5 12h14" />
      </svg>
      {t('nav.publishOrder')}
    </button>
  );
}

function AppContent() {
  const { t } = useI18n();

  return (
    <div className="app">
      {/* 全局星空背景 */}
      <div className="cosmos" aria-hidden="true">
        <div className="stars stars-a" />
        <div className="stars stars-b" />
        <div className="nebula" />
      </div>

      <nav className="nav">
        <div className="nav-inner">
          <div className="nav-left">
            <Link to="/" className="nav-brand">
              <BrandMark size={28} />
              <span className="nav-word">Virtual</span>
            </Link>
            <div className="nav-links">
              <Link to="/characters">{t('nav.characters')}</Link>
              <Link to="/orders">{t('nav.orders')}</Link>
              <Link to="/studio">{t('nav.studio')}</Link>
            </div>
          </div>
          <div className="nav-actions">
            <NavPublishOrder />
            <NavLangSelector />
            <a
              className="nav-github"
              href="https://github.com/literature95/Virtual"
              target="_blank"
              rel="noopener noreferrer"
              aria-label={t('nav.githubRepo')}
              title={t('nav.githubRepo')}
            >
              <svg
                viewBox="0 0 24 24"
                width="18"
                height="18"
                aria-hidden="true"
                focusable="false"
              >
                <path
                  fill="currentColor"
                  d="M12 .5C5.73.5.5 5.74.5 12.02c0 5.09 3.29 9.4 7.86 10.93.58.11.79-.25.79-.56 0-.28-.01-1.02-.02-2-3.2.7-3.88-1.54-3.88-1.54-.52-1.33-1.28-1.68-1.28-1.68-1.05-.72.08-.71.08-.71 1.16.08 1.77 1.2 1.77 1.2 1.03 1.77 2.7 1.26 3.36.96.1-.75.4-1.26.73-1.55-2.55-.29-5.24-1.28-5.24-5.68 0-1.26.45-2.28 1.19-3.09-.12-.29-.52-1.46.11-3.05 0 0 .97-.31 3.18 1.18a11.1 11.1 0 0 1 5.79 0c2.2-1.49 3.17-1.18 3.17-1.18.63 1.59.23 2.76.11 3.05.74.81 1.19 1.83 1.19 3.09 0 4.41-2.69 5.38-5.25 5.67.41.36.78 1.06.78 2.14 0 1.55-.01 2.8-.01 3.18 0 .31.21.68.8.56A11.53 11.53 0 0 0 23.5 12.02C23.5 5.74 18.27.5 12 .5Z"
                />
              </svg>
            </a>
            <a
              className="nav-cta"
              href="/app-release.apk"
              download="Virtual-Android.apk"
            >
              {t('nav.downloadApp')}
            </a>
            <NavAuth />
          </div>
        </div>
      </nav>

      <main className="main">
        <Routes>
          <Route path="/" element={<Home />} />
          <Route path="/characters" element={<Characters />} />
          <Route path="/orders" element={<Orders />} />
          <Route path="/account" element={<Account />} />
          <Route path="/u/:id" element={<UserProfile />} />
          <Route path="/studio" element={<Studio />} />
        </Routes>
      </main>

      <footer className="footer">
        <span className="footer-mark">
          <BrandMark size={16} />
        </span>
        <span>{t('nav.footerDesc')}</span>
        <span className="footer-dim">{t('nav.footerPower')}</span>
      </footer>
    </div>
  );
}

function App() {
  return (
    <I18nProvider>
      <AuthProvider>
        <AuthDialogProvider>
          <ConfirmProvider>
            <BrowserRouter>
              <OrderComposerProvider>
                <AppContent />
              </OrderComposerProvider>
            </BrowserRouter>
          </ConfirmProvider>
        </AuthDialogProvider>
      </AuthProvider>
    </I18nProvider>
  );
}

export default App;
