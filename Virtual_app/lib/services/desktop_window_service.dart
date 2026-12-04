import 'desktop_window_stub.dart'
    if (dart.library.js_interop) 'desktop_window_web.dart' as impl;

/// 桌面端窗口管理服务 (Electron / Web JS 交互桥梁)
class DesktopWindowService {
  /// 最小化窗口
  static void minimize() {
    impl.sendDesktopAction('minimize');
  }

  /// 最大化或还原窗口
  static void maximize() {
    impl.sendDesktopAction('maximize');
  }

  /// 关闭窗口
  static void close() {
    impl.sendDesktopAction('close');
  }

  /// 切换窗口置顶
  static void togglePin() {
    impl.sendDesktopAction('pin');
  }

  /// 重新加载
  static void reload() {
    impl.sendDesktopAction('reload');
  }

  /// 打开或关闭开发者工具
  static void toggleDevTools() {
    impl.sendDesktopAction('devtools');
  }
}
