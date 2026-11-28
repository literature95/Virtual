# Virtual_web

Virtual 官网与角色卡浏览站（React + Vite），生产地址 https://virtual.literature95.com 。

本目录只负责 Web 端；App（`Virtual_app`）与后端（`Virtual_background`）见仓库根 `README.md`。

## 技术栈

| 项 | 值 |
|---|---|
| React | 19 |
| Vite | 8（`@vitejs/plugin-react`） |
| 路由 | `react-router-dom` 7 |
| 代码检查 | oxlint |
| 开发端口 | `5173`（`/api` 代理到后端 `http://localhost:8080`） |

## 页面与目录

```text
src/
  App.jsx            # 应用壳：顶栏（GitHub 图标 + 下载 App + 登录态）、路由出口
  App.css            # 深空设计系统（近黑 #0e0e0e + 三色渐变 + 玻璃拟态）
  main.jsx           # 入口
  api/client.js      # 后端 API 封装（含 JWT token 管理）
  state/auth.jsx     # 登录态（AuthProvider：token + user，/api/auth/me 启动校验）
  lib/charaCard.js   # 角色卡解析/导出复用逻辑
  components/        # AuthDialog（登录注册弹窗）· OrderComposer（发布委托弹窗）
  pages/
    Home.jsx         # 首页：Hero + 角色卡预览 + 应用介绍
    Characters.jsx   # 角色卡浏览页（后端 /api/characters + 详情弹窗 + 登录后发布）
    Orders.jsx       # 委托广场 /orders（待接单委托卡片流 + 搜索/模型/分级筛选 + 详情接单）
    Login.jsx        # 登录（邮箱 + 密码）/ 忘记密码（邮箱验证码重置）
    Register.jsx     # 注册（邮箱验证码，注册即登录，与 App 同一账号库）
    Account.jsx      # 个人中心（改昵称/简介/密码、退出登录）
    UserProfile.jsx  # 用户主页 /u/:id（资料 + 统计 + 动态流，后端 /api/users/[id]）
  assets/            # 品牌图标、hero 图等静态资源
```

顶栏右上角除「下载 App」（`/app-release.apk`）外，左侧相邻的 **GitHub 图标**为内联 SVG，
链接 `https://github.com/literature95/Virtual`，`target="_blank"` + `rel="noopener noreferrer"`，
`aria-label="GitHub 仓库"`；窄屏同样可见，不抢「下载 App」的视觉权重。

## 登录 / 注册与账号互通（2026-11-28）

官网登录注册与 App **共用同一后端 / 同一账号库**（`/api/auth/*`，JWT，SMTP 验证码真发信）：

- 路由：`/login`（含忘记密码：邮箱验证码重置）、`/register`（验证码注册，成功即登录）、
  `/account`（个人中心：左侧信息卡 + 菜单【我的主页 / 我的关注 / 账号设置】+ 退出登录）、
  `/u/:id`（用户主页 + 动态流，后端 `/api/users/[id]`）；
- 登录态：JWT 存 `localStorage`（`virtual_token`），`AuthProvider` 启动时用 `/api/auth/me`
  校验有效性；请求封装自动带 `Authorization: Bearer`；
- 角色卡「上传」按钮接登录态：未登录先跳登录页，登录后带身份发布（后端当前为可选鉴权）；
- 部署：`bash deploy/push_web_dist.sh`（三步法：tar 打包 → scp → 远端解压，保留 APK/
  备份/models/，见 `deploy/push_web_remote.sh`）。

## 委托广场与发布委托（2026-11-28）

- `/orders` 委托广场：`GET /api/orders?status=pending` 的暗黑卡片流（预算徽标 / 内容分级 /
  目标模型 / 发布者），顶部搜索 + 模型筛选 chips + SFW/R18 分段；卡片「查看详情 / 接单」
  打开详情层，接单走 `PATCH /api/orders/:id {status:"processing"}`（不能接自己的单，
  并发抢单只有一个赢家）；
- 顶栏「发布委托」按钮全局可用：未登录先弹登录；表单 = 标题 / 要求描述 / 预算（虚拟币）/
  目标模型 / 内容分级，提交 `POST /api/orders` —— 后端校验余额并冻结托管，余额不足（402）
  时在弹窗内提示并跳「我的钱包」充值；
- **虚拟币与「虚拟号」同级**：注册自动赠送 100（`users.coin_balance` DEFAULT 100），
  个人中心新增「我的钱包」（可用 / 冻结 + 充值档位）；顶栏下拉与自己的主页也显示余额；
  充值接口 `POST /api/wallet` 目前回 501（支付通道接入中），不做假加币；
- 发布成功后广播 `virtual:orders-changed` 事件，广场页监听刷新（同路由导航不会重挂载页面）；
- 页面容器沿用统一对齐线（`--page-max` / `--nav-pad`）。

## 本地开发

```bash
npm install
npm run dev     # http://localhost:5173（已代理 /api → :8080）
npm run build   # 产出 dist/
npm run preview
npm run lint    # oxlint
```

后端未启动时，首页/角色页的数据请求会失败，页面外壳与「下载 App」仍可正常打开（角色区暂无内容）。

## 版本与发布

- `public/version.json` 是官网的版本/更新说明来源，**必须与 `Virtual_app/pubspec.yaml` 的 `version` 一致**（当前 `1.0.28+29`；线上仍为 1.0.27+28，本次未部署）。
- `public/app-release.apk` 不入库（见 `Virtual_web/.gitignore`），由部署脚本从构建产物同步；`dist/app-release.apk` 同样不入库。
- 部署静态站：在仓库根执行 `bash deploy/push_web_dist.sh`。脚本会排除本地 `app-release.apk`、清空远端 `dist`（保留线上 APK 与备份）后再上传，避免 Web 构建覆盖正在分发的安装包。
- 完整发版流程（升版本 → 测试 → 构建 APK → 部署静态站 → tag/Release）见根 `README.md`「发版流程」。

## 注意事项

- 站点是 SPA，nginx 对不存在的路径会 `try_files` 回退到 `index.html` 并返回 **200**；确认线上文件是否存在必须比对内容哈希，不能只看状态码。
- 线上 `app-release.apk` 与 `version.json` 是用户实际下载/更新的依据，发布后需核对字节数与 SHA256。
- **页面容器统一对齐顶栏**（2026-11-28）：对齐线是 `App.css` `:root` 的 `--nav-max: 1200px`（`.nav-inner` 最大宽）与 `--nav-pad: 20px`（`.nav` 左右留白），`--page-max = --nav-max + --nav-pad × 2`。页面容器统一写 `max-width: var(--page-max)` + 左右 `padding: var(--nav-pad)`，内容区左右边缘即与 `.nav-inner` 重合（个人中心、首页 hero/features/peek/band、角色卡页、创作者主页 `/u/:id`、页脚均已按此）；新增页面不要另写一套宽度。首页 `.peek-grid`（966px）是有意居中的窄内容，不在此列。
- **用户头像统一**：全站头像走 `.bubble-avatar`，形态与「我的主页」的 `.profile-avatar` 一致 —— 正圆、无边框/无阴影、白色粗体首字母；首字母字号挂在容器上，随 `.sm/.lg/.xl` 等比缩放。不要再引入气泡形或带描边/发光的头像。
