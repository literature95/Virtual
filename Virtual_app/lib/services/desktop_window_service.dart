import 'package:flutter/material.dart';

import 'desktop_window_stub.dart'
    if (dart.library.js_interop) 'desktop_window_web.dart'
    if (dart.library.io) 'desktop_window_io.dart' as impl;

/// 桌面端窗口管理服务
///
/// 三态条件导入实现：
/// - 原生桌面（Windows/macOS/Linux）→ desktop_window_io.dart
///   （window_manager 无边框窗口 + tray_manager 托盘 + 状态持久化）
/// - Web/Electron 壳 → desktop_window_web.dart（window.desktopHost JS 桥）
/// - 其他（Android/iOS 宽屏等）→ desktop_window_stub.dart（no-op 兜底）
class DesktopWindowService {
  /// 原生桌面：初始化无边框窗口/托盘/状态持久化（幂等，可重复调用）
  static Future<void> init() => impl.initDesktopWindow();

  /// 最小化窗口
  static void minimize() {
    impl.sendDesktopAction('minimize');
  }

  /// 最大化或还原窗口
  static void maximize() {
    impl.sendDesktopAction('maximize');
  }

  /// 关闭窗口（原生端默认隐藏到托盘）
  static void close() {
    impl.sendDesktopAction('close');
  }

  /// 切换窗口置顶
  static void togglePin() {
    impl.sendDesktopAction('pin');
  }

  /// 显式退出应用（托盘菜单使用）
  static void exitApp() {
    impl.sendDesktopAction('exit');
  }

  /// 重新加载
  static void reload() {
    impl.sendDesktopAction('reload');
  }

  /// 打开或关闭开发者工具
  static void toggleDevTools() {
    impl.sendDesktopAction('devtools');
  }

  /// 当前实现是否提供最大化/置顶状态事件流。
  /// 原生桌面为 true（UI 订阅事件即可）；Web 壳为 false（UI 需本地翻转兜底）。
  static bool get supportsStateEvents => impl.supportsStateEvents;

  /// 最大化状态变化流（仅原生桌面有事件）
  static Stream<bool> get maximizedChanges => impl.maximizedChanges;

  /// 置顶状态变化流（仅原生桌面有事件）
  static Stream<bool> get pinnedChanges => impl.pinnedChanges;

  /// 用系统默认浏览器打开外部链接
  static Future<void> openExternalUrl(String url) => impl.openExternalUrl(url);

  /// 顶栏拖拽移动区域：原生为 DragToMoveArea（双击切换最大化），
  /// Web/其他平台直接透传 child。
  static Widget windowDragArea({required Widget child}) =>
      impl.createWindowDragArea(child: child);
}
