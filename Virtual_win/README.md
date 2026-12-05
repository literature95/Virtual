# Virtual Windows 桌面端

Virtual 官方 Windows 桌面端应用工程与发布产物目录。

---

## 一、 桌面端当前进度与实现状态

Windows 桌面端已迁移为 **Flutter 原生 Windows 应用**（`flutter build windows`）：

- **无 Chromium / 无 WebView 壳**：Dart 代码 AOT 编译为 x64 原生机器码，渲染经
  Impeller/Skia → ANGLE → Direct3D 直调 GPU；安装包体积较 Electron 方案大幅下降，内存占用更低
- **桌面级 Workbench 布局**：与移动端同一套代码，≥900px 宽度自动切换
  `DesktopWorkbenchShell`（活动栏 + 会话侧栏 + 主画布 + 检查器四列），
  Ctrl+I / Ctrl+H / Ctrl+N / Ctrl+K 快捷键与命令面板

| 模块 | 状态 | 详细说明 |
|---|---|---|
| **窗口能力（原生）** | ✅ 完成 | 基于 `window_manager` + `tray_manager`：无边框窗口（Flutter 自绘标题栏，顶栏拖拽移动 / 双击最大化）、最小化/最大化/置顶、关闭隐藏到系统托盘（托盘菜单恢复/退出）、窗口尺寸与最大化状态持久化（SharedPreferences） |
| **本地数据存储** | ✅ 完成 | `sqflite_common_ffi` 原生 SQLite 高性能持久化，万级消息毫秒级加载，离线弱网平滑可用 |
| **多模型流式对话** | ✅ 完成 | 直连 OpenAI 兼容协议（20+ 平台）、Anthropic、Gemini，SSE 流式打字机渲染、限流指数退避与并发会话锁 |
| **本地模型推理** | ⚠️ 待实测 | `nobodywho`（Rust/llama.cpp，GGUF）声明支持 Windows；Windows 端 TTS 云端音频播放降级为系统 TTS（`flutter_tts`） |
| **安装包与绿色版** | ✅ 完成 | 免安装绿色版（`dist/Virtual/Virtual.exe`）与标准安装程序（`release/Virtual_Setup_v1.0.0.exe`） |

> 历史说明：1.0.0 版桌面端曾采用 **Electron 壳加载 Flutter Web 产物**的方案
> （`src/main.js` + `preload.js` + 内嵌 HTTP 服务器），已于本次迁移**整体废弃并删除**。
> 若需查阅旧实现，见 git 历史中 `Virtual_win/src/` 的提交记录。

---

## 二、 目录结构说明

```
Virtual_win/
├── README.md                      # 本文档
├── dist/                          # 绿色免安装运行目录（构建后生成）
│   └── Virtual/
│       ├── Virtual.exe            # 原生桌面端主程序（Flutter 引擎，双击即可运行）
│       ├── data/                  # Flutter AOT 产物与资源（flutter_assets）
│       └── *.dll                  # Flutter 引擎与插件原生库
├── release/                       # 正式分发安装包目录
│   └── Virtual_Setup_v1.0.0.exe   # Windows 独立安装包向导程序
├── installer/                     # Inno Setup 安装包配置文件
│   ├── installer.iss              # 安装包脚本定义（由 build.ps1 生成）
│   └── app_icon.ico               # Windows 应用程序图标（同步至 runner 资源）
└── scripts/                       # 工具与构建脚本
    ├── build.ps1                  # 一键构建：原生编译 + 绿色版组装 + 安装包
    ├── generate_brand_assets.ps1  # 品牌视觉与多尺寸图标生成（PNG/ICO/BMP）
    ├── install_build_tools.bat    # Flutter Windows C++ 构建环境安装脚本
    ├── test_runtime.ps1           # 原生运行时冒烟测试（启动 → 存活检查 → 自动结束）
    └── verify_icons.ps1           # 品牌图标校验
```

桌面端 UI 源码位于 `Virtual_app/lib/views/desktop/`（17 个视图文件），
与移动端共用同一套 Provider / 服务层 / 路由。

---

## 三、 快速上手与运行

### 1. 运行绿色免安装版
进入 `Virtual_win/dist/Virtual/` 目录，直接双击运行：
```
Virtual_win\dist\Virtual\Virtual.exe
```

### 2. 执行安装包安装
运行 `Virtual_win/release/Virtual_Setup_v1.0.0.exe`：
- 按照向导选择安装路径（默认安装到当前用户目录，无需管理员 UAC 提权）。
- 自动创建桌面快捷方式与开始菜单项。
- 关闭窗口默认最小化到系统托盘；彻底退出请用托盘右键菜单「退出 Virtual」。

---

## 四、 重新编译与打包

前置条件：安装 VS C++ 工具链（MSVC + CMake + Windows SDK）与 nuget.exe（`flutter_tts`、
`flutter_inappwebview`、`geolocator` 等插件的 Windows 端需要）：

```powershell
# 1) VS C++ 工具链（已装可跳过；flutter doctor 应显示 Visual Studio 打勾）
Virtual_win/scripts/install_build_tools.bat

# 2) nuget.exe（放入 PATH，例如 D:\Tools\nuget）
#    https://dist.nuget.org/win-x86-commandline/latest/nuget.exe
#    并确保至少配置一个 nuget 源：
nuget sources add -name nuget.org -source https://api.nuget.org/v3/index.json
```

一键构建（原生编译 + 绿色版 + 安装包）：

```powershell
# 在根目录或 Virtual_win 目录下执行
powershell -ExecutionPolicy Bypass -File Virtual_win/scripts/build.ps1
```

