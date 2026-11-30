import { createContext, useContext, useEffect, useState } from 'react';
import { api } from '../api/client';
import { useAuth, useCountdown } from '../state/auth';
import { useI18n } from '../i18n';

// ── 表单面板：登录 / 注册 / 忘记密码（同一弹窗内切换） ──

function LoginPanel({ onDone, goTab }) {
  const { login } = useAuth();
  const { t } = useI18n();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState(null);

  const submit = async (e) => {
    e.preventDefault();
    if (busy) return;
    setMsg(null);
    setBusy(true);
    try {
      await login(email, password);
      onDone();
    } catch (err) {
      setMsg({ type: 'err', text: err.message });
    } finally {
      setBusy(false);
    }
  };

  return (
    <>
      <form className="auth-form" onSubmit={submit}>
        <label className="auth-field">
          <span className="auth-label">{t('auth.email')}</span>
          <input
            type="email"
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            placeholder="you@example.com"
            autoComplete="email"
            required
          />
        </label>
        <label className="auth-field">
          <span className="auth-label">{t('auth.password')}</span>
          <input
            type="password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            placeholder={t('auth.passwordHint')}
            autoComplete="current-password"
            required
          />
        </label>
        {msg && <div className={`auth-msg ${msg.type}`}>{msg.text}</div>}
        <button type="submit" className="auth-btn" disabled={busy}>
          {busy ? t('auth.loggingIn') : t('auth.loginBtn')}
        </button>
      </form>
      <div className="auth-switch">
        <span>{t('auth.noAccount')}</span>
        <button type="button" className="auth-linklike" onClick={() => goTab('register')}>
          {t('auth.register')}
        </button>
        <button type="button" className="auth-linklike" onClick={() => goTab('reset')}>
          {t('auth.forgotPassword')}
        </button>
      </div>
    </>
  );
}

function RegisterPanel({ onDone, goTab }) {
  const { register } = useAuth();
  const { t } = useI18n();
  const [email, setEmail] = useState('');
  const [code, setCode] = useState('');
  const [password, setPassword] = useState('');
  const [pass2, setPass2] = useState('');
  const [nickname, setNickname] = useState('');
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState(null);
  const [left, startCountdown] = useCountdown(60);

  const sendCode = async () => {
    if (busy || left > 0) return;
    setMsg(null);
    setBusy(true);
    try {
      const d = await api.sendCode(email.trim().toLowerCase(), 'register');
      setMsg({
        type: 'ok',
        text: d.devCode
          ? t('auth.devCodeSent', { code: d.devCode })
          : t('auth.codeSent'),
      });
      startCountdown();
    } catch (err) {
      setMsg({ type: 'err', text: err.message });
    } finally {
      setBusy(false);
    }
  };

  const submit = async (e) => {
    e.preventDefault();
    if (busy) return;
    if (password !== pass2) {
      setMsg({ type: 'err', text: t('auth.passMismatch') });
      return;
    }
    setMsg(null);
    setBusy(true);
    try {
      await register(email, code, password, nickname);
      onDone();
    } catch (err) {
      setMsg({ type: 'err', text: err.message });
    } finally {
      setBusy(false);
    }
  };

  return (
    <>
      <form className="auth-form" onSubmit={submit}>
        <label className="auth-field">
          <span className="auth-label">{t('auth.nickname')}</span>
          <input
            type="text"
            value={nickname}
            onChange={(e) => setNickname(e.target.value)}
            placeholder={t('auth.nicknamePlaceholder')}
            maxLength={24}
            required
          />
        </label>
        <div className="auth-field auth-code-row">
          <label className="auth-field-inner">
            <span className="auth-label">{t('auth.email')}</span>
            <input
              type="email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              placeholder="you@example.com"
              autoComplete="email"
              required
            />
          </label>
          <button
            type="button"
            className="auth-code-btn"
            onClick={sendCode}
            disabled={busy || left > 0 || !email.trim()}
          >
            {left > 0 ? t('auth.resendCode', { sec: left }) : t('auth.sendCode')}
          </button>
        </div>
        <label className="auth-field">
          <span className="auth-label">{t('auth.code')}</span>
          <input
            type="text"
            inputMode="numeric"
            value={code}
            onChange={(e) => setCode(e.target.value)}
            placeholder={t('auth.codePlaceholder')}
            required
          />
        </label>
        <label className="auth-field">
          <span className="auth-label">{t('auth.password')}</span>
          <input
            type="password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            placeholder={t('auth.passwordHint')}
            autoComplete="new-password"
            required
          />
        </label>
        <label className="auth-field">
          <span className="auth-label">{t('auth.confirmPassword')}</span>
          <input
            type="password"
            value={pass2}
            onChange={(e) => setPass2(e.target.value)}
            placeholder={t('auth.confirmPasswordHint')}
            autoComplete="new-password"
            required
          />
        </label>
        {msg && <div className={`auth-msg ${msg.type}`}>{msg.text}</div>}
        <button type="submit" className="auth-btn" disabled={busy}>
          {busy ? t('auth.registering') : t('auth.registerBtn')}
        </button>
      </form>
      <div className="auth-switch">
        <span>{t('auth.hasAccount')}</span>
        <button type="button" className="auth-linklike" onClick={() => goTab('login')}>
          {t('auth.goLoginDirect')}
        </button>
      </div>
    </>
  );
}

