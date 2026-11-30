import { useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth } from '../state/auth';
import { useAuthDialog } from '../components/AuthDialog';
import { useOrderComposer } from '../components/OrderComposer';
import { useI18n } from '../i18n';

// ── 委托广场：全部待接单（pending）订单的暗黑卡片流 ──

const FETCH_LIMIT = 100;

function formatTimeAgo(iso, t, locale) {
  const ms = Date.now() - new Date(iso).getTime();
  if (!Number.isFinite(ms) || ms < 0) return '';
  const min = Math.floor(ms / 60000);
  if (min < 1) return t('common.timeJustNow');
  if (min < 60) return t('common.timeMinutesAgo', { n: min });
  const h = Math.floor(min / 60);
  if (h < 24) return t('common.timeHoursAgo', { n: h });
  const d = Math.floor(h / 24);
  if (d < 30) return t('common.timeDaysAgo', { n: d });
  return new Date(iso).toLocaleDateString(locale === 'ja' ? 'ja-JP' : locale === 'en' ? 'en-US' : 'zh-CN');
}

function matchesQuery(o, q) {
  if (!q) return true;
  const hay = [
    o.title,
    o.description,
    o.targetModel,
    o.buyer?.name,
  ]
    .filter(Boolean)
    .join(' ')
    .toLowerCase();
  return hay.includes(q);
}