该脚本自动执行：
1. 生成品牌图标并同步 `app_icon.ico` 到 `windows/runner/resources`（PE 图标）；
2. `flutter build windows --release --no-tree-shake-icons`；
3. 组装绿色版 `dist/Virtual/`（exe + data/ + 插件 dll）；
4. 调用 Inno Setup 编译器生成 `release/Virtual_Setup_v1.0.0.exe`。

---

## 五、 构建环境已知问题与网络适配（重要）

以下适配是首次原生编译时攻克 15 轮问题的沉淀，**重新搭建构建环境时必须逐一核对**。

### 1. 中国网络环境：sentry_flutter 的 GitHub 依赖

`sentry_flutter` 的 Windows 插件在 CMake generate 阶段会 FetchContent 克隆
`getsentry/sentry-native`（含 5 个 GitHub 子模块），国内直连 github.com 会挂死/被重置。
项目已做三层适配：

- **`Virtual_app/windows/CMakeLists.txt`**（已入库）：头部设置
  `FETCHCONTENT_FULLY_DISCONNECTED ON`（跳过下载，直接使用本地预克隆源码）与
  `SENTRY_BACKEND "inproc"`（进程内崩溃捕获，不依赖 crashpad/breakpad 子模块）
- **git 镜像转发**（本机全局配置，重建环境需重做）：
  ```bash
  git config --global url."https://gitclone.com/github.com/getsentry/".insteadOf "https://github.com/getsentry/"
  git config --global url."https://gitclone.com/github.com/google/".insteadOf "https://github.com/google/"
  ```
- **sentry-native 预克隆**：主仓库（0.16.6）需存在于
  `Virtual_app/build/windows/x64/_deps/sentry-native-src`；缺失时手动执行：
  ```powershell
  git clone https://gitclone.com/github.com/getsentry/sentry-native `
    Virtual_app/build/windows/x64/_deps/sentry-native-src
  ```

### 2. pub 缓存修补清单（`pub cache repair` / 升级后会丢失，需重做）

以下补丁直接修改 `D:\Pub\Cache\hosted\pub.dev\` 下的包源码，删除 pub 缓存或执行
`flutter pub cache repair` 后**必须重新应用**：

| # | 文件 | 补丁内容 |
|---|---|---|
| 1 | `sentry_flutter-9.30.2/sentry-native/sentry-native.cmake` | `FetchContent_Declare` 增加 `GIT_SUBMODULES ""`（跳过子模块克隆） |
| 2 | `sentry_flutter-9.30.2/windows/CMakeLists.txt` | `set(SENTRY_BACKEND ...)` 改为仅未定义时 FORCE（允许项目级 `inproc` 覆盖） |
| 3 | `flutter_sound-9.30.0/windows/CMakeLists.txt` | `PROJECT_NAME`/`PLUGIN_NAME` 由历史名 `taudio` 改为 `flutter_sound`/`flutter_sound_plugin` |
| 4 | `flutter_sound-9.30.0/windows/include/flutter_sound/flutter_sound_plugin_c_api.h` | 新建桥接头（声明 `FlutterSoundPluginCApiRegisterWithRegistrar`，C++ 链接） |
| 5 | `flutter_sound-9.30.0/windows/taudio_plugin_c_api.cpp` | 增加别名导出 `FlutterSoundPluginCApiRegisterWithRegistrar`（C++ 链接，非 `extern "C"`） |

### 3. MSVC 编译坑：GBK 注释

MSVC 在中文 Windows 上以 GBK 解析源码，`/W4 /WX` 下 pub 缓存里 C++ 文件的
**中文 UTF-8 注释会触发 C4819（编码转换警告）→ 当作错误中断编译**。
给第三方包源码打补丁时，新增注释必须**只用 ASCII 字符**，不要写中文。

### 4. PowerShell 脚本编码：UTF-8 with BOM

PowerShell 5.1 对无 BOM 的 `.ps1` 按 ANSI/GBK 解析，中文字符串会破坏语法
（典型症状：`Unexpected token '}'` 解析错误）。
`scripts/*.ps1` 含中文时**必须保存为 UTF-8 with BOM**。

---

## 六、 原生窗口能力实现说明

窗口服务三态条件导入（`lib/services/desktop_window_service.dart`）：

| 实现 | 命中条件 | 说明 |
|---|---|---|
| `desktop_window_io.dart` | 原生桌面（Windows/macOS/Linux） | window_manager 无边框窗口 + tray_manager 托盘 + 状态流 |
| `desktop_window_web.dart` | Web | `window.desktopHost` JS 桥（历史 Electron 壳兼容，现已无壳） |
| `desktop_window_stub.dart` | 其他（Android/iOS 宽屏） | no-op 兜底，避免误调抛 MissingPluginException |

关键行为：
- **拖拽移动**：顶栏经 `DesktopWindowService.windowDragArea`（DragToMoveArea）拖拽，双击切换最大化；
  顶栏内按钮/搜索栏点击不受影响
- **最大化状态**：原生端由 `maximizedChanges` 事件流驱动 UI（含 Win+Up 等系统触发），
  Web 端无事件流、按钮点击本地翻转
- **关闭到托盘**：`setPreventClose(true)` + `onWindowClose` 隐藏窗口；
  托盘菜单「退出 Virtual」设置退出标记后真正销毁
- **状态持久化**：窗口尺寸/最大化状态防抖写入 SharedPreferences
  （键 `window.width` / `window.height` / `window.maximized`）

---

## 七、 备选：Flutter Web 产物（已废弃用于桌面分发）

`flutter build web` 流程仍保留（Web 端编译基线校验），但**不再用于桌面分发**。
若未来需要浏览器版客户端，可基于 web 产物另行部署。
