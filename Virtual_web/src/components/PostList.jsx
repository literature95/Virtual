import { Link } from 'react-router-dom';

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

/** 动态流列表（/api/posts 与 /api/users/[id].posts 字段一致，两处共用） */
export default function PostList({ posts, emptyText = '还没有发布动态' }) {
  if (!posts || posts.length === 0) {
    return <div className="char-empty mono">{emptyText}</div>;
  }
  return (
    <ul className="post-list">
      {posts.map((p) => (
        <li key={p.id} className="post-item">
          <div className="post-top">
            {p.community && <span className="post-chip mono">{p.community}</span>}
            {p.type && <span className="post-chip mono dim">{p.type}</span>}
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
            {p.author?.id && (
              <Link className="post-author" to={`/u/${p.author.id}`}>
                @{p.author.name || '匿名'}
              </Link>
            )}
          </div>
        </li>
      ))}
    </ul>
  );
}
