import { useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth } from '../state/auth';
import { useAuthDialog } from '../components/AuthDialog';
import { useOrderComposer } from '../components/OrderComposer';

// ── 委托广场：全部待接单（pending）订单的暗黑卡片流 ──
//
// 数据：GET /api/orders?status=pending（一次拉 100 条，搜索 / 模型 / 分级在
// 客户端过滤——委托量到千级再切换服务端分页 + 过滤参数）。
// 接单：PATCH /api/orders/:id {status:'processing'}（后端校验：不能接自己的单，
// 并发抢单只有一个赢家）。

const FETCH_LIMIT = 100;

function timeAgo(iso) {
  const ms = Date.now() - new Date(iso).getTime();
  if (!Number.isFinite(ms) || ms < 0) return '';
  const min = Math.floor(ms / 60000);
  if (min < 1) return '刚刚';
  if (min < 60) return `${min} 分钟前`;
  const h = Math.floor(min / 60);
  if (h < 24) return `${h} 小时前`;
  const d = Math.floor(h / 24);
  if (d < 30) return `${d} 天前`;
  return new Date(iso).toLocaleDateString('zh-CN');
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
      setAcceptMsg({ type: 'err', text: err.message || '接单失败' });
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
        <h1>委托广场</h1>
        <p>发布你的需求，让创作者接单交付；预算由平台托管，交付确认后才划出</p>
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
            placeholder="搜索委托标题 / 描述 / 模型 / 发布人"
            aria-label="搜索委托"
          />
          <button type="submit" className="search-btn">搜索</button>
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
            全部
          </button>
          <button
            type="button"
            role="tab"
            aria-selected={grade === 'sfw'}
            className={grade === 'sfw' ? 'active' : ''}
            onClick={() => setGrade('sfw')}
          >
            SFW
          </button>
          <button
            type="button"
            role="tab"
            aria-selected={grade === 'r18'}
            className={grade === 'r18' ? 'active' : ''}
            onClick={() => setGrade('r18')}
          >
            R18
          </button>
        </div>
        <div className="toolbar-spacer" />
        <button
          type="button"
          className="upload-btn"
          onClick={() => (user ? openComposer() : openAuth('login'))}
          title={user ? '发布一个委托，预算冻结托管' : '登录后可发布委托'}
        >
          <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
            <path d="M12 16V4M7 9l5-5 5 5" />
            <path d="M5 20h14" />
          </svg>
          发布委托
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
            全部模型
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
          <span className="live-dot on" /> 正在加载委托…
        </div>
      )}
      {error && <div className="error-tip mono">LOAD FAILED · {error}</div>}

      {!loading && !error && (
        <>
          <div className="char-count mono">
            {query.trim() || model || grade !== 'all'
              ? `命中 ${filtered.length} / ${orders.length} 个待接单委托`
              : `共 ${orders.length} 个待接单委托`}
          </div>

          {filtered.length === 0 ? (
            <div className="char-empty mono">
              还没有待接单的委托 · 点右上角「发布委托」发一个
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
                      : <span className="order-model none">未指定模型</span>}
                    <span className="order-time">{timeAgo(o.createdAt)}</span>
                  </div>
                  <div className="order-foot">
                    <Link to={`/u/${o.buyer?.id ?? ''}`} className="order-buyer" title="查看发布者主页">
                      <span className="bubble-avatar sm">
                        <span>{(o.buyer?.name || '?').charAt(0).toUpperCase()}</span>
                      </span>
                      <span className="order-buyer-name">{o.buyer?.name || '匿名'}</span>
                    </Link>
                    <button
                      type="button"
                      className={`order-view ${isMine(o) ? 'mine' : ''}`}
                      onClick={() => setSelected(o)}
                    >
                      {isMine(o) ? '查看详情 · 等待接单' : '查看详情 / 接单'}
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
            <button className="sheet-close" onClick={() => setSelected(null)} aria-label="关闭">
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
                  {selected.status === 'pending' ? '待接单' : selected.status}
                </span>
              </div>
              <h2>{selected.title}</h2>
              <div className="order-detail-meta mono">
                {selected.targetModel
                  ? <span>◇ 目标模型：{selected.targetModel}</span>
                  : <span>◇ 未指定模型</span>}
                <span>◷ {timeAgo(selected.createdAt)}发布</span>
                <span>№ {selected.id}</span>
              </div>
              <Link to={`/u/${selected.buyer?.id ?? ''}`} className="char-author-chip order-detail-buyer">
                <span className="bubble-avatar sm">
                  <span>{(selected.buyer?.name || '?').charAt(0).toUpperCase()}</span>
                </span>
                <span className="char-author-meta">
                  <span className="char-author-label mono">发布者</span>
                  <span className="char-author-name">{selected.buyer?.name || '匿名'}</span>
                </span>
                <span className="char-author-arrow">→</span>
              </Link>
            </div>

            <div className="order-detail-body">
              {selected.description ? (
                <section className="sheet-sec">
                  <h4 className="mono">// 需求描述</h4>
                  <p className="order-detail-desc">{selected.description}</p>
                </section>
              ) : (
                <section className="sheet-sec">
                  <h4 className="mono">// 需求描述</h4>
                  <p className="order-detail-desc dim">（发布者没有填写详细描述）</p>
                </section>
              )}
            </div>

            <footer className="order-detail-foot">
              {isMine(selected) ? (
                <p className="order-foot-hint mono">
                  这是你自己发布的委托 · 预算已冻结托管，等待创作者接单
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
                    {acceptBusy ? '接单中…' : `接单 · 托管预算 ${selected.budget} 虚拟币`}
                  </button>
                  <p className="order-foot-hint mono">
                    接单后进入「进行中」，交付并经买家确认后预算划入你的余额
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
