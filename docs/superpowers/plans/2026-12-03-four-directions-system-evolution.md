# Virtual 系统级全方位演进实施计划 (四大方向协同推进)

> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:executing-plans` to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 
全面推进 Virtual 的四大演进方向：桌面端双栏对比与长文本导出（特权交互）、双端增量漫游与同步状态可视化（数据闭环）、微软 Edge-TTS 自然多角色音色与世界书记忆增强（视听表现力）、GitHub Actions 全平台自动化发布流水线（工程基建）。

**Architecture:**
- **UI/Workbench 层**: 采用自适应 Flex/Dual-Canvas 架构，支持单栏沉浸与双栏对比（Dual-Chat Arena）无缝切换；提供 Markdown/JSON/长图格式化导出器。
- **Audio/Media 层**: 接入微软 Edge-TTS 协议引擎，提供数十种逼真男女生音色（如晓晓、云希、云扬等），与现有全局互斥播放器 `_DesktopTtsPlayer` 深度集成。
- **Sync/Data 层**: 基于客户端 `CloudSyncService` 与后端 `Virtual_background/routes/api/conversations`，在桌面端顶部工作台与设置页暴露动态同步指示器（已同步/同步中/离线/重试），实现静默秒级上云与增量漫游。
- **DevOps/CI 层**: 在 `.github/workflows/release.yml` 中构建多平台矩阵（Ubuntu + Windows），在 Tag 触发时并发输出 Android arm64 APK、Windows Inno Setup 安装包与 Web 静态产物，并自动化发布至 GitHub Release。

---

## 相互影响与依赖分析 (Mutual Impact & Conflict Analysis)

| 方向 | 涉及层次 | 对其他方向的影响 | 结论 |
|---|---|---|---|
| **方向一：桌面特权交互** (双栏对比/对话导出) | 客户端 UI / 视图层 | 仅依赖现有 `ChatProvider` 与 `Conversation` 模型，不改动数据库底层，不侵入网络协议。 | **无冲突，完全独立** |
| **方向二：双端云同步** (增量漫游/同步状态看板) | 数据网络 / 同步服务层 | 完善客户端状态反馈与冲突合并策略；为方向一的双栏与方向三的世界书提供云端持久化保障。 | **无冲突，正向赋能** |
| **方向三：视听表现力** (Edge-TTS自然音色/世界书记忆) | 媒体合成 / 上下文增强 | 扩充音色选择并对接音频流播放，增强 LLM 提示词注入，不影响聊天核心数据结构。 | **无冲突，体验升维** |
| **方向四：工程自动化** (GitHub Actions发布流水线) | 仓库 DevOps / 编译流程 | 独立于应用代码逻辑，仅负责自动化编译构建与发版分发。 | **无冲突，完全解耦** |

**综合评估**：四大方向互不阻塞，呈现分层递进、相互协同的正向关系。执行时采用模块化递进策略，确保每一步均保持 100% 测试通过与零回归。

---

## 阶段一：工程自动化与发布流水线 (Direction 4: DevOps & CI/CD)

### Task 4.1: 创建 GitHub Actions 全平台发版工作流
- **文件**:
  - 创建: `.github/workflows/release.yml`
- **内容**:
  - 触发条件：`git push tags: 'v*'`
  - Job 1: `build-android` (Ubuntu runner) -> 编译 `Virtual-arm64.apk`
  - Job 2: `build-windows` (Windows runner) -> 运行 Inno Setup 编译 `Virtual_Setup_vX.Y.Z.exe`
  - Job 3: `build-web` (Ubuntu runner) -> 编译 `Virtual_web/dist`
  - Job 4: `publish-release` -> 收集 APK 与 EXE 资产，调用 `softprops/action-gh-release` 创建 Release
- **验收标准**: Workflow 语法验证通过，步骤无断点。

---

## 阶段二：视听表现力与沉浸体验 (Direction 3: Audio & Lorebook)

### Task 3.1: 微软 Edge-TTS 自然拟真多角色音色服务
- **文件**:
  - 创建: `Virtual_app/lib/services/edge_tts_service.dart`
  - 修改: `Virtual_app/lib/views/desktop/desktop_chat_canvas.dart`
  - 修改: `Virtual_app/lib/views/character/character_edit_page.dart`
- **内容**:
  - 实现基于微软 Edge-TTS 协议的高品质语音合成（支持 `zh-CN-XiaoxiaoNeural`, `zh-CN-YunxiNeural`, `zh-CN-YunjianNeural` 等知名高拟真音色）；
  - 允许在角色详情/编辑页为角色绑定“专属音色”；
  - 升级 `_DesktopTtsPlayer`：若当前平台可用且配置了专属音色，优先采用 Edge-TTS 高拟真发音，不支持时平滑降级至系统 TTS。
- **验收标准**: 单元测试验证音色解析与调度逻辑，播放时互斥有效。

### Task 3.2: 世界书设定与记忆检索增强
- **文件**:
  - 修改: `Virtual_app/lib/services/lorebook_service.dart`
  - 修改: `Virtual_app/lib/views/desktop/desktop_workbench_shell.dart`
- **内容**:
  - 优化世界书关键词与会话上下文的实时匹配度，在 LLM 请求发送前高效提取注入；
  - 桌面端工作台世界书入口保持深色极简风格与快速编辑。
- **验收标准**: 相关已有测试全部通过，长剧情背景匹配准确度提升。

---

## 阶段三：桌面端特权能力演进 (Direction 1: Desktop Power Features)

### Task 1.1: 桌面端双栏对比模式 (Dual-Chat Arena)
- **文件**:
  - 修改: `Virtual_app/lib/views/desktop/desktop_chat_canvas.dart`
  - 修改: `Virtual_app/lib/views/desktop/desktop_workbench_shell.dart`
- **内容**:
  - 在桌面端聊天画布顶栏添加“分屏对比 / 双栏模式”切换开关；
  - 开启后主工作区分为左、右双栏对话区域：
    - 左栏：当前主会话；
    - 右栏：副会话选择器（可切换任意角色或同角色的不同端点模型）；
  - 支持“同步提问”与“独立提问”，方便横向评估不同模型在同一人设下的文风、逻辑与回复延迟。
- **验收标准**: 大屏（>=1024px）下双栏渲染顺畅，输入框焦点清晰，窄屏（<1024px）平滑收起。

### Task 1.2: 聊天记录多格式导出器 (Export Transcript)
- **文件**:
  - 创建: `Virtual_app/lib/services/chat_export_service.dart`
  - 修改: `Virtual_app/lib/views/desktop/desktop_inspector_panel.dart`
- **内容**:
  - 支持导出当前对话为 Markdown 格式（含角色设定头、时间戳与排版气泡）；
  - 支持导出为标准 JSON 格式（兼容第三方酒馆规范与备份恢复）；
  - 一键复制到剪贴板或保存为本地文件。
- **验收标准**: 导出文本无乱码，特殊 Markdown 标记转义准确。

---

## 阶段四：双端数据漫游与自托管云同步闭环 (Direction 2: Cloud Sync)

### Task 2.1: 桌面端同步状态实时看板与手动触发
- **文件**:
  - 修改: `Virtual_app/lib/views/desktop/desktop_workbench_shell.dart`
  - 修改: `Virtual_app/lib/services/cloud_sync_service.dart`
- **内容**:
  - 在桌面端左侧边栏底部工具栏或标题栏增加“云端同步”状态指示灯（同步中 🔄、已同步 ✅、离线 ☁️、同步异常 ⚠️）；
  - 点击弹出微缩同步状态窗，展示最后同步时间、同步项计数，并提供“立即与云端双向同步”操作；
  - 登录后自动触发全量会话与消息的静默同步。
- **验收标准**: 前端 319 个测试及后端 115 个测试 100% 通过，断网模式下零阻塞、网络恢复后增量同步正常。

---

## 阶段五：系统构建、回归验收与发版部署

### Task 5.1: 全量测试验证与桌面端安装包重新打包
- 执行 `flutter test` 与 `dart test`；
- 执行 `flutter build web --release` 与 Inno Setup 打包 Windows 生产安装包；
- 部署上传至生产服务器并完成端到端验收。
