import { Link } from 'react-router-dom';
import { useI18n } from '../i18n';

function formatRelativeTime(iso, t) {
  if (!iso) return '';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '';
  const now = new Date();
  const diff = (now - d) / 1000;
  if (diff < 60) return t('common.timeJustNow');
  if (diff < 3600) return t('common.timeMinutesAgo', { n: Math.floor(diff / 60) });
  if (diff < 86400) return t('common.timeHoursAgo', { n: Math.floor(diff / 3600) });
  if (diff < 86400 * 30) return t('common.timeDaysAgo', { n: Math.floor(diff / 86400) });
  return d.toISOString().slice(0, 10);
}

function summaryOf(post) {
  const text = (post.content || '').trim();
  return text.length > 120 ? `${text.slice(0, 120)}…` : text;
}

/** 动态流列表（/api/posts 与 /api/users/[id].posts 字段一致，两处共用） */
export default function PostList({ posts, emptyText }) {
  const { t } = useI18n();
  if (!posts || posts.length === 0) {
    return <div className="char-empty mono">{emptyText || t('profile.noPosts')}</div>;
  }
  return (
    <ul className="post-list">
      {posts.map((p) => (
        <li key={p.id} className="post-item">
          <div className="post-top">
            {p.community && <span className="post-chip mono">{p.community}</span>}
            {p.type && <span className="post-chip mono dim">{p.type}</span>}
            <span className="post-time mono">{formatRelativeTime(p.createdAt, t)}</span>
          </div>
          {p.title && <h4 className="post-title">{p.title}</h4>}
          {p.content && <p className="post-content">{summaryOf(p)}</p>}
          {(p.tags ?? []).length > 0 && (
            <div className="post-tags mono">
              {p.tags.map((tag) => (
                <span key={tag}>{tag}</span>
              ))}
            </div>
          )}
          <div className="post-foot mono">
            <span>♥ {p.likes ?? 0}</span>
            <span>💬 {p.comments ?? 0}</span>
            {p.author?.id && (
              <Link className="post-author" to={`/u/${p.author.id}`}>
                @{p.author.name || t('profile.anonymous')}
              </Link>
            )}
          </div>
        </li>
      ))}
    </ul>
  );
}
