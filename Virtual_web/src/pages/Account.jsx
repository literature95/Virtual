import { useEffect, useState } from 'react';
import { Navigate, useNavigate } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth } from '../state/auth';
import PostList from '../components/PostList';

/** 我的主页面板：统计 + 动态流（数据同 /u/:id，/api/users/[me] 自带 posts） */
function HomePanel({ me }) {
  const [data, setData] = useState(null);
  const [error, setError] = useState(null);

  useEffect(() => {
    let alive = true;
    api
      .user(me.id)
      .then((d) => {
        if (alive) setData(d);
      })
      .catch((e) => {
        if (alive) setError(e.message);
      });
    return () => {
      alive = false;
    };
  }, [me.id]);

  if (error) return <div className="error-tip mono">LOAD FAILED · {error}</div>;
  if (!data) return <div className="loading mono">加载中…</div>;

  return (
    <section className="acct-panel">
      <h2>我的主页</h2>
      <p className="acct-panel-sub">这就是别人访问 /u/{me.id.slice(0, 8)}… 时看到的页面</p>
      <div className="user-stats mono acct-stats">
        <span>动态 {data.postCount ?? 0}</span>
        <span>粉丝 {data.followerCount ?? 0}</span>
        <span>关注 {data.followingCount ?? 0}</span>
      </div>
      <h3 className="mono section-tag acct-subtag">// POSTS</h3>
      <PostList posts={data.posts} />
    </section>
  );
}

/** 我的关注面板：GET /api/follows（头像 + 昵称，点击进 TA 的主页） */
function FollowsPanel() {
  const [list, setList] = useState(null);
  const [error, setError] = useState(null);

  useEffect(() => {
    let alive = true;
    api
      .follows()
      .then((d) => {
        if (alive) setList(Array.isArray(d) ? d : []);
      })
      .catch((e) => {
        if (alive) setError(e.message);
      });
    return () => {
      alive = false;
    };
  }, []);

  return (
    <section className="acct-panel">
      <h2>我的关注</h2>
      <p className="acct-panel-sub">点击头像或昵称进入 TA 的主页</p>
      {error && <div className="error-tip mono">LOAD FAILED · {error}</div>}
      {!error && list === null && <div className="loading mono">加载中…</div>}
      {!error && list && list.length === 0 && (
        <div className="char-empty mono">还没有关注任何人 · 在动态里点「关注作者」即可</div>
      )}
      {!error && list && list.length > 0 && (
        <ul className="follow-list">
          {list.map((u) => (
            <li key={u.id}>
              <Link className="follow-row" to={`/u/${u.id}`}>
                <span className="bubble-avatar sm">
                  <span>{(u.name || '?').charAt(0).toUpperCase()}</span>
                </span>
                <span className="follow-name">{u.name || '匿名'}</span>
                <span className="follow-arrow">→</span>
              </Link>
            </li>
          ))}
        </ul>
      )}
    </section>
  );
}

