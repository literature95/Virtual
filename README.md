# Virtual

## 一、项目介绍

Virtual 是一个**本地优先、跨模型、隐私向**的 AI 角色聊天全栈项目。用户可创建、导入并与 AI 角色进行沉浸式流式对话，同时自由接入任意大模型服务。

核心特色：

| 特色 | 说明 |
|---|---|
| **本地优先** | 数据默认保存在设备本地，不上云，隐私可控、离线可用 |
| **跨模型接入** | 直连 20+ LLM 平台（OpenAI 兼容 / Anthropic / Gemini），支持 BYOK（自带密钥） |
| **自托管后端** | 除模型调用外，所有外部服务走本地后端，后端地址可配置（本机 / 局域网 / 自建服务器） |
| **角色卡系统** | 导入、创建、分享 AI 角色，内置 5 个种子角色与在线角色卡广场 |
| **角色库** | 详情页一键把整张角色卡**完整下载**到本地库，离线亦可调用 |
| **社区互动** | 账号体系 + 帖子/点赞/评论/关注/用户主页，数据落在自托管后端 |
| **多模态对话** | 支持图片输入，转 OpenAI 视觉格式参与对话 |
| **统一品牌视觉** | 深空色 + 三色签名渐变（紫→珊瑚→橙）+ 玻璃拟态，App / Web 双端一致 |

项目定位为「自托管工具」：目标是成为隐私敏感用户与技术爱好者在移动端/桌面端可自持的 AI 角色聊天客户端，而非对标云端 SaaS 的巨型产品。

### 当前版本与下载

