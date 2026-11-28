import { useState } from 'react';
import { Link, Navigate, useNavigate } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth } from '../state/auth';

export default function Account() {
  const { user, ready, refresh, logout } = useAuth();
  const nav = useNavigate();

  const [nickname, setNickname] = useState('');
  const [bio, setBio] = useState('');
  const [profileTouched, setProfileTouched] = useState(false);
  const [pMsg, setPMsg] = useState(null);

  const [oldPass, setOldPass] = useState('');
  const [newPass, setNewPass] = useState('');
  const [pass2, setPass2] = useState('');
  const [wMsg, setWMsg] = useState(null);

  if (!ready) {
    return <div className="auth-page"><div className="loading mono">加载中…</div></div>;
  }
  if (!user) {
    return <Navigate to="/login" state={{ from: '/account' }} replace />;
  }

  const shownNickname = profileTouched ? nickname : user.nickname || '';
  const shownBio = profileTouched ? bio : user.bio || '';

  const saveProfile = async (e) => {
    e.preventDefault();
    if (pMsg?.busy) return;
    setPMsg(null);
    setPMsg({ busy: true });
    try {
      await saveProfileData(shownNickname, shownBio);
      setPMsg({ type: 'ok', text: '资料已更新' });
    } catch (err) {
      setPMsg({ type: 'err', text: err.message });
    }
  };

  const saveProfileData = async (nick, b) => {
    await api.updateProfile({
      ...(nick && nick !== user.nickname ? { nickname: nick } : {}),
      ...(b !== (user.bio || '') ? { bio: b } : {}),
    });
    await refresh();
  }

  const changePassword = async (e) => {
    e.preventDefault();
    if (wMsg?.busy) return;
    if (newPass !== pass2) {
      setWMsg({ type: 'err', text: '两次输入的新密码不一致' });
      return;
    }
    setWMsg(null);
    setWMsg({ busy: true });
    try {
      await api.changePassword(oldPass, newPass);
      setWMsg({ type: 'ok', text: '密码已修改' });
      setOldPass('');
      setNewPass('');
      setPass2('');
    } catch (err) {
      setWMsg({ type: 'err', text: err.message });
    }
  };

  const doLogout = () => {
    logout();
    nav('/');
  };

  return (
    <div className="auth-page">
      <div className="auth-card auth-card-wide">
        <header className="page-head">
          <span className="mono section-tag">// MY ACCOUNT</span>
          <h1>个人中心</h1>
          <p className="mono auth-email">{user.email}</p>
        </header>

        <section className="auth-sec">
          <h3 className="mono">// PROFILE</h3>
          <form className="auth-form" onSubmit={saveProfile}>
            <div className="auth-profile-row">
              <span className="bubble-avatar lg">
                <span>{(shownNickname || user.email).charAt(0).toUpperCase()}</span>
              </span>
              <Link className="auth-profile-link" to={`/u/${user.id}`}>
                查看我的主页 →
              </Link>
            </div>
            <label className="auth-field">
              <span className="auth-label">昵称</span>
              <input
                type="text"
                value={shownNickname}
                onChange={(e) => {
                  setNickname(e.target.value);
                  setProfileTouched(true);
                }}
                placeholder="社区里展示的名字"
                maxLength={24}
              />
            </label>
            <label className="auth-field">
              <span className="auth-label">简介</span>
              <textarea
                className="auth-textarea"
                value={shownBio}
                onChange={(e) => {
                  setBio(e.target.value);
                  setProfileTouched(true);
                }}
                placeholder="一句话介绍自己（可选，最多 200 字）"
                maxLength={200}
                rows={2}
              />
            </label>
            {pMsg && pMsg.text && (
              <div className={`auth-msg ${pMsg.type}`}>{pMsg.text}</div>
            )}
            <button type="submit" className="auth-btn" disabled={!!pMsg?.busy}>
              {pMsg?.busy ? '保存中…' : '保存资料'}
            </button>
          </form>
        </section>

        <section className="auth-sec">
          <h3 className="mono">// PASSWORD</h3>
          <form className="auth-form" onSubmit={changePassword}>
            <label className="auth-field">
              <span className="auth-label">当前密码</span>
              <input
                type="password"
                value={oldPass}
                onChange={(e) => setOldPass(e.target.value)}
                autoComplete="current-password"
                required
              />
            </label>
            <label className="auth-field">
              <span className="auth-label">新密码</span>
              <input
                type="password"
                value={newPass}
                onChange={(e) => setNewPass(e.target.value)}
                placeholder="至少 6 位"
                autoComplete="new-password"
                required
              />
            </label>
            <label className="auth-field">
              <span className="auth-label">确认新密码</span>
              <input
                type="password"
                value={pass2}
                onChange={(e) => setPass2(e.target.value)}
                autoComplete="new-password"
                required
              />
            </label>
            {wMsg && wMsg.text && (
              <div className={`auth-msg ${wMsg.type}`}>{wMsg.text}</div>
            )}
            <button type="submit" className="auth-btn" disabled={!!wMsg?.busy}>
              {wMsg?.busy ? '提交中…' : '修改密码'}
            </button>
          </form>
        </section>

        <section className="auth-sec auth-sec-danger">
          <h3 className="mono">// SESSION</h3>
          <button type="button" className="btn-ghost auth-logout" onClick={doLogout}>
            退出登录
          </button>
        </section>
      </div>
    </div>
  );
}
