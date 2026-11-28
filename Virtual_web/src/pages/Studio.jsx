import { useEffect, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth } from '../state/auth';
import { useAuthDialog } from '../components/AuthDialog';
import { useOrderComposer } from '../components/OrderComposer';
import appIcon from '../assets/app_icon_grad.png';

// ── 创作者中心 /studio ──
// 布局类比猫箱创作者中心：开始创作（三张入口卡）+ 我的作品（类型筛选 + 草稿箱 + 空态）。
// Virtual 的三种作品：角色卡（上传/草稿/发布）、动态（文字帖）、委托（买家视角）。

const TYPE_CHIPS = [
  { key: 'character', label: '角色' },
  { key: 'post', label: '动态' },
  { key: 'order', label: '委托' },
];

function timeOf(iso) {
  if (!iso) return '';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '';
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(
    d.getDate(),
  ).padStart(2, '0')}`;
}

/** 发布动态弹层（创作者中心内） */
function PostComposer({ open, onClose, onCreated }) {
  const { user } = useAuth();
  const [title, setTitle] = useState('');
  const [content, setContent] = useState('');
  const [community, setCommunity] = useState('综合');
  const [tags, setTags] = useState('');
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState(null);

  useEffect(() => {
    if (open) {
      setTitle('');
      setContent('');
      setCommunity('综合');
      setTags('');
      setMsg(null);
      setBusy(false);
    }
  }, [open]);

  useEffect(() => {
    if (!open) return undefined;
    const onKey = (e) => {
      if (e.key === 'Escape' && !busy) onClose();
    };
    document.addEventListener('keydown', onKey);
    return () => document.removeEventListener('keydown', onKey);
  }, [open, onClose, busy]);

  if (!open || !user) return null;

  const submit = async (e) => {
    e.preventDefault();
    if (busy) return;
    if (!title.trim()) {
      setMsg({ type: 'err', text: '标题不能为空' });
      return;
    }
    setBusy(true);
    setMsg(null);
    try {
      await api.createPost({
        title: title.trim(),
        content: content.trim(),
        community,
        type: 'text',
        tags: tags
          .split(/[,，\s]+/)
          .map((t) => t.trim())
          .filter(Boolean)
          .slice(0, 8),
      });
      setMsg({ type: 'ok', text: '动态已发布' });
      onCreated?.();
      setTimeout(onClose, 800);
    } catch (err) {
      setMsg({ type: 'err', text: err.message || '发布失败' });
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="veil" onClick={() => !busy && onClose()}>
      <div
        className="sheet auth-sheet"
        onClick={(e) => e.stopPropagation()}
        role="dialog"
        aria-modal="true"
        aria-label="发布动态"
      >
        <button className="sheet-close" onClick={() => !busy && onClose()} aria-label="关闭">
          ×
        </button>
        <h2 className="auth-sheet-title">发布动态</h2>
        <p className="auth-sheet-sub">发布后会出现在你的主页「动态」与社区信息流</p>
        <form className="auth-form" onSubmit={submit}>
          <label className="auth-field">
            <span className="auth-label">标题</span>
            <input
              type="text"
              value={title}
              onChange={(e) => setTitle(e.target.value)}
              placeholder="一句话说清这条动态"
              maxLength={80}
              required
            />
          </label>
          <label className="auth-field">
            <span className="auth-label">正文</span>
            <textarea
              className="auth-textarea"
              value={content}
              onChange={(e) => setContent(e.target.value)}
              placeholder="想说的内容（可选）"
              maxLength={5000}
              rows={5}
            />
          </label>
          <div className="auth-field">
            <span className="auth-label">分类</span>
            <div className="seg order-grade-seg" role="tablist" aria-label="动态分类">
              {['综合', '角色', '攻略', '日常'].map((c) => (
                <button
                  key={c}
                  type="button"
                  role="tab"
                  aria-selected={community === c}
                  className={community === c ? 'active' : ''}
                  onClick={() => setCommunity(c)}
                >
                  {c}
                </button>
              ))}
            </div>
          </div>
          <label className="auth-field">
            <span className="auth-label">标签（可选，逗号分隔）</span>
            <input
              type="text"
              value={tags}
              onChange={(e) => setTags(e.target.value)}
              placeholder="治愈, 赛博, 便利店"
              maxLength={60}
            />
          </label>
          {msg && <div className={`auth-msg ${msg.type}`}>{msg.text}</div>}
          <button type="submit" className="auth-btn" disabled={busy}>
            {busy ? '发布中…' : '发布动态'}
          </button>
        </form>
      </div>
    </div>
  );
}

/** 作品空态（类比猫箱：吉祥物 + 暂无作品 + 引导文案） */
function WorksEmpty({ text, hint, action }) {
  return (
    <div className="studio-empty">
      <img className="studio-empty-mark" src={appIcon} alt="" aria-hidden="true" />
      <div className="studio-empty-title">{text}</div>
      {hint && <div className="studio-empty-hint mono">{hint}</div>}
      {action}
    </div>
  );
}

export default function Studio() {
  const { user, ready, refresh } = useAuth();
  const { openAuth } = useAuthDialog();
  const { openComposer } = useOrderComposer();
  const nav = useNavigate();

  const [chip, setChip] = useState('character'); // character | post | order
  const [draftsOnly, setDraftsOnly] = useState(false);
  const [cards, setCards] = useState(null);
  const [posts, setPosts] = useState(null);
  const [orders, setOrders] = useState(null);
  const [error, setError] = useState(null);
  const [pubBusy, setPubBusy] = useState(null);
  const [showPost, setShowPost] = useState(false);

  const load = () => {
    if (!user) return;
    setError(null);
    api
      .charactersMine()
      .then((d) => setCards(Array.isArray(d) ? d : []))
      .catch((e) => setError(e.message));
    api
      .user(user.id)
      .then((d) => setPosts(Array.isArray(d?.posts) ? d.posts : []))
      .catch(() => setPosts([]));
    api
      .orders({ mine: 'buyer', limit: 100 })
      .then((d) => setOrders(Array.isArray(d?.items) ? d.items : []))
      .catch(() => setOrders([]));
  };

  useEffect(() => {
    if (user) load();
  }, [user?.id]); // eslint-disable-line react-hooks/exhaustive-deps

  if (!ready) {
    return (
      <div className="studio-page">
        <div className="loading mono">加载中…</div>
      </div>
    );
  }
  if (!user) {
    return (
      <div className="studio-page">
        <h1 className="studio-h1">创作者中心</h1>
        <div className="studio-empty">
          <img className="studio-empty-mark" src={appIcon} alt="" aria-hidden="true" />
          <div className="studio-empty-title">登录后开始创作</div>
          <div className="studio-empty-hint mono">角色卡 / 动态 / 委托 都在这里管理</div>
          <button type="button" className="auth-btn" onClick={() => openAuth('login')}>
            登录 / 注册
          </button>
        </div>
      </div>
    );
  }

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

  const publishedCards = (cards ?? []).filter((c) => c.published);
  const draftCards = (cards ?? []).filter((c) => !c.published);

  // 草稿箱只看角色卡草稿（动态 / 委托没有草稿态）；平时 chip=character 只出已发布
  const showCharacters = draftsOnly || chip === 'character';
  const showPosts = !draftsOnly && chip === 'post';
  const showOrders = !draftsOnly && chip === 'order';
  const listCards = draftsOnly ? draftCards : publishedCards;

  return (
    <div className="studio-page">
      <h1 className="studio-h1">开始创作</h1>
      <div className="studio-create">
        <button
          type="button"
          className="studio-card c-role"
          onClick={() => nav('/characters?upload=1')}
        >
          <span className="studio-icon i-role" aria-hidden="true">
            <svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
              <circle cx="12" cy="8" r="4" />
              <path d="M4 21c0-4 3.6-7 8-7s8 3 8 7" />
            </svg>
          </span>
          <span className="studio-card-label">创建角色卡</span>
        </button>

        <button
          type="button"
          className="studio-card c-post"
          onClick={() => setShowPost(true)}
        >
          <span className="studio-icon i-post" aria-hidden="true">
            <svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
              <path d="M4 5h16v12H8l-4 4z" />
              <path d="M8 9h8M8 13h5" />
            </svg>
          </span>
          <span className="studio-card-label">发布动态</span>
        </button>

        <button
          type="button"
          className="studio-card c-order"
          onClick={() => openComposer()}
        >
          <span className="studio-icon i-order" aria-hidden="true">
            <svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
              <circle cx="12" cy="12" r="9" />
              <path d="M10 8.5l6 3.5-6 3.5z" />
            </svg>
          </span>
          <span className="studio-card-label">
            发布委托
            <span className="studio-card-extra" onClick={(e) => { e.stopPropagation(); nav('/orders'); }}>
              去广场 ›
            </span>
          </span>
        </button>
      </div>

      <div className="studio-works-head">
        <h2 className="studio-h2">我的作品</h2>
        <button
          type="button"
          className={`studio-draft-toggle${draftsOnly ? ' active' : ''}`}
          onClick={() => setDraftsOnly((v) => !v)}
        >
          草稿箱 {draftCards.length > 0 ? draftCards.length : ''}
        </button>
      </div>

      {!draftsOnly && (
        <div className="studio-chips" role="tablist" aria-label="作品类型">
          {TYPE_CHIPS.map((t) => (
            <button
              key={t.key}
              type="button"
              role="tab"
              aria-selected={chip === t.key}
              className={`studio-chip${chip === t.key ? ' active' : ''}`}
              onClick={() => setChip(t.key)}
            >
              {t.label}
            </button>
          ))}
        </div>
      )}
      {draftsOnly && (
        <p className="studio-draft-hint mono">
          草稿箱 · 上传角色卡时取消「发布到社区」即存为草稿，只有自己可见
        </p>
      )}

      {error && <div className="error-tip mono">LOAD FAILED · {error}</div>}

      {/* 角色卡 */}
      {showCharacters && (
        <>
          <h3 className="mono studio-sec">// 角色卡 {draftsOnly ? draftCards.length : publishedCards.length}</h3>
          {(cards === null && !draftsOnly) || (draftsOnly && cards === null) ? (
            <div className="loading mono">加载中…</div>
          ) : listCards.length === 0 ? (
            draftsOnly ? (
              <WorksEmpty text="草稿箱是空的" hint="上传角色卡时取消「发布到社区」即可存草稿" />
            ) : (
              <WorksEmpty
                text="暂无角色卡"
                hint="快去创建角色吧"
                action={
                  <button
                    type="button"
                    className="auth-btn"
                    onClick={() => nav('/characters?upload=1')}
                  >
                    创建角色卡
                  </button>
                }
              />
            )
          ) : (
            <div className="char-grid studio-cards-grid">
              {listCards.map((c) => (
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
                  {!c.published && <span className="tile-chip draft">草稿</span>}
                  {(c.tags ?? []).length > 0 && c.published && (
                    <span className="tile-chip">{c.tags[0]}</span>
                  )}
                  <span className="tile-body">
                    <h3>{c.name}</h3>
                    <p className="mono">
                      {c.characterVersion ? `v${c.characterVersion}` : ''}
                    </p>
                  </span>
                  {!c.published && (
                    <button
                      type="button"
                      className="studio-publish-btn"
                      disabled={pubBusy === c.id}
                      onClick={() => publishDraft(c.id)}
                    >
                      {pubBusy === c.id ? '发布中…' : '发布'}
                    </button>
                  )}
                </div>
              ))}
            </div>
          )}
        </>
      )}

      {/* 动态 */}
      {showPosts && (
        <>
          <h3 className="mono studio-sec">// 动态 {posts?.length ?? ''}</h3>
          {posts === null && <div className="loading mono">加载中…</div>}
          {posts !== null && posts.length === 0 && (
            <WorksEmpty
              text="还没有发过动态"
              hint="记录创作日常、分享角色设定"
              action={
                <button type="button" className="auth-btn" onClick={() => setShowPost(true)}>
                  发布动态
                </button>
              }
            />
          )}
          {posts !== null && posts.length > 0 && (
            <ul className="post-list">
              {posts.map((p) => (
                <li key={p.id} className="post-item">
                  <div className="post-top">
                    {p.community && <span className="post-chip mono">{p.community}</span>}
                    <span className="post-time mono">{timeOf(p.createdAt)}</span>
                  </div>
                  {p.title && <h4 className="post-title">{p.title}</h4>}
                  {p.content && (
                    <p className="post-content">
                      {(p.content || '').slice(0, 120)}
                    </p>
                  )}
                </li>
              ))}
            </ul>
          )}
        </>
      )}

      {/* 委托 */}
      {showOrders && (
        <>
          <h3 className="mono studio-sec">// 委托 {orders?.length ?? ''}</h3>
          {orders === null && <div className="loading mono">加载中…</div>}
          {orders !== null && orders.length === 0 && (
            <WorksEmpty
              text="还没有发过委托"
              hint="发一个委托，预算托管冻结，创作者交付后验收"
              action={
                <button type="button" className="auth-btn" onClick={() => openComposer()}>
                  发布委托
                </button>
              }
            />
          )}
          {orders !== null && orders.length > 0 && (
            <div className="acct-orders">
              {orders.map((o) => (
                <article key={o.id} className="acct-order">
                  <header className="acct-order-top">
                    <span className={`order-badge st-${o.status}`}>
                      {{ pending: '待接单', processing: '进行中', delivered: '已交付', completed: '已完成', cancelled: '已取消' }[o.status] ?? o.status}
                    </span>
                    <span className="acct-order-time mono">{timeOf(o.createdAt)}</span>
                  </header>
                  <h3 className="acct-order-title">{o.title}</h3>
                  <footer className="acct-order-meta mono">
                    <span>预算 {o.budget} 虚拟币</span>
                    <span>接单 {o.creator?.name ?? '—'}</span>
                  </footer>
                </article>
              ))}
            </div>
          )}
          <p className="studio-draft-hint mono">
            管理委托状态请到 <Link to="/account?tab=orders">个人中心 · 我的委托</Link>
          </p>
        </>
      )}

      <PostComposer
        open={showPost}
        onClose={() => setShowPost(false)}
        onCreated={load}
      />
    </div>
  );
}
