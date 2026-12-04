import 'package:flutter/material.dart';

/// 桌面端工作台专属设计常量与样式表
class DesktopTheme {
  DesktopTheme._();

  /// 导航栏宽度（左一栏，展开 200px，折叠 64px）
  static const double activityBarWidth = 200.0;
  static const double activityBarCollapsedWidth = 64.0;

  /// 次级导航 / 会话列表栏宽度（左二栏）
  static const double sidebarWidth = 280.0;

  /// 右侧检查器面板宽度（右一栏）
  static const double inspectorWidth = 340.0;

  /// 桌面聊天内容区域居中最大宽度（防止超宽带鱼屏上阅读行太长）
  static const double chatCanvasMaxWidth = 920.0;

  /// 桌面端圆角
  static const double radiusS = 6.0;
  static const double radiusM = 10.0;
  static const double radiusL = 14.0;
  static const double radiusCard = 10.0;

  /// 桌面端暗黑模式工作台背景（严格对标 UI原型图.html 设计规范）
  static const Color darkActivityBarBg = Color(0xFF000000);
  static const Color darkSidebarBg = Color(0xFF000000);
  static const Color darkCanvasBg = Color(0xFF000000);
  static const Color darkInspectorBg = Color(0xFF0A0A0A);
  static const Color darkBorder = Color(0xFF161616);
  static const Color darkCardBg = Color(0xFF0A0A0A);
  static const Color darkCardHover = Color(0xFF121212);
  static const Color darkCardHoverBg = Color(0xFF121212);
  static const Color darkInputBg = Color(0xFF121212);
  static const Color darkSurface = Color(0xFF121212);
  static const Color darkSurfaceHover = Color(0xFF1A1A1A);
  static const Color darkText = Color(0xFFEDEDED);
  static const Color darkMuted = Color(0xFF888888);
  static const Color darkMutedText = Color(0xFF888888);
  static const Color darkAccentRed = Color(0xFFE5484D);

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

/// 桌面端设计系统 Token 规范 (DshTokens + DesktopNative 规格)
class DesktopTokens {
  DesktopTokens._();

  // ── 间距规范 (4dp 栅格) ──
  static const double space2 = 2.0;
  static const double space4 = 4.0;
  static const double space6 = 6.0;
  static const double space8 = 8.0;
  static const double space10 = 10.0;
  static const double space12 = 12.0;
  static const double space16 = 16.0;
  static const double space20 = 20.0;
  static const double space24 = 24.0;
  static const double space32 = 32.0;
  static const double space48 = 48.0;

  // ── 圆角规范 ──
  static const double radiusS = 6.0;
  static const double radiusM = 10.0;
  static const double radiusCard = 12.0;
  static const double radiusL = 14.0;
  static const double radiusXL = 18.0;
  static const double radiusPill = 999.0;

  // ── 动效时长与缓动 ──
  static const Duration durationFast = Duration(milliseconds: 150);
  static const Duration durationNormal = Duration(milliseconds: 200);
  static const Duration durationSlow = Duration(milliseconds: 300);
  static const Curve curveFast = Curves.easeOutCubic;
  static const Curve curveDefault = Curves.easeInOut;

  // ── 鼠标光标规范 ──
  static const MouseCursor clickCursor = SystemMouseCursors.click;
  static const MouseCursor textCursor = SystemMouseCursors.text;
  static const MouseCursor resizeCursor = SystemMouseCursors.resizeColumn;

  // ── 品牌与强调色 ──
  static const Color accentElectricPurple = Color(0xFF7C3AED);
  static const Color accentCyan = Color(0xFF25F4EE);
  static const Color brandRed = Color(0xFFFE2C55); // 抖音红 / 强吸引力动作色
  static const Color douyinSurface = Color(0xFF252732);
  static const Color douyinHover = Color(0xFF2A2D3A);
  static const Color douyinTextPrimary = Color(0xFFFFFFFF);
  static const Color douyinTextSecondary = Color(0xFF8E8F94);
  static const Color douyinTextMuted = Color(0xFF636570);
  static const Color statusSuccess = Color(0xFF10B981);
  static const Color statusWarning = Color(0xFFF59E0B);
  static const Color statusDanger = Color(0xFFFE2C55);
}
