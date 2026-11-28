import { useState } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth, useCountdown } from '../state/auth';

export default function Login() {
  const { login } = useAuth();
  const nav = useNavigate();
  const loc = useLocation();
  const from = loc.state?.from || '/';

  const [tab, setTab] = useState('login'); // 'login' | 'reset'
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState(null); // { type: 'ok' | 'err', text }

  // 重置密码
  const [rCode, setRCode] = useState('');
  const [rPass, setRPass] = useState('');
  const [rLeft, startRCountdown] = useCountdown(60);

  const submitLogin = async (e) => {
    e.preventDefault();
    if (busy) return;
    setMsg(null);
    setBusy(true);
    try {
      await login(email, password);
      nav(from, { replace: true });
    } catch (err) {
      setMsg({ type: 'err', text: err.message });
    } finally {
      setBusy(false);
    }
  };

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

  const submitReset = async (e) => {
    e.preventDefault();
    if (busy) return;
    setMsg(null);
    setBusy(true);
    try {
      await api.resetPassword(email.trim().toLowerCase(), rCode.trim(), rPass);
      setMsg({ type: 'ok', text: '密码已重置，请用新密码登录' });
      setTab('login');
      setPassword('');
      setRCode('');
      setRPass('');
    } catch (err) {
      setMsg({ type: 'err', text: err.message });
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="auth-page">
      <div className="auth-card">
        <header className="page-head">
          <span className="mono section-tag">// ACCOUNT</span>
          <h1>{tab === 'login' ? '登录 Virtual' : '重置密码'}</h1>
          <p>与 App 共用同一账号，官网注册的号可直接在 App 登录</p>
        </header>

        {tab === 'reset' && (
          <button type="button" className="auth-back" onClick={() => setTab('login')}>
            ← 返回登录
          </button>
        )}

        {tab === 'login' ? (
          <form className="auth-form" onSubmit={submitLogin}>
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
            <div className="auth-switch">
              <span>还没有账号？</span>
              <Link to="/register">注册</Link>
              <button
                type="button"
                className="auth-linklike"
                onClick={() => setMsg(null) || setTab('reset')}
              >
                忘记密码
              </button>
            </div>
          </form>
        ) : (
          <form className="auth-form" onSubmit={submitReset}>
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
        )}
      </div>
    </div>
  );
}
