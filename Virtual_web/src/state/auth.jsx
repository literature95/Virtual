import { createContext, useContext, useEffect, useMemo, useState } from 'react';
import { api, getToken, setToken } from '../api/client';

// 登录态上下文：token + user，启动时用 /api/auth/me 校验本地 token 有效性。
const AuthCtx = createContext(null);

export function AuthProvider({ children }) {
  const [user, setUser] = useState(null);
  const [ready, setReady] = useState(false);

  useEffect(() => {
    const token = getToken();
    if (!token) {
      setReady(true);
      return;
    }
    api
      .me()
      .then((d) => setUser(d.user ?? null))
      .catch((err) => {
        // 仅服务端明确判定登录失效（401）才清 token；
        // 网络抖动 / 后端重启空窗（502/503）不清，避免误杀登录态
        if (err?.status === 401) setToken(null);
      })
      .finally(() => setReady(true));
  }, []);

  const value = useMemo(
    () => ({
      user,
      ready,
      async login(email, password) {
        const d = await api.login(email.trim().toLowerCase(), password);
        setToken(d.token);
        setUser(d.user);
        return d.user;
      },
      async register(email, code, password, nickname) {
        const d = await api.register(
          email.trim().toLowerCase(),
          code.trim(),
          password,
          nickname && nickname.trim() ? nickname.trim() : undefined,
        );
        setToken(d.token);
        setUser(d.user);
        return d.user;
      },
      async refresh() {
        const d = await api.me();
        setUser(d.user ?? null);
        return d.user;
      },
      logout() {
        setToken(null);
        setUser(null);
      },
    }),
    [user, ready],
  );

  return <AuthCtx.Provider value={value}>{children}</AuthCtx.Provider>;
}

export function useAuth() {
  const ctx = useContext(AuthCtx);
  if (!ctx) throw new Error('useAuth 必须在 AuthProvider 内使用');
  return ctx;
}

// 验证码倒计时钩子（注册 / 重置密码共用）
export function useCountdown(seconds = 60) {
  const [left, setLeft] = useState(0);
  useEffect(() => {
    if (left <= 0) return undefined;
    const t = setTimeout(() => setLeft((c) => c - 1), 1000);
    return () => clearTimeout(t);
  }, [left]);
  return [left, () => setLeft(seconds), () => setLeft(0)];
}
