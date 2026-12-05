import 'package:flutter/material.dart';

/// 桌面端窗口能力 —— 非 Web 平台的空实现兜底。
///
/// 命中条件：既非 Web（js_interop）也非原生桌面走 io 实现的场景
/// （例如 Android/iOS 宽屏设备触发桌面布局时）。所有操作均为 no-op，
/// 避免 Android 平板误调 window_manager 抛 MissingPluginException。
const bool supportsStateEvents = false;

Future<void> initDesktopWindow() async {}

void sendDesktopAction(String action, [dynamic data]) {
  // 非 Web / 非原生桌面的空实现
}

Stream<bool> get maximizedChanges => const Stream<bool>.empty();

Stream<bool> get pinnedChanges => const Stream<bool>.empty();

Future<void> openExternalUrl(String url) async {}

Widget createWindowDragArea({required Widget child}) => child;
