# 桌面端全方位原生工作台设计文档 (Desktop Native Workbench Design)

**文档路径**: `docs/superpowers/specs/2026-12-04-desktop-native-workbench-design.md`  
**版本**: v1.0.0  
**日期**: 2026-12-04  
**状态**: 待确认 (Pending User Approval)

---

## 1. 意图与背景 (Intent & The Why)

当前 `Virtual_app` 在桌面端（Windows / 宽屏 Web，`screenWidth >= 900`）运行 `DesktopWorkbenchShell`，但除 `/chat` 实现了基础的三栏工作台之外，其余所有核心路由（广场 `/home`、角色工坊 `/characters`、发现社区 `/discover`、世界书 `/lorebook`、模型端点 `/endpoints`、设置 `/settings`）均简单回退至 `_buildGenericDesktopCanvas(maxWidth: 1280)`。

这导致桌面端存在显著的“移动端粗糙套壳感”：
1. 宽屏屏幕两侧出现大面积无意义的空白留白；
2. 页面内部沿用手机端的单列垂直滚动、窄卡片与浮动按钮（FAB）；
3. 编辑与查看严重依赖手机端底部弹窗（BottomSheet），无法多任务并行与分栏联动；
4. 缺乏桌面原生的悬停态、右键菜单（Context Menu）、键盘焦点链及快捷键。

用户的明确目标是：**“桌面端全方位优化，实现 APP 的所有功能，UI 设计好看一点，不要使用 App 的 UI”**。我们需要为桌面端打造第一方、专业级、高信息密度且富有 Cyber Dark 美感的一体化原生工作台。

---

## 2. 目标、非目标与反向目标 (Goals, Non-Goals, Anti-Goals)

### 2.1 目标 (Goals)
1. **全功能模块桌面原生化**：为广场、角色库、社区发现、世界书、模型端点、设置中心、双模型竞技场打造专属的宽屏多栏/高密度视图。
2. **统一桌面设计系统 (`DesktopTokens`)**：规范桌面端紧凑栅格（4/8/12/16/20/24dp）、精准圆角（6/10/14dp）、1px 微光边框、Cyber Dark 色彩梯度及 150~200ms 微动效。
3. **桌面端交互完备性**：
   - 全局鼠标悬停态与光标样式（`SystemMouseCursors.click`）；
   - 键盘优先导航（`FocusTraversalGroup`、方向键/Tab、Esc 退出、快捷键）；
   - 原生右键上下文菜单（`showDesktopContextMenu`）。
4. **主从双栏与分栏协同**：在角色工坊与世界书工坊中实现“左侧大纲树/列表 + 右侧深度编辑与实时预览”，彻底消灭移动端跳页编辑。
5. **保持 100% 功能对齐与测试通过率**：现有 445 个单元/组件测试不发生任何回退，`dart analyze` 保持 0 issues。

### 2.2 非目标 (Non-Goals)
1. 不改动 `< 900px` 窄屏/移动端页面的布局结构与交互逻辑（保持移动端原生良好体验）。
2. 不重构或变动后端 Dart Frog 接口协议与数据库表结构（前端桌面视图直接复用现有数据服务层）。
3. 不引入重型第三方全家桶 UI 库，避免依赖冲突与包体积膨胀。

### 2.3 反向目标 (Anti-Goals)
1. **严禁“伪桌面端”**：严禁仅给移动端页面包一层 `Card` 或加个 `maxWidth: 1280` 就声称完成了桌面端优化。
2. **严禁在桌面端弹出移动端 BottomSheet**：所有弹窗改用桌面级模态框（Dialog）或右侧滑入式抽屉（Slide-over Inspector）。
3. **严禁忽略键鼠体验**：不可保留移动端“长按触发多选”的单触控逻辑，必须支持鼠标右键、Ctrl/Shift 多选与悬停快捷操作。

---

## 3. 约束条件 (Constraints)

1. **响应式断点**：`screenWidth >= 900` 自动激活桌面工作台；`screenWidth < 900` 优雅回退到移动端 `HomeShell` 布局。
2. **技术栈**：Flutter 3.x + Dart 3.13.1，Windows x64 与 Web 端编译目标。
3. **代码规范与质量**：必须保证 `flutter analyze` 零警告，所有测试用例持续绿灯通过。

---

## 4. 方案选型与权衡 (Approaches)

| 维度 | 方案 A：第一方深度桌面原生工作台（已选定） | 方案 B：依赖驱动自适应包裹 (`desktop_ui_kit` + `adaptive_shell`) |
| :--- | :--- | :--- |
| **视觉一致性** | 完美贴合 `Virtual` Cyber Dark 品牌规范与玻璃拟态，质感专业统一 | 易受第三方组件硬编码样式约束，与 Cyber Dark 主题有摩擦感 |
| **交互深度** | 针对角色、世界书、模型端点量身定制双栏 IDE 与测试台 | 仅提供通用组件，核心业务逻辑依然停留在简单包装 |
| **依赖稳定性** | 零新增第三方外部包，无版本锁定与安全漏洞风险 | 增加多项外部依赖，未来 Flutter SDK 升级存在兼容隐患 |
| **测试维护** | 直接复用现有 `Provider` 与 `AppDatabase`，测试体系完全平移 | 需要调整现有路由架构与 Widget 树，可能引发测试大面积重写 |

