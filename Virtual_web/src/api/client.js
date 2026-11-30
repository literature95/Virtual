// API 客户端 —— 默认走相对路径（Vite proxy → Virtual_background:8080）。
// 生产部署与后端同域（nginx /api 反代），无跨域问题。
const BASE_URL = import.meta.env.VITE_API_BASE || '';

// 登录态（JWT）：localStorage 持久化，静态官网标准做法。
const TOKEN_KEY = 'virtual_token';

export function getToken() {
  try {
    return localStorage.getItem(TOKEN_KEY);
  } catch {
    return null;
  }
}

export function setToken(token) {
  try {
    if (token) localStorage.setItem(TOKEN_KEY, token);
    else localStorage.removeItem(TOKEN_KEY);
  } catch {
    /* 隐私模式等场景静默 */
  }
}

function headersWithAuth(extra = {}) {
  const headers = { ...extra };
  const token = getToken();
  if (token) headers.Authorization = `Bearer ${token}`;
  return headers;
}

async function request(path, { method = 'GET', body, headers = {}, auth = false } = {}) {
  const res = await fetch(`${BASE_URL}${path}`, {
    method,
    headers: auth ? headersWithAuth(headers) : headers,
    body,
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return res.json();
}

// JSON 请求：自动序列化；后端 `{"error": "..."}` 约定统一转 Error 抛出。
async function requestJson(path, { method = 'GET', data, auth = false } = {}) {
  const headers = {};
  if (data !== undefined) headers['Content-Type'] = 'application/json';
  const res = await fetch(`${BASE_URL}${path}`, {
    method,
    headers: auth ? headersWithAuth(headers) : headers,
    body: data !== undefined ? JSON.stringify(data) : undefined,
  });
  let payload = null;
  try {
    payload = await res.json();
  } catch {
    /* 网关 HTML 错误页等非 JSON 响应 */
  }
  if (!res.ok) {
    const msg =
      (payload && (payload.error || payload.message)) ||
      `请求失败（HTTP ${res.status}）`;
    const err = new Error(msg);
    err.status = res.status;
    err.payload = payload; // 后端的 code / extra（如 402 的当前余额）供调用方分支
    throw err;
  }
  return payload;
}

export const api = {
  // ── 公共 ──
  health: () => request('/api/health'),
  metadata: (params = {}) => {
    const q = new URLSearchParams(params).toString();
    return request(`/api/metadata${q ? '?' + q : ''}`);
  },
  characters: (params = {}) => {
    const q = new URLSearchParams(params).toString();
    return request(`/api/characters${q ? '?' + q : ''}`);
  },
  character: (id) => request(`/api/characters/${id}`),
  // 我的角色卡（?mine=1，需登录；发布时记录了作者的卡）
  charactersMine: () => requestJson('/api/characters?mine=1', { auth: true }),
  // 某创作者已发布的角色卡（公开；创作者主页「角色卡」tab）
  charactersByAuthor: (userId) =>
    request(`/api/characters?author=${encodeURIComponent(userId)}`),
  appInfo: () => request('/api/app-info'),

  // 发布角色卡：multipart/form-data，body 为 FormData（card=JSON 串，avatar=可选文件）。
  // 登录后自动带 Authorization（后端当前为可选鉴权，带上以备后续收紧）。
  uploadCharacter: async (formData) => {
    const res = await fetch(`${BASE_URL}/api/characters`, {
      method: 'POST',
      headers: headersWithAuth(),
      body: formData,
    });
    let body = null;
    try {
      body = await res.json();
    } catch {
      /* 非 JSON 响应（如网关 HTML 错误页）走下面处理 */
    }
    if (!res.ok) {
      let msg =
        (body && (body.body || body.message)) ||
        (typeof body === 'string' ? body : '');
      if (!msg) {
        if (res.status === 413) {
          msg = '文件过大，服务器拒绝了本次上传（超出 32MB 上限）。请压缩立绘图片后重试。';
        } else if (res.status === 502 || res.status === 504) {
          msg = `后端服务无响应（HTTP ${res.status}），请稍后重试`;
        } else if (res.status === 401) {
          msg = '登录已过期，请重新登录后再发布';
        } else {
          msg = `上传失败（HTTP ${res.status}）`;
        }
      }
      throw new Error(msg);
    }
    return body;
  },

  // 切换发布状态（草稿⇄已发布，仅发布者本人；POST /api/characters/[id]/publish）
  setCharacterPublished: async (id, published) => {
    const res = await fetch(
      `${BASE_URL}/api/characters/${encodeURIComponent(id)}/publish`,
      {
        method: 'POST',
        headers: headersWithAuth({ 'Content-Type': 'application/json' }),
        body: JSON.stringify({ published }),
      },
    );
    if (!res.ok) {
      let msg = '';
      try {
        const b = await res.json();
        msg = b?.error ?? b?.message ?? '';
      } catch {
        /* 非 JSON 错误响应走下面映射 */
      }
      if (!msg) {
        msg =
          res.status === 401
            ? '登录已过期，请重新登录'
            : res.status === 403
              ? '只能管理自己发布的角色卡'
              : res.status === 404
                ? '角色卡不存在'
                : `操作失败（HTTP ${res.status}）`;
      }
      throw new Error(msg);
    }
    return res.json().catch(() => ({}));
  },

  // 删除角色卡（仅发布者本人；DELETE /api/characters/[id]）
  deleteCharacter: async (id) => {
    const res = await fetch(`${BASE_URL}/api/characters/${encodeURIComponent(id)}`, {
      method: 'DELETE',
      headers: headersWithAuth(),
    });
    if (!res.ok) {
      let msg = '';
      try {
        const b = await res.json();
        msg = b?.error ?? b?.message ?? '';
      } catch {
        /* 非 JSON 错误响应走下面映射 */
      }
      if (!msg) {
        msg =
          res.status === 401
            ? '登录已过期，请重新登录'
            : res.status === 403
              ? '只能管理自己发布的角色卡'
              : res.status === 404
                ? '角色卡不存在'
                : `删除失败（HTTP ${res.status}）`;
      }
      throw new Error(msg);
    }
    return res.json().catch(() => ({}));
  },

  // 编辑角色卡（仅原作者本人；PUT /api/characters/[id]）
  // 支持 FormData（若上传了新立绘文件）或普通 JSON 对象
  // 支持 save_mode: 'new_version'（发布新版本，默认）或 'overwrite'（覆盖当前版本）
  updateCharacter: async (id, payload) => {
    const isFormData = payload instanceof FormData;
    const headers = headersWithAuth(
      isFormData ? {} : { 'Content-Type': 'application/json' },
    );
    const body = isFormData ? payload : JSON.stringify(payload);
    const res = await fetch(
      `${BASE_URL}/api/characters/${encodeURIComponent(id)}`,
      {
        method: 'PUT',
        headers,
        body,
      },
    );
    let result = null;
    try {
      result = await res.json();
    } catch {
      /* 非 JSON 响应 */
    }
    if (!res.ok) {
      let msg = result?.error || result?.message;
      if (!msg) {
        msg =
          res.status === 401
            ? '登录已过期，请重新登录'
            : res.status === 403
              ? '只有角色卡的原作者可编辑该角色卡'
              : res.status === 404
                ? '角色卡不存在'
                : `更新失败（HTTP ${res.status}）`;
      }
      throw new Error(msg);
    }
    return result;
  },

  // ── 账号（与 App 同一后端 / 同一账号库）──
  // sendCode：purpose='register'|'reset'；SMTP 未配置的降级模式响应带 devCode
  sendCode: (email, purpose = 'register') =>
    requestJson('/api/auth/send-code', { method: 'POST', data: { email, purpose } }),
  register: (email, code, password, nickname) =>
    requestJson('/api/auth/register', {
      method: 'POST',
      data: {
        email,
        code,
        password,
        ...(nickname ? { nickname } : {}),
      },
    }),
  login: (email, password) =>
    requestJson('/api/auth/login', { method: 'POST', data: { email, password } }),
  me: () => requestJson('/api/auth/me', { auth: true }),
  updateProfile: (patch) =>
    requestJson('/api/users/me', { method: 'PATCH', data: patch, auth: true }),
  changePassword: (oldPassword, newPassword) =>
    requestJson('/api/auth/change-password', {
      method: 'POST',
      data: { oldPassword, newPassword },
      auth: true,
    }),
  resetPassword: (email, code, newPassword) =>
    requestJson('/api/auth/reset-password', {
      method: 'POST',
      data: { email, code, newPassword },
    }),

  // ── 钱包（虚拟币，与「虚拟号」同级）──
  wallet: () => requestJson('/api/wallet', { auth: true }),
  // 充值：支付通道未接入时后端回 501 RECHARGE_UNAVAILABLE
  recharge: (amount) =>
    requestJson('/api/wallet', { method: 'POST', data: { amount }, auth: true }),

  // ── 社区 ──
  posts: (params = {}) => {
    const q = new URLSearchParams(params).toString();
    return request(`/api/posts${q ? '?' + q : ''}`);
  },
  // 用户主页（含动态流）：未登录也可看，带 token 时返回 isFollowing/likedByMe
  user: (id) => requestJson(`/api/users/${id}`, { auth: true }),
  // 我的关注列表（[{id, name, avatarUrl}]，需登录）
  follows: () => requestJson('/api/follows', { auth: true }),
  // 关注 / 取关（POST /api/follows/[userId] 是切换；取消用 DELETE）
  followUser: (id) =>
    requestJson(`/api/follows/${encodeURIComponent(id)}`, { method: 'POST', auth: true }),
  unfollowUser: (id) =>
    requestJson(`/api/follows/${encodeURIComponent(id)}`, { method: 'DELETE', auth: true }),

  // ── 委托订单（交易底座）──
  // 列表（分页）：{items, total, limit, offset, hasMore}
  // params: {status, r18: '1'|'0', mine: 'buyer'|'creator', buyerId, creatorId, limit, offset}
  orders: (params = {}) => {
    const q = new URLSearchParams(params).toString();
    return request(`/api/orders${q ? '?' + q : ''}`);
  },
  order: (id) => request(`/api/orders/${encodeURIComponent(id)}`),
  // 发布委托（需登录）：余额不足时后端返回 402，
  // err.status === 402 且 err.payload.{coinBalance, required} 可用于「提示充值」
  createOrder: (data) =>
    requestJson('/api/orders', { method: 'POST', data, auth: true }),
  // 流转订单状态：接单 {status:'processing'} / 交付 / 确认完成 / 取消
  transitionOrder: (id, status) =>
    requestJson(`/api/orders/${encodeURIComponent(id)}`, {
      method: 'PATCH',
      data: { status },
      auth: true,
    }),
  // 显式动作：要求修改 {action:'revise'}（已交付 → 进行中，冻结款不动）
  orderAction: (id, action) =>
    requestJson(`/api/orders/${encodeURIComponent(id)}`, {
      method: 'PATCH',
      data: { action },
      auth: true,
    }),

  // ── 动态（创作者中心 / 社区）──
  createPost: (data) =>
    requestJson('/api/posts', { method: 'POST', data, auth: true }),
};
