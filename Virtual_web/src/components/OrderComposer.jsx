import { createContext, useContext, useEffect, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { api } from '../api/client';
import { useAuth } from '../state/auth';
import { useI18n } from '../i18n';

// ── 发布委托弹窗（全局）：顶栏「发布委托」按钮打开 ──

function OrderComposer({ open, onClose }) {
  const { user, refresh } = useAuth();
  const { t } = useI18n();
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
      setMsg({ type: 'err', text: t('orderComposer.budgetInvalid') });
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
        text: t('orderComposer.createdSuccess', { id: r.order?.id ?? '', value }),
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
          text: t('orderComposer.insufficientCoins', { cur, need }),
        });
      } else {
        setMsg({ type: 'err', text: err.message || t('orderComposer.createFailed') });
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
        aria-label={t('orderComposer.modalTitle')}
      >
        <button className="sheet-close" onClick={() => !busy && onClose()} aria-label={t('common.close')}>
          ×
        </button>
        <h2 className="auth-sheet-title">{t('orderComposer.modalTitle')}</h2>
        <p className="auth-sheet-sub">
          {t('orderComposer.modalDesc')}
        </p>

        <form className="auth-form" onSubmit={submit}>
          <label className="auth-field">
            <span className="auth-label">{t('orderComposer.titleField')}</span>
            <input
              type="text"
              value={title}
              onChange={(e) => setTitle(e.target.value)}
              placeholder={t('orderComposer.titlePlaceholder')}
              maxLength={60}
              required
            />
          </label>
          <label className="auth-field">
            <span className="auth-label">{t('orderComposer.descField')}</span>
            <textarea
              className="auth-textarea"
              value={description}
              onChange={(e) => setDescription(e.target.value)}
              placeholder={t('orderComposer.descPlaceholder')}
              maxLength={5000}
              rows={4}
            />
          </label>
          <label className="auth-field">
            <span className="auth-label">{t('orderComposer.budgetField')}</span>
            <input
              type="number"
              inputMode="numeric"
              min="1"
              step="1"
              value={budget}
              onChange={(e) => setBudget(e.target.value)}
              placeholder={t('orderComposer.budgetPlaceholder', { bal: user.coinBalance ?? 0 })}
              required
            />
          </label>
          <label className="auth-field">
            <span className="auth-label">{t('orderComposer.targetModelField')}</span>
            <input
              type="text"
              value={targetModel}
              onChange={(e) => setTargetModel(e.target.value)}
              placeholder={t('orderComposer.targetModelPlaceholder')}
              maxLength={60}
            />
          </label>

          <div className="auth-field">
            <span className="auth-label">{t('orderComposer.gradingField')}</span>
            <div className="seg order-grade-seg" role="tablist" aria-label={t('orderComposer.gradingField')}>
              <button
                type="button"
                role="tab"
                aria-selected={!isR18}
                className={!isR18 ? 'active' : ''}
                onClick={() => setIsR18(false)}
              >
                {t('orderComposer.sfw')}
              </button>
              <button
                type="button"
                role="tab"
                aria-selected={isR18}
                className={isR18 ? 'active' : ''}
                onClick={() => setIsR18(true)}
              >
                {t('orderComposer.r18')}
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
              {t('orderComposer.rechargeBtn')}
            </button>
          )}
          <button type="submit" className="auth-btn" disabled={busy}>
            {busy ? t('orderComposer.submitting') : t('orderComposer.submitAction', {
              budget: budget && parseInt(budget, 10) > 0 ? parseInt(budget, 10) : '—',
            })}
          </button>
          <p className="order-wallet mono">
            {t('orderComposer.myCoins', {
              bal: user.coinBalance ?? 0,
              frozen: user.coinFrozen ?? 0,
            })}
            <button
              type="button"
              className="wallet-link"
              onClick={() => {
                onClose();
                nav('/account?tab=wallet');
              }}
            >
              {t('orderComposer.rechargeAction')}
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