export default function Orders() {
  const { user } = useAuth();
  const { openAuth } = useAuthDialog();
  const { openComposer } = useOrderComposer();
  const { t, locale } = useI18n();

  const [orders, setOrders] = useState([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState(null);
  const [selected, setSelected] = useState(null);
  const [acceptBusy, setAcceptBusy] = useState(false);
  const [acceptMsg, setAcceptMsg] = useState(null);

  const [input, setInput] = useState('');
  const [query, setQuery] = useState('');
  const [model, setModel] = useState(''); // '' = 全部
  const [grade, setGrade] = useState('all'); // 'all' | 'sfw' | 'r18'

  function load() {
    setLoading(true);
    api
      .orders({ status: 'pending', limit: FETCH_LIMIT })
      .then((d) => {
        setOrders(Array.isArray(d?.items) ? d.items : []);
        setLoading(false);
      })
      .catch((e) => {
        setError(e.message);
        setLoading(false);
      });
  }

  useEffect(() => {
    load();
  }, []);

  // 发布弹窗等处发生了订单变化（同路由导航不会重挂载本页，靠事件广播刷新）
  useEffect(() => {
    const onChange = () => load();
    window.addEventListener('virtual:orders-changed', onChange);
    return () => window.removeEventListener('virtual:orders-changed', onChange);
  }, []);

  // 弹详情时锁滚动（与角色卡页一致）
  useEffect(() => {
    document.body.style.overflow = selected ? 'hidden' : '';
    return () => {
      document.body.style.overflow = '';
    };
  }, [selected]);

  // 模型筛选词表：按出现频次降序
  const models = useMemo(() => {
    const freq = new Map();
    for (const o of orders) {
      const m = (o.targetModel ?? '').trim();
      if (m) freq.set(m, (freq.get(m) || 0) + 1);
    }
    return [...freq.entries()]
      .sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0]))
      .map((e) => e[0]);
  }, [orders]);

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    return orders.filter((o) => {
      if (!matchesQuery(o, q)) return false;
      if (model && (o.targetModel ?? '') !== model) return false;
      if (grade === 'sfw' && o.isR18) return false;
      if (grade === 'r18' && !o.isR18) return false;
      return true;
    });
  }, [orders, query, model, grade]);

  const submitSearch = (e) => {
    e.preventDefault();
    setQuery(input);
  };

  // ── 接单（详情弹层里触发）──
  const accept = async () => {
    if (!selected || acceptBusy) return;
    if (!user) {
      openAuth('login');
      return;
    }
    setAcceptBusy(true);
    setAcceptMsg(null);
    try {
      await api.transitionOrder(selected.id, 'processing');
      setOrders((prev) => prev.filter((o) => o.id !== selected.id));
      setSelected(null);
    } catch (err) {
      setAcceptMsg({ type: 'err', text: err.message || t('orders.acceptFailed') });
      // 大概率是并发抢单输了（409）或已被接走：刷新列表
      load();
    } finally {
      setAcceptBusy(false);
    }
  };

  const isMine = (o) => user && o.buyer?.id === user.id;

  return (
    <div className="orders-page">
      <header className="page-head">
        <span className="mono section-tag">// ORDERS</span>
        <h1>{t('orders.title')}</h1>
        <p>{t('orders.headerDesc')}</p>
      </header>

      {/* 顶部居中搜索栏 */}
      <div className="char-search">
        <form className="search-box" onSubmit={submitSearch} role="search">
          <span className="search-ico" aria-hidden="true">
            <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round">
              <circle cx="11" cy="11" r="7" />
              <path d="M21 21l-4.3-4.3" />
            </svg>
          </span>
          <input
            type="search"
            value={input}
            onChange={(e) => setInput(e.target.value)}
            placeholder={t('orders.searchPlaceholder')}
            aria-label={t('orders.searchPlaceholder')}
          />
          <button type="submit" className="search-btn">{t('orders.searchBtn')}</button>
        </form>
      </div>

      {/* 工具栏：分级筛选 + 发布委托 */}
      <div className="char-toolbar">
        <div className="seg" role="tablist" aria-label="内容分级">
          <button
            type="button"
            role="tab"
            aria-selected={grade === 'all'}
            className={grade === 'all' ? 'active' : ''}
            onClick={() => setGrade('all')}
          >
            {t('orders.gradeAll')}
          </button>
          <button
            type="button"
            role="tab"
            aria-selected={grade === 'sfw'}
            className={grade === 'sfw' ? 'active' : ''}
            onClick={() => setGrade('sfw')}
          >
            {t('orders.gradeSfw')}
          </button>
          <button
            type="button"
            role="tab"
            aria-selected={grade === 'r18'}
            className={grade === 'r18' ? 'active' : ''}
            onClick={() => setGrade('r18')}
          >
            {t('orders.gradeR18')}
          </button>
        </div>
        <div className="toolbar-spacer" />
        <button
          type="button"
          className="upload-btn"
          onClick={() => (user ? openComposer() : openAuth('login'))}
          title={user ? t('orders.postOrderTip') : t('orders.postOrderLoginTip')}
        >
          <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
            <path d="M12 16V4M7 9l5-5 5 5" />
            <path d="M5 20h14" />
          </svg>
          {t('orders.postOrder')}
        </button>
      </div>

      {/* 模型筛选 */}
      {models.length > 0 && (
        <div className="char-tags">
          <button
            type="button"
            className={`tag-chip ${model === '' ? 'active' : ''}`}
            onClick={() => setModel('')}
          >
            {t('orders.allModels')}
          </button>
          {models.map((m) => (
            <button
              type="button"
              key={m}
              className={`tag-chip ${model === m ? 'active' : ''}`}
              onClick={() => setModel(model === m ? '' : m)}
            >
              {m}
            </button>
          ))}
        </div>
      )}

      {loading && (
        <div className="loading mono">
          <span className="live-dot on" /> {t('orders.loadingOrders')}
        </div>
      )}
      {error && <div className="error-tip mono">LOAD FAILED · {error}</div>}

      {!loading && !error && (
        <>
          <div className="char-count mono">
            {query.trim() || model || grade !== 'all'
              ? t('orders.matchCount', { match: filtered.length, total: orders.length })
              : t('orders.totalCount', { total: orders.length })}
          </div>

          {filtered.length === 0 ? (
            <div className="char-empty mono">
              {t('orders.emptyNotice')}
            </div>
          ) : (
            <div className="order-grid">
              {filtered.map((o, i) => (
                <article
                  key={o.id}
                  className="order-card"
                  style={{ '--d': `${Math.min(i, 12) * 45}ms` }}
                >
                  <div className="order-card-top">
                    <span className="order-budget mono">
                      <i aria-hidden="true">◈</i>
                      {o.budget}
                    </span>
                    <span className={`order-chip ${o.isR18 ? 'r18' : 'sfw'}`}>
                      {o.isR18 ? 'R18' : 'SFW'}
                    </span>
                  </div>
                  <h3 className="order-title" title={o.title}>{o.title}</h3>
                  {o.description && <p className="order-desc">{o.description}</p>}
                  <div className="order-meta mono">
                    {o.targetModel
                      ? <span className="order-model">◇ {o.targetModel}</span>
                      : <span className="order-model none">{t('orders.unspecifiedModel')}</span>}
                    <span className="order-time">{formatTimeAgo(o.createdAt, t, locale)}</span>
                  </div>
                  <div className="order-foot">
                    <Link to={`/u/${o.buyer?.id ?? ''}`} className="order-buyer" title={t('orders.viewPublisher')}>
                      <span className="bubble-avatar sm">
                        <span>{(o.buyer?.name || '?').charAt(0).toUpperCase()}</span>
                      </span>
                      <span className="order-buyer-name">{o.buyer?.name || t('orders.anonymous')}</span>
                    </Link>
                    <button
                      type="button"
                      className={`order-view ${isMine(o) ? 'mine' : ''}`}
                      onClick={() => setSelected(o)}
                    >
                      {isMine(o) ? t('orders.viewMine') : t('orders.viewAndAccept')}
                    </button>
                  </div>
                </article>
              ))}
            </div>
          )}
        </>
      )}

      {/* 委托详情弹层 */}
      {selected && (
        <div className="veil" onClick={() => setSelected(null)}>
          <article
            className="sheet order-detail-sheet"
            onClick={(e) => e.stopPropagation()}
          >
            <button className="sheet-close" onClick={() => setSelected(null)} aria-label={t('common.close')}>
              ×
            </button>

            <div className="order-detail-head">
              <div className="order-detail-badges">
                <span className="order-budget mono">
                  <i aria-hidden="true">◈</i>
                  {selected.budget}
                </span>
                <span className={`order-chip ${selected.isR18 ? 'r18' : 'sfw'}`}>
                  {selected.isR18 ? 'R18' : 'SFW'}
                </span>
                <span className="order-status-chip mono">
                  {selected.status === 'pending' ? t('orders.statusPending') : selected.status}
                </span>
              </div>
              <h2>{selected.title}</h2>
              <div className="order-detail-meta mono">
                {selected.targetModel
                  ? <span>{t('orders.targetModelMeta', { model: selected.targetModel })}</span>
                  : <span>{t('orders.unspecifiedModelMeta')}</span>}
                <span>{t('orders.postedAt', { time: formatTimeAgo(selected.createdAt, t, locale) })}</span>
                <span>№ {selected.id}</span>
              </div>
              <Link to={`/u/${selected.buyer?.id ?? ''}`} className="char-author-chip order-detail-buyer">
                <span className="bubble-avatar sm">
                  <span>{(selected.buyer?.name || '?').charAt(0).toUpperCase()}</span>
                </span>
                <span className="char-author-meta">
                  <span className="char-author-label mono">{t('orders.buyerLabel')}</span>
                  <span className="char-author-name">{selected.buyer?.name || t('orders.anonymous')}</span>
                </span>
                <span className="char-author-arrow">→</span>
              </Link>
            </div>

            <div className="order-detail-body">
              {selected.description ? (
                <section className="sheet-sec">
                  <h4 className="mono">{t('orders.descTitle')}</h4>
                  <p className="order-detail-desc">{selected.description}</p>
                </section>
              ) : (
                <section className="sheet-sec">
                  <h4 className="mono">{t('orders.descTitle')}</h4>
                  <p className="order-detail-desc dim">{t('orders.noDesc')}</p>
                </section>
              )}
            </div>

            <footer className="order-detail-foot">
              {isMine(selected) ? (
                <p className="order-foot-hint mono">
                  {t('orders.mineFootHint')}
                </p>
              ) : (
                <>
                  {acceptMsg && (
                    <div className={`auth-msg ${acceptMsg.type}`}>{acceptMsg.text}</div>
                  )}
                  <button
                    type="button"
                    className="order-accept-btn"
                    onClick={() => (user ? accept() : openAuth('login'))}
                    disabled={acceptBusy}
                  >
                    {acceptBusy ? t('orders.acceptBusy') : t('orders.acceptBtn', { budget: selected.budget })}
                  </button>
                  <p className="order-foot-hint mono">
                    {t('orders.acceptFootHint')}
                  </p>
                </>
              )}
            </footer>
          </article>
        </div>
      )}
    </div>
  );
}