/** 账号设置面板：昵称 / 简介 / 密码 */
function SettingsPanel({ me }) {
  const [nickname, setNickname] = useState(me.nickname || '');
  const [bio, setBio] = useState(me.bio || '');
  const [pMsg, setPMsg] = useState(null);

  const [oldPass, setOldPass] = useState('');
  const [newPass, setNewPass] = useState('');
  const [pass2, setPass2] = useState('');
  const [wMsg, setWMsg] = useState(null);
  const { refresh } = useAuth();

  const saveProfile = async (e) => {
    e.preventDefault();
    if (pMsg?.busy) return;
    setPMsg({ busy: true });
    try {
      await api.updateProfile({
        ...(nickname && nickname !== me.nickname ? { nickname } : {}),
        ...(bio !== (me.bio || '') ? { bio } : {}),
      });
      await refresh();
      setPMsg({ type: 'ok', text: '资料已更新' });
    } catch (err) {
      setPMsg({ type: 'err', text: err.message });
    }
  };

  const changePassword = async (e) => {
    e.preventDefault();
    if (wMsg?.busy) return;
    if (newPass !== pass2) {
      setWMsg({ type: 'err', text: '两次输入的新密码不一致' });
      return;
    }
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

  return (
    <section className="acct-panel">
      <h2>账号设置</h2>
      <p className="acct-panel-sub mono">{me.email}</p>

      <form className="auth-form" onSubmit={saveProfile}>
        <label className="auth-field">
          <span className="auth-label">昵称</span>
          <input
            type="text"
            value={nickname}
            onChange={(e) => setNickname(e.target.value)}
            placeholder="社区里展示的名字"
            maxLength={24}
          />
        </label>
        <label className="auth-field">
          <span className="auth-label">简介</span>
          <textarea
            className="auth-textarea"
            value={bio}
            onChange={(e) => setBio(e.target.value)}
            placeholder="一句话介绍自己（可选，最多 200 字）"
            maxLength={200}
            rows={2}
          />
        </label>
        {pMsg && pMsg.text && <div className={`auth-msg ${pMsg.type}`}>{pMsg.text}</div>}
        <button type="submit" className="auth-btn" disabled={!!pMsg?.busy}>
          {pMsg?.busy ? '保存中…' : '保存资料'}
        </button>
      </form>

      <div className="acct-divider" />

      <form className="auth-form" onSubmit={changePassword}>
        <h3 className="mono acct-subtag">// PASSWORD</h3>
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
        {wMsg && wMsg.text && <div className={`auth-msg ${wMsg.type}`}>{wMsg.text}</div>}
        <button type="submit" className="auth-btn" disabled={!!wMsg?.busy}>
          {wMsg?.busy ? '提交中…' : '修改密码'}
        </button>
      </form>
    </section>
  );
}

/** 个人中心：左侧信息卡 + 菜单，右侧内容区（参考 SkillPay 式布局） */
export default function Account() {
  const { user, ready, logout } = useAuth();
  const nav = useNavigate();
  const [tab, setTab] = useState('home'); // 'home' | 'follows' | 'settings'

  if (!ready) {
    return <div className="auth-page"><div className="loading mono">加载中…</div></div>;
  }
  if (!user) {
    return <Navigate to="/login" state={{ from: '/account' }} replace />;
  }

  const name = user.nickname || (user.email || '').split('@')[0] || '我';

  const doLogout = () => {
    logout();
    nav('/');
  };

  return (
    <div className="acct-layout">
      <aside className="acct-side">
        <div className="acct-idcard">
          <span className="bubble-avatar xl">
            <span>{name.charAt(0).toUpperCase()}</span>
          </span>
          <div className="acct-idmeta">
            <div className="acct-nick">{name}</div>
            <div className="acct-handle mono">@{user.id.slice(0, 8)}</div>
          </div>
        </div>
        {user.bio && <p className="acct-bio">{user.bio}</p>}

        <nav className="acct-menu" aria-label="个人中心菜单">
          <button
            type="button"
            className={tab === 'home' ? 'active' : ''}
            onClick={() => setTab('home')}
          >
            我的主页
          </button>
          <button
            type="button"
            className={tab === 'follows' ? 'active' : ''}
            onClick={() => setTab('follows')}
          >
            我的关注
          </button>
          <button
            type="button"
            className={tab === 'settings' ? 'active' : ''}
            onClick={() => setTab('settings')}
          >
            账号设置
          </button>
        </nav>

        <div className="acct-spacer" />
        <button type="button" className="acct-logout" onClick={doLogout}>
          退出登录
        </button>
      </aside>

      <main className="acct-main">
        {tab === 'home' && <HomePanel me={user} />}
        {tab === 'follows' && <FollowsPanel />}
        {tab === 'settings' && <SettingsPanel me={user} />}
      </main>
    </div>
  );
}
