import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth } from '../state/auth';
import { useAuthDialog } from '../components/AuthDialog';
import { useConfirm } from './ConfirmDialog';
import { useI18n } from '../i18n';
import { normalizeCharacter, getAvatarThumbUrl } from '../lib/character';

const summaryOf = (p) => {
  const text = (p.content || '').replace(/\s+/g, ' ').trim();
  return text.length > 72 ? `${text.slice(0, 72)}…` : text;
};

const timeOf = (t) => {
  if (!t) return '';
  const d = new Date(t);
  if (Number.isNaN(d.getTime())) return '';
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
};

/**
 * 创作者主页（/u/:id 与 个人中心「我的主页」共用同一视图）
 * 排版学抖音：横幅 + 头像左（不跨卡片边缘）+ 信息列（昵称 → 动态/粉丝/关注 →
 * 虚拟号 → 简介）+ 右上操作按钮；下方「动态」「角色卡」两个 tab。
 */
export default function CreatorProfile({ id, embedded = false }) {
  const { user } = useAuth();
  const { openAuth } = useAuthDialog();
  const confirm = useConfirm();
  const { t } = useI18n();
  const [data, setData] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState(null);
  const [following, setFollowing] = useState(false);
  const [followBusy, setFollowBusy] = useState(false);
  const [avatarOk, setAvatarOk] = useState(true);
  const [tab, setTab] = useState('posts');
  const [cards, setCards] = useState(null);

  useEffect(() => {
    let alive = true;
    setLoading(true);
    setError(null);
    setAvatarOk(true);
    setCards(null);
    setTab('posts');
    api
      .user(id)
      .then((d) => {
        if (alive) setData(d);
      })
      .catch((e) => {
        if (alive) setError(e.message);
      })
      .finally(() => {
        if (alive) setLoading(false);
      });
    // 作者已发布角色卡（公开接口，只出已发布）
    api
      .charactersByAuthor(id)
      .then((list) => {
        if (alive) {
          const arr = Array.isArray(list) ? list : [];
          setCards(arr.map(normalizeCharacter));
        }
      })
      .catch(() => {
        if (alive) setCards([]);
      });
    return () => {
      alive = false;
    };
  }, [id]);

  // 关注状态：登录后拉自己的关注列表比对（未登录不查）
  useEffect(() => {
    if (!user) {
      setFollowing(false);
      return undefined;
    }
    let alive = true;
    api
      .follows()
      .then((list) => {
        if (alive) {
          setFollowing((Array.isArray(list) ? list : []).some((f) => f.id === id));
        }
      })
      .catch(() => {});
    return () => {
      alive = false;
    };
  }, [user, id]);

  const toggleFollow = async () => {
    if (!user) {
      openAuth('login');
      return;
    }
    if (followBusy) return;
    setFollowBusy(true);
    const wasFollowing = following;
    try {
      if (wasFollowing) {
        await api.unfollowUser(id);
      } else {
        await api.followUser(id);
      }
      setFollowing(!wasFollowing);
      setData((d) =>
        d
          ? {
              ...d,
              followerCount: Math.max(0, (d.followerCount ?? 0) + (wasFollowing ? -1 : 1)),
            }
          : d,
      );
    } catch (e) {
      confirm.alert({
        title: '操作失败',
        message: e.message || '操作失败',
      });
    } finally {
      setFollowBusy(false);
    }
  };

  const isMe = user && (user.id === id || user.id === data?.id);
  const name = data?.nickname || data?.name || t('profile.anonymous');
  const posts = data?.posts ?? [];

  return (
    <div className={`profile-page${embedded ? ' embedded' : ''}`}>
      {loading && <div className="loading mono">{t('common.loading')}</div>}
      {error && <div className="error-tip mono">LOAD FAILED · {error}</div>}
      {!loading && !error && data && (
        <>
          <header className="profile-hero">
            <div className="profile-banner" aria-hidden="true" />
            <div className="profile-hero-in">
              <span className="profile-avatar">
                {data.avatarUrl && avatarOk ? (
                  <img
                    src={data.avatarUrl}
                    alt={name}
                    onError={() => setAvatarOk(false)}
                  />
                ) : (
                  <span>{name.charAt(0).toUpperCase()}</span>
                )}
              </span>

              <div className="profile-info">
                <h1 className="profile-name">{name}</h1>
                <div className="profile-stats mono">
                  <span>
                    {t('profile.postsCount', { n: data.postCount ?? 0 })}
                  </span>
                  <span>
                    {t('profile.followersCount', { n: data.followerCount ?? 0 })}
                  </span>
                  <span>
                    {t('profile.followingCount', { n: data.followingCount ?? 0 })}
                  </span>
                </div>
                <div className="profile-meta mono">
                  {t('profile.virtualNo', { id: (data.id || '').slice(0, 8) })}
                </div>
                {isMe && data.coinBalance != null && (
                  <div className="profile-meta mono profile-coin">
                    {t('profile.coinsMeta', {
                      bal: data.coinBalance,
                      frozen: (data.coinFrozen ?? 0) > 0 ? t('profile.frozenCoins', { frozen: data.coinFrozen }) : '',
                    })}
                  </div>
                )}
                {data.bio && <p className="profile-bio">{data.bio}</p>}
              </div>

              <div className="profile-side">
                {isMe ? (
                  <Link to="/account" className="profile-follow following">
                    {t('profile.editProfile')}
                  </Link>
                ) : (
                  <button
                    type="button"
                    className={`profile-follow ${following ? 'following' : ''}`}
                    onClick={toggleFollow}
                    disabled={followBusy}
                  >
                    {following ? t('profile.following') : t('profile.follow')}
                  </button>
                )}
              </div>
            </div>
          </header>

          <nav className="profile-tabs" aria-label="创作者内容分区">
            <button
              type="button"
              className={tab === 'posts' ? 'active' : ''}
              onClick={() => setTab('posts')}
            >
              {t('profile.tabPosts', { n: posts.length })}
            </button>
            <button
              type="button"
              className={tab === 'cards' ? 'active' : ''}
              onClick={() => setTab('cards')}
            >
              {t('profile.tabCards', { n: cards ? cards.length : '' })}
            </button>
          </nav>

          <section className="profile-works">
            {tab === 'posts' && (
              <>
                {posts.length === 0 && (
                  <div className="char-empty mono">{t('profile.noPosts')}</div>
                )}
                {posts.length > 0 && (
                  <div className="works-grid">
                    {posts.map((p) => (
                      <article key={p.id} className="work-tile">
                        <div className="work-top mono">
                          {p.type && <span className="work-type">{p.type}</span>}
                          <span className="work-time">{timeOf(p.createdAt)}</span>
                        </div>
                        {p.title && <h3 className="work-title">{p.title}</h3>}
                        <p className="work-excerpt">{summaryOf(p) || t('profile.noTextContent')}</p>
                        <footer className="work-foot mono">
                          <span>♥ {p.likes ?? 0}</span>
                          <span>💬 {p.comments ?? 0}</span>
                        </footer>
                      </article>
                    ))}
                  </div>
                )}
              </>
            )}

            {tab === 'cards' && (
              <>
                {cards === null && <div className="loading mono">{t('common.loading')}</div>}
                {cards !== null && cards.length === 0 && (
                  <div className="char-empty mono">{t('profile.noCards')}</div>
                )}
                {cards !== null && cards.length > 0 && (
                  <div className="char-grid profile-cards">
                    {cards.map((c) => (
                      <div
                        key={`${c.id}-${c.characterVersion ?? ''}`}
                        className="char-tile"
                        title={c.name}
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
                        {(c.tags ?? []).length > 0 && (
                          <span className="tile-chip">{c.tags[0]}</span>
                        )}
                        <span className="tile-body">
                          <h3>{c.name}</h3>
                          <p className="mono">
                            {c.characterVersion ? `v${c.characterVersion}` : ''}
                          </p>
                        </span>
                      </div>
                    ))}
                  </div>
                )}
              </>
            )}
          </section>
        </>
      )}
    </div>
  );
}