**选型结论**：采用**方案 A**，吸收 `desktop_ui_kit` 与 `DshTokens` 的桌面级设计模式，在 `lib/views/desktop/` 下构建第一方专属组件。

---

## 5. 架构与详细设计 (Architecture & Detailed Design)

### 5.1 桌面设计系统规范 (`DesktopTokens`)
在 `lib/views/desktop/desktop_theme.dart` 中建立完善的桌面 Token：
- **间距规范**：`space4 = 4`, `space8 = 8`, `space12 = 12`, `space16 = 16`, `space20 = 20`, `space24 = 24`, `space32 = 32`；
- **圆角规范**：`radiusS = 6`, `radiusM = 10`, `radiusL = 14`, `radiusPill = 999`；
- **配色层级**：
  - `canvasBg`：深邃背景色（`#0E1117` / `#161922`）；
  - `surfaceBg`：一级卡片面板色（`#1A1D27` / `#1F2430`）；
  - `surfaceHover`：悬停微光色（`#262B3A`）；
  - `borderColor`：细微分割线（`#272B38`，宽度 1px）；
  - `accentColor`：品牌电光紫 `#7C3AED` 与渐变青蓝 `#20D5EC`；
- **动效规范**：`durationFast = 150ms`, `durationNormal = 200ms`, `curve = Curves.easeOutCubic`。

### 5.2 核心模块桌面视图设计

#### 1. 广场与市场 (`DesktopHomeView` / 路由 `/home`)
- **多列自适应卡片瀑布流**：根据工作台宽度动态计算列数（3~5 列），卡片具备鼠标悬停上浮微动效、立绘遮罩暗光、快速开始对话入口与作者角标。
- **顶部高级筛选栏**：整合搜索输入框（即时防抖过滤）、多维分类胶囊（全部 / 二次元 / 奇幻 / 科幻 / 助手）、热度与最新排序下拉选单。
- **右侧即时预览抽屉 (`DesktopCharacterPreviewDrawer`)**：点击卡片非直接跳页，而是平滑从右侧滑出角色大立绘、详细设定、开场白预览、一键入库与对话按钮。

#### 2. 角色工坊 Studio (`DesktopCharactersView` / 路由 `/characters`)
- **Master-Detail 双栏架构**：
  - **左栏 (340px)**：角色库大纲树。支持搜索、排序（最近使用/名称）、角色新建按钮、文件导入/URL 导入快捷入口，支持键盘上下键切换激活角色。
  - **右栏 (主舞台)**：角色 Studio 编辑与调优中心。
    - 顶部：角色元信息条（立绘卡、名称、版本、公开状态、一键启动工作台对话）；
    - 中部标签页：
      - *人设与提示词*：支持 Markdown 的 System Prompt 编辑器与分词统计；
      - *开场白与示例对话*：多段开场白轮播管理与 Dialogue 示例配置；
      - *世界书绑定*：直接勾选绑定或新建关联词条；
      - *音色与 TTS 调校*：实时试听语音生成效果与音色下拉选择。

#### 3. 发现社区 (`DesktopDiscoverView` / 路由 `/discover`)
- **宽屏双列/三列动态流**：适配桌面宽度的帖子卡片，支持图文排版、角色引用小胶囊、点赞/收藏交互。
- **分栏阅读器与评论抽屉**：点击帖子后，在右侧展开评论区与互动面板，左侧保持动态流浏览上下文，无需往返前进后退。

#### 4. 世界书工坊 (`DesktopLorebookView` / 路由 `/lorebook`)
- **IDE 风格双栏编辑器**：
  - **左栏 (320px)**：世界书列表及内部条目大纲树，支持批量启用/禁用开关、条目关键字搜索、Token 消耗预估标签。
  - **右栏 (主编辑舞台)**：
    - 基础属性：Keys 激活关键词（胶囊标签输入）、Secondary Keys 辅助键；
    - 插入策略：插入顺序（Slider 0~100）、插入位置（角色人设前/后、消息末尾）；
    - 正则触发器配置：实时输入测试文本，绿光高亮显示正则匹配命中项；
    - 内容编辑器：大文本框支持代码/Markdown 等宽字体与行号提示。

