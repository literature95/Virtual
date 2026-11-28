import { useEffect, useRef, useState } from 'react';
import { BrowserRouter, Routes, Route, Link } from 'react-router-dom';
import Home from './pages/Home';
import Characters from './pages/Characters';
import Orders from './pages/Orders';
import Account from './pages/Account';
import UserProfile from './pages/UserProfile';
import Studio from './pages/Studio';
import { AuthProvider, useAuth } from './state/auth';
import { AuthDialogProvider, useAuthDialog } from './components/AuthDialog';
import { OrderComposerProvider, useOrderComposer } from './components/OrderComposer';
import appIcon from './assets/app_icon_grad.png';
import './App.css';

/// 品牌 mark 统一资源：签名渐变透明底图标（导航/页脚/图标/favicon 同源）
export { default as brandMarkUrl } from './assets/app_icon_grad.png';

/** 品牌 mark：与「畅所欲言」同款签名渐变，透明底 */
export function BrandMark({ size = 30 }) {
  return (
    <img
      className="brand-mark-img"
      src={appIcon}
      width={size}
      height={size}
      alt=""
      aria-hidden="true"
      draggable={false}
    />
  );
}

/** 顶栏登录态：未登录只显示「登录」按钮（弹窗内可切注册/忘记密码）；已登录显示头像下拉 */
function NavAuth() {
  const { user, ready, logout } = useAuth();
  const { openAuth } = useAuthDialog();
  const [open, setOpen] = useState(false);
  const ref = useRef(null);

  useEffect(() => {
    if (!open) return undefined;
    const close = (e) => {
      if (ref.current && !ref.current.contains(e.target)) setOpen(false);
    };
    document.addEventListener('click', close);
    return () => document.removeEventListener('click', close);
  }, [open]);

  if (!ready) return null;

  if (!user) {
    return (
      <div className="nav-auth">
        <button
          type="button"
          className="nav-cta"
          onClick={() => openAuth('login')}
        >
          登录
        </button>
      </div>
    );
  }

  const name = user.nickname || (user.email || '').split('@')[0] || '我';
  return (
    <div className="nav-user" ref={ref}>
      <button
        type="button"
        className="nav-user-btn"
        onClick={() => setOpen((v) => !v)}
        aria-expanded={open}
        title={user.email}
      >
        <span className="bubble-avatar sm">
          <span>{name.charAt(0).toUpperCase()}</span>
        </span>
        <span className="nav-user-name">{name}</span>
        <svg
          viewBox="0 0 24 24"
          width="12"
          height="12"
          fill="none"
          stroke="currentColor"
          strokeWidth="2.4"
          strokeLinecap="round"
          strokeLinejoin="round"
          aria-hidden="true"
          className={open ? 'chev up' : 'chev'}
        >
          <path d="M6 9l6 6 6-6" />
        </svg>
      </button>
      {open && (
        <div className="nav-user-menu">
          <div className="nav-user-head">
            <span className="bubble-avatar sm">
              <span>{name.charAt(0).toUpperCase()}</span>
            </span>
            <div className="nav-user-headmeta">
              <div className="nav-user-nick">{name}</div>
              <div className="nav-user-handle mono">{user.email}</div>
              <div className="nav-user-coin mono">
                虚拟币 {user.coinBalance ?? 0}
                {(user.coinFrozen ?? 0) > 0 ? ` · 冻结 ${user.coinFrozen}` : ''}
              </div>
            </div>
          </div>
          <Link to="/account" onClick={() => setOpen(false)}>
            个人中心
          </Link>
          <Link to="/account?tab=settings" onClick={() => setOpen(false)}>
            账号设置
          </Link>
          <div className="nav-user-sep" />
          <button
            type="button"
            className="nav-user-logout"
            onClick={() => {
              setOpen(false);
              logout();
            }}
          >
            退出登录
          </button>
        </div>
      )}
    </div>
  );
}