function ResetPanel({ onDone, goTab }) {
  const { t } = useI18n();
  const [email, setEmail] = useState('');
  const [rCode, setRCode] = useState('');
  const [rPass, setRPass] = useState('');
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState(null);
  const [rLeft, startRCountdown] = useCountdown(60);

  const sendResetCode = async () => {
    if (busy || rLeft > 0) return;
    setMsg(null);
    setBusy(true);
    try {
      const d = await api.sendCode(email.trim().toLowerCase(), 'reset');
      setMsg({
        type: 'ok',
        text: d.devCode
          ? t('auth.devCodeSent', { code: d.devCode })
          : t('auth.resetCodeSent'),
      });
      startRCountdown();
    } catch (err) {
      setMsg({ type: 'err', text: err.message });
    } finally {
      setBusy(false);
    }
  };

  const submit = async (e) => {
    e.preventDefault();
    if (busy) return;
    setMsg(null);
    setBusy(true);
    try {
      await api.resetPassword(email.trim().toLowerCase(), rCode.trim(), rPass);
      setMsg({ type: 'ok', text: t('auth.resetSuccess') });
      setTimeout(() => goTab('login'), 900);
    } catch (err) {
      setMsg({ type: 'err', text: err.message });
    } finally {
      setBusy(false);
    }
  };

  return (
    <>
      <form className="auth-form" onSubmit={submit}>
        <label className="auth-field">
          <span className="auth-label">{t('auth.registerEmail')}</span>
          <input
            type="email"
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            placeholder="you@example.com"
            autoComplete="email"
            required
          />
        </label>
        <div className="auth-field auth-code-row">
          <label className="auth-field-inner">
            <span className="auth-label">{t('auth.code')}</span>
            <input
              type="text"
              inputMode="numeric"
              value={rCode}
              onChange={(e) => setRCode(e.target.value)}
              placeholder={t('auth.codePlaceholderShort')}
              required
            />
          </label>
          <button
            type="button"
            className="auth-code-btn"
            onClick={sendResetCode}
            disabled={busy || rLeft > 0 || !email.trim()}
          >
            {rLeft > 0 ? t('auth.resendCodeShort', { sec: rLeft }) : t('auth.sendCode')}
          </button>
        </div>
        <label className="auth-field">
          <span className="auth-label">{t('auth.newPassword')}</span>
          <input
            type="password"
            value={rPass}
            onChange={(e) => setRPass(e.target.value)}
            placeholder={t('auth.passwordHint')}
            autoComplete="new-password"
            required
          />
        </label>
        {msg && <div className={`auth-msg ${msg.type}`}>{msg.text}</div>}
        <button type="submit" className="auth-btn" disabled={busy}>
          {busy ? t('auth.submitting') : t('auth.resetBtn')}
        </button>
      </form>
      <div className="auth-switch">
        <span>{t('auth.rememberPassword')}</span>
        <button type="button" className="auth-linklike" onClick={() => goTab('login')}>
          {t('auth.backToLogin')}
        </button>
      </div>
    </>
  );
}

// ── 弹窗本体 ──

export function AuthDialog({ open, initialTab = 'login', onClose }) {
  const { t } = useI18n();
  const [tab, setTab] = useState(initialTab);

  const tabTitles = {
    login: t('auth.loginTitle'),
    register: t('auth.registerTitle'),
    reset: t('auth.resetTitle'),
  };

  useEffect(() => {
    if (open) {
      setTab(initialTab);
    }
  }, [open, initialTab]);

  // ESC 关闭
  useEffect(() => {
    if (!open) return undefined;
    const onKey = (e) => {
      if (e.key === 'Escape') onClose();
    };
    document.addEventListener('keydown', onKey);
    return () => document.removeEventListener('keydown', onKey);
  }, [open, onClose]);

  if (!open) return null;

  const switchTab = (tTab) => setTab(tTab);

  return (
    <div
      className="veil"
      onClick={() => onClose()}
    >
      <div className="sheet auth-sheet" onClick={(e) => e.stopPropagation()} role="dialog" aria-modal="true">
        <button className="sheet-close" onClick={() => onClose()} aria-label={t('common.close')}>
          ×
        </button>
        <h2 className="auth-sheet-title">{tabTitles[tab] ?? tabTitles.login}</h2>
        <p className="auth-sheet-sub">{t('auth.dialogSub')}</p>
        {tab === 'login' && <LoginPanel onDone={onClose} goTab={switchTab} />}
        {tab === 'register' && <RegisterPanel onDone={onClose} goTab={switchTab} />}
        {tab === 'reset' && <ResetPanel onDone={onClose} goTab={switchTab} />}
      </div>
    </div>
  );
}

// ── 全局 Provider：任意组件 openAuth('login'|'register') 打开弹窗 ──

const AuthDialogCtx = createContext({ openAuth: () => {} });

export function AuthDialogProvider({ children }) {
  const [tab, setTab] = useState(null); // null = 关闭
  const openAuth = (t = 'login') => setTab(t);
  const close = () => setTab(null);

  return (
    <AuthDialogCtx.Provider value={{ openAuth }}>
      {children}
      <AuthDialog open={tab !== null} initialTab={tab ?? 'login'} onClose={close} />
    </AuthDialogCtx.Provider>
  );
}

export function useAuthDialog() {
  return useContext(AuthDialogCtx);
}
