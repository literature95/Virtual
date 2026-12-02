import { createContext, useContext, useState, useRef, useCallback, useEffect, useMemo } from 'react';

const ConfirmContext = createContext(null);

export function ConfirmProvider({ children }) {
  const [dialogState, setDialogState] = useState(null);
  const resolverRef = useRef(null);

  const showConfirm = useCallback((options) => {
    return new Promise((resolve) => {
      resolverRef.current = resolve;
      if (typeof options === 'string') {
        setDialogState({
          type: 'confirm',
          title: '请确认',
          message: options,
          confirmText: '确定',
          cancelText: '取消',
          danger: false,
        });
      } else {
        setDialogState({
          type: 'confirm',
          title: options.title || '请确认',
          message: options.message || '',
          confirmText: options.confirmText || '确定',
          cancelText: options.cancelText || '取消',
          danger: options.danger || false,
        });
      }
    });
  }, []);

  const showAlert = useCallback((options) => {
    return new Promise((resolve) => {
      resolverRef.current = resolve;
      if (typeof options === 'string') {
        setDialogState({
          type: 'alert',
          title: '提示',
          message: options,
          confirmText: '我知道了',
        });
      } else {
        setDialogState({
          type: 'alert',
          title: options.title || '提示',
          message: options.message || '',
          confirmText: options.confirmText || '我知道了',
        });
      }
    });
  }, []);

  const handleConfirm = useCallback(() => {
    if (resolverRef.current) {
      resolverRef.current(true);
      resolverRef.current = null;
    }
    setDialogState(null);
  }, []);

  const handleCancel = useCallback(() => {
    if (resolverRef.current) {
      resolverRef.current(false);
      resolverRef.current = null;
    }
    setDialogState(null);
  }, []);

  // Keyboard navigation: Escape cancels, Enter confirms
  useEffect(() => {
    if (!dialogState) return;
    const handleKeyDown = (e) => {
      if (e.key === 'Escape') {
        handleCancel();
      } else if (e.key === 'Enter') {
        e.preventDefault();
        handleConfirm();
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [dialogState, handleCancel, handleConfirm]);

  const confirmApi = useMemo(() => {
    const fn = (opts) => showConfirm(opts);
    fn.alert = showAlert;
    return fn;
  }, [showConfirm, showAlert]);

  return (
    <ConfirmContext.Provider value={confirmApi}>
      {children}
      {dialogState && (
        <div className="veil confirm-veil" onClick={handleCancel}>
          <div
            className="sheet confirm-sheet"
            onClick={(e) => e.stopPropagation()}
            role="dialog"
            aria-modal="true"
          >
            <button
              className="sheet-close"
              onClick={handleCancel}
              aria-label="关闭"
            >
              ×
            </button>
            <div className="confirm-icon-wrap">
              {dialogState.danger ? (
                <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#f43f5e" strokeWidth="2">
                  <path strokeLinecap="round" strokeLinejoin="round" d="M12 9v2m0 4h.01m-6.938 4h13.856c1.54 0 2.502-1.667 1.732-3L13.732 4c-.77-1.333-2.694-1.333-3.464 0L3.34 16c-.77 1.333.192 3 1.732 3z" />
                </svg>
              ) : (
                <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#8b5cf6" strokeWidth="2">
                  <circle cx="12" cy="12" r="10" />
                  <line x1="12" y1="16" x2="12" y2="12" />
                  <line x1="12" y1="8" x2="12.01" y2="8" />
                </svg>
              )}
            </div>
            <h3 className="confirm-title">{dialogState.title}</h3>
            <p className="confirm-msg">{dialogState.message}</p>
            <div className="confirm-actions">
              {dialogState.type === 'confirm' && (
                <button
                  type="button"
                  className="confirm-btn confirm-btn-cancel"
                  onClick={handleCancel}
                >
                  {dialogState.cancelText}
                </button>
              )}
              <button
                type="button"
                className={`confirm-btn confirm-btn-confirm ${dialogState.danger ? 'danger' : ''}`}
                onClick={handleConfirm}
                autoFocus
              >
                {dialogState.confirmText}
              </button>
            </div>
          </div>
        </div>
      )}
    </ConfirmContext.Provider>
  );
}

export function useConfirm() {
  const ctx = useContext(ConfirmContext);
  if (!ctx) {
    throw new Error('useConfirm must be used within a ConfirmProvider');
  }
  return ctx;
}
