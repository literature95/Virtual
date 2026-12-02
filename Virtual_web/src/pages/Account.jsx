import { useEffect, useState } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth } from '../state/auth';
import { useAuthDialog } from '../components/AuthDialog';
import { useConfirm } from '../components/ConfirmDialog';
import { useI18n } from '../i18n';
import { normalizeCharacter, getAvatarThumbUrl } from '../lib/character';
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
  const { t } = useI18n();
  return (
    <section className="acct-panel">
      <h2>{t('account.myHome')}</h2>
      <CreatorProfile id={me.id} embedded />
    </section>
  );
}

/** 我的角色卡面板：GET /api/characters?mine=1，按发布状态分「已发布 / 未发布」 */
function CardsPanel() {
  const { t } = useI18n();
  const confirm = useConfirm();
  const [list, setList] = useState(null);
  const [error, setError] = useState(null);
  const [pubBusy, setPubBusy] = useState(null); // 正在切换发布状态的卡 id

  const load = () => {
    api
      .charactersMine()
      .then((d) => {
        const arr = Array.isArray(d) ? d : [];
        setList(arr.map(normalizeCharacter));
      })
      .catch((e) => setError(e.message));
  };

  useEffect(() => {
    load();
  }, []);

  const publishDraft = async (id, name) => {
    if (pubBusy) return;
    const ok = await confirm({
      title: '发布到社区',
      message: `确定要发布「${name || '该角色卡'}」到社区广场吗？\n发布后所有人均可在角色卡列表中发现并与该角色进行对话。`,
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

  const unpublishCard = async (id, name) => {
    if (pubBusy) return;
    const ok = await confirm({
      title: '下架角色卡',
      message: `确定要下架「${name || '该角色卡'}」吗？\n下架后将转为私有草稿移入草稿箱，不会在社区广场展示。`,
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

  const deleteCard = async (id, name, isDraft = false) => {
    if (pubBusy) return;
    const ok = await confirm({
      title: isDraft ? '删除草稿' : '删除角色卡',
      message: isDraft
        ? `确定要彻底删除草稿「${name || '该角色卡'}」吗？\n删除后不可恢复。`
        : `确定要彻底删除角色卡「${name || '该角色卡'}」吗？\n删除后该卡所有版本及社区展示均将被永久清除。`,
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

  const published = (list ?? []).filter((c) => c.published);
  const drafts = (list ?? []).filter((c) => !c.published);

  return (
    <section className="acct-panel">
      <h2>{t('account.myCards')}</h2>
      <p className="acct-panel-sub">
        {t('account.cardsSub')}
      </p>
      {error && <div className="error-tip mono">LOAD FAILED · {error}</div>}
      {!error && list === null && <div className="loading mono">{t('common.loading')}</div>}
      {!error && list && (
        <>
          <h3 className="mono section-tag acct-subtag">
            {t('account.publishedTag', { count: published.length })}
          </h3>
          {published.length === 0 && (
            <div className="char-empty mono">{t('account.noPublishedCards')}</div>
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
                  {(c.tags ?? []).length > 0 && (
                    <span className="tile-chip">{c.tags[0]}</span>
                  )}
                  <span className="tile-body">
                    <h3>{c.name}</h3>
                    <p className="mono">{c.characterVersion ? `v${c.characterVersion}` : ''}</p>
                  </span>
                  <div className="studio-tile-actions">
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
                      <span>{pubBusy === c.id ? '下架中…' : '下架'}</span>
                    </button>
                  </div>
                </div>
              ))}
            </div>
          )}

          <h3 className="mono section-tag acct-subtag">
            {t('account.draftsTag', { count: drafts.length })}
          </h3>
          {drafts.length === 0 && (
            <div className="char-empty mono">
              {t('account.noDrafts')}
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
                      {t('account.draftVersionMeta', { version: c.characterVersion ?? '1.0' })}
                    </span>
                  </span>
                  <div className="draft-actions">
                    <button
                      type="button"
                      className="draft-publish-btn"
                      onClick={() => publishDraft(c.id, c.name)}
                      disabled={pubBusy === c.id}
                      title="发布到社区广场"
                    >
                      {pubBusy === c.id ? t('studio.publishing') : t('studio.publishBtn')}
                    </button>
                    <button
                      type="button"
                      className="draft-del-btn"
                      onClick={() => deleteCard(c.id, c.name, true)}
                      disabled={pubBusy === c.id}
                      title="彻底删除该草稿"
                    >
                      🗑️
                    </button>
                  </div>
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
  const { t } = useI18n();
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
      <h2>{t('account.myFollows')}</h2>
      <p className="acct-panel-sub">{t('account.followsSub')}</p>
      {error && <div className="error-tip mono">LOAD FAILED · {error}</div>}
      {!error && list === null && <div className="loading mono">{t('common.loading')}</div>}
      {!error && list && list.length === 0 && (
        <div className="char-empty mono">{t('account.noFollows')}</div>
      )}
      {!error && list && list.length > 0 && (
        <ul className="follow-list">
          {list.map((u) => (
            <li key={u.id}>
              <Link className="follow-row" to={`/u/${u.id}`}>
                <span className="bubble-avatar sm">
                  <span>{(u.name || '?').charAt(0).toUpperCase()}</span>
                </span>
                <span className="follow-name">{u.name || t('profile.anonymous')}</span>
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
  const { t } = useI18n();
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
      <h2>{t('account.myLikes')}</h2>
      <p className="acct-panel-sub">{t('account.likesSub')}</p>
      {error && <div className="error-tip mono">LOAD FAILED · {error}</div>}
      {!error && list === null && <div className="loading mono">{t('common.loading')}</div>}
      {!error && list && <PostList posts={list} emptyText={t('account.noLikes')} />}
    </section>
  );
}

/** 开发中占位面板 */
function PlaceholderPanel({ title, desc }) {
  const { t } = useI18n();
  return (
    <section className="acct-panel">
      <h2>{title}</h2>
      <p className="acct-panel-sub">{desc}</p>
      <div className="char-empty mono">{t('account.comingSoon')}</div>
    </section>
  );
}

/** 账号设置面板：昵称 / 简介 / 密码 */
function SettingsPanel({ me }) {
  const { t } = useI18n();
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
      setPMsg({ type: 'ok', text: t('account.profileUpdated') });
    } catch (err) {
      setPMsg({ type: 'err', text: err.message });
    }
  };

  const changePassword = async (e) => {
    e.preventDefault();
    if (wMsg?.busy) return;
    if (newPass !== pass2) {
      setWMsg({ type: 'err', text: t('auth.passMismatch') });
      return;
    }
    setWMsg({ busy: true });
    try {
      await api.changePassword(oldPass, newPass);
      setWMsg({ type: 'ok', text: t('account.passwordChanged') });
      setOldPass('');
      setNewPass('');
      setPass2('');
    } catch (err) {
      setWMsg({ type: 'err', text: err.message });
    }
  };

  return (
    <section className="acct-panel">
      <h2>{t('account.tabSettings')}</h2>
      <p className="acct-panel-sub mono">{me.email}</p>

      <form className="auth-form" onSubmit={saveProfile}>
        <label className="auth-field">
          <span className="auth-label">{t('account.nickname')}</span>
          <input
            type="text"
            value={nickname}
            onChange={(e) => setNickname(e.target.value)}
            placeholder={t('auth.nicknamePlaceholder')}
            maxLength={24}
          />
        </label>
        <label className="auth-field">
          <span className="auth-label">{t('account.bio')}</span>
          <textarea
            className="auth-textarea"
            value={bio}
            onChange={(e) => setBio(e.target.value)}
            placeholder={t('account.bioPlaceholder')}
            maxLength={200}
            rows={2}
          />
        </label>
        {pMsg && pMsg.text && (
          <div className={`auth-msg ${pMsg.type}`}>{pMsg.text}</div>
        )}
        <button type="submit" className="auth-btn" disabled={!!pMsg?.busy}>
          {pMsg?.busy ? t('account.saving') : t('account.saveProfile')}
        </button>
      </form>

      <div className="acct-divider" />

      <form className="auth-form" onSubmit={changePassword}>
        <h3 className="mono acct-subtag">// PASSWORD</h3>
        <label className="auth-field">
          <span className="auth-label">{t('account.currentPassword')}</span>
          <input
            type="password"
            value={oldPass}
            onChange={(e) => setOldPass(e.target.value)}
            autoComplete="current-password"
            required
          />
        </label>
        <label className="auth-field">
          <span className="auth-label">{t('account.newPassword')}</span>
          <input
            type="password"
            value={newPass}
            onChange={(e) => setNewPass(e.target.value)}
            placeholder={t('auth.passwordHint')}
            autoComplete="new-password"
            required
          />
        </label>
        <label className="auth-field">
          <span className="auth-label">{t('account.confirmNewPassword')}</span>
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
          {wMsg?.busy ? t('auth.submitting') : t('account.changePassword')}
        </button>
      </form>
    </section>
  );
}

/** 我的钱包面板：虚拟币余额 + 充值档位（支付通道接入中） */
function WalletPanel() {
  const { user, refresh } = useAuth();
  const { t } = useI18n();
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
      setMsg({ type: 'ok', text: t('account.rechargeSuccess', { amount }) });
    } catch (err) {
      setMsg({ type: 'err', text: err.message || t('account.rechargeFailed') });
    } finally {
      setBusyPack(null);
    }
  };

  return (
    <section className="acct-panel">
      <h2>{t('account.walletTitle')}</h2>
      <p className="acct-panel-sub">
        {t('account.walletSub')}
      </p>

      <div className="wallet-cards">
        <div className="wallet-card">
          <span className="wallet-label">{t('account.availableCoin')}</span>
          <span className="wallet-num mono">{user.coinBalance ?? 0}</span>
        </div>
        <div className="wallet-card frozen">
          <span className="wallet-label">{t('account.frozenCoin')}</span>
          <span className="wallet-num mono">{user.coinFrozen ?? 0}</span>
        </div>
      </div>

      <h3 className="mono acct-subtag">// RECHARGE</h3>
      <p className="acct-panel-sub">{t('account.rechargeSub')}</p>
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
            <span>{t('account.coins')}</span>
            <span className="wallet-pack-cta">
              {busyPack === n ? t('account.processing') : t('account.recharge')}
            </span>
          </button>
        ))}
      </div>
      {msg && <div className={`auth-msg ${msg.type}`}>{msg.text}</div>}
      <p className="wallet-note mono">
        {t('account.walletNote')}
      </p>
    </section>
  );
}

function timeAgo(iso, t) {
  const ms = Date.now() - new Date(iso).getTime();
  if (!Number.isFinite(ms) || ms < 0) return '';
  const min = Math.floor(ms / 60000);
  if (min < 1) return t ? t('common.timeJustNow') : '刚刚';
  if (min < 60) return t ? t('common.timeMinutesAgo', { n: min }) : `${min} 分钟前`;
  const h = Math.floor(min / 60);
  if (h < 24) return t ? t('common.timeHoursAgo', { n: h }) : `${h} 小时前`;
  const d = Math.floor(h / 24);
  if (d < 30) return t ? t('common.timeDaysAgo', { n: d }) : `${d} 天前`;
  return new Date(iso).toLocaleDateString();
}

/** 订单卡片主体（我的委托 / 我的接单共用） */
function OrderCard({ o, role, busy, onAction, children }) {
  const { t } = useI18n();
  const other = role === 'buyer' ? o.creator : o.buyer;
  const otherLabel = role === 'buyer' ? t('orders.creator') : t('orders.buyer');
  const statusMap = {
    pending: t('orders.statusPending'),
    processing: t('orders.statusProcessing'),
    delivered: t('orders.statusDelivered'),
    completed: t('orders.statusCompleted'),
    cancelled: t('orders.statusCancelled'),
  };

  return (
    <article className="acct-order">
      <header className="acct-order-top">
        <span className={`order-badge st-${o.status}`}>
          {statusMap[o.status] ?? o.status}
        </span>
        {o.isR18 && <span className="order-badge r18">R18</span>}
        <span className="acct-order-time mono">{timeAgo(o.createdAt, t)}</span>
      </header>
      <h3 className="acct-order-title">{o.title}</h3>
      {o.description && <p className="acct-order-desc">{o.description}</p>}
      <footer className="acct-order-meta mono">
        <span>{t('studio.budgetLabel', { budget: o.budget })}</span>
        {o.targetModel && <span>{t('orders.targetModelMeta', { model: o.targetModel })}</span>}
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
  const { t } = useI18n();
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
      <h2>{t('account.myOrders')}</h2>
      <p className="acct-panel-sub">
        {t('account.myOrdersSub')}
      </p>
      {msg && <div className={`auth-msg ${msg.type}`}>{msg.text}</div>}
      {error && <div className="error-tip mono">LOAD FAILED · {error}</div>}
      {!error && list === null && <div className="loading mono">{t('common.loading')}</div>}
      {!error && list && list.length === 0 && (
        <div className="char-empty mono">
          {t('account.noOrdersBuyer')}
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
                  onClick={() => act(o, { status: 'cancelled' }, t('account.orderCancelledToast'))}
                >
                  {t('orders.cancelAction')}
                </button>
              )}
              {o.status === 'processing' && (
                <span className="order-hint mono">{t('account.orderWaitingDelivery')}</span>
              )}
              {o.status === 'delivered' && (
                <>
                  <button
                    type="button"
                    className="order-mini-btn primary"
                    disabled={busyId === o.id}
                    onClick={() => act(o, { status: 'completed' }, t('account.orderApprovedToast'))}
                  >
                    {t('account.orderApprove')}
                  </button>
                  <button
                    type="button"
                    className="order-mini-btn ghost"
                    disabled={busyId === o.id}
                    onClick={() => act(o, { action: 'revise' }, t('account.orderRevisedToast'))}
                  >
                    {t('account.orderRevise')}
                  </button>
                </>
              )}
              {o.status === 'completed' && (
                <span className="order-hint mono">{t('account.orderCompletedNote')}</span>
              )}
              {o.status === 'cancelled' && (
                <span className="order-hint mono">{t('account.orderCancelledNote')}</span>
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
  const { t } = useI18n();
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
      <h2>{t('account.myJobs')}</h2>
      <p className="acct-panel-sub">
        {t('account.myJobsSub')}
      </p>
      {msg && <div className={`auth-msg ${msg.type}`}>{msg.text}</div>}
      {error && <div className="error-tip mono">LOAD FAILED · {error}</div>}

      <div className="seg order-grade-seg" role="tablist" aria-label={t('account.myJobs')}>
        <button
          type="button"
          role="tab"
          aria-selected={scope === 'open'}
          className={scope === 'open' ? 'active' : ''}
          onClick={() => setScope('open')}
        >
          {t('account.jobOpenTab', { count: openList ? openList.length : '' })}
        </button>
        <button
          type="button"
          role="tab"
          aria-selected={scope === 'active'}
          className={scope === 'active' ? 'active' : ''}
          onClick={() => setScope('active')}
        >
          {t('account.jobActiveTab', { count: active.length || '' })}
        </button>
        <button
          type="button"
          role="tab"
          aria-selected={scope === 'done'}
          className={scope === 'done' ? 'active' : ''}
          onClick={() => setScope('done')}
        >
          {t('account.jobDoneTab', { count: done.length || '' })}
        </button>
      </div>

      {scope === 'open' && (
        <>
          {openList === null && !error && <div className="loading mono">{t('common.loading')}</div>}
          {openList && openList.length === 0 && (
            <div className="char-empty mono">{t('account.noOpenJobs')}</div>
          )}
          {openList && openList.length > 0 && (
            <div className="acct-orders">
              {openList.map((o) => (
                <OrderCard key={o.id} o={o} role="creator" busy={busyId === o.id}>
                  <button
                    type="button"
                    className="order-mini-btn primary"
                    disabled={busyId === o.id}
                    onClick={() => act(o, { status: 'processing' }, t('account.jobAcceptedToast'))}
                  >
                    {t('account.acceptJob')}
                  </button>
                </OrderCard>
              ))}
            </div>
          )}
        </>
      )}

      {scope === 'active' && (
        <>
          {mineList === null && !error && <div className="loading mono">{t('common.loading')}</div>}
          {mineList !== null && active.length === 0 && (
            <div className="char-empty mono">{t('account.noActiveJobs')}</div>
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
                      onClick={() => act(o, { status: 'delivered' }, t('account.jobDeliveredToast'))}
                    >
                      {t('account.submitDelivery')}
                    </button>
                  )}
                  {o.status === 'delivered' && (
                    <span className="order-hint mono">{t('account.jobDeliveredHint')}</span>
                  )}
                </OrderCard>
              ))}
            </div>
          )}
        </>
      )}

      {scope === 'done' && (
        <>
          {mineList === null && !error && <div className="loading mono">{t('common.loading')}</div>}
          {mineList !== null && done.length === 0 && (
            <div className="char-empty mono">{t('account.noDoneJobs')}</div>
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
  { key: 'home', labelKey: 'account.menuHome', icon: 'home' },
  { key: 'wallet', labelKey: 'account.menuWallet', icon: 'wallet' },
  { key: 'orders', labelKey: 'account.menuOrders', icon: 'order' },
  { key: 'jobs', labelKey: 'account.menuJobs', icon: 'briefcase' },
  { key: 'cards', labelKey: 'account.menuCards', icon: 'card' },
  { key: 'follows', labelKey: 'account.menuFollows', icon: 'follow' },
  { key: 'favorites', labelKey: 'account.menuFavorites', icon: 'star' },
  { key: 'likes', labelKey: 'account.menuLikes', icon: 'heart' },
  { key: 'verify', labelKey: 'account.menuVerify', icon: 'shield' },
  { key: 'apikeys', labelKey: 'account.menuApikeys', icon: 'key' },
  { key: 'settings', labelKey: 'account.menuSettings', icon: 'gear' },
];

/** 个人中心：左侧信息卡 + 常驻余额 + 菜单，右侧内容区；?tab= 直达（顶栏「账号设置」用） */
export default function Account() {
  const { t } = useI18n();
  const { user, ready, logout } = useAuth();
  const { openAuth } = useAuthDialog();
  const nav = useNavigate();
  const [params, setParams] = useSearchParams();
  const tab = MENU.some((m) => m.key === params.get('tab'))
    ? params.get('tab')
    : 'home';
  const setTab = (tabKey) =>
    setParams(tabKey === 'home' ? {} : { tab: tabKey }, { replace: true });

  if (!ready) {
    return (
      <div className="auth-page">
        <div className="loading mono">{t('common.loading')}</div>
      </div>
    );
  }
  if (!user) {
    return (
      <div className="auth-page">
        <div className="auth-card acct-guest-card">
          <h2 className="auth-title">{t('account.guestTitle')}</h2>
          <p className="auth-sub">{t('account.guestSub')}</p>
          <button
            type="button"
            className="auth-btn"
            onClick={() => openAuth('login')}
          >
            {t('account.guestLoginBtn')}
          </button>
        </div>
      </div>
    );
  }

  const name = user.nickname || (user.email || '').split('@')[0] || t('account.myHome');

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
        <Link to="/account?tab=wallet" className="acct-balance" title={t('account.enterWallet')}>
          <span className="acct-balance-label">{t('account.currentBalance')}</span>
          <span className="acct-balance-num mono">{user.coinBalance ?? 0}</span>
          <span className="acct-balance-unit">{t('account.coins')}</span>
          {(user.coinFrozen ?? 0) > 0 ? (
            <span className="acct-balance-frozen mono">{t('account.frozenCoins', { n: user.coinFrozen })}</span>
          ) : (
            <span className="acct-balance-frozen mono">{t('account.noFrozen')}</span>
          )}
        </Link>
        {user.bio && <p className="acct-bio">{user.bio}</p>}

        <nav className="acct-menu" aria-label={t('account.title')}>
          {MENU.map((m) => (
            <button
              key={m.key}
              type="button"
              className={tab === m.key ? 'active' : ''}
              onClick={() => setTab(m.key)}
            >
              <MenuIcon name={m.icon} />
              <span>{t(m.labelKey)}</span>
            </button>
          ))}
        </nav>

        <div className="acct-spacer" />
        <button type="button" className="acct-logout" onClick={doLogout}>
          {t('account.logout')}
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
            title={t('account.menuFavorites')}
            desc={t('account.favSub')}
          />
        )}
        {tab === 'likes' && <LikesPanel />}
        {tab === 'verify' && (
          <PlaceholderPanel
            title={t('account.menuVerify')}
            desc={t('account.verifySub')}
          />
        )}
        {tab === 'apikeys' && (
          <PlaceholderPanel
            title={t('account.menuApikeys')}
            desc={t('account.apiKeysSub')}
          />
        )}
        {tab === 'settings' && <SettingsPanel me={user} />}
      </main>
    </div>
  );
}
