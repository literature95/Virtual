import 'dart:js_interop';

import 'package:flutter/material.dart';

/// 桌面端窗口能力 —— Web/Electron 壳实现（经 preload.js 的 window.desktopHost 桥）。

const bool supportsStateEvents = false;

@JS('sendDesktopAction')
external void _sendDesktopAction(JSString action, [JSAny? data]);

void sendDesktopAction(String action, [dynamic data]) {
  try {
    if (data != null) {
      _sendDesktopAction(action.toJS, (data.toString()).toJS);
    } else {
      _sendDesktopAction(action.toJS);
    }
  } catch (_) {}
}

Future<void> initDesktopWindow() async {}

Stream<bool> get maximizedChanges => const Stream<bool>.empty();

Stream<bool> get pinnedChanges => const Stream<bool>.empty();

Future<void> openExternalUrl(String url) async {}

Widget createWindowDragArea({required Widget child}) => child;
