import { createContext, useContext, useEffect, useState } from 'react';
import { api } from '../api/client';
import { useAuth, useCountdown } from '../state/auth';

// ── 表单面板：登录 / 注册 / 忘记密码（同一弹窗内切换） ──

function LoginPanel({ onDone, goTab }) {
  const { login } = useAuth();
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
          <span className="auth-label">邮箱</span>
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
          <span className="auth-label">密码</span>
          <input
            type="password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            placeholder="至少 6 位"
            autoComplete="current-password"
            required
          />
        </label>
        {msg && <div className={`auth-msg ${msg.type}`}>{msg.text}</div>}
        <button type="submit" className="auth-btn" disabled={busy}>
          {busy ? '登录中…' : '登录'}
        </button>
      </form>
      <div className="auth-switch">
        <span>还没有账号？</span>
        <button type="button" className="auth-linklike" onClick={() => goTab('register')}>
          注册
        </button>
        <button type="button" className="auth-linklike" onClick={() => goTab('reset')}>
          忘记密码
        </button>
      </div>
    </>
  );
}

function RegisterPanel({ onDone, goTab }) {
  const { register } = useAuth();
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
          ? `邮件服务未配置，本次验证码：${d.devCode}`
          : '验证码已发送到你的邮箱，请查收',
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
      setMsg({ type: 'err', text: '两次输入的密码不一致' });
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
          <span className="auth-label">昵称</span>
          <input
            type="text"
            value={nickname}
            onChange={(e) => setNickname(e.target.value)}
            placeholder="社区里展示的名字"
            maxLength={24}
            required
          />
        </label>
        <div className="auth-field auth-code-row">
          <label className="auth-field-inner">
            <span className="auth-label">邮箱</span>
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
            {left > 0 ? `${left}s 后重发` : '发送验证码'}
          </button>
        </div>
        <label className="auth-field">
          <span className="auth-label">验证码</span>
          <input
            type="text"
            inputMode="numeric"
            value={code}
            onChange={(e) => setCode(e.target.value)}
            placeholder="请输入邮箱收到的验证码"
            required
          />
        </label>
        <label className="auth-field">
          <span className="auth-label">密码</span>
          <input
            type="password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            placeholder="至少 6 位"
            autoComplete="new-password"
            required
          />
        </label>
        <label className="auth-field">
          <span className="auth-label">确认密码</span>
          <input
            type="password"
            value={pass2}
            onChange={(e) => setPass2(e.target.value)}
            placeholder="再输入一次"
            autoComplete="new-password"
            required
          />
        </label>
        {msg && <div className={`auth-msg ${msg.type}`}>{msg.text}</div>}
        <button type="submit" className="auth-btn" disabled={busy}>
          {busy ? '注册中…' : '注册并登录'}
        </button>
      </form>
      <div className="auth-switch">
        <span>已有账号？</span>
        <button type="button" className="auth-linklike" onClick={() => goTab('login')}>
          直接登录
        </button>
      </div>
    </>
  );
}

function ResetPanel({ onDone, goTab }) {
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
          ? `邮件服务未配置，本次验证码：${d.devCode}`
          : '验证码已发送到你的邮箱',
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
      setMsg({ type: 'ok', text: '密码已重置，请用新密码登录' });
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
          <span className="auth-label">注册邮箱</span>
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
            <span className="auth-label">验证码</span>
            <input
              type="text"
              inputMode="numeric"
              value={rCode}
              onChange={(e) => setRCode(e.target.value)}
              placeholder="6 位验证码"
              required
            />
          </label>
          <button
            type="button"
            className="auth-code-btn"
            onClick={sendResetCode}
            disabled={busy || rLeft > 0 || !email.trim()}
          >
            {rLeft > 0 ? `${rLeft}s` : '发送验证码'}
          </button>
        </div>
        <label className="auth-field">
          <span className="auth-label">新密码</span>
          <input
            type="password"
            value={rPass}
            onChange={(e) => setRPass(e.target.value)}
            placeholder="至少 6 位"
            autoComplete="new-password"
            required
          />
        </label>
        {msg && <div className={`auth-msg ${msg.type}`}>{msg.text}</div>}
        <button type="submit" className="auth-btn" disabled={busy}>
          {busy ? '提交中…' : '重置密码'}
        </button>
      </form>
      <div className="auth-switch">
        <span>想起密码了？</span>
        <button type="button" className="auth-linklike" onClick={() => goTab('login')}>
          返回登录
        </button>
      </div>
    </>
  );
}

// ── 弹窗本体 ──

const TAB_TITLE = {
  login: '登录 Virtual',
  register: '注册 Virtual 账号',
  reset: '重置密码',
};

export function AuthDialog({ open, initialTab = 'login', onClose }) {
  const [tab, setTab] = useState(initialTab);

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

  const switchTab = (t) => setTab(t);

  return (
    <div
      className="veil"
      onClick={() => onClose()}
    >
      <div className="sheet auth-sheet" onClick={(e) => e.stopPropagation()} role="dialog" aria-modal="true">
        <button className="sheet-close" onClick={() => onClose()} aria-label="关闭">
          ×
        </button>
        <h2 className="auth-sheet-title">{TAB_TITLE[tab] ?? TAB_TITLE.login}</h2>
        <p className="auth-sheet-sub">与 App 共用同一账号，官网注册的号可直接在 App 登录</p>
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
