import { useEffect, useState } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth } from '../state/auth';
import { useAuthDialog } from '../components/AuthDialog';
import CreatorProfile from '../components/CreatorProfile';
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
    wallet: (
      <>
        <path d="M20 7H5a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V9a2 2 0 0 0-2-2z" />
        <path d="M16 13.5h4" />
        <path d="M17 7V5.5A1.5 1.5 0 0 0 15.5 4H5" />
      </>
    ),
    order: (
      <>
        <path d="M9 3h6v3H9z" />
        <path d="M9 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V5a2 2 0 0 0-2-2h-2" />
        <path d="M9 12h6M9 16h4" />
      </>
    ),
    briefcase: (
      <>
        <rect x="2.5" y="7" width="19" height="13" rx="2" />
        <path d="M8 7V5a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2" />
        <path d="M2.5 12h19" />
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

/** 我的主页面板：与 /u/:id 创作者主页同一视图（动态 + 角色卡 tab） */
function HomePanel({ me }) {
  return (
    <section className="acct-panel">
      <h2>我的主页</h2>
      <CreatorProfile id={me.id} embedded />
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

/** 我的钱包面板：虚拟币余额 + 充值档位（支付通道接入中） */
function WalletPanel() {
  const { user, refresh } = useAuth();
  const [msg, setMsg] = useState(null);
  const [busyPack, setBusyPack] = useState(null);

  const packs = [100, 500, 1000];

  const recharge = async (amount) => {
    if (busyPack) return;
    setBusyPack(amount);
    setMsg(null);
    try {
      await api.recharge(amount);
      await refresh();
      setMsg({ type: 'ok', text: `充值 ${amount} 虚拟币成功` });
    } catch (err) {
      setMsg({ type: 'err', text: err.message || '充值失败，请稍后重试' });
    } finally {
      setBusyPack(null);
    }
  };

  return (
    <section className="acct-panel">
      <h2>我的钱包</h2>
      <p className="acct-panel-sub">
        虚拟币与「虚拟号」一样是账号自带属性；注册自动赠送 100，发委托等消费不够时在这里充值
      </p>

      <div className="wallet-cards">
        <div className="wallet-card">
          <span className="wallet-label">可用虚拟币</span>
          <span className="wallet-num mono">{user.coinBalance ?? 0}</span>
        </div>
        <div className="wallet-card frozen">
          <span className="wallet-label">托管冻结</span>
          <span className="wallet-num mono">{user.coinFrozen ?? 0}</span>
        </div>
      </div>

      <h3 className="mono acct-subtag">// 充值</h3>
      <p className="acct-panel-sub">选择档位，支付成功后虚拟币实时到账</p>
      <div className="wallet-packs">
        {packs.map((n) => (
          <button
            key={n}
            type="button"
            className="wallet-pack"
            onClick={() => recharge(n)}
            disabled={!!busyPack}
          >
            <b className="mono">{n}</b>
            <span>虚拟币</span>
            <span className="wallet-pack-cta">
              {busyPack === n ? '处理中…' : '充值'}
            </span>
          </button>
        ))}
      </div>
      {msg && <div className={`auth-msg ${msg.type}`}>{msg.text}</div>}
      <p className="wallet-note mono">
        发布委托会把预算从可用转入托管冻结，创作者交付、你确认完成后才划给创作者；要求修改会把订单退回进行中（冻结款不动）。
      </p>
    </section>
  );
}

/** 订单状态文案与时间 */
const ORDER_STATUS = {
  pending: '待接单',
  processing: '进行中',
  delivered: '已交付',
  completed: '已完成',
  cancelled: '已取消',
};

function timeAgo(iso) {
  const ms = Date.now() - new Date(iso).getTime();
  if (!Number.isFinite(ms) || ms < 0) return '';
  const min = Math.floor(ms / 60000);
  if (min < 1) return '刚刚';
  if (min < 60) return `${min} 分钟前`;
  const h = Math.floor(min / 60);
  if (h < 24) return `${h} 小时前`;
  const d = Math.floor(h / 24);
  if (d < 30) return `${d} 天前`;
  return new Date(iso).toLocaleDateString('zh-CN');
}

/** 订单卡片主体（我的委托 / 我的接单共用） */
function OrderCard({ o, role, busy, onAction, children }) {
  const other = role === 'buyer' ? o.creator : o.buyer;
  const otherLabel = role === 'buyer' ? '创作者' : '买家';
  return (
    <article className="acct-order">
      <header className="acct-order-top">
        <span className={`order-badge st-${o.status}`}>
          {ORDER_STATUS[o.status] ?? o.status}
        </span>
        {o.isR18 && <span className="order-badge r18">R18</span>}
        <span className="acct-order-time mono">{timeAgo(o.createdAt)}</span>
      </header>
      <h3 className="acct-order-title">{o.title}</h3>
      {o.description && <p className="acct-order-desc">{o.description}</p>}
      <footer className="acct-order-meta mono">
        <span>预算 {o.budget} 虚拟币</span>
        {o.targetModel && <span>模型 {o.targetModel}</span>}
        <span>
          {otherLabel} {other ? other.name : '—'}
        </span>
      </footer>
      {(children || onAction) && (
        <div className="acct-order-actions">{children}</div>
      )}
    </article>
  );
}

/** 我的委托（买家视角）：自己发布的单子 + 验收 / 要求修改 / 取消 */
function MyOrdersPanel() {
  const { refresh } = useAuth();
  const [list, setList] = useState(null);
  const [error, setError] = useState(null);
  const [busyId, setBusyId] = useState(null);
  const [msg, setMsg] = useState(null);

  const load = () => {
    setError(null);
    api
      .orders({ mine: 'buyer', limit: 100 })
      .then((d) => setList(Array.isArray(d?.items) ? d.items : []))
      .catch((e) => setError(e.message));
  };

  useEffect(() => {
    load();
  }, []);

  const act = async (o, patch, okText) => {
    if (busyId) return;
    setBusyId(o.id);
    setMsg(null);
    try {
      if (patch.action) {
        await api.orderAction(o.id, patch.action);
      } else {
        await api.transitionOrder(o.id, patch.status);
      }
      await refresh();
      setMsg({ type: 'ok', text: okText });
      load();
    } catch (err) {
      setMsg({ type: 'err', text: err.message || '操作失败' });
    } finally {
      setBusyId(null);
    }
  };

  return (
    <section className="acct-panel">
      <h2>我的委托</h2>
      <p className="acct-panel-sub">
        我发布的委托（买家视角）；创作者交付后在这里验收，验收通过冻结款划给创作者
      </p>
      {msg && <div className={`auth-msg ${msg.type}`}>{msg.text}</div>}
      {error && <div className="error-tip mono">LOAD FAILED · {error}</div>}
      {!error && list === null && <div className="loading mono">加载中…</div>}
      {!error && list && list.length === 0 && (
        <div className="char-empty mono">
          还没有发过委托 · 顶栏「发布委托」即可发一个
        </div>
      )}
      {!error && list && list.length > 0 && (
        <div className="acct-orders">
          {list.map((o) => (
            <OrderCard key={o.id} o={o} role="buyer" busy={busyId === o.id}>
              {o.status === 'pending' && (
                <button
                  type="button"
                  className="order-mini-btn ghost"
                  disabled={busyId === o.id}
                  onClick={() => act(o, { status: 'cancelled' }, '已取消，托管款已退回')}
                >
                  取消委托
                </button>
              )}
              {o.status === 'processing' && (
                <span className="order-hint mono">进行中 · 等待创作者交付</span>
              )}
              {o.status === 'delivered' && (
                <>
                  <button
                    type="button"
                    className="order-mini-btn primary"
                    disabled={busyId === o.id}
                    onClick={() => act(o, { status: 'completed' }, '验收通过，冻结款已划给创作者')}
                  >
                    验收通过
                  </button>
                  <button
                    type="button"
                    className="order-mini-btn ghost"
                    disabled={busyId === o.id}
                    onClick={() => act(o, { action: 'revise' }, '已退回进行中，等待创作者修改')}
                  >
                    要求修改
                  </button>
                </>
              )}
              {o.status === 'completed' && (
                <span className="order-hint mono">已完成 · 预算已划给创作者</span>
              )}
              {o.status === 'cancelled' && (
                <span className="order-hint mono">已取消 · 托管款已退回</span>
              )}
            </OrderCard>
          ))}
        </div>
      )}
    </section>
  );
}

/** 我的接单（创作者视角）：可接单 + 进行中提交交付 */
function MyJobsPanel() {
  const { user, refresh } = useAuth();
  const [scope, setScope] = useState('open'); // open | active
  const [openList, setOpenList] = useState(null);
  const [mineList, setMineList] = useState(null);
  const [error, setError] = useState(null);
  const [busyId, setBusyId] = useState(null);
  const [msg, setMsg] = useState(null);

  const load = () => {
    setError(null);
    api
      .orders({ status: 'pending', limit: 100 })
      .then((d) => {
        const items = Array.isArray(d?.items) ? d.items : [];
        setOpenList(items.filter((o) => o.buyer?.id !== user?.id));
      })
      .catch((e) => setError(e.message));
    api
      .orders({ mine: 'creator', limit: 100 })
      .then((d) => setMineList(Array.isArray(d?.items) ? d.items : []))
      .catch(() => setMineList([]));
  };

  useEffect(() => {
    if (user) load();
  }, [user?.id]);

  const act = async (o, patch, okText) => {
    if (busyId) return;
    setBusyId(o.id);
    setMsg(null);
    try {
      if (patch.action) {
        await api.orderAction(o.id, patch.action);
      } else {
        await api.transitionOrder(o.id, patch.status);
      }
      await refresh();
      setMsg({ type: 'ok', text: okText });
      load();
    } catch (err) {
      setMsg({ type: 'err', text: err.message || '操作失败' });
    } finally {
      setBusyId(null);
    }
  };

  const active = (mineList ?? []).filter((o) =>
    ['processing', 'delivered'].includes(o.status),
  );
  const done = (mineList ?? []).filter((o) =>
    ['completed', 'cancelled'].includes(o.status),
  );

  return (
    <section className="acct-panel">
      <h2>我的接单</h2>
      <p className="acct-panel-sub">
        创作者视角：接别人的 pending 单，交付后等买家验收；要求修改会退回进行中
      </p>
      {msg && <div className={`auth-msg ${msg.type}`}>{msg.text}</div>}
      {error && <div className="error-tip mono">LOAD FAILED · {error}</div>}

      <div className="seg order-grade-seg" role="tablist" aria-label="接单视角">
        <button
          type="button"
          role="tab"
          aria-selected={scope === 'open'}
          className={scope === 'open' ? 'active' : ''}
          onClick={() => setScope('open')}
        >
          可接单 {openList ? openList.length : ''}
        </button>
        <button
          type="button"
          role="tab"
          aria-selected={scope === 'active'}
          className={scope === 'active' ? 'active' : ''}
          onClick={() => setScope('active')}
        >
          进行中 / 已交付 {active.length || ''}
        </button>
        <button
          type="button"
          role="tab"
          aria-selected={scope === 'done'}
          className={scope === 'done' ? 'active' : ''}
          onClick={() => setScope('done')}
        >
          历史 {done.length || ''}
        </button>
      </div>

      {scope === 'open' && (
        <>
          {openList === null && !error && <div className="loading mono">加载中…</div>}
          {openList && openList.length === 0 && (
            <div className="char-empty mono">暂时没有可接的委托 · 去广场看看</div>
          )}
          {openList && openList.length > 0 && (
            <div className="acct-orders">
              {openList.map((o) => (
                <OrderCard key={o.id} o={o} role="creator" busy={busyId === o.id}>
                  <button
                    type="button"
                    className="order-mini-btn primary"
                    disabled={busyId === o.id}
                    onClick={() => act(o, { status: 'processing' }, '接单成功，开始干活吧')}
                  >
                    接单
                  </button>
                </OrderCard>
              ))}
            </div>
          )}
        </>
      )}

      {scope === 'active' && (
        <>
          {mineList === null && !error && <div className="loading mono">加载中…</div>}
          {mineList !== null && active.length === 0 && (
            <div className="char-empty mono">还没有进行中的单子 · 去「可接单」接一个</div>
          )}
          {active.length > 0 && (
            <div className="acct-orders">
              {active.map((o) => (
                <OrderCard key={o.id} o={o} role="creator" busy={busyId === o.id}>
                  {o.status === 'processing' && (
                    <button
                      type="button"
                      className="order-mini-btn primary"
                      disabled={busyId === o.id}
                      onClick={() => act(o, { status: 'delivered' }, '已提交交付，等买家验收')}
                    >
                      提交交付
                    </button>
                  )}
                  {o.status === 'delivered' && (
                    <span className="order-hint mono">已交付 · 等买家验收（可能被要求修改）</span>
                  )}
                </OrderCard>
              ))}
            </div>
          )}
        </>
      )}

      {scope === 'done' && (
        <>
          {mineList === null && !error && <div className="loading mono">加载中…</div>}
          {mineList !== null && done.length === 0 && (
            <div className="char-empty mono">还没有已完成 / 已取消的接单</div>
          )}
          {done.length > 0 && (
            <div className="acct-orders">
              {done.map((o) => (
                <OrderCard key={o.id} o={o} role="creator" />
              ))}
            </div>
          )}
        </>
      )}
    </section>
  );
}

const MENU = [
  { key: 'home', label: '我的主页', icon: 'home' },
  { key: 'wallet', label: '我的钱包', icon: 'wallet' },
  { key: 'orders', label: '我的委托', icon: 'order' },
  { key: 'jobs', label: '我的接单', icon: 'briefcase' },
  { key: 'cards', label: '我的角色卡', icon: 'card' },
  { key: 'follows', label: '我的关注', icon: 'follow' },
  { key: 'favorites', label: '我的收藏', icon: 'star' },
  { key: 'likes', label: '我的点赞', icon: 'heart' },
  { key: 'verify', label: '实名认证', icon: 'shield' },
  { key: 'apikeys', label: 'API 密钥', icon: 'key' },
  { key: 'settings', label: '账号设置', icon: 'gear' },
];

/** 个人中心：左侧信息卡 + 常驻余额 + 菜单，右侧内容区；?tab= 直达（顶栏「账号设置」用） */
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

        {/* 当前余额：侧栏常驻，点按进钱包 */}
        <Link to="/account?tab=wallet" className="acct-balance" title="进入我的钱包">
          <span className="acct-balance-label">当前余额</span>
          <span className="acct-balance-num mono">{user.coinBalance ?? 0}</span>
          <span className="acct-balance-unit">虚拟币</span>
          {(user.coinFrozen ?? 0) > 0 ? (
            <span className="acct-balance-frozen mono">冻结 {user.coinFrozen}</span>
          ) : (
            <span className="acct-balance-frozen mono">无冻结</span>
          )}
        </Link>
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
        {tab === 'wallet' && <WalletPanel />}
        {tab === 'orders' && <MyOrdersPanel />}
        {tab === 'jobs' && <MyJobsPanel />}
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
