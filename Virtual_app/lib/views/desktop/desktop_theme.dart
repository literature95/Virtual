import 'package:flutter/material.dart';

/// 桌面端工作台专属设计常量与样式表
class DesktopTheme {
  DesktopTheme._();

  /// 导航栏宽度（左一栏，仿桌面端宽版现代导航）
  static const double activityBarWidth = 190.0;

  /// 次级导航 / 会话列表栏宽度（左二栏）
  static const double sidebarWidth = 300.0;

  /// 右侧检查器面板宽度（右一栏）
  static const double inspectorWidth = 340.0;

  /// 桌面聊天内容区域居中最大宽度（防止超宽带鱼屏上阅读行太长）
  static const double chatCanvasMaxWidth = 920.0;

  /// 桌面端圆角
  static const double radiusS = 6.0;
  static const double radiusM = 10.0;
  static const double radiusL = 14.0;
  static const double radiusCard = 12.0;

  /// 桌面端暗黑模式工作台背景梯度
  static const Color darkActivityBarBg = Color(0xFF12141A);
  static const Color darkSidebarBg = Color(0xFF181B22);
  static const Color darkCanvasBg = Color(0xFF1C2029);
  static const Color darkInspectorBg = Color(0xFF181B22);
  static const Color darkBorder = Color(0xFF222530);
  static const Color darkCardBg = Color(0xFF222733);
  static const Color darkCardHover = Color(0xFF2A303F);
  static const Color darkInputBg = Color(0xFF1E222B);

  /// 桌面端亮色模式工作台背景
  static const Color lightActivityBarBg = Color(0xFFF8FAFC);
  static const Color lightSidebarBg = Color(0xFFF1F5F9);
  static const Color lightCanvasBg = Color(0xFFFFFFFF);
  static const Color lightInspectorBg = Color(0xFFF1F5F9);
  static const Color lightBorder = Color(0xFFE2E8F0);
  static const Color lightCardBg = Color(0xFFFFFFFF);
  static const Color lightCardHover = Color(0xFFF1F5F9);
  static const Color lightInputBg = Color(0xFFFFFFFF);

  /// 根据主题获取表面色
  static Color activityBarBg(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? darkActivityBarBg
        : lightActivityBarBg;
  }

  static Color sidebarBg(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? darkSidebarBg
        : lightSidebarBg;
  }

  static Color canvasBg(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? darkCanvasBg
        : lightCanvasBg;
  }

  static Color inspectorBg(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? darkInspectorBg
        : lightInspectorBg;
  }

  static Color borderColor(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? darkBorder
        : lightBorder;
  }

  static Color cardBg(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? darkCardBg
        : lightCardBg;
  }

  static Color cardHover(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? darkCardHover
        : lightCardHover;
  }

  static Color inputBg(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? darkInputBg
        : lightInputBg;
  }
}
