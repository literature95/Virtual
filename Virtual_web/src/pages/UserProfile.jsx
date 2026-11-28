import { useEffect, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth } from '../state/auth';
import PostList from '../components/PostList';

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
            <PostList posts={data.posts} />
          </section>
        </div>
      )}
    </div>
  );
}
