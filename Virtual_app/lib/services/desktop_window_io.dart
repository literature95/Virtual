/// 桌面端窗口能力 —— 原生（Windows/macOS/Linux）实现。
///
/// 基于 window_manager + tray_manager：
/// - 无边框窗口（标题栏由 Flutter 自绘，顶栏经 WindowDragArea 拖拽移动）
/// - 关闭时隐藏到系统托盘，托盘菜单可恢复窗口或退出
/// - 窗口尺寸/最大化状态持久化（对应 Electron 版的 window-state.json）
/// - 最大化/置顶状态以流通知 UI（替代 Electron 的 window-maximized / window-pinned 事件）
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';

bool get _isDesktop =>
    Platform.isWindows || Platform.isMacOS || Platform.isLinux;

/// 原生桌面提供窗口状态事件流（UI 可订阅，无需本地翻转兜底）
bool get supportsStateEvents => _isDesktop;

final StreamController<bool> _maximizedController =
    StreamController<bool>.broadcast();
final StreamController<bool> _pinnedController =
    StreamController<bool>.broadcast();
bool _isPinned = false;
bool _quitRequested = false;
bool _initialized = false;

/// 初始化无边框窗口与托盘（幂等，重复调用无副作用）。
/// 仅在原生桌面平台生效；Web/移动端调用直接返回。
Future<void> initDesktopWindow() async {
  if (!_isDesktop || _initialized) return;
  _initialized = true;

  await windowManager.ensureInitialized();

  // 恢复上次窗口尺寸与最大化状态（持久化于 SharedPreferences）
  final prefs = await SharedPreferences.getInstance();
  final width = prefs.getDouble('window.width') ?? 1280;
  final height = prefs.getDouble('window.height') ?? 820;
  final wasMaximized = prefs.getBool('window.maximized') ?? false;

  final options = WindowOptions(
    size: Size(width, height),
    minimumSize: const Size(860, 600),
    center: true,
    title: 'Virtual',
    titleBarStyle: TitleBarStyle.hidden,
  );

  await windowManager.waitUntilReadyToShow(options, () async {
    await windowManager.show();
    await windowManager.focus();
    if (wasMaximized) {
      await windowManager.maximize();
    }
    await windowManager.setPreventClose(true);
  });

  windowManager.addListener(_WindowEvents());

  if (Platform.isWindows) {
    await _setupTray();
  }
}

/// 托盘图标路径：打包后位于 <exe>/data/flutter_assets/assets/images/ 下；
/// flutter run 调试时回退到相对项目根的路径。
Future<String?> _trayIconPath() async {
  if (!Platform.isWindows) return null;
  final exeDir = File(Platform.resolvedExecutable).parent.path;
  final candidates = [
    '$exeDir\\data\\flutter_assets\\assets\\images\\app_icon.ico',
    'assets\\images\\app_icon.ico',
  ];
  for (final path in candidates) {
    if (await File(path).exists()) return path;
  }
  return null;
}

Future<void> _setupTray() async {
  final iconPath = await _trayIconPath();
  if (iconPath != null) {
    try {
      await trayManager.setIcon(iconPath);
    } catch (_) {
      // 图标缺失不阻塞：托盘仍可用（系统默认空白图标）
    }
  }
  await trayManager.setToolTip('Virtual');
  await trayManager.setContextMenu(Menu(items: [
    MenuItem(key: 'show', label: '打开 Virtual'),
    MenuItem.separator(),
    MenuItem(key: 'quit', label: '退出 Virtual'),
  ]));
  trayManager.addListener(_TrayEvents());
}

/// 保存窗口尺寸与最大化状态（防抖调用，避免拖动/缩放时高频写盘）
Future<void> _saveWindowState() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final maximized = await windowManager.isMaximized();
    await prefs.setBool('window.maximized', maximized);
    if (!maximized) {
      // 最大化时不覆盖记忆中的"还原后尺寸"，保证还原窗口能回到合理大小
      final size = await windowManager.getSize();
      await prefs.setDouble('window.width', size.width);
      await prefs.setDouble('window.height', size.height);
    }
  } catch (_) {}
}

class _WindowEvents with WindowListener {
  static Timer? _saveTimer;

  @override
  void onWindowMaximize() => _maximizedController.add(true);

  @override
  void onWindowUnmaximize() => _maximizedController.add(false);

  /// 关闭窗口：默认隐藏到系统托盘；仅托盘菜单显式退出时才真正销毁
  @override
  void onWindowClose() async {
    if (_quitRequested) {
      try {
        await trayManager.destroy();
      } catch (_) {}
      await windowManager.destroy();
      exit(0);
    }
    await _saveWindowState();
    await windowManager.hide();
  }

  @override
  void onWindowMove() => _scheduleSave();

  @override
  void onWindowResized() => _scheduleSave();

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), () {
      _saveWindowState();
    });
  }
}

class _TrayEvents with TrayListener {
  @override
  void onTrayIconMouseDown() {
    windowManager.show();
    windowManager.focus();
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'show':
        windowManager.show();
        windowManager.focus();
        break;
      case 'quit':
        _quitRequested = true;
        windowManager.close();
        break;
    }
  }
}

void sendDesktopAction(String action, [dynamic data]) {
  if (!_isDesktop) return;
  switch (action) {
    case 'minimize':
      windowManager.minimize();
      break;
    case 'maximize':
      _toggleMaximize();
      break;
    case 'close':
      windowManager.close();
      break;
    case 'pin':
      _togglePin();
      break;
    case 'exit':
      _quitRequested = true;
      windowManager.close();
      break;
    case 'reload':
    case 'devtools':
    case 'zoom-in':
    case 'zoom-out':
    case 'reset-zoom':
      // 原生窗口无 Web 语义的重载/缩放；保留动作名兼容旧调用，不做任何事
      break;
  }
}

Future<void> _toggleMaximize() async {
  if (await windowManager.isMaximized()) {
    await windowManager.unmaximize();
  } else {
    await windowManager.maximize();
  }
}

Future<void> _togglePin() async {
  _isPinned = !(await windowManager.isAlwaysOnTop());
  await windowManager.setAlwaysOnTop(_isPinned);
  _pinnedController.add(_isPinned);
}

Stream<bool> get maximizedChanges => _maximizedController.stream;

Stream<bool> get pinnedChanges => _pinnedController.stream;

/// 打开外部链接（系统默认浏览器）
Future<void> openExternalUrl(String url) async {
  if (!_isDesktop) return;
  try {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {}
}

/// 顶栏拖拽移动区域：原生端为 window_manager 的 DragToMoveArea，
/// 同时支持双击切换最大化（对标系统标题栏行为）。
Widget createWindowDragArea({required Widget child}) {
  if (!_isDesktop) return child;
  return GestureDetector(
    onDoubleTap: () => sendDesktopAction('maximize'),
    child: DragToMoveArea(child: child),
  );
}
