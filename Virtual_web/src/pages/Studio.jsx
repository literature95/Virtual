import { useEffect, useState } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth } from '../state/auth';
import { useAuthDialog } from '../components/AuthDialog';
import { useConfirm } from '../components/ConfirmDialog';
import { useOrderComposer } from '../components/OrderComposer';
import { useI18n } from '../i18n';
import { normalizeCharacter, getAvatarThumbUrl } from '../lib/character';
import CharacterEditorModal from '../components/CharacterEditorModal';
import appIcon from '../assets/app_icon_grad.png';

// ── 创作者中心 /studio ──
// 布局类比猫箱创作者中心：开始创作（三张入口卡）+ 我的作品（类型筛选 + 草稿箱 + 空态）。
// Virtual 的三种作品：角色卡（上传/草稿/发布）、动态（文字帖）、委托（买家视角）。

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
  const { t } = useI18n();
  const [title, setTitle] = useState('');
  const [content, setContent] = useState('');
  const [community, setCommunity] = useState('综合');
  const [tags, setTags] = useState('');
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState(null);

  const categories = [
    { key: '综合', label: t('studio.catGeneral') },
    { key: '角色', label: t('studio.catRole') },
    { key: '攻略', label: t('studio.catGuide') },
    { key: '日常', label: t('studio.catDaily') },
  ];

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
      setMsg({ type: 'err', text: t('studio.titleRequired') });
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
      setMsg({ type: 'ok', text: t('studio.postPublished') });
      onCreated?.();
      setTimeout(onClose, 800);
    } catch (err) {
      setMsg({ type: 'err', text: err.message || t('studio.postFailed') });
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
        aria-label={t('studio.publishModalTitle')}
      >
        <button className="sheet-close" onClick={() => !busy && onClose()} aria-label={t('common.close')}>
          ×
        </button>
        <h2 className="auth-sheet-title">{t('studio.publishModalTitle')}</h2>
        <p className="auth-sheet-sub">{t('studio.publishModalSub')}</p>
        <form className="auth-form" onSubmit={submit}>
          <label className="auth-field">
            <span className="auth-label">{t('studio.titleField')}</span>
            <input
              type="text"
              value={title}
              onChange={(e) => setTitle(e.target.value)}
              placeholder={t('studio.postTitlePlaceholder')}
              maxLength={80}
              required
            />
          </label>
          <label className="auth-field">
            <span className="auth-label">{t('studio.contentField')}</span>
            <textarea
              className="auth-textarea"
              value={content}
              onChange={(e) => setContent(e.target.value)}
              placeholder={t('studio.postContentPlaceholder')}
              maxLength={5000}
              rows={5}
            />
          </label>
          <div className="auth-field">
            <span className="auth-label">{t('studio.communityField')}</span>
            <div className="seg order-grade-seg" role="tablist" aria-label={t('studio.communityField')}>
              {categories.map((c) => (
                <button
                  key={c.key}
                  type="button"
                  role="tab"
                  aria-selected={community === c.key}
                  className={community === c.key ? 'active' : ''}
                  onClick={() => setCommunity(c.key)}
                >
                  {c.label}
                </button>
              ))}
            </div>
          </div>
          <label className="auth-field">
            <span className="auth-label">{t('studio.tagsField')}</span>
            <input
              type="text"
              value={tags}
              onChange={(e) => setTags(e.target.value)}
              placeholder={t('studio.tagsPlaceholder')}
              maxLength={60}
            />
          </label>
          {msg && <div className={`auth-msg ${msg.type}`}>{msg.text}</div>}
          <button type="submit" className="auth-btn" disabled={busy}>
            {busy ? t('studio.publishing') : t('studio.btnPublish')}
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
  const confirm = useConfirm();
  const { t } = useI18n();
  const nav = useNavigate();
  const [params, setParams] = useSearchParams();

  const [chip, setChip] = useState('character'); // character | post | order
  const [draftsOnly, setDraftsOnly] = useState(false);
  const [charSubTab, setCharSubTab] = useState('all'); // all | published | draft
  const [cards, setCards] = useState(null);
  const [posts, setPosts] = useState(null);
  const [orders, setOrders] = useState(null);
  const [error, setError] = useState(null);
  const [pubBusy, setPubBusy] = useState(null);
  const [showPost, setShowPost] = useState(false);
  const [editingCharacter, setEditingCharacter] = useState(null);

  const startCreateCard = () => {
    if (!user) {
      openAuth('login');
      return;
    }
    setEditingCharacter({
      id: null,
      name: '',
      creator: user?.nickname || user?.username || '',
      character_version: '1.0',
      published: true,
    });
  };

  useEffect(() => {
    if (!ready) return;
    if (
      params.get('upload') === '1' ||
      params.get('create') === 'character' ||
      params.get('create') === '1'
    ) {
      if (user) {
        startCreateCard();
      } else {
        openAuth('login');
      }
      setParams({}, { replace: true });
    }
  }, [params, ready, user]); // eslint-disable-line react-hooks/exhaustive-deps

  const typeChips = [
    { key: 'character', label: t('studio.tabCharacters') },
    { key: 'post', label: t('studio.tabPosts') },
    { key: 'order', label: t('studio.tabOrders') },
  ];

  const load = () => {
    if (!user) return;
    setError(null);
    api
      .charactersMine()
      .then((d) => {
        const arr = Array.isArray(d) ? d : [];
        setCards(arr.map(normalizeCharacter));
      })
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
        <div className="loading mono">{t('common.loading')}</div>
      </div>
    );
  }
  if (!user) {
    return (
      <div className="studio-page">
        <h1 className="studio-h1">{t('studio.title')}</h1>
        <div className="studio-empty">
          <img className="studio-empty-mark" src={appIcon} alt="" aria-hidden="true" />
          <div className="studio-empty-title">{t('studio.guestTitle')}</div>
          <div className="studio-empty-hint mono">{t('studio.guestHint')}</div>
          <button type="button" className="auth-btn" onClick={() => openAuth('login')}>
            {t('studio.guestLoginBtn')}
          </button>
        </div>
      </div>
    );
  }

  const publishDraft = async (id, cardName) => {
    if (pubBusy) return;
    const ok = await confirm({
      title: '发布到社区',
      message: `确定要发布「${cardName || '该角色卡'}」到社区广场吗？\n发布后所有人均可在角色卡列表中发现并与该角色进行对话。`,
      confirmText: '立即发布',
    });
    if (!ok) return;
    setPubBusy(id);
    try {
      await api.setCharacterPublished(id, true);
      load();
    } catch (e) {
      await confirm.alert({
        title: '发布失败',
        message: e.message || t('characters.uploadFailed'),
      });
    } finally {
      setPubBusy(null);
    }
  };

  const unpublishCard = async (id, cardName) => {
    if (pubBusy) return;
    const ok = await confirm({
      title: '下架角色卡',
      message: `确定要下架「${cardName || '该角色卡'}」吗？\n下架后将转为私有草稿移入草稿箱，社区广场中将不再公开展示，您可以随时重新编辑或再次发布。`,
      confirmText: '确认下架',
      danger: true,
    });
    if (!ok) return;
    setPubBusy(id);
    try {
      await api.setCharacterPublished(id, false);
      load();
    } catch (e) {
      await confirm.alert({
        title: '下架失败',
        message: e.message || '下架失败',
      });
    } finally {
      setPubBusy(null);
    }
  };

  const deleteCard = async (id, cardName, isDraft = false) => {
    if (pubBusy) return;
    const ok = await confirm({
      title: isDraft ? '删除草稿' : '删除角色卡',
      message: isDraft
        ? `确定要彻底删除草稿「${cardName || '该角色卡'}」吗？\n删除后不可恢复。`
        : `确定要彻底删除角色卡「${cardName || '该角色卡'}」吗？\n删除后该卡所有版本及社区展示均将被永久清除。`,
      confirmText: '确认删除',
      danger: true,
    });
    if (!ok) return;
    setPubBusy(id);
    try {
      await api.deleteCharacter(id);
      load();
    } catch (e) {
      await confirm.alert({
        title: '删除失败',
        message: e.message || '删除失败',
      });
    } finally {
      setPubBusy(null);
    }
  };

  const publishedCards = (cards ?? []).filter((c) => c.published);
  const draftCards = (cards ?? []).filter((c) => !c.published);

  // 角色卡草稿与已发布拆分
  const showCharacters = draftsOnly || chip === 'character';
  const showPosts = !draftsOnly && chip === 'post';
  const showOrders = !draftsOnly && chip === 'order';

  // 默认查看「全部角色卡」（包含草稿，附草稿标识与一键发布快捷入口）
  const listCards = draftsOnly
    ? draftCards
    : charSubTab === 'published'
      ? publishedCards
      : charSubTab === 'draft'
        ? draftCards
        : (cards ?? []);

  return (
    <div className="studio-page">
      <h1 className="studio-h1">{t('studio.startCreating')}</h1>
      <div className="studio-create">
        <button
          type="button"
          className="studio-card c-role"
          onClick={startCreateCard}
        >
          <span className="studio-icon i-role" aria-hidden="true">
            <svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
              <circle cx="12" cy="8" r="4" />
              <path d="M4 21c0-4 3.6-7 8-7s8 3 8 7" />
            </svg>
          </span>
          <span className="studio-card-label">{t('studio.createCard')}</span>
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
          <span className="studio-card-label">{t('studio.createPost')}</span>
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
            {t('studio.createOrder')}
            <span className="studio-card-extra" onClick={(e) => { e.stopPropagation(); nav('/orders'); }}>
              {t('studio.goToPlaza')}
            </span>
          </span>
        </button>
      </div>

      <div className="studio-works-head">
        <h2 className="studio-h2">{t('studio.myWorks')}</h2>
        {draftCards.length > 0 && (
          <button
            type="button"
            className={`studio-draft-toggle${draftsOnly || charSubTab === 'draft' ? ' active' : ''}`}
            onClick={() => {
              if (draftsOnly || charSubTab === 'draft') {
                setDraftsOnly(false);
                setCharSubTab('all');
              } else {
                setChip('character');
                setDraftsOnly(false);
                setCharSubTab('draft');
              }
            }}
          >
            {t('studio.drafts')} ({draftCards.length})
          </button>
        )}
      </div>

      {!draftsOnly && (
        <div className="studio-chips" role="tablist" aria-label={t('studio.myWorks')}>
          {typeChips.map((tChip) => (
            <button
              key={tChip.key}
              type="button"
              role="tab"
              aria-selected={chip === tChip.key}
              className={`studio-chip${chip === tChip.key ? ' active' : ''}`}
              onClick={() => {
                setChip(tChip.key);
                setDraftsOnly(false);
              }}
            >
              {tChip.label}
              {tChip.key === 'character' && cards ? ` (${cards.length})` : ''}
              {tChip.key === 'post' && posts ? ` (${posts.length})` : ''}
              {tChip.key === 'order' && orders ? ` (${orders.length})` : ''}
            </button>
          ))}
        </div>
      )}
      {draftsOnly && (
        <p className="studio-draft-hint mono">
          {t('studio.draftsDesc')}
        </p>
      )}

      {/* 角色卡二级状态子筛选（全部 / 已发布 / 草稿箱） */}
      {showCharacters && !draftsOnly && (
        <div className="studio-sub-tabs" role="tablist" aria-label="角色卡筛选">
          <button
            type="button"
            role="tab"
            aria-selected={charSubTab === 'all'}
            className={`studio-sub-tab${charSubTab === 'all' ? ' active' : ''}`}
            onClick={() => setCharSubTab('all')}
          >
            全部 {cards ? `(${cards.length})` : ''}
          </button>
          <button
            type="button"
            role="tab"
            aria-selected={charSubTab === 'published'}
            className={`studio-sub-tab${charSubTab === 'published' ? ' active' : ''}`}
            onClick={() => setCharSubTab('published')}
          >
            已发布 {cards ? `(${publishedCards.length})` : ''}
          </button>
          <button
            type="button"
            role="tab"
            aria-selected={charSubTab === 'draft'}
            className={`studio-sub-tab draft-tab${charSubTab === 'draft' ? ' active' : ''}`}
            onClick={() => setCharSubTab('draft')}
          >
            草稿箱 {cards && draftCards.length > 0 ? `(${draftCards.length})` : ''}
          </button>
        </div>
      )}

      {error && <div className="error-tip mono">LOAD FAILED · {error}</div>}

      {/* 角色卡 */}
      {showCharacters && (
        <>
          <h3 className="mono studio-sec">
            {t('studio.charactersSection', {
              count: draftsOnly
                ? draftCards.length
                : charSubTab === 'published'
                  ? publishedCards.length
                  : charSubTab === 'draft'
                    ? draftCards.length
                    : (cards?.length ?? 0),
            })}
          </h3>
          {cards === null ? (
            <div className="loading mono">{t('common.loading')}</div>
          ) : listCards.length === 0 ? (
            charSubTab === 'draft' || draftsOnly ? (
              <WorksEmpty text={t('studio.draftsEmpty')} hint={t('studio.draftsEmptyHint')} />
            ) : charSubTab === 'published' && draftCards.length > 0 ? (
              <WorksEmpty
                text="暂无已发布角色卡"
                hint={`您有 ${draftCards.length} 张未发布的草稿卡片`}
                action={
                  <button
                    type="button"
                    className="auth-btn"
                    onClick={() => setCharSubTab('draft')}
                  >
                    查看草稿箱
                  </button>
                }
              />
            ) : (
              <WorksEmpty
                text={t('studio.emptyWorks')}
                hint={t('studio.goCreate')}
                action={
                  <button
                    type="button"
                    className="auth-btn"
                    onClick={startCreateCard}
                  >
                    {t('studio.createCard')}
                  </button>
                }
              />
            )
          ) : (
            <div className="char-grid studio-cards-grid">
              {listCards.map((c) => (
                <div
                  key={`${c.id}-${c.characterVersion ?? ''}`}
                  className="char-tile studio-char-tile"
                  title={`${c.name} - ${t('common.edit') || '编辑'}`}
                  onClick={() => setEditingCharacter(c)}
                >
                  <span className="fallback-cover" aria-hidden="true">
                    {c.name?.charAt(0)}
                  </span>
                  {c.avatarUrl && (
                    <img
                      className="char-cover"
                      src={c.avatarThumbUrl || c.avatar_thumb_url || getAvatarThumbUrl(c.avatarUrl)}
                      alt={c.name}
                      loading="lazy"
                      decoding="async"
                      onError={(e) => {
                        if (e.currentTarget.src !== c.avatarUrl) {
                          e.currentTarget.src = c.avatarUrl;
                        } else {
                          e.currentTarget.style.display = 'none';
                        }
                      }}
                    />
                  )}
                  <span className="tile-shade" />
                  {!c.published && <span className="tile-chip draft">{t('studio.draftsBadge')}</span>}
                  {(c.tags ?? []).length > 0 && c.published && (
                    <span className="tile-chip">{c.tags[0]}</span>
                  )}
                  <span className="tile-body">
                    <h3>{c.name}</h3>
                    <p className="mono">
                      {c.characterVersion ? `v${c.characterVersion}` : ''}
                    </p>
                  </span>
                  <div className="studio-tile-actions">
                    {c.published ? (
                      <button
                        type="button"
                        className="studio-tile-unpub-btn"
                        disabled={pubBusy === c.id}
                        onClick={(e) => {
                          e.stopPropagation();
                          unpublishCard(c.id, c.name);
                        }}
                        title="从社区下架并移入草稿箱"
                      >
                        <svg
                          width="12"
                          height="12"
                          viewBox="0 0 24 24"
                          fill="none"
                          stroke="currentColor"
                          strokeWidth="2.2"
                          strokeLinecap="round"
                          strokeLinejoin="round"
                          aria-hidden="true"
                        >
                          <path d="M21 8v13H3V8" />
                          <path d="M1 3h22v5H1z" />
                          <path d="M10 12h4" />
                        </svg>
                        <span>{pubBusy === c.id ? (t('studio.unpublishing') || '下架中…') : (t('studio.unpublishBtn') || '下架')}</span>
                      </button>
                    ) : (
                      <>
                        <button
                          type="button"
                          className="studio-tile-pub-btn"
                          disabled={pubBusy === c.id}
                          onClick={(e) => {
                            e.stopPropagation();
                            publishDraft(c.id, c.name);
                          }}
                          title="发布到社区广场"
                        >
                          {pubBusy === c.id ? t('studio.publishing') : t('studio.publishBtn')}
                        </button>
                        <button
                          type="button"
                          className="studio-tile-del-btn"
                          disabled={pubBusy === c.id}
                          onClick={(e) => {
                            e.stopPropagation();
                            deleteCard(c.id, c.name, true);
                          }}
                          title="彻底删除该草稿"
                        >
                          🗑️
                        </button>
                      </>
                    )}
                  </div>
                </div>
              ))}
            </div>
          )}
        </>
      )}

      {/* 动态 */}
      {showPosts && (
        <>
          <h3 className="mono studio-sec">
            {t('studio.postsSection', { count: posts?.length ?? '' })}
          </h3>
          {posts === null && <div className="loading mono">{t('common.loading')}</div>}
          {posts !== null && posts.length === 0 && (
            <WorksEmpty
              text={t('studio.noPosts')}
              hint={t('studio.noPostsHint')}
              action={
                <button type="button" className="auth-btn" onClick={() => setShowPost(true)}>
                  {t('studio.createPost')}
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
          <h3 className="mono studio-sec">
            {t('studio.ordersSection', { count: orders?.length ?? '' })}
          </h3>
          {orders === null && <div className="loading mono">{t('common.loading')}</div>}
          {orders !== null && orders.length === 0 && (
            <WorksEmpty
              text={t('studio.noOrders')}
              hint={t('studio.noOrdersHint')}
              action={
                <button type="button" className="auth-btn" onClick={() => openComposer()}>
                  {t('studio.createOrder')}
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
                      {{
                        pending: t('orders.statusPending'),
                        processing: t('orders.statusProcessing'),
                        delivered: t('orders.statusDelivered'),
                        completed: t('orders.statusCompleted'),
                        cancelled: t('orders.statusCancelled'),
                      }[o.status] ?? o.status}
                    </span>
                    <span className="acct-order-time mono">{timeOf(o.createdAt)}</span>
                  </header>
                  <h3 className="acct-order-title">{o.title}</h3>
                  <footer className="acct-order-meta mono">
                    <span>{t('studio.budgetLabel', { budget: o.budget })}</span>
                    <span>{t('studio.takenBy', { name: o.creator?.name ?? '—' })}</span>
                  </footer>
                </article>
              ))}
            </div>
          )}
          <p className="studio-draft-hint mono">
            {t('studio.manageOrdersHint')}{' '}
            <Link to="/account?tab=orders">{t('nav.account')} · {t('orders.tabMine')}</Link>
          </p>
        </>
      )}

      <PostComposer
        open={showPost}
        onClose={() => setShowPost(false)}
        onCreated={load}
      />

      {editingCharacter && (
        <CharacterEditorModal
          isOpen={!!editingCharacter}
          character={editingCharacter}
          currentUser={user}
          onClose={() => setEditingCharacter(null)}
          onSaved={() => {
            load();
            setEditingCharacter(null);
          }}
          onDeleted={() => {
            load();
            setEditingCharacter(null);
          }}
        />
      )}
    </div>
  );
}
