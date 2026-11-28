import { useEffect, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth } from '../state/auth';
import { useAuthDialog } from '../components/AuthDialog';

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

/** 创作者主页（/u/:id）：抖音式大横幅 + 头像 + 数据行 + 作品网格 */
export default function UserProfile() {
  const { id } = useParams();
  const { user } = useAuth();
  const { openAuth } = useAuthDialog();
  const [data, setData] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState(null);
  const [following, setFollowing] = useState(false);
  const [followBusy, setFollowBusy] = useState(false);
  const [avatarOk, setAvatarOk] = useState(true);

  useEffect(() => {
    let alive = true;
    setLoading(true);
    setError(null);
    setAvatarOk(true);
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
      window.alert(e.message || '操作失败');
    } finally {
      setFollowBusy(false);
    }
  };

  const isMe = user && (user.id === id || user.id === data?.id);
  const name = data?.nickname || data?.name || '?';
  const posts = data?.posts ?? [];

  return (
    <div className="profile-page">
      {loading && <div className="loading mono">加载中…</div>}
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
                    关注 <b>{data.followingCount ?? 0}</b>
                  </span>
                  <span>
                    粉丝 <b>{data.followerCount ?? 0}</b>
                  </span>
                  <span>
                    作品 <b>{data.postCount ?? 0}</b>
                  </span>
                </div>
                <div className="profile-meta mono">
                  虚拟号：{(data.id || '').slice(0, 8)}
                </div>
                {data.bio && <p className="profile-bio">{data.bio}</p>}
              </div>

              <div className="profile-side">
                {isMe ? (
                  <Link to="/account" className="profile-follow following">
                    编辑资料
                  </Link>
                ) : (
                  <button
                    type="button"
                    className={`profile-follow ${following ? 'following' : ''}`}
                    onClick={toggleFollow}
                    disabled={followBusy}
                  >
                    {following ? '已关注' : '+ 关注'}
                  </button>
                )}
              </div>
            </div>
          </header>

          <nav className="profile-tabs" aria-label="创作者内容分区">
            <button type="button" className="active">
              作品 {posts.length}
            </button>
          </nav>

          <section className="profile-works">
            {posts.length === 0 && (
              <div className="char-empty mono">还没有发布作品 · 去社区发第一条动态吧</div>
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
                    <p className="work-excerpt">{summaryOf(p) || '（无文字内容）'}</p>
                    <footer className="work-foot mono">
                      <span>♥ {p.likes ?? 0}</span>
                      <span>💬 {p.comments ?? 0}</span>
                    </footer>
                  </article>
                ))}
              </div>
            )}
          </section>
        </>
      )}
    </div>
  );
}
