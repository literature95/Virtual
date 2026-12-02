# Windows 桌面端全功能适配与用户数据云端化统一实现方案

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 构建并跑通 `Virtual_app` Windows 桌面端原生应用，实现移动端全功能对齐，并将用户所有的私有数据（会话记录、聊天历史、世界书、私有角色卡）统一持久化至云端 PostgreSQL 数据库，实现移动端与桌面端双向实时数据漫游。

**Architecture:**
采用「服务端云端真理源（PostgreSQL + REST API）+ 客户端本地高速缓存（SQLite FFI + Local-First Sync）」的双层架构。服务端扩展会话、消息、世界书及私有角色数据表与鉴权端点；客户端在 Windows 平台通过 `sqflite_common_ffi` 运行原生 SQLite，并通过 `CloudSyncService` 在登录态下自动与云端数据库进行双向增量同步，在离线/弱网下毫秒级渲染。

**Tech Stack:**
- **Desktop**: Flutter 3.x, C++ Runner, CMake, `sqflite_common_ffi`, `file_picker`, Windows x64.
- **Backend**: Dart Frog, PostgreSQL 14+, JWT 鉴权, JSONB 序列化, Systemd.
- **Database**: `conversations`, `messages`, `user_lorebooks`, `characters` (PostgreSQL).

---

## Global Constraints

- 100% 向后兼容：所有后端新端点与字段不得影响现有已发版的 App 与 Web 前端。
- 零延迟 UI：对话产生消息时必须先落端侧 SQLite 确保 60fps 实时渲染打字机，再异步可靠同步云端。
- 幂等同步：消息与会话的云端存储以复合主键 `(id, user_id)` 为准，支持网络重试与多端合并，不丢消息不重号。
- 平台防御：移动端特异性插件（如相机扫码、图片裁剪、第三方统计）在 Windows 下必须具备零崩溃平滑降级。

---

## Review Focus

1. **未登录访客模式**：未登录时仍可正常使用本地功能，登录后自动触发一次全量上云合并。
2. **长会话消息分页拉取**：消息接口支持按时间正序与分页 `limit/before`，防止加载上万条历史消息打爆网络。
3. **Windows 插件原生符号链接与编译**：解决 C++ Runner 依赖、CMake 构建与原生 DLL 链接。
4. **弱网与断网恢复**：网络断开时本地正常读写，网络恢复后队列消息自动重推云端。
5. **多端互通**：在 Windows 端创建会话并发送消息，移动端登录同一账号能完整拉取并继续对话。

---

## 任务拆解与实施计划

### Task 1: 服务端数据库表与数据结构扩充 (Virtual_background)

**Files:**
- Modify: `Virtual_background/lib/database/db.dart`
- Test: `Virtual_background/test/database_sync_schema_test.dart`

**Steps:**
- [ ] 编写测试用例验证新表的建表与约束逻辑。
- [ ] 在 `db.dart` 中新增 `conversations`（会话表：`id, user_id, character_id, title, is_pinned, unread_count, last_message, updated_at, created_at`）。
- [ ] 在 `db.dart` 中新增 `messages`（消息表：`id, conversation_id, user_id, role, content, thoughts, images, created_at`）及复合索引 `(conversation_id, created_at)`。
- [ ] 在 `db.dart` 中新增 `user_lorebooks`（用户独立世界书表：`id, user_id, name, description, entries, updated_at, created_at`）。
- [ ] 运行数据库单元测试，验证建表脚本幂等性。

---

### Task 2: 服务端用户数据 API 路由开发与部署 (Virtual_background)

**Files:**
- Create: `Virtual_background/routes/api/conversations/index.dart`
- Create: `Virtual_background/routes/api/conversations/[id]/index.dart`
- Create: `Virtual_background/routes/api/conversations/[id]/messages/index.dart`
- Create: `Virtual_background/routes/api/lorebooks/index.dart`
- Create: `Virtual_background/routes/api/lorebooks/[id].dart`
- Test: `Virtual_background/test/conversations_api_test.dart`
- Deploy: 云服务器 `120.55.194.238`