/** 顶栏「发布委托」：未登录先弹登录，已登录弹发布表单（全局 OrderComposer） */
function NavPublishOrder() {
  const { user } = useAuth();
  const { openAuth } = useAuthDialog();
  const { openComposer } = useOrderComposer();

  return (
    <button
      type="button"
      className="nav-order-btn"
      onClick={() => (user ? openComposer() : openAuth('login'))}
      title={user ? '发布一个委托，预算将从可用余额冻结托管' : '登录后可发布委托'}
    >
      <svg
        viewBox="0 0 24 24"
        width="15"
        height="15"
        fill="none"
        stroke="currentColor"
        strokeWidth="2.2"
        strokeLinecap="round"
        strokeLinejoin="round"
        aria-hidden="true"
      >
        <path d="M12 5v14M5 12h14" />
      </svg>
      发布委托
    </button>
  );
}

function App() {
  return (
    <AuthProvider>
      <AuthDialogProvider>
        <BrowserRouter>
        <OrderComposerProvider>
        <div className="app">
          {/* 全局星空背景 */}
          <div className="cosmos" aria-hidden="true">
            <div className="stars stars-a" />
            <div className="stars stars-b" />
            <div className="nebula" />
          </div>

          <nav className="nav">
            <div className="nav-inner">
            <div className="nav-left">
              <Link to="/" className="nav-brand">
                <BrandMark size={28} />
                <span className="nav-word">Virtual</span>
              </Link>
              <div className="nav-links">
                <Link to="/">首页</Link>
                <Link to="/characters">角色卡</Link>
                <Link to="/orders">委托广场</Link>
                <Link to="/studio">创作者中心</Link>
              </div>
            </div>
            <div className="nav-actions">
                <NavPublishOrder />
                <a
                  className="nav-github"
                  href="https://github.com/literature95/Virtual"
                  target="_blank"
                  rel="noopener noreferrer"
                  aria-label="GitHub 仓库"
                  title="GitHub 仓库"
                >
                  <svg
                    viewBox="0 0 24 24"
                    width="18"
                    height="18"
                    aria-hidden="true"
                    focusable="false"
                  >
                    <path
                      fill="currentColor"
                      d="M12 .5C5.73.5.5 5.74.5 12.02c0 5.09 3.29 9.4 7.86 10.93.58.11.79-.25.79-.56 0-.28-.01-1.02-.02-2-3.2.7-3.88-1.54-3.88-1.54-.52-1.33-1.28-1.68-1.28-1.68-1.05-.72.08-.71.08-.71 1.16.08 1.77 1.2 1.77 1.2 1.03 1.77 2.7 1.26 3.36.96.1-.75.4-1.26.73-1.55-2.55-.29-5.24-1.28-5.24-5.68 0-1.26.45-2.28 1.19-3.09-.12-.29-.52-1.46.11-3.05 0 0 .97-.31 3.18 1.18a11.1 11.1 0 0 1 5.79 0c2.2-1.49 3.17-1.18 3.17-1.18.63 1.59.23 2.76.11 3.05.74.81 1.19 1.83 1.19 3.09 0 4.41-2.69 5.38-5.25 5.67.41.36.78 1.06.78 2.14 0 1.55-.01 2.8-.01 3.18 0 .31.21.68.8.56A11.53 11.53 0 0 0 23.5 12.02C23.5 5.74 18.27.5 12 .5Z"
                    />
                  </svg>
                </a>
                <a
                  className="nav-cta"
                  href="/app-release.apk"
                  download="Virtual-Android.apk"
                >
                  下载 App
                </a>
                <NavAuth />
            </div>
            </div>
          </nav>

          <main className="main">
            <Routes>
              <Route path="/" element={<Home />} />
              <Route path="/characters" element={<Characters />} />
              <Route path="/orders" element={<Orders />} />
              <Route path="/account" element={<Account />} />
              <Route path="/u/:id" element={<UserProfile />} />
              <Route path="/studio" element={<Studio />} />
              <Route path="/u/:id" element={<UserProfile />} />
            </Routes>
          </main>

          <footer className="footer">
            <span className="footer-mark">
              <BrandMark size={16} />
            </span>
            <span>Virtual · 本地优先的 AI 角色聊天客户端</span>
            <span className="footer-dim">POWERED BY VIRTUAL_BACKGROUND :8080</span>
          </footer>
        </div>
        </OrderComposerProvider>
        </BrowserRouter>
      </AuthDialogProvider>
    </AuthProvider>
  );
}

export default App;
