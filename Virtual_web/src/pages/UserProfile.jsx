import { useEffect, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth } from '../state/auth';

function timeOf(iso) {
  if (!iso) return '';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '';
  const now = new Date();
  const diff = (now - d) / 1000;
  if (diff < 60) return '刚刚';
  if (diff < 3600) return `${Math.floor(diff / 60)} 分钟前`;
  if (diff < 86400) return `${Math.floor(diff / 3600)} 小时前`;
  if (diff < 86400 * 30) return `${Math.floor(diff / 86400)} 天前`;
  return d.toISOString().slice(0, 10);
}

function summaryOf(post) {
  const text = (post.content || '').trim();
  return text.length > 120 ? `${text.slice(0, 120)}…` : text;
}

export default function UserProfile() {
  const { id } = useParams();
  const { user } = useAuth();
  const [data, setData] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState(null);

  useEffect(() => {
    let alive = true;
    setLoading(true);
    setError(null);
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

  const isMe = user && (user.id === id || user.id === data?.id);

  return (
    <div className="auth-page">
      {loading && <div className="loading mono">加载中…</div>}
      {error && <div className="error-tip mono">LOAD FAILED · {error}</div>}
      {!loading && !error && data && (
        <div className="auth-card auth-card-wide user-page">
          <header className="user-head">
            <span className="bubble-avatar xl">
              <span>
                {(data.nickname || data.name || '?').charAt(0).toUpperCase()}
              </span>
            </span>
            <div className="user-meta">
              <h1>{data.nickname || data.name}</h1>
              {data.bio && <p className="user-bio">{data.bio}</p>}
              <div className="user-stats mono">
                <span>动态 {data.postCount ?? 0}</span>
                <span>粉丝 {data.followerCount ?? 0}</span>
                <span>关注 {data.followingCount ?? 0}</span>
              </div>
            </div>
            {isMe && (
              <Link to="/account" className="upload-btn user-edit-btn">
                编辑资料
              </Link>
            )}
          </header>

          <section className="user-posts">
            <h3 className="mono section-tag">// POSTS</h3>
            {(data.posts || []).length === 0 ? (
              <div className="char-empty mono">还没有发布动态</div>
            ) : (
              <ul className="post-list">
                {(data.posts || []).map((p) => (
                  <li key={p.id} className="post-item">
                    <div className="post-top">
                      {p.community && (
                        <span className="post-chip mono">{p.community}</span>
                      )}
                      {p.type && (
                        <span className="post-chip mono dim">{p.type}</span>
                      )}
                      <span className="post-time mono">{timeOf(p.createdAt)}</span>
                    </div>
                    {p.title && <h4 className="post-title">{p.title}</h4>}
                    {p.content && <p className="post-content">{summaryOf(p)}</p>}
                    {(p.tags ?? []).length > 0 && (
                      <div className="post-tags mono">
                        {p.tags.map((t) => (
                          <span key={t}>{t}</span>
                        ))}
                      </div>
                    )}
                    <div className="post-foot mono">
                      <span>♥ {p.likes ?? 0}</span>
                      <span>💬 {p.comments ?? 0}</span>
                    </div>
                  </li>
                ))}
              </ul>
            )}
          </section>
        </div>
      )}
    </div>
  );
}