**Steps:**
- [ ] 编写会话与消息 REST 端点单元测试（创建会话、批量写入消息、分页读取消息、删除会话）。
- [ ] 实现 `GET /api/conversations` 与 `POST /api/conversations`（按登录用户 user_id 隔离）。
- [ ] 实现 `GET /api/conversations/[id]/messages`（分页读取）与 `POST /api/conversations/[id]/messages`（批量或单条增量上报）。
- [ ] 实现 `GET /api/lorebooks` 与 `POST /api/lorebooks`。
- [ ] 运行 Dart 单元测试确保全部通过。
- [ ] 将编译产物部署至服务器 `120.55.194.238`，热重启 `virtual-backend` 并验证在线 API。

---

### Task 3: 桌面端环境兼容与依赖适配 (Virtual_app)

**Files:**
- Modify: `Virtual_app/pubspec.yaml`
- Modify: `Virtual_app/lib/main.dart`
- Modify: `Virtual_app/lib/data/app_database.dart`
- Modify: `Virtual_app/lib/data/sqlite_storage.dart`
- Modify: `Virtual_app/lib/views/character/character_edit_page.dart`
- Modify: `Virtual_app/lib/views/home/category_characters_page.dart`

**Steps:**
- [ ] 在 `pubspec.yaml` 引入 `sqflite_common_ffi: ^2.3.3`。
- [ ] 在 `main.dart` 中为 Windows 桌面端执行 `sqfliteFfiInit()` 并绑定 `databaseFactory = databaseFactoryFfi`。
- [ ] 处理移动端特异插件在 Windows 下的降级：
  - `image_cropper`：Windows 下跳过原生裁剪，直接使用原图或保存；
  - `mobile_scanner`：Windows 下提供文本/图片导入替代；
  - `clarity_flutter`：仅在移动端启动，Windows 下自动空跑。
- [ ] 运行 `flutter test` 验证本地测试全部通过。
- [ ] 验证 Windows 工程解析与编译无语法错误。

---

### Task 4: 客户端云端同步服务开发与数据层接轨 (Virtual_app)

**Files:**
- Create: `Virtual_app/lib/services/cloud_sync_service.dart`
- Modify: `Virtual_app/lib/data/app_database.dart`
- Modify: `Virtual_app/lib/providers/chat_provider.dart`
- Modify: `Virtual_app/lib/services/world_info_service.dart`
- Test: `Virtual_app/test/services/cloud_sync_service_test.dart`

**Steps:**
- [ ] 编写 `CloudSyncService` 单元测试（测试与服务端会话同步、消息追加与拉取）。
- [ ] 实现 `CloudSyncService`：
  - `syncConversations()`：同步会话列表并与本地 SQLite 双向合并；
  - `syncMessages(conversationId)`：按需向服务端拉取或批量上传本地新增消息；
  - `syncLorebooks()`：世界书双向云漫游。
- [ ] 在 `AuthProvider` 登录成功后自动触发全量增量拉取。
- [ ] 在 `ChatProvider` 发送/接收消息时，先写入本地 SQLite 保证无感交互，并在后台通过 `CloudSyncService` 异步持久化到服务器。

---

### Task 5: 全端联调、Windows 桌面构建与交付

**Files:**
- Build: `Virtual_app/build/windows/x64/runner/Release/`
- Documentation: `docs/superpowers/specs/2026-12-02-desktop-and-cloud-sync-manual.md`

**Steps:**
- [ ] 运行完整的端到端集成测试与单元测试。
- [ ] 执行 `flutter build windows` 构建 Windows 独立发布包。
- [ ] 验证桌面端界面全流程：登录账号 $\rightarrow$ 自动拉取云端历史会话 $\rightarrow$ 角色对话 $\rightarrow$ 验证服务器数据库同步成功。
- [ ] 提交并推送最新代码至 GitHub `origin/main`。