#### 5. 模型端点中心 (`DesktopEndpointsView` / 路由 `/endpoints`)
- **专业 AI 接入仪表盘**：
  - **Provider 网格**：OpenAI / Claude / DeepSeek / Ollama(本地) / OneAPI 等分组卡片；
  - **延迟测速矩阵**：一键 Ping 测速，卡片上直观显示延迟标签（如 `85ms 🟢` 或 `Timeout 🔴`）；
  - **右侧端点编辑与连通性测试台**：快速配置 Base URL、API Key 与可用模型拉取列表，并提供一键 "Hello World" 连通性测试。

#### 6. 系统设置中心 (`DesktopSettingsView` / 路由 `/settings`)
- **macOS / VS Code 风格双栏设置**：
  - **左侧导航栏 (220px)**：通用设置、外观与主题、模型与推理、语音与 TTS、语音识别 ASR、存储与备份、网络与代理、关于与更新。
  - **右侧设置控制面板**：结构化设置分组卡片，支持内联 Switch 开关、平滑 Slider、Dropdown 菜单与路径选择器。

#### 7. 个人中心与资产管理 (`DesktopProfileView` / 路由 `/profile`)
- **宽屏个人中心工作台**：整合原本分散在移动端的各项个人资产与业务操作。
  - **顶部身份看板**：大尺寸个人头像、昵称、签名、UID、快速退出登录与编辑资料（弹窗式完成，无需切页）。
  - **三大 Tab 分区联动**：
    1. *我的资产与钱包*：显示代币余额、充值/提现记录、流水明细卡片。
    2. *我的委托与订单 (`/orders`)*：桌面表格级订单列表，状态标签（待接单/进行中/已完成）、一键查看详情抽屉与新建委托。
    3. *安全与设置*：密码修改与账号绑定设置。

#### 8. 双模型对战竞技场 (`DesktopArenaView` / 路由 `/arena`)
- **即时沙盒评测台 (Ephemeral Playground)**：
  - **生命周期**：纯内存即时测试（不污染正式聊天数据库历史，类似 LM Arena）。
  - **双栏对比画布**：左侧 Model A、右侧 Model B，顶部提供独立模型与端点下拉选择器；
  - **实时流式与吞吐测速**：同一输入框广播 Prompt，两侧同时并行流式打字输出，实时统计首字延迟 (TTFT)、生成速度 (Tokens/s) 仪表盘；
  - **胜出评分与反馈**：一键胜出标记（高亮动效与战绩微统计）。
  - **入口**：ActivityBar 新增「竞技场」或与端点管理中心/快捷指令弹窗 (Ctrl+K) 联动。

#### 9. 次级工具与深链接托管容器 (`DesktopSecondaryPageHost`)
- 对于插件管理 (`/plugins`)、预设管理 (`/presets`)、正则词表 (`/regex`) 等独立辅助页面，以及深链接直达：
  - 采用桌面原生容器 `DesktopSecondaryPageHost` 托管，提供标准的**桌面级顶栏、面包屑导航 (Breadcrumbs) 与返回上一级按钮**，杜绝手机端狭窄抽屉感。

### 5.3 保存范式与草稿生命周期 (Save Paradigm & Draft Lifecycle)
- **显式保存 + 快捷键**：角色工坊与世界书工坊采用桌面标准的显式保存机制，支持 `Ctrl+S` 全局快捷键，并在右侧编辑栏右上角提供明显的“保存更改”操作按钮。
- **脏数据防丢守卫 (Dirty Guard)**：当用户修改了人设、词条或端点但尚未保存时，若通过鼠标点击左侧列表其他项或按方向键切换，自动弹出桌面微模态提示：“当前有未保存的更改，是否保存？”。
- **新建实体生命周期**：点击“新建”时，右侧载入内存空白草稿表单，左侧显示带虚线框的“未命名草稿”占位；点击保存校验通过后原子化写入数据库并转为正式实体。

---

## 6. 构建者职责划分 (What's Left to the Builder)

1. **组件实现落位**：在 `lib/views/desktop/` 下创建各个子视图文件（如 `desktop_home_view.dart`, `desktop_characters_view.dart`, `desktop_lorebook_view.dart`, `desktop_endpoints_view.dart`, `desktop_settings_view.dart`, `desktop_profile_view.dart`, `desktop_arena_view.dart`, `desktop_secondary_page_host.dart` 等）。
2. **路由分发接入**：在 `DesktopWorkbenchShell` 的中央舞台区域根据 `widget.currentPath` 进行分发，针对 8 大核心模块渲染原生桌面视图，其余次级页面经由 `DesktopSecondaryPageHost` 托管。
3. **空状态与异常处理**：为无数据、搜索无结果、网络断开等情况设计精致的 Cyber Dark 风格插画/图标占位符。
4. **验证与回归测试**：运行全部自动化测试与静态分析，确保 445 个测试用例持续全部通过。

---

## 7. 审批与门禁确认 (Sign-off & Approvals)

- [ ] 架构设计方案与模块划分确认
- [ ] 交互规范与设计 Token 确认
- [ ] 门禁检查：经由用户确认后，方可进入 `writing-plans` 编制具体执行计划。