| 项 | 值 |
|---|---|
| **App 版本** | **1.0.32+33**（`Virtual_app/pubspec.yaml`；`Virtual_web/public/version.json` 与线上均已同步部署） |
| **最新 Tag** | `v1.0.32`（提交 `a383093`） |
| **GitHub Release** | [Virtual v1.0.32](https://github.com/literature95/Virtual/releases/tag/v1.0.32)（自 v1.0.6 起对外发版，当前 Latest） |
| **官网 APK** | https://virtual.literature95.com/app-release.apk（当前 1.0.32+33，与 GitHub Release 同一产物） |
| **GitHub 资产** | `Virtual-1.0.32-arm64.apk`（63,582,165 B，SHA-256 `4BB247CA…BDAEE6`，与官网 APK 一致） |
| **内置模型** | MiniCPM5-2B heretic Q6_K（2,070,225,632 B，SHA-256 `1FF2BC11…7AE4A`），不随 APK 分发，官网 `models/` 在线下载（断点续传） |
| **PackageName** | `app.bitbear.virtual` |
| **官网** | https://virtual.literature95.com |

> 历史版本说明：GitHub Releases **从 v1.0.6 起建立**，只保证「当前 Latest」可安装（当前为 v1.0.31）。中间开发包（1.0.3～1.0.5）构建产物已覆盖，不再补挂；代码演进见 `main` 提交历史。回滚需求优先用服务器保留的最近 1 份 APK 备份（见故障排查）。
>
> 1.0.32+33 已于 2026-11-28 发布上线：**应用内直接更新**——发现新版本后更新弹窗内直接下载（进度/取消），SHA-256 校验后自动调起系统安装器，不再跳浏览器；首次需授权一次「安装未知应用」。官网 APK 与 GitHub Release（`Virtual-1.0.32-arm64.apk`）同一产物，**63,582,165 B（60.6MB，仅 arm64-v8a）**，sha256 `4BB247CA…BDAEE6`，`versionName=1.0.32 / versionCode=33`。
>
> 1.0.31+32 发布于 2026-11-28 早间：内置模型改为官网在线下载（详见 4.1），APK 63,566,205 B（sha256 `CD2EBB96…C7689F1E`）；上一版 1.0.30+31 为 108,036,733 B（sha256 `A2836882…ADBECC310`）。

### 发版流程（每次上线固定做）

1. **升版本**：改 `Virtual_app/pubspec.yaml` 的 `version: x.y.z+build`（Android 覆盖安装必须提高 `build`），并把 `Virtual_web/public/version.json` 改成同一版本、更新 `notes` / `changes`。
2. **测试**：`flutter test`（App）+ `dart test`（后端）+ `flutter analyze` / `dart analyze`。
3. **构建并同步 APK**（三处一致，勿手拷）：
   ```bash
   cd Virtual_app && flutter build apk --release --target-platform android-arm64
   cd .. && bash deploy/deploy_apk.sh
   ```

   > 仍建议带 `--target-platform android-arm64`（保证 `libapp.so` / `libflutter.so` 只出 arm64；插件 AAR 自带的 armeabi-v7a / x86_64 原生库由 `packagingOptions.jniLibs.excludes` 剔除，安装包从约 108MB 减到约 55MB）。
   > 1.0.31+32 起内置模型走**在线下载**（见 5.1）：APK 不含 `.gguf`；模型文件托管在服务器 `/var/www/virtual/dist/models/`（2,070,225,632 B，上传后勿被 `push_web_dist.sh` 清理——脚本已保留 `models/`），App 端点页断点续传下载。
4. **（若有后端/接口变更）部署后端**：`dart_frog build` 后同步服务器 `build/routes`、`build/lib`、`build/bin/server.dart` 并 `systemctl restart virtual-backend`（JIT 冷启动约 30s）。
5. **（若有 Web 变更）部署静态站**：`cd Virtual_web && npm run build`，再 `bash deploy/push_web_dist.sh`（保留线上 APK）。
6. **Git + GitHub Release**（自 v1.0.6 起）：
   ```bash
   git add -A && git commit -m "release: vX.Y ..."
   git tag -a vX.Y -m "..."
   git push origin main
   git push origin refs/tags/vX.Y:refs/tags/vX.Y
   # 需 gh 登录或 GH_TOKEN；脚本会把 app-release.apk 挂到 Release
   bash deploy/create_github_release.sh   # 按需改脚本内 tag 名
   ```
7. **验收**：官网下载 APK 的**字节数与 SHA256** 与本地产物一致；GitHub Release 标为 Latest 且 asset 大小一致。

## 二、技术栈

| 端 | 技术 | 版本 | 职责 |
|---|---|---|---|
| **Virtual_app** | Flutter / Dart | Flutter 3.47.1 · Dart 3.13.1 | 聊天客户端，功能主体（占约 92% 代码量） |
| **Virtual_background** | Dart Frog（shelf） | dart_frog 1.2.6 · shelf 1.4.2 | 本地 API 服务，端口 `:8080` |
| **Virtual_web** | React + Vite | React 19 · Vite 8 | 官网（首页 + 角色卡 + 登录注册/个人中心/个人主页），端口 `:5173` |

关键依赖：

| 类别 | 依赖 |
|---|---|
| 状态管理 | Provider（6 个 ChangeNotifier：settings/metadata/endpoint/character/chat/**auth**） |
| 路由 | GoRouter（**43 条路由**，ShellRoute 包裹 4 Tab；二级页面走根路由） |
| 网络 | Dio、http（App 直连 LLM 厂商）；Dart Frog/shelf（后端） |
| 本地存储 | SharedPreferences（整表 JSON 持久化，已引 `sqflite` 待启用） |
| 数据库（可选） | PostgreSQL（`postgres` 驱动，未安装自动降级到内存种子） |
| 鉴权 | bcrypt（口令哈希）+ dart_jsonwebtoken（会话 JWT）+ mailer（邮箱验证码） |
| UI 组件 | flutter_markdown、cached_network_image、image_picker、lottie 等 |
| 本地模型 | nobodywho ^6.0.0（Rust/llama.cpp 封装）；本地部署（1.0.30+31 恢复）：**1.0.31+32 起提供内置模型在线下载**（MiniCPM5-2B heretic，Q6_K，约 1.93GB，Apache-2.0，官网托管），端点页一键下载；仍支持自行导入 GGUF（见 5.1） |
| 代码生成 | freezed / freezed_annotation ^3.1.0（2026-11-03 从 2.x 升级以对齐 nobodywho 依赖；项目当前无 `@freezed`/`@JsonSerializable` 使用，无生成物受影响） |
| 设计系统 | `design_tokens.dart` 单一来源（颜色/间距/圆角/字号） |
| 测试 | flutter_test（App）、test（后端）、oxlint（Web） |

架构原则：

1. **除模型调用外**，App 所有外部服务走 `Virtual_background` 本地后端
2. **模型调用**保持 App 直连厂商 API（OpenAI 兼容 / Anthropic / Gemini 三适配器，均 SSE 流式）；「**部署**」型端点（本机 nobodywho）与接入型并存：1.0.31+32 起内置 MiniCPM5-2B 模型由官网在线分发（Apache-2.0，用户显式点击才下载，断点续传、SHA-256 校验），下载后离线运行；也支持用户自备 GGUF
3. **PostgreSQL 可选**：未安装时后端自动降级到内存种子数据

```
┌─────────────────┐         ┌────────────────────┐        ┌────────────┐
│ Virtual_web      │────────▶│                    │───────▶│ PostgreSQL │
│ React 官网       │  5173   │ Virtual_background │        │ (可选)     │
└─────────────────┘         │   Dart Frog :8080  │        └────────────┘
┌─────────────────┐         │                    │
│ Virtual_app      │────────▶│  /api/*            │        ┌────────────┐
│ Flutter 移动端   │ 设置页配 │  /avatars/*        │───────▶│ LLM 厂商   │
│                  │后端地址   │                    │        │ (直连)     │
└─────────────────┘         └────────────────────┘        └────────────┘
```

## 三、文件结构

```
d:\Documents\Desktop\Virtual\
├── Virtual_app/                 # Flutter 客户端（功能主体）
│   ├── lib/
│   │   ├── main.dart            # 入口，MultiProvider 装配
│   │   ├── providers/           # 6 个 ChangeNotifier：auth/settings/metadata/endpoint/character/chat
│   │   ├── services/            # 业务服务层
│   │   │   ├── adapters/        #   LLM 适配器：openai/anthropic/gemini/llm_adapter/nobodywho（+ web stub）
│   │   │   ├── api_service.dart #   模型调用分发（当前仅「接入」型：按 platform 路由）
│   │   │   ├── app_image_cache.dart     #   图片统一缓存：CachedNetworkImageProvider / base64 LRU / FileImage + ResizeImage
│   │   │   ├── retry_policy.dart        #   上游限流重试决策（429/5xx、Retry-After、2/6/15s 退避）
│   │   │   ├── conversation_request_lock.dart # 同一对话串行锁
│   │   │   ├── plot_option_parser.dart  #   剧情选项 JSON/文本三级解析
│   │   │   ├── asr/tts/image_generation/web_search_service.dart  # 已直连实现，未收敛后端
│   │   │   ├── online_character_service.dart   # 在线角色卡（后端 /api/characters）
│   │   │   ├── community_api_service.dart      # 社区：帖子/点赞/评论/关注/用户主页
│   │   │   ├── prompt_service.dart             # 多模态消息组装
│   │   │   └── ...（preset/lorebook/regex/plugin/backup/import/export 等，共 34 个服务文件）
│   │   ├── models/              # 14 个数据模型：character/chat_message/conversation/endpoint/
│   │   │                        #   lorebook/persona/preset/regex_rule/plugin/chat_theme/
│   │   │                        #   app_metadata/agent_run/banner_item/community_post
│   │   ├── views/               # 按域分目录（character/chat/home/discover/profile/settings/
│   │   │                        #   endpoint/lorebook/preset/regex/plugin/theme/more/
│   │   │                        #   onboarding/debug/common）
│   │   │                        #   common/ 含 cached_app_image（统一图片组件 + 预加载器）
│   │   │                        #   discover/ 含 user_profile_page + post_detail_page
│   │   ├── route/               # GoRouter，43 条路由，ShellRoute 包裹 4 Tab
│   │   ├── config/              # app_feature_flags.dart（localDeployEnabled = true）
│   │   ├── theme/               # design_tokens（唯一来源）+ app_theme（浅/深双主题）+ tavo_brand
│   │   ├── data/                # app_database.dart（SharedPreferences 持久化）
│   │   └── utils/               # image_data / random_order / multi_select 等工具类
│   ├── android/app/src/main/    # APK 不含 GGUF；本地模型由端点页在线下载/导入到 App 私有 models/ 目录
│   └── test/                    # 35 个测试文件（296 例：角色卡/PNG/世界书/角色库/社区/设置/
│                                #   Provider 注册/对话菜单与背景/立绘背景/限流重试/图片缓存/多选/标签筛选/GGUF 导入/提示词模式）
│
├── Virtual_background/          # Dart Frog 后端（端口 8080）
│   ├── routes/
│   │   ├── _middleware.dart     # 全局 CORS 中间件
│   │   └── api/                 # 23 个 API 路由文件 / 26 个端点：health/metadata/app-info/banners、
│   │                            #   characters(index,[id],[id]/export)、
│   │                            #   auth(send-code/register/login/me/change-password/reset-password)、
│   │                            #   users([id],me)、posts(index,[id],[id]/like,[id]/comments)、
│   │                            #   follows(index,[userId])、banners、avatars/[file]、uploads/[file]
│   ├── lib/
│   │   ├── config.dart          # 环境配置（DB/SMTP/JWT，全部走 env + --dart-define）
│   │   ├── auth_service.dart    # bcrypt 口令、JWT 签发校验、验证码
│   │   ├── avatar_url.dart      # 立绘 URL 解析器（相对路径 → 按请求来源补全）
│   │   ├── character_card_mapper.dart # 角色卡映射/校验/共享 upsert SQL
│   │   ├── community_mapper.dart      # 社区帖子 行→JSON 的**唯一**映射入口
│   │   ├── path_param.dart      # 路径参数解码（dart_frog 不解码 %XX）
│   │   └── database/            # db.dart（连接 + 降级）+ seed.dart（5 个种子角色）
│   ├── tool/import_cards.dart   # 角色卡批量导入（PNG/JSON → PG upsert + 立绘落盘）
│   ├── e2e_test.py              # 端到端脚本（28 项，覆盖注册→发帖→评论→关注→资料→改密→重置）
│   ├── public/avatars/          # 5 张本地立绘（char-001~005.jpg）
│   ├── serve.ps1                # 单端口预览启动器（含 App 壳禁缓存补丁）
│   └── test/                    # 7 个测试文件（73 例）
│
├── Virtual_web/                 # React 官网（端口 5173）
│   └── src/
│       ├── api/client.js        # API 封装（含 JWT token 管理）
│       ├── state/auth.jsx       # 登录态（AuthProvider，/api/auth/me 启动校验）
│       ├── lib/charaCard.js     # 角色卡解析/导出复用逻辑
│       ├── pages/               # Home / Characters / Login / Register / Account / UserProfile
│       ├── App.jsx / App.css    # 入口（顶栏登录态 + GitHub 入口）+ 深空设计系统
│       └── assets/              # 静态资源
│
├── docs/                        # 项目分析与战略评估文档
├── .github/workflows/ci.yml     # CI：App analyze+test / 后端 analyze+test / Web lint+build
└── README.md
```

## 四、各端功能与计划

### 4.1 Virtual_app（Flutter 客户端）

**已实现：**

| 功能域 | 说明 |
|---|---|
| 导航 | **4 Tab 主导航（首页/发现/角色/我的）**，窄屏 NavigationBar / 宽屏 NavigationRail；GoRouter **43 条路由**。二级页面全部注册为根路由（无底部导航），入口一律 `push`；有返回箭头的页面按系统返回回上一级，仅根页面退出 App。会话详情走独立路由 `/chat/:id`，但导航高亮归入「角色」Tab |
| 首页 | 在线角色卡广场：后端 `/api/characters` 拉取 + 分类过滤 chips + 搜索；**顶栏一行**为「搜索框 : 分类按钮 = 4 : 1」、高 40dp、左右留白 5dp，无抽屉、无 "Virtual" 字标；分类按钮进入**标签筛选页**（四组词表、同组并集/跨组交集）；竖版封面卡（0.62 比例、照片铺满、2~3 列网格，已导入角色带角标）；点击卡片 → 详情页 → 幂等导入 → 直达对话（已聊过则回原对话） |
| 对话 | 会话列表（搜索/置顶/长按菜单：重命名/置顶/删除）；聊天页流式输出；**剧情选项与继续生成**：最后一条 AI 回复下方「生成选项 / 换一批 / 继续」（显式触发、不自动请求）；「继续」写入隐藏用户消息（`isHidden=true`，界面不渲染但仍入库并进入 Prompt）；隐藏消息导出时标注；右上角**三点下拉菜单**：角色信息 / 对话背景 / 导出为 Markdown / 模型信息 / 清空消息 |
| 对话背景 | 按**对话**维度设置聊天页背景：**角色 PNG 立绘全屏**（默认开启，可关闭）/ 内置渐变预设（8 款）/ 图片直链 / 本地图片 + 不透明度 + 模糊四档；立绘优先，缺失时自动回落到渐变或图片；立绘之上叠加**可调黑色遮罩**（`portraitScrimOpacity`，0–85%，默认 55%）保证气泡可读。**复用主题表 `ChatTheme`**（id 由对话 id 派生 `conv-bg-<convId>`），不新增数据表、不改 `Conversation` 模型；删除对话时连带清理 |
| 角色信息 | 从对话页菜单进入的**只读**本地角色档案：立绘 / 简介 / 性格 / 场景 / 开场白 / 备选开场白 / 示例对话 / 系统提示 / 元信息。与在线卡详情页（`/home/character/:id`）互补 —— 这里展示的就是**真正参与 prompt 组装**的那份本地卡，便于排查 OOC |
| 角色 | 顶栏**单行**「**角色 / 历史**」两分段（收藏分段已移除）+ 搜索图标 + ⋮ 菜单（角色管理 / 上传 / 创建角色卡；**三选一**：新建 / 从文件导入 / 从 URL 导入，均只进**本地角色库，不上传**）。**角色**=角色库（3 列网格，**图下标题**统一卡片样式 `style: below`）；**历史**=会话列表（同一卡片组件）；长按进入**批量多选**（已选 N 项 / 全选 / 置顶 / 删除 / 取消，删除二次确认）；**新建/导入的角色自动进角色库**（幂等），首页在线卡需详情页点「加入角色库」。角色卡导出 —— **唯一格式为 PNG**（内嵌 CCv3 全字段与 `character_book` 世界书） |
| 社区 | 发现页社区信息流：帖子列表（分类 chips + 搜索）、点赞、评论（**正序分页** + 乐观插入并失败回滚）、关注/取关、点作者头像进**用户主页**、点卡片进**帖子详情**、点角色卡直达角色详情 |
| 世界书 | **Lorebook 管理 —— 唯一格式为 JSON**：导入自动识别 SillyTavern World Info（`entries` 为对象）/ CCv3 `character_book`（`entries` 为数组）/ 本 App 导出格式；导出为 SillyTavern 形态，便于跨前端交换 |
| 模型接入 | **接入 + 部署并存**（1.0.31+32 起提供内置模型 MiniCPM5-2B heretic 在线下载，端点页一键获取；也支持自行导入 GGUF）。接入型：OpenAI 兼容 20+ 平台 / Anthropic / Gemini 三适配器，均 SSE 流式，已解析思维链字段。上游 429/500/502/503/504 按 `Retry-After` 或 **2/6/15s ±20%** 退避，最多 4 次尝试（首次 + 3 次重试）；同一对话经 `conversation_request_lock` 串行（见下「端点接入/部署」） |
| 图片 | 统一 `AppImageCache` + `CachedAppImage`：http 走共享磁盘缓存（**400 张 / 30 天**）、base64 LRU 24 条、本地文件走 `FileImage`；按「显示宽 × DPR」降采样（上限 4096）；150ms 淡入 + 骨架占位；预取并发 2 |
| 多模态 | 图片输入（≤4 张，预览条可删除），转 OpenAI 视觉格式（data URL）。**上传策略（2026-09-14）**：只有**最新一条用户消息**的图片随请求上传；历史消息中的图片一律降级为 `[图片]` 文本占位，不重复上传（未来图片生成走「最新对话文本 + 图片」同一口径） |
| 发现 | **社区聚合页**（推荐 / 发现 / 关注 三 Tab，底栏进入默认「发现」）：发现 Tab 为竖向角色卡流（点卡进详情，点赞/转发为本地状态）；推荐/关注为后端帖子流；**首屏只发 1 个请求**（`/api/characters`），社区数据切到对应 Tab 才懒加载；客户端首批渲染 12 张、滑动追加；预取下一张（`lookahead=1`）；下拉刷新才随机重排 |
| 我的 | 头像/昵称/ID + 我的角色卡计数 + API 接入/主题外观/插件/更多；**资料编辑**（昵称/简介/头像）与**修改密码** |
| 设置 | 后端地址配置、语言切换（跟随系统/简中/English/日本語）、数据迁移（JSON 导出导入） |
| 设计系统 | `design_tokens.dart` 单一来源 + 浅/深双主题 + 星空背景/玻璃拟态，与 Web 端统一 |

**端点接入/部署（1.0.30+31 恢复；1.0.31+32 起内置模型在线下载）**：`LlmEndpoint.mode` 的 `接入` / `部署`
两型并存，`AppFeatureFlags.localDeployEnabled = true`，**提供内置模型 MiniCPM5-2B heretic（Q6_K，2,070,225,632 B，Apache-2.0）官网在线下载**：

| 项 | 当前实际状态 |
|---|---|
| 新建/编辑端点 | 「接入 / 部署」SegmentedButton 可切换；部署型隐藏 baseUrl/apiKey/平台/连接测试，显示模型文件、提示词模式与推理参数（上下文/最大输出/温度/GPU 层数/线程数/重复惩罚） |
| 模型来源 | ① 内置下载：端点页「下载内置模型」→ dio 流式下载官网 `models/` 下的 MiniCPM5-2B heretic 到 `getExternalFilesDir(null)/models/`（断点续传、进度/取消、空间预检、字节 + SHA-256 双校验、原子改名）→ 回填路径；② 自行导入 `.gguf`（`file_picker` + SAF，无需存储权限）→ 校验 GGUF 头 → 流式复制同目录 → 回填路径；也支持手填 adb 已推送的绝对路径 |
| 模型管理 | 显示是否存在 + 字节数；更换 / 删除（二次确认，只删 App 目录内文件，外部路径只提示不代删）；内置模型删除后可重新下载 |
| 已存在的部署型端点 | 恢复可推理；`chat_provider` 的「本地部署已停用」守卫已移除 |
| 模型打包 | APK 内 `*.gguf` = 0：模型仅托管在官网 `/models/`，用户显式点击才下载（无后台静默下载），下载后离线运行 |
| 提示词模式 | 部署端点可选 **精简（默认，≤2B）/ 完整（≥3B）**；精简 = 压缩角色卡 + 最近 4 轮 + 本轮指令，完整 = 云端同源的完整角色卡 + 世界书 + 历史裁剪 |
| APK 体积 | 不含模型：仅保留 arm64-v8a 原生库，1.0.31+32 约 **55MB**（1.0.30+31 为 108,036,733 B）；模型 1.93GB 走官网在线下载 |
| 云端对话路径 | 不受影响：完整角色卡 + 世界书 + `PromptService.assembleSystem` 两遍拼装 + `ContextWindowService.trim` |

导入流程、两档模式差异与失败提示见 [`Virtual_app/README.md` 5.1](Virtual_app/README.md#51-本地部署已恢复2026-11-06-103031)。
Web 端保留 nobodywho stub：可编译，但部署型明确提示「不支持本地模型导入/推理」。

**格式约定（项目级，非可选）：角色卡用 PNG，世界书用 JSON。**

**角色卡导入来源支持矩阵：**

| 来源 | 形态 | Web | 桌面 | 移动 |
|---|---|---|---|---|
| PNG 卡片 | `tEXt` / `zTXt` / `iTXt` 中的 `chara` / `ccv3`（base64，规范形态；压缩块自动 zlib 解压） | ✅ | ✅ | ✅ |
| URL 直链 | 按字节拉取后走统一识别入口，**JSON 与 PNG 直链均支持**（自动识别，见 `CharacterImportService.importBundleFromUrl`） | ✅ | ✅ | ✅ |
| 本地文件 | 角色库 `+` 菜单「从文件导入」：JSON / PNG 同一入口（`importBundleFromBytes` 回退链） | ✅ | ✅ | ✅ |

**角色卡导出**：统一 PNG —— 写入 `chara` 与 `ccv3` 两个 `tEXt` 块（值同为
`base64(UTF-8 CCv3 JSON)`）。底图取角色立绘，无立绘时生成品牌色占位图；
`data:` URL 头像会被剥离为 `"none"`，避免同一张图在卡内存两遍。

**对话背景（项目级约定）**：背景值统一存在 `ChatTheme.backgroundImage` 这一个字符串字段里，
用前缀区分来源 —— `preset:<id>` = 内置渐变，`http(s)://…` = 图片直链，其余 = 本地文件路径
（Web 端无法渲染本地文件，自动降级为空，不抛异常）。归属关系由**对话 id 派生的固定主题 id**
`conv-bg-<conversationId>` 表达：主题存在即设过背景。渲染入口只有
`views/chat/chat_background.dart` 的 `ChatBackgroundLayer`，聊天页与设置页预览共用，避免两处效果不一致。
**不要**给对话背景写 `isActive: true` —— 那是「全局生效主题」的标记，会被 `getActiveTheme()` 抢走。

**角色立绘背景（1.0.28+29）**：`ChatTheme.useCharacterPortrait`（默认 true）与
`portraitScrimOpacity`（默认 0.55，clamp 0–0.85）两个新字段控制。立绘取
`Character.avatarPath`（PNG 卡面的 http / base64 data URL / 本地文件），先用
`ChatBackgroundLayer.usablePortraitPath` → `AppImageCache.providerFor` 判定可渲染，
再由 `ChatBackgroundLayer` 以 `BoxFit.cover` + `Alignment(0, -0.25)` 铺满全屏，
按「屏宽 × DPR」解码一次并复用 Flutter image cache。优先级：**立绘 > `backgroundImage`**；
立绘不可用或开关关闭时自动回落。老数据（无新字段）按「有自定义背景 → false、无背景 → true」
兼容，避免覆盖用户已选的渐变/图片。

**Provider 注册（项目级约定）**：`AppDatabase` 是**全局单例**，在 `main()` 里创建后必须
经 `ChangeNotifierProvider<AppDatabase>.value` 注册进 Provider 树，否则所有用到
`context.read<AppDatabase>()` 的页面（角色编辑 / 角色管理 / 世界书 / 预设 / 正则 / 备份，
共 9 个页面）都会在运行期抛 `ProviderNotFoundException`。

这类缺陷**没有编译错误、没有 lint 提示**，且角色编辑页是在 `addPostFrameCallback`
里读取的 —— 异常发生在 `setState(_isLoading = false)` **之前**，界面于是永久停在转圈上，
表现为「点创建角色没反应」。回归测试 `test/app_providers_test.dart` 用两道防线钉死：
① 逐类型断言 Provider 树里都取得到；② 真正 pump 一次「新建角色」页，断言它渲染出表单
而不是一直转圈。注意必须用 `ChangeNotifierProvider` 而非普通 `Provider` —— 后者会触发
provider 的 `debugCheckInvalidValueType` 断言。

**「加入角色库」语义（项目级约定）**：不是加一个引用，而是把**整张卡下载到本地库**，
之后离线亦可调用。两个后端接口字段量不同，必须注意：

| 接口 | 返回字段 |
|---|---|
| `GET /api/characters`（列表） | **仅 9 个精简字段**（无 personality / scenario / exampleMessages / systemPrompt） |
| `GET /api/characters/:id`（详情） | **完整卡**（含上述全部 + alternateGreetings / creatorNotes / extensions / characterBook） |

因此入库前必须判断是否为完整卡，否则本地只会存到一个「壳」，模型必然 OOC。
另有一个易踩的坑：详情页的角色 id 是**后端卡 id**，而角色库存的是**本地角色 UUID**，
二者命名空间不同 —— 任何「在线实体 → 本地集合」的收录动作都必须先经
`findBySourceId(...) ?? 下载完整卡` 归一化为本地 id，**不能直接拿列表接口的 id 入库**
（否则会表现为「点了加入但库里还是空」。回归测试见 `test/character_shelf_test.dart`）。

**世界书导入/导出**：统一 JSON。导入自动识别三种形态（SillyTavern World Info /
CCv3 `character_book` / 本 App 导出），导出为 SillyTavern World Info 形态。
注意 SillyTavern 与 CCv3 的同名字段语义不同（`disable` 与 `enabled` 相反、
`position` 是整数 0..4），照搬会**静默**出错 —— 映射表见文档第九节。

已知不支持：JPEG / WEBP 内嵌卡片（存量卡片几乎全是 PNG）、chub.ai 网页链接
（其公开下载 API 已废弃，需先在页面点 Download 拿到文件）。
若一块卡片同时带 `chara` 与 `ccv3` 且内容不一致，取 `spec` 版本更高的一方，
避免丢掉 V3 独有字段。

**上下文编译两遍拼装（2026-09-14）**：发送/重新生成时先经
`PromptService.assembleSystem` 拼出**完整 system 文本**（预设 + 世界书块 +
角色全字段 + 示例对话），用真实文本估算 token（`estimateSystemTokens`，含
beforeUser/afterUser 块与余量）→ `ContextWindowService.trim` 裁剪历史 →
`buildMessages(assembled:)` 复用第一遍结果（世界书只选一次）。替代旧的
「字段长度累加」估算——旧法漏掉预设/世界书/示例对话三个大头，长对话必超窗。
开场白在插入消息列表时经 `resolvePersona` 链渲染 `{{user}}` 等宏并落库。
回归测试 `test/context_assembly_test.dart`（8 例）。
容器布局、写入规范与世界书字段映射见 `docs/character-card-schema.md` 第八、九节。
卡片疑似有问题时：

```bash
# 看某张 PNG 到底有哪些 chunk（块级取证）
python Virtual_app/tool/inspect_card_png.py <文件.png>
# 逐张诊断，或对整库做回归（输出成功率 / 关键字分布 / 失败清单）
dart run Virtual_app/tool/card_png_probe.dart <文件或目录>
```

**待实现：**

- [ ] **角色库完全离线**：当前 `avatarPath` 存的是后端 URL，立绘仍是网络图，断网时角色库卡面无图（仅占位）。要做到完全离线需把立绘字节也下载到本地（Web 端需另想持久化手段）
- [ ] 消息存储由 SharedPreferences 整表 JSON 迁移到 SQLite（`sqflite` 已引入未启用，解决长会话性能悬崖）
- [ ] 国际化补全 `.arb` 文件（当前仅框架级，业务文案硬编码中文）
- [ ] 决定 TTS/ASR/图片生成/联网搜索是否收敛到后端（App 侧已直连实现，视统一计费需求而定）

### 4.2 Virtual_background（Dart Frog 后端）

**已实现（25 个路由文件 / 33 个端点）：**

| 端点 | 用途 |
|---|---|
| `GET /api/health` | 健康检查 |
| `GET /api/metadata` | App 元数据（顶级数组，`api-secret` 仅在编译期注入时下发） |
| `GET /api/app-info` | 应用介绍/下载信息 |
| `GET /api/banners` | 首页轮播位（无数据时返回空数组，App 不渲染轮播） |
| **角色卡** | |
| `GET /api/characters` | 角色卡列表（**精简 9 字段**，见 4.1 的说明） |
| `GET /api/characters/:id` | 角色卡详情（**完整 CCv3 字段** + `characterBook` 世界书原样下发） |
| `POST /api/characters` | **发布角色卡**（multipart：`card`=角色卡 JSON、`avatar`=立绘文件；按 `id + character_version` upsert，同版本覆盖、换版本新增一行；卡内 `avatar: "none"` 占位值归一化为 NULL；可选 `X-Api-Token` 鉴权） |
| `GET /api/characters/:id/export` | 导出角色卡（CCv2 完整包；上传过的角色由 `raw_card` 原样吐回，保证上传=导出） |
| **账号** | |
| `POST /api/auth/send-code` | 发送邮箱验证码；`purpose=register\|reset` 两种用途在 `email_codes` 按 `(email,purpose)` 隔离 |
| `POST /api/auth/register` | 注册，返回 JWT 与用户 id |
| `POST /api/auth/login` | 登录，返回 JWT |
| `GET /api/auth/me` | 当前登录用户资料（含 `bio`） |
| `POST /api/auth/change-password` | 改密（需校验旧密码） |
| `POST /api/auth/reset-password` | 用验证码重置密码（`purpose=reset`） |
| `GET /api/users/:id` | 用户主页：`postCount`/`followerCount`/`followingCount`/`isFollowing` + TA 的帖子列表 |
| `PATCH /api/users/me` | 更新资料（昵称/简介/头像）；**只更新 body 中显式出现的键**（不传=不动，`avatarUrl:""`=清空） |
| **社区** | |
| `GET /api/posts` | 帖子列表；`?community=` 分类过滤、`?following=1` 只看已关注作者 |
| `POST /api/posts` | 发布帖子（需登录）；`community` 缺省落回「综合」 |
| `GET /api/posts/:id` | 帖子详情，额外返回 **`isFollowingAuthor`**（当前用户是否关注作者） |
| `POST /api/posts/:id/like` | 点赞 / 取消点赞（切换），返回最新 `liked` / `likes` |
| `GET /api/posts/:id/comments` | 评论列表（**时间正序**，`?limit=&offset=` 分页，供前端上滑加载更早评论） |
| `POST /api/posts/:id/comments` | 发表评论（需登录） |
| `GET /api/follows` | 我的关注列表 |
| `POST /api/follows/:userId` | 关注 / 取关（切换） |
| **委托订单（交易底座）** | |
| `GET /api/orders` | 订单列表（`?status=` 过滤、`?mine=buyer|creator`、`?r18=1|0` 分级、`?buyerId/creatorId`、`?limit=&offset=` 分页，返回 `{items,total,hasMore,…}`） |
| `POST /api/orders` | **发布委托**（需登录；校验买家 `coin_balance`，足够则扣除并等额转入 `coin_frozen` 托管冻结，不足返回 402） |
| `GET /api/orders/:id` | 订单详情 |
| `PATCH /api/orders/:id` | 状态流转（接单/交付/确认完成/取消）或修改需求（仅买家、仅待接单；改预算按差额补冻结/退回）；写响应带调用者最新余额 |
| `DELETE /api/orders/:id` | 删除委托（仅买家；待接单删除先退回托管款，已取消可直接删） |
| **静态资源** | |
| `GET /api/avatars/:file` | 内置角色立绘（jpg/png/webp 白名单，1 天缓存） |
| `GET /api/uploads/:file` | 用户上传立绘（同白名单与 CORS 处理） |

其他能力：全局 CORS 中间件；PostgreSQL 可选 + 失败降级内存种子（5 个角色，空库首次启动自动灌入）；角色卡 schema 已对齐 App 的完整角色模型（`characters` 表 27 列，含幂等增量迁移，**复合主键 `(id, character_version)`** 支持多版本）；社区表 `users`（含 `bio`）/ `email_codes` / `community_posts` / `post_likes` / `follows` / `post_comments`；**中文（非 ASCII）id 全链路可用** —— `slugify` 保留汉字，详情/导出路由对路径参数补解码（dart_frog 不解码，Dart `Uri.path` 也只归一化 ASCII 转义），立绘文件名对非 ASCII id 追加 FNV-1a 短哈希以免不同中文名同版本互相覆盖；立绘本地化（存相对路径，响应时按请求来源补全绝对 URL，App/Web 零改动）；api-secret 与 PUBLISH_TOKEN 编译期外置（`String.fromEnvironment`）；**交易底座**：`users.coin_balance/coin_frozen`（注册自动赠送 100，与「虚拟号」同级）+ `orders` 委托表，状态机与资金规则集中在 `lib/order_rules.dart`，所有写操作单事务 + 条件 UPDATE 保证并发安全（发委托校验余额并冻结、取消退回、完成划款给创作者）；**96 个单元测试**（9 个文件）+ `e2e_test.py` **28 项**、`e2e_orders_test.py` **85 项**端到端（注册 → 发帖 → 评论 → 关注 → 用户主页 → 帖子详情 → 关注列表 → 改资料 → 改密 → 验证码重置；订单全流程含并发抢单与账目守恒）。

**帖子 JSON 的唯一映射入口**：三个端点（列表 / 详情 / 用户主页帖子列表）共用
`lib/community_mapper.dart` 的 `postJsonFromRow()`。历史上三处各写一份映射曾导致
「列表页评论数恒为 0」这类**不抛异常的字段漂移**，故集中一处并配单元测试。

**批量导入角色卡（PNG / JSON → 数据库）**：`tool/import_cards.dart` 把角色卡批量灌入 PostgreSQL，与 `POST /api/characters` 同一条 mapper/upsert 链路。**PNG 卡片**会解析其 `tEXt`/`zTXt`/`iTXt` 文本块取出内嵌卡片数据，并把**卡面图像本身落盘为立绘**（`public/uploads/`，命名与上传协议一致），App 的角色墙据此显示头像：

```bash
cd Virtual_background
# 单张卡试跑：只解析，不落库不落盘
dart run tool/import_cards.dart "/路径/xx.png" --dry-run
# 卡库批量导入（PNG 卡库通常需要递归）
dart run tool/import_cards.dart "/路径/卡库" --recursive
```

选项：`--recursive` 递归子目录 · `--limit=N` 限量 · `--batch-size=N` 每事务条数（默认 100） · `--no-avatar` 不落盘立绘 · `--avatar-dir=PATH` · `--id-from=name|file`（默认 `name`，取卡内 name 的 slug 并保留中文） · `--dry-run`。批量事务 + 坏行隔离，同 `(id, character_version)` 覆盖，可重跑幂等；同名不同卡会互相覆盖，运行结束会报告重复计数（此时建议 `--id-from=file`）。

注意：`GET /api/characters` 列表接口尚无分页，单次导入建议控制在几千张以内（万级会拖垮 App/Web 列表加载）。

发布协议设计见 [`docs/character-publish-design.md`](docs/character-publish-design.md)。

**待实现：**

- [ ] **列表接口分页不统一**：`posts/[id]/comments` 已有完整 `?limit=&offset=`，但 `GET /api/posts` 是硬编码 `LIMIT 100`（会静默截断）、`GET /api/characters` **无任何 LIMIT**（全量返回）、`GET /api/follows` 无分页 —— 建议统一为 `?limit=&offset=` 并补 `hasMore`
- [ ] 写接口补全：`PUT/PATCH/DELETE /api/characters`（POST 已支持；改删与版本历史列表待加）
- [ ] 基础鉴权：`X-Install-Token` 自签 token 校验（当前仅 POST 支持可选 `X-Api-Token`）
- [ ] Docker Compose 部署模板（PostgreSQL + 后端 + 数据卷）
- [ ] 部署文档 `docs/deploy.md`（一键启动、升级、备份）
- [ ] `metadata` 端点查询参数（`?ch=&lc=&pf=`）实际生效
- [ ] 路由层测试：`posts`/`follows`/`comments`/`users` 的核心逻辑目前靠 `e2e_test.py` 覆盖；纯函数已抽出并有单测（`community_mapper.dart`），路由 handler 级测试需先做数据库注入改造

### 4.3 Virtual_web（React 官网）

**已实现：**

- 官网首页：Hero 区（左文右机不对称布局 + 漂浮玻璃胶囊 + CSS 手机 mockup）+ 角色卡预览 + 应用介绍
- 角色卡浏览页：后端 `/api/characters` 拉取 + 沉浸式图片卡 + 详情弹窗；上传按钮接登录态（未登录先跳登录）
- 账号体系（2026-11-28 起）：登录 / 注册（邮箱验证码，与 App 同一账号库）/ 个人中心 / 用户主页（动态流），见 `Virtual_web/README.md`
- **委托广场 `/orders`（2026-11-28）**：待接单委托的暗黑卡片流（搜索 / 模型 / SFW-R18 筛选、详情层接单）+ 顶栏「发布委托」全局弹窗（发委托冻结托管、余额不足提示充值），见 `Virtual_web/README.md`
- 深空设计系统：近黑深空 `#0e0e0e` + 星空闪烁 + 三色签名渐变 + 楷体 display 字体
- 顶栏「下载 App」左侧 GitHub 图标入口（`App.jsx` 内联 SVG，链接 `https://github.com/literature95/Virtual`，新窗口打开；移动端同样可见）
- `/api` 代理到后端 `:8080`

**待实现：**

- [ ] 角色卡管理后台
- [ ] 接口离线降级数据（后端不可用时角色区隐藏、下载按钮回退为 `#`）
- [ ] 补充更多角色立绘（当前 5 个）

### 4.4 后续计划（按优先级）

| 优先级 | 阶段 | 内容 |
|---|---|---|
| 短期 | 接口一致性 | 列表接口统一分页、角色库离线立绘本地化、路由层测试的数据库注入改造 |
| 中期 | 存储与质量 | SQLite 替换 SharedPreferences、国际化 `.arb` 补全、后端写接口补全与部署模板 |
| 长期 | 能力收敛 | TTS/ASR/图片生成/联网搜索代理到后端（若需统一用量统计）、Web 角色卡管理后台、CI/CD + Release 签名、金币充值/支付通道与订单争议流程 |

## 五、快速启动

### 1. 启动后端（先启动，App 和 Web 都依赖它）

```bash
cd Virtual_background
dart pub get
dart_frog dev --port 8080
# ✅ http://localhost:8080
```

用量追踪密钥（可选，默认不下发）：通过编译期变量注入，未提供时 `/api/metadata` 不含 `api-secret` 条目，App 自动禁用追踪：

```bash
# dev 模式
dart_frog dev --port 8080 --dart-define=API_SECRET_KEY=xxx --dart-define=API_SECRET_IV=yyy
# 或直接运行构建产物（JIT 模式下 -D 生效）
dart -DAPI_SECRET_KEY=xxx -DAPI_SECRET_IV=yyy build/bin/server.dart
```

邮箱验证码（可选）：未配置 SMTP 时验证码走控制台降级输出，注册/改密/重置流程仍可完整跑通：

```bash
# PowerShell
$env:SMTP_HOST='smtp.qq.com'; $env:SMTP_PORT='465'
$env:SMTP_USER='you@qq.com'; $env:SMTP_PASS='授权码'
```

生产部署请固定 `JWT_SECRET`（未配置时每次启动随机生成，重启后所有登录态失效）。

App 侧登录会话持久化在 SharedPreferences（键 `auth_session`），启动时经 `AuthProvider.validateSession` 调 `GET /api/auth/me` 校验：token 失效（401）自动清除登录态（「我的」页回到「点击登录 / 注册」）；网络不通时保留会话（离线不丢登录态）。回归测试 `test/auth_session_validation_test.dart`。

### 2. 启动 Web 官网

```bash
cd Virtual_web
npm install
npm run dev
# ✅ http://localhost:5173  （已配置 /api 代理到 8080）
```

### 3. 启动 Flutter App

```bash
cd Virtual_app
flutter pub get
flutter run
```

App 首次启动后，进入 **设置 → 后端地址**，默认 `http://localhost:8080`，可改为：
- 真机调试：`http://<电脑IP>:8080`（如 `http://192.168.1.145:8080`）
- 自定义部署服务器地址

## 六、故障排查

| 问题 | 解决 |
|---|---|
| 后端启动报错 `StdinException` | Windows 终端不影响 HTTP 服务，看 "Running on http://localhost:8080" 即可 |
| 非交互 shell 下 `dart_frog dev` 报 mason `BricksJson.rootDir` 空指针 | 沙箱/CI 环境缺 `APPDATA` 变量，设置 `MASON_CACHE=<任意目录>` 即可；仍异常时改用 `dart_frog build` + `dart build/bin/server.dart` |
| 后端连接 PostgreSQL 失败 | 正常降级到内存数据，控制台会显示 "degraded to memory" |
| App 元数据加载失败 | 自动回退 `assets/metadata_default.json`，无网也能跑 |
| 对话一发送就报 `type 'Utf8Decoder' is not a subtype of type 'StreamTransformer<Uint8List, String>' of 'streamTransformer'` | dio 的 `ResponseBody.stream` 运行时类型是 `Stream<Uint8List>`，在其上调用 `.transform(utf8.decoder)` 会因泛型实参不匹配被运行时检查拒绝（`as Stream<List<int>>` 无法规避，它只改静态类型）。必须用 `utf8.decoder.bind(stream)`；已抽为 `decodeSseLines()` 统一实现，回归见 `test/sse_decode_test.dart`（含反例固化） |
| 报 `request reached max organization concurrency: N, please try again after X seconds` / `Too many requests for this free model` | 上游账号并发额度占满（同一 API Key / 免费模型档同时只允许 N 个请求，常见 N=1）。客户端按 `Retry-After`（无则 2s / 6s / 15s ±20% 退避）自动重试 3 次，且同一对话串行、快速连点第二次会被拦截；仍失败时说明额度被其它会话/进程占用，等待或换 Key / 换模型 / 换端点。详见 `Virtual_app/README.md`「4.1 上游限流与重试」 |
| Web `npm run dev` 启动但 API 404 | 确认后端 8080 端口已启动 |
| 用户下载到的 App 仍是旧版本 | App 分发包有**三处**（构建产物 / `Virtual_web/public/` / 服务器 `/var/www/virtual/dist/`），必须同步。用 `bash deploy/deploy_apk.sh` 一键同步 + 三层哈希校验，勿手动 `cp`。对外分发以 **GitHub Release Latest** 与官网 APK 为准 |
| 服务器磁盘被 APK 备份占满 | 单个 APK 约 **103MB**（1.0.30+31 本地构建 108,036,733 B；线上 1.0.27+28 为 108,003,841 B）。`deploy_apk.sh` 已固化「只保留最近 1 份备份」（`VIRTUAL_KEEP_APK_BACKUPS` 可调），勿手动无限制 `cp` |
| 小屏/后端不可达时进入发现页报 `RenderFlex overflowed` | 错误态曾用固定 `Column` 展示完整 `DioException` 文案；1.0.29+30 已改为 `SingleChildScrollView`（角色流 `character_discover_feed` 与帖子流 `discover_page._ErrorState`），内容超高可滚动 |
| 部署型端点导入模型后提示「文件不存在」 | 手填路径必须是设备上真实存在的绝对路径；App 只复制用户通过选择器选中的文件，外部路径不代校验、不代删。导入成功后建议直接使用自动回填的路径 |
| 改了后端代码但接口行为没变 | `dart_frog build` 后运行时实际加载 `build/routes/**` 与 `build/lib/**` 副本，只改项目根目录可能不生效；需同步两份并 `systemctl restart virtual-backend`（JIT 冷启动约 30s，期间 502 属正常） |
| 想确认线上某文件是否存在，返回 200 却不对 | 站点是 SPA，nginx 对不存在的路径会回退到 `index.html` 并返回 **200**，状态码不能作为存在性判据；必须比对文件内容哈希 |
| 真机 App 连不上后端 | 改设置页后端地址为 `http://<电脑局域网IP>:8080` |
| 重新部署后 App 仍是旧界面 | App 壳文件（`/`）与 `main.dart.js` 必须带 `cache-control: no-cache`。`dart_frog build` 会重新生成 `build/bin/server.dart` 而**冲掉**该补丁，需按 `serve.ps1` 第 2.5 步重打。检查：`curl -sI http://localhost:8080/ \| grep -i cache-control` |
| `flutter build web` 报 `errno 183`（字体复制冲突） | `pubspec.yaml` 里手动内置的 `fonts/materialicons-regular.otf` 与 Flutter 内置 `MaterialIcons-Regular.otf` **同路径**（Windows 大小写不敏感），构建产物目录中二者争抢同一文件名。清理 `build/web` 后重建即可缓解；根治见「相关文档」的已知问题说明 |

## 七、相关文档

| 文档 | 内容 |
|---|---|
| `docs/character-card-schema.md` | 角色卡字段映射（CCv2/v3 → App）、`mes_example` 说话人解析规则、世界书映射、Prompt 组装顺序、密度护栏 |
| `docs/character-publish-design.md` | 角色卡发布协议设计（multipart 字段、鉴权、upsert 语义） |
| `docs/project-analysis-2026-09-08.md` | 全项目架构分析与技术债清单 |
| `docs/github-release-v1.0.27-2026-11-05.md` | v1.0.27 发布记录（commit/tag/Release/asset 校验） |
| `docs/image-loading-cache-report-2026-11-05.md` | 图片缓存与降采样改造报告（1.0.25+26） |
| `docs/discover-loading-2026-11-05-report.md` | 发现页加载优化报告（1.0.27+28） |
| `docs/ui-polish-2026-11-05-report.md` | 首页顶栏 / 标签筛选 / 卡片与多选打磨报告（1.0.26+27） |
| `spec.md` / `tasks.md` | **历史归档**：本地模型稳定性修复方案，该方案曾随本地部署停用；1.0.30+31 恢复本地部署时已按新需求重写（模型用户自备、精简/完整两档），文中细节仅作历史参考 |

## 八、开发约束

- 后端 API **端口与 JSON 格式与 App 现有调用保持一致**，App 解析逻辑零改动
- 先能运行再逐步完善
- **文档时时同步**（改代码要同步更新 README）
- 功能为主导，项目主体保持不变
- 目录命名统一 `Virtual_` 前缀
