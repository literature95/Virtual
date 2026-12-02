# Virtual Windows 桌面端

Virtual 官方 Windows 桌面端应用工程与发布产物目录。

---

## 一、 桌面端当前进度与实现状态

目前 Windows 桌面端已完成**全功能对齐与分发打包**，具备以下核心能力：

| 模块 | 状态 | 详细说明 |
|---|---|---|
| **界面与交互** | ✅ 完成 | 桌面端窗口尺寸自适应（默认 1280×820，最小 860×600），深空玻璃拟态设计在宽屏下自适应侧边 NavigationRail，支持对话立绘全屏与高斯模糊遮罩 |
| **本地数据存储** | ✅ 完成 | 引入 `sqflite_common_ffi`，支持桌面原生 SQLite 高性能持久化存储，万级消息毫秒级加载，离线弱网平滑可用 |
| **云端数据漫游** | ✅ 完成 | 集成 `CloudSyncService`，登录后与云端自托管数据库（PostgreSQL）双向增量漫游会话、历史聊天记录与世界书（Lorebook） |
| **多模型流式对话** | ✅ 完成 | 桌面端网络层直连 OpenAI 兼容协议（20+ 平台）、Anthropic、Gemini，支持 SSE 流式打字机渲染、限流指数退避与并发会话锁 |
| **平台插件平滑降级** | ✅ 完成 | 移动端特异插件（如移动端摄像头扫码、图片原生裁剪等）在 Windows 桌面端实现零崩溃平滑降级兼容 |
| **离线运行与独立包** | ✅ 完成 | 内置轻量沙箱服务与 Electron 独立运行时，不依赖外部浏览器环境，无跨域限制，双击即可独立运行 |
| **安装包与绿色版** | ✅ 完成 | 提供两套分发形态：免安装绿色版（`dist/Virtual/Virtual.exe`）与标准化安装程序（`release/Virtual_Setup_v1.0.0.exe`，~48.4MB） |

---

## 二、 目录结构说明

```
Virtual_win/
├── README.md                      # 本文档
├── dist/                          # 绿色免安装运行目录（构建后生成）
│   └── Virtual/
│       ├── Virtual.exe            # 桌面端主程序（直接双击即可运行）
│       └── resources/app/         # 桌面端静态资源与客户端核心逻辑
├── release/                       # 正式分发安装包目录
│   └── Virtual_Setup_v1.0.0.exe   # Windows 独立安装包向导程序（约 48.4MB）
├── src/                           # 桌面端壳工程代码
│   ├── main.js                    # Electron 主进程（端口调度、窗口控制、外部浏览器调用）
│   └── package.json               # 桌面端工程元数据
├── installer/                     # Inno Setup 安装包配置文件
│   ├── installer.iss              # 安装包脚本定义
│   └── app_icon.ico               # Windows 应用程序图标
└── scripts/                       # 工具与构建脚本
    ├── build.ps1                  # 桌面端一键编译与安装包生成脚本
    └── install_build_tools.bat    # Flutter Windows 原生 C++ 构建环境安装脚本
```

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

---

## 四、 重新编译与打包

若修改了 `Virtual_app` 的代码或桌面端配置，可随时通过 PowerShell 重新构建：

```powershell
# 在根目录或 Virtual_win 目录下执行
powershell -ExecutionPolicy Bypass -File Virtual_win/scripts/build.ps1
```

该脚本将自动执行：
1. 校验/触发 Flutter 编译产物；
2. 注入 Electron 独立运行时与主进程服务；
3. 更新 `dist/Virtual/` 绿色免安装版；
4. 调用 Inno Setup 编译器生成最新的 `release/Virtual_Setup_v1.0.0.exe` 安装包。

---

## 五、 原生 Flutter Windows C++ 支持（备选/原生进阶）

在 `Virtual_app/windows` 目录下，项目保留了标准的 Flutter C++ Runner 源码。若需要编译纯原生 Windows x64 二进制文件（而非 Electron 壳）：
1. 运行 `Virtual_win/scripts/install_build_tools.bat` 安装 Visual Studio C++ 工具链（MSVC + CMake + Windows SDK）。
2. 在 `Virtual_app` 下执行：
   ```bash
   flutter build windows --release
   ```
产物将输出在 `Virtual_app/build/windows/x64/runner/Release/`。
