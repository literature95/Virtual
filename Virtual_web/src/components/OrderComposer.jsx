import { createContext, useContext, useEffect, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth } from '../state/auth';

// ── 发布委托弹窗（全局）：顶栏「发布委托」按钮打开 ──
//
// 表单：标题 / 要求描述 / 预算（虚拟币）/ 目标模型 / 内容分级（SFW·R18）。
// 提交走 POST /api/orders：后端校验买家 coin_balance，足够则扣除并等额转入
// coin_frozen（托管冻结）。余额不足（HTTP 402）时提示充值（通道暂未开放）。

function OrderComposer({ open, onClose }) {
  const { user, refresh } = useAuth();
  const nav = useNavigate();

  const [title, setTitle] = useState('');
  const [description, setDescription] = useState('');
  const [budget, setBudget] = useState('');
  const [targetModel, setTargetModel] = useState('');
  const [isR18, setIsR18] = useState(false);
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState(null); // { type: 'ok'|'err', text }

  // 每次打开都回到空白表单（上次失败/成功的残留不该带进来）
  useEffect(() => {
    if (open) {
      setTitle('');
      setDescription('');
      setBudget('');
      setTargetModel('');
      setIsR18(false);
      setMsg(null);
      setBusy(false);
    }
  }, [open]);

  // ESC 关闭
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
    const value = parseInt(budget, 10);
    if (!Number.isInteger(value) || value <= 0) {
      setMsg({ type: 'err', text: '预算需为正整数虚拟币' });
      return;
    }
    setBusy(true);
    setMsg(null);
    try {
      const r = await api.createOrder({
        title: title.trim(),
        description: description.trim(),
        budget: value,
        ...(targetModel.trim() ? { targetModel: targetModel.trim() } : {}),
        isR18,
      });
      setMsg({
        type: 'ok',
        text: `委托已发布（${r.order?.id ?? ''}），预算 ${value} 虚拟币已转入托管冻结`,
      });
      await refresh(); // 刷新登录态里的虚拟币余额
      // 广场页可能已经打开（同路由导航不会重挂载），广播事件让它重新拉列表
      window.dispatchEvent(new CustomEvent('virtual:orders-changed'));
      setTimeout(() => {
        onClose();
        nav('/orders');
      }, 900);
    } catch (err) {
      if (err.status === 402) {
        const cur = err.payload?.coinBalance ?? user.coinBalance ?? '?';
        const need = err.payload?.required ?? value;
        setMsg({
          type: 'err',
          needRecharge: true,
          text: `虚拟币余额不足：当前可用 ${cur}，本次需 ${need}。请先到「我的钱包」充值。`,
        });
      } else {
        setMsg({ type: 'err', text: err.message || '发布失败，请稍后重试' });
      }
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="veil" onClick={() => !busy && onClose()}>
      <div
        className="sheet auth-sheet order-composer-sheet"
        onClick={(e) => e.stopPropagation()}
        role="dialog"
        aria-modal="true"
        aria-label="发布委托"
      >
        <button className="sheet-close" onClick={() => !busy && onClose()} aria-label="关闭">
          ×
        </button>
        <h2 className="auth-sheet-title">发布委托</h2>
        <p className="auth-sheet-sub">
          预算将从可用余额转入平台托管冻结，创作者交付、你确认后才会划出
        </p>

        <form className="auth-form" onSubmit={submit}>
          <label className="auth-field">
            <span className="auth-label">标题</span>
            <input
              type="text"
              value={title}
              onChange={(e) => setTitle(e.target.value)}
              placeholder="一句话说清你要什么，如：写一首深夜便利店主题的歌"
              maxLength={60}
              required
            />
          </label>
          <label className="auth-field">
            <span className="auth-label">要求描述</span>
            <textarea
              className="auth-textarea"
              value={description}
              onChange={(e) => setDescription(e.target.value)}
              placeholder="风格、篇幅、交付形式、其它要求（可选，最多 5000 字）"
              maxLength={5000}
              rows={4}
            />
          </label>
          <label className="auth-field">
            <span className="auth-label">预算（虚拟币）</span>
            <input
              type="number"
              inputMode="numeric"
              min="1"
              step="1"
              value={budget}
              onChange={(e) => setBudget(e.target.value)}
              placeholder={`可用 ${user.coinBalance ?? 0} 虚拟币`}
              required
            />
          </label>
          <label className="auth-field">
            <span className="auth-label">目标模型（可选）</span>
            <input
              type="text"
              value={targetModel}
              onChange={(e) => setTargetModel(e.target.value)}
              placeholder="希望创作者用什么模型完成，如 suno-v5"
              maxLength={60}
            />
          </label>

          <div className="auth-field">
            <span className="auth-label">内容分级</span>
            <div className="seg order-grade-seg" role="tablist" aria-label="内容分级">
              <button
                type="button"
                role="tab"
                aria-selected={!isR18}
                className={!isR18 ? 'active' : ''}
                onClick={() => setIsR18(false)}
              >
                SFW · 全年龄
              </button>
              <button
                type="button"
                role="tab"
                aria-selected={isR18}
                className={isR18 ? 'active' : ''}
                onClick={() => setIsR18(true)}
              >
                R18
              </button>
            </div>
          </div>

          {msg && <div className={`auth-msg ${msg.type}`}>{msg.text}</div>}
          {msg?.needRecharge && (
            <button
              type="button"
              className="auth-btn wallet-go"
              onClick={() => {
                onClose();
                nav('/account?tab=wallet');
              }}
            >
              去充值
            </button>
          )}
          <button type="submit" className="auth-btn" disabled={busy}>
            {busy ? '发布中…' : `发布委托 · 冻结 ${budget && parseInt(budget, 10) > 0 ? parseInt(budget, 10) : '—'} 虚拟币`}
          </button>
          <p className="order-wallet mono">
            我的虚拟币：可用 {user.coinBalance ?? 0} · 托管冻结 {user.coinFrozen ?? 0}
            <button
              type="button"
              className="wallet-link"
              onClick={() => {
                onClose();
                nav('/account?tab=wallet');
              }}
            >
              充值
            </button>
          </p>
        </form>
      </div>
    </div>
  );
}

// ── 全局 Provider：任意组件 openComposer() 打开发布表单 ──

const OrderComposerCtx = createContext({ openComposer: () => {} });

export function OrderComposerProvider({ children }) {
  const [open, setOpen] = useState(false);
  const openComposer = () => setOpen(true);
  const close = () => setOpen(false);

  return (
    <OrderComposerCtx.Provider value={{ openComposer }}>
      {children}
      <OrderComposer open={open} onClose={close} />
    </OrderComposerCtx.Provider>
  );
}

export function useOrderComposer() {
  return useContext(OrderComposerCtx);
}
