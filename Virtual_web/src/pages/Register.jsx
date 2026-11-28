import { useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth, useCountdown } from '../state/auth';

export default function Register() {
  const { register } = useAuth();
  const nav = useNavigate();

  const [email, setEmail] = useState('');
  const [code, setCode] = useState('');
  const [password, setPassword] = useState('');
  const [pass2, setPass2] = useState('');
  const [nickname, setNickname] = useState('');
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState(null); // { type: 'ok' | 'err', text }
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
      nav('/', { replace: true });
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
          <span className="mono section-tag">// REGISTER</span>
          <h1>注册 Virtual 账号</h1>
          <p>邮箱验证码注册，注册即登录；App 与官网账号互通</p>
        </header>

        <form className="auth-form" onSubmit={submit}>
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
          <label className="auth-field">
            <span className="auth-label">昵称（可选）</span>
            <input
              type="text"
              value={nickname}
              onChange={(e) => setNickname(e.target.value)}
              placeholder="社区里展示的名字"
              maxLength={24}
            />
          </label>
          {msg && <div className={`auth-msg ${msg.type}`}>{msg.text}</div>}
          <button type="submit" className="auth-btn" disabled={busy}>
            {busy ? '注册中…' : '注册并登录'}
          </button>
          <div className="auth-switch">
            <span>已有账号？</span>
            <Link to="/login">直接登录</Link>
          </div>
        </form>
      </div>
    </div>
  );
}
