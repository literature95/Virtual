import { useEffect, useState } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth } from '../state/auth';
import { useAuthDialog } from '../components/AuthDialog';
import PostList from '../components/PostList';

/** 侧栏菜单图标（统一 1.9 描边风格） */
function MenuIcon({ name }) {
  const shapes = {
    home: <path d="M3 10.5L12 3l9 7.5M5 9.5V21h5v-6h4v6h5V9.5" />,
    card: (
      <>
        <rect x="2.5" y="5" width="19" height="14" rx="2.5" />
        <path d="M2.5 10h19" />
      </>
    ),
    follow: (
      <>
        <path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2" />
        <circle cx="9" cy="7" r="4" />
        <path d="M19 8v6M22 11h-6" />
      </>
    ),
    star: (
      <path d="M12 2.5l2.9 6 6.6.9-4.8 4.6 1.2 6.5-5.9-3.2-5.9 3.2 1.2-6.5L2.5 9.4l6.6-.9z" />
    ),
    heart: (
      <path d="M20.8 4.6a5.5 5.5 0 0 0-7.8 0L12 5.7l-1-1.1a5.5 5.5 0 0 0-7.8 7.8l1 1.1L12 21l7.8-7.5 1-1.1a5.5 5.5 0 0 0 0-7.8z" />
    ),
    shield: (
      <>
        <path d="M12 2.5l8 3v6.5c0 5-3.4 8.5-8 10-4.6-1.5-8-5-8-10V5.5z" />
        <path d="M9 11.5l2 2 4-4.5" />
      </>
    ),
    key: (
      <>
        <circle cx="7.5" cy="15.5" r="4.5" />
        <path d="M10.7 12.3L21 2M15 7l3 3" />
      </>
    ),
    gear: (
      <>
        <circle cx="12" cy="12" r="3" />
        <path d="M19.4 15a1.7 1.7 0 0 0 .3 1.9l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.9-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1-1.6 1.7 1.7 0 0 0-1.9.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.9 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.6-1 1.7 1.7 0 0 0-.3-1.9l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.9.3 1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.9-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.9 1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z" />
      </>
    ),
  };
  return (
    <svg
      viewBox="0 0 24 24"
      width="15"
      height="15"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.9"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      {shapes[name]}
    </svg>
  );
}

/** 我的主页面板：统计 + 动态流（数据同 /u/:id） */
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
      <p className="acct-panel-sub">
        这就是别人访问 /u/{me.id.slice(0, 8)}… 时看到的页面
      </p>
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

/** 我的角色卡面板：GET /api/characters?mine=1，按发布状态分「已发布 / 未发布」 */
function CardsPanel() {
  const [list, setList] = useState(null);
  const [error, setError] = useState(null);
  const [pubBusy, setPubBusy] = useState(null); // 正在切换发布状态的卡 id

  const load = () => {
    api
      .charactersMine()
      .then((d) => setList(Array.isArray(d) ? d : []))
      .catch((e) => setError(e.message));
  };

  useEffect(() => {
    load();
  }, []);

  const publishDraft = async (id) => {
    if (pubBusy) return;
    setPubBusy(id);
    try {
      await api.setCharacterPublished(id, true);
      load();
    } catch (e) {
      window.alert(e.message || '发布失败');
    } finally {
      setPubBusy(null);
    }
  };

  const published = (list ?? []).filter((c) => c.published);
  const drafts = (list ?? []).filter((c) => !c.published);

  return (
    <section className="acct-panel">
      <h2>我的角色卡</h2>
      <p className="acct-panel-sub">
        已发布进社区列表；草稿只有自己可见，随时可发布
      </p>
      {error && <div className="error-tip mono">LOAD FAILED · {error}</div>}
      {!error && list === null && <div className="loading mono">加载中…</div>}
      {!error && list && (
        <>
          <h3 className="mono section-tag acct-subtag">
            // 已发布 · {published.length}
          </h3>
          {published.length === 0 && (
            <div className="char-empty mono">还没有发布到社区的角色卡</div>
          )}
          {published.length > 0 && (
            <div className="char-grid mine-grid">
              {published.map((c) => (
                <div key={`${c.id}-${c.characterVersion ?? ''}`} className="char-tile" title={c.name}>
                  <span className="fallback-cover" aria-hidden="true">
                    {c.name?.charAt(0)}
                  </span>
                  {c.avatarUrl && (
                    <img
                      className="char-cover"
                      src={c.avatarUrl}
                      alt={c.name}
                      loading="lazy"
                      onError={(e) => {
                        e.currentTarget.style.display = 'none';
                      }}
                    />
                  )}
                  <span className="tile-shade" />
                  {(c.tags ?? []).length > 0 && (
                    <span className="tile-chip">{c.tags[0]}</span>
                  )}
                  <span className="tile-body">
                    <h3>{c.name}</h3>
                    <p className="mono">{c.characterVersion ? `v${c.characterVersion}` : ''}</p>
                  </span>
                </div>
              ))}
            </div>
          )}

          <h3 className="mono section-tag acct-subtag">
            // 未发布 · {drafts.length}
          </h3>
          {drafts.length === 0 && (
            <div className="char-empty mono">
              没有草稿 · 上传时取消「发布到社区」即可存为草稿
            </div>
          )}
          {drafts.length > 0 && (
            <ul className="draft-list">
              {drafts.map((c) => (
                <li key={`${c.id}-${c.characterVersion ?? ''}`} className="draft-row">
                  <span className="bubble-avatar sm">
                    <span>{(c.name || '?').charAt(0)}</span>
                  </span>
                  <span className="draft-meta">
                    <span className="draft-name">{c.name}</span>
                    <span className="draft-sub mono">
                      草稿 · v{c.characterVersion ?? '1.0'} · 仅自己可见
                    </span>
                  </span>
                  <button
                    type="button"
                    className="draft-publish-btn"
                    onClick={() => publishDraft(c.id)}
                    disabled={pubBusy === c.id}
                  >
                    {pubBusy === c.id ? '发布中…' : '发布'}
                  </button>
                </li>
              ))}
            </ul>
          )}
        </>
      )}
    </section>
  );
}

/** 我的关注面板：GET /api/follows */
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

/** 我的点赞面板：GET /api/posts?liked=1 */
function LikesPanel() {
  const [list, setList] = useState(null);
  const [error, setError] = useState(null);

  useEffect(() => {
    let alive = true;
    api
      .posts({ liked: '1' })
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
      <h2>我的点赞</h2>
      <p className="acct-panel-sub">我点赞过的动态，按点赞时间倒序</p>
      {error && <div className="error-tip mono">LOAD FAILED · {error}</div>}
      {!error && list === null && <div className="loading mono">加载中…</div>}
      {!error && list && <PostList posts={list} emptyText="还没有点赞任何动态" />}
    </section>
  );
}

/** 开发中占位面板 */
function PlaceholderPanel({ title, desc }) {
  return (
    <section className="acct-panel">
      <h2>{title}</h2>
      <p className="acct-panel-sub">{desc}</p>
      <div className="char-empty mono">该功能正在开发中，敬请期待</div>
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
        {pMsg && pMsg.text && (
          <div className={`auth-msg ${pMsg.type}`}>{pMsg.text}</div>
        )}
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
        {wMsg && wMsg.text && (
          <div className={`auth-msg ${wMsg.type}`}>{wMsg.text}</div>
        )}
        <button type="submit" className="auth-btn" disabled={!!wMsg?.busy}>
          {wMsg?.busy ? '提交中…' : '修改密码'}
        </button>
      </form>
    </section>
  );
}

const MENU = [
  { key: 'home', label: '我的主页', icon: 'home' },
  { key: 'cards', label: '我的角色卡', icon: 'card' },
  { key: 'follows', label: '我的关注', icon: 'follow' },
  { key: 'favorites', label: '我的收藏', icon: 'star' },
  { key: 'likes', label: '我的点赞', icon: 'heart' },
  { key: 'verify', label: '实名认证', icon: 'shield' },
  { key: 'apikeys', label: 'API 密钥', icon: 'key' },
  { key: 'settings', label: '账号设置', icon: 'gear' },
];

/** 个人中心：左侧信息卡 + 菜单（8 项），右侧内容区；?tab= 直达（顶栏「账号设置」用） */
export default function Account() {
  const { user, ready, logout } = useAuth();
  const { openAuth } = useAuthDialog();
  const nav = useNavigate();
  const [params, setParams] = useSearchParams();
  const tab = MENU.some((m) => m.key === params.get('tab'))
    ? params.get('tab')
    : 'home';
  const setTab = (t) =>
    setParams(t === 'home' ? {} : { tab: t }, { replace: true });

  if (!ready) {
    return (
      <div className="auth-page">
        <div className="loading mono">加载中…</div>
      </div>
    );
  }
  if (!user) {
    return (
      <div className="auth-page">
        <div className="auth-card acct-guest-card">
          <h2 className="auth-title">登录后查看个人中心</h2>
          <p className="auth-sub">个人主页、我的角色卡、点赞与账号设置都在这里</p>
          <button
            type="button"
            className="auth-btn"
            onClick={() => openAuth('login')}
          >
            登录 / 注册
          </button>
        </div>
      </div>
    );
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
            <div className="acct-handle mono">{user.email}</div>
          </div>
        </div>
        {user.bio && <p className="acct-bio">{user.bio}</p>}

        <nav className="acct-menu" aria-label="个人中心菜单">
          {MENU.map((m) => (
            <button
              key={m.key}
              type="button"
              className={tab === m.key ? 'active' : ''}
              onClick={() => setTab(m.key)}
            >
              <MenuIcon name={m.icon} />
              <span>{m.label}</span>
            </button>
          ))}
        </nav>

        <div className="acct-spacer" />
        <button type="button" className="acct-logout" onClick={doLogout}>
          退出登录
        </button>
      </aside>

      <main className="acct-main">
        {tab === 'home' && <HomePanel me={user} />}
        {tab === 'cards' && <CardsPanel />}
        {tab === 'follows' && <FollowsPanel />}
        {tab === 'favorites' && (
          <PlaceholderPanel
            title="我的收藏"
            desc="收藏喜欢的动态与角色卡，方便随时回看"
          />
        )}
        {tab === 'likes' && <LikesPanel />}
        {tab === 'verify' && (
          <PlaceholderPanel
            title="实名认证"
            desc="社区创作者实名信息认证"
          />
        )}
        {tab === 'apikeys' && (
          <PlaceholderPanel
            title="API 密钥"
            desc="开放接口调用凭证管理"
          />
        )}
        {tab === 'settings' && <SettingsPanel me={user} />}
      </main>
    </div>
  );
}
