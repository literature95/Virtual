// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/settings_provider.dart';
import '../../theme/tavo_brand.dart';
import 'desktop_chat_canvas.dart';
import 'desktop_conversation_sidebar.dart';
import 'desktop_inspector_panel.dart';
import 'desktop_login_dialog.dart';
import 'desktop_theme.dart';

/// 桌面端专属多列工作台外壳（Desktop Workbench Shell）
///
/// 采用现代桌面级生产力应用的标准布局（Master-Detail-Inspector）：
/// - 列 1: 极窄活动栏 (Activity Bar, 68px)
/// - 列 2: 会话列表次级栏 (Conversation Sidebar, 300px)
/// - 列 3: 主工作画布 (Main Stage, 自适应宽)
/// - 列 4: 检查器面板 (Inspector Panel, 340px, 可平滑折叠)
class DesktopWorkbenchShell extends StatefulWidget {
  final String currentPath;
  final Widget child;

  const DesktopWorkbenchShell({
    super.key,
    required this.currentPath,
    required this.child,
  });

  @override
  State<DesktopWorkbenchShell> createState() => _DesktopWorkbenchShellState();
}

class _DesktopWorkbenchShellState extends State<DesktopWorkbenchShell> {
  bool _isInspectorOpen = true;

  void _toggleInspector() {
    setState(() {
      _isInspectorOpen = !_isInspectorOpen;
    });
  }

  /// 提取当前路由中的对话 ID（若存在）
  String? _getActiveConversationId() {
    final path = widget.currentPath;
    if (path.startsWith('/chat/')) {
      final segments = path.split('/');
      if (segments.length >= 3) {
        return segments[2];
      }
    }
    return null;
  }

  /// 提取当前对话绑定的角色 ID（供检查器使用）
  String? _getActiveCharacterId(String? conversationId) {
    if (conversationId == null) return null;
    final chatProvider = context.read<ChatProvider>();
    try {
      final conv = chatProvider.conversations.firstWhere(
        (c) => c.id == conversationId,
      );
      return conv.characterId;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeConvId = _getActiveConversationId();
    final activeCharId = _getActiveCharacterId(activeConvId);
    final isChatRoute = widget.currentPath.startsWith('/chat');

    // 快捷键支持：Ctrl + I 切换检查器，Ctrl + N 新建对话
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyI, control: true):
            _toggleInspector,
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): () {
          // 触发新建对话
          context.go('/chat');
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── 第一列：左侧现代桌面导航栏 ──
              _buildActivityBar(context),

              // ── 右侧工作台多列区域（全局顶栏 + 主画布舞台） ──
              Expanded(
                child: Column(
                  children: [
                    // 顶部工作台全局导航栏 (含搜索框与右上角醒目登录按钮/用户信息胶囊)
                    _buildDesktopHeader(context),

                    // 下方多列舞台区域 (会话列表 + 主舞台 + 检查器)
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // ── 第二列：会话列表栏 (仅在 /chat 模式下常驻) ──
                          if (isChatRoute)
                            DesktopConversationSidebar(
                              activeConversationId: activeConvId,
                              onSelectConversation: (id) {
                                context.go('/chat/$id');
                              },
                            ),

                          // ── 第三列：主内容舞台 (主聊天画布或其它页面) ──
                          Expanded(
                            child: isChatRoute
                                ? DesktopChatCanvas(
                                    conversationId: activeConvId,
                                    isInspectorOpen: _isInspectorOpen,
                                    onToggleInspector: _toggleInspector,
                                    onStartNewChat: () {
                                      context.go('/chat');
                                    },
                                  )
                                : _buildGenericDesktopCanvas(
                                    context, widget.child),
                          ),

                          // ── 第四列：右侧检查器面板 (可平滑折叠) ──
                          if (isChatRoute && activeConvId != null)
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeInOut,
                              width: _isInspectorOpen
                                  ? DesktopTheme.inspectorWidth
                                  : 0,
                              child: _isInspectorOpen
                                  ? DesktopInspectorPanel(
                                      characterId: activeCharId,
                                      onClose: () => setState(
                                          () => _isInspectorOpen = false),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 第一列：左侧现代桌面导航栏 (仿抖音电脑端宽版边栏风格)
  Widget _buildActivityBar(BuildContext context) {
    final borderColor = DesktopTheme.borderColor(context);
    final activityBg = DesktopTheme.activityBarBg(context);
    final path = widget.currentPath;

    final isHome = path == '/home' || path == '/';
    final isChat = path.startsWith('/chat');
    final isCharacters =
        path.startsWith('/characters') || path.startsWith('/character/');
    final isDiscover = path.startsWith('/discover');
    final isLorebooks = path.startsWith('/lorebook');
    final isEndpoints = path.startsWith('/endpoint');
    final isSettings = path.startsWith('/settings') ||
        path.startsWith('/presets') ||
        path.startsWith('/theme');
    final isProfile = path.startsWith('/profile');

    return Container(
      width: DesktopTheme.activityBarWidth,
      decoration: BoxDecoration(
        color: activityBg,
        border: Border(
          right: BorderSide(color: borderColor, width: 1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 顶部品牌 Logo 与应用名 (与 Web 端完全统一的官方渐变 Logo 与品牌标识，无 PC 标签)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Row(
              children: [
                TavoBrand.logo(size: 28),
                const SizedBox(width: 10),
                ShaderMask(
                  shaderCallback: (bounds) =>
                      TavoColors.signGradient.createShader(
                    Rect.fromLTWH(0, 0, bounds.width, bounds.height),
                  ),
                  child: const Text(
                    'Virtual',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 4),

          // 核心发现与交互区 (第一组)
          _buildActivityItem(
            context: context,
            icon: Icons.storefront_outlined,
            activeIcon: Icons.storefront_rounded,
            label: '广场',
            isActive: isHome,
            onTap: () => context.go('/home'),
          ),
          _buildActivityItem(
            context: context,
            icon: Icons.chat_bubble_outline_rounded,
            activeIcon: Icons.chat_bubble_rounded,
            label: '对话',
            isActive: isChat,
            onTap: () => context.go('/chat'),
          ),
          _buildActivityItem(
            context: context,
            icon: Icons.face_3_outlined,
            activeIcon: Icons.face_3_rounded,
            label: '角色',
            isActive: isCharacters,
            onTap: () => context.go('/characters'),
          ),
          _buildActivityItem(
            context: context,
            icon: Icons.explore_outlined,
            activeIcon: Icons.explore_rounded,
            label: '社区',
            isActive: isDiscover,
            onTap: () => context.go('/discover'),
          ),
          _buildActivityItem(
            context: context,
            icon: Icons.person_outline_rounded,
            activeIcon: Icons.person_rounded,
            label: '我的',
            isActive: isProfile,
            onTap: () {
              final auth = context.read<AuthProvider>();
              if (!auth.isLoggedIn) {
                showDesktopLoginDialog(context);
              } else {
                context.go('/profile');
              }
            },
          ),

          // 分组分隔线
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Divider(
              height: 1,
              thickness: 1,
              color: borderColor.withOpacity(0.6),
            ),
          ),

          // 工具与设置区 (第二组)
          _buildActivityItem(
            context: context,
            icon: Icons.auto_stories_outlined,
            activeIcon: Icons.auto_stories_rounded,
            label: '世界书',
            isActive: isLorebooks,
            onTap: () => context.go('/lorebooks'),
          ),
          _buildActivityItem(
            context: context,
            icon: Icons.hub_outlined,
            activeIcon: Icons.hub_rounded,
            label: '模型端点',
            isActive: isEndpoints,
            onTap: () => context.go('/endpoints'),
          ),
          _buildActivityItem(
            context: context,
            icon: Icons.settings_outlined,
            activeIcon: Icons.settings_rounded,
            label: '设置',
            isActive: isSettings,
            onTap: () => context.push('/settings'),
          ),

          const Spacer(),

          // 仿抖音 PC：底部移动端 App 下载指引卡片
          _buildAppDownloadCard(context),
          const SizedBox(height: 4),

          // 仿抖音 PC：底部版权与版本号
          _buildCopyrightInfo(context),
          const SizedBox(height: 4),

          // 仿抖音 PC：底部三联功能图标栏 (意见反馈, 快捷键与帮助, 设置)
          _buildBottomUtilityBar(context),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildActivityItem({
    required BuildContext context,
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
    Widget? trailing,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final activeBg = isDark
        ? const Color(0xFF282B37)
        : theme.colorScheme.primary.withOpacity(0.12);
    final activeTextColor = isDark ? Colors.white : theme.colorScheme.primary;
    final inactiveTextColor =
        isDark ? const Color(0xFF90929A) : const Color(0xFF475569);
    final hoverColor = isDark
        ? Colors.white.withOpacity(0.06)
        : Colors.black.withOpacity(0.04);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          hoverColor: hoverColor,
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: isActive ? activeBg : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(
                  isActive ? activeIcon : icon,
                  size: 20,
                  color: isActive ? activeTextColor : inactiveTextColor,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                      color: isActive ? activeTextColor : inactiveTextColor,
                    ),
                  ),
                ),
                if (trailing != null) trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 仿抖音 PC：左下角移动端下载指引卡片
  Widget _buildAppDownloadCard(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E212C) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDark ? const Color(0xFF2B2F3D) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TavoBrand.logo(size: 16),
                const SizedBox(width: 6),
                Text(
                  'Virtual 移动端',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              '随时随地 多端畅聊',
              style: TextStyle(
                fontSize: 10,
                color: isDark ? const Color(0xFF8C909F) : const Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 26,
              child: ElevatedButton(
                onPressed: () => _showAppDownloadDialog(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF20D5EC),
                  foregroundColor: const Color(0xFF0F141C),
                  elevation: 0,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                child: const Text(
                  '下载 APP',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 仿抖音 PC：底部版本与版权微标
  Widget _buildCopyrightInfo(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? const Color(0xFF555B6D) : const Color(0xFF94A3B8);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '2026 © Virtual',
            style: TextStyle(
              fontSize: 10,
              color: textColor,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            'v1.0.0 正式版',
            style: TextStyle(
              fontSize: 9.5,
              color: textColor.withOpacity(0.8),
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }

  /// 仿抖音 PC：底部三联功能图标栏 (意见反馈, 快捷键, 设置)
  Widget _buildBottomUtilityBar(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final iconColor = isDark ? const Color(0xFF7E8494) : const Color(0xFF64748B);
    final hoverColor = isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.05);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildUtilityIconButton(
            icon: Icons.chat_bubble_outline_rounded,
            tooltip: '意见反馈',
            color: iconColor,
            hoverColor: hoverColor,
            onTap: () => _showFeedbackDialog(context),
          ),
          _buildUtilityIconButton(
            icon: Icons.help_outline_rounded,
            tooltip: '快捷键与帮助',
            color: iconColor,
            hoverColor: hoverColor,
            onTap: () => _showShortcutsDialog(context),
          ),
          _buildUtilityIconButton(
            icon: Icons.settings_outlined,
            tooltip: '应用设置',
            color: iconColor,
            hoverColor: hoverColor,
            onTap: () => context.push('/settings'),
          ),
        ],
      ),
    );
  }

  Widget _buildUtilityIconButton({
    required IconData icon,
    required String tooltip,
    required Color color,
    required Color hoverColor,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          hoverColor: hoverColor,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Icon(icon, size: 16, color: color),
          ),
        ),
      ),
    );
  }

  /// 弹出移动端下载对话框
  void _showAppDownloadDialog(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) {
        return Dialog(
          backgroundColor: isDark ? const Color(0xFF1E212B) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isDark ? const Color(0xFF2C303E) : const Color(0xFFE2E8F0),
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          TavoBrand.logo(size: 24),
                          const SizedBox(width: 8),
                          Text(
                            'Virtual 移动端下载',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        splashRadius: 18,
                        color: isDark ? Colors.white54 : Colors.black54,
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: 140,
                    height: 140,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF20D5EC), width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF20D5EC).withOpacity(0.15),
                          blurRadius: 12,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.qr_code_2_rounded,
                            size: 96,
                            color: Colors.black87,
                          ),
                          Text(
                            '扫码直接下载',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '支持 Android / iOS / Web 数据多端漫游',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isDark ? Colors.white70 : Colors.black87,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '手机随时畅聊，角色与记忆实时无缝同步',
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? const Color(0xFF8C909F) : const Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 40,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Clipboard.setData(const ClipboardData(
                          text: 'https://virtual.literature95.com/download/virtual.apk',
                        ));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('已复制 Android APK 下载地址到剪贴板！'),
                            duration: Duration(seconds: 2),
                          ),
                        );
                        Navigator.of(ctx).pop();
                      },
                      icon: const Icon(Icons.android_rounded, size: 18),
                      label: const Text(
                        '下载 Android APK (v1.0.0)',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF20D5EC),
                        foregroundColor: const Color(0xFF0F141C),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// 弹出快捷键指南对话框
  void _showShortcutsDialog(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) {
        return Dialog(
          backgroundColor: isDark ? const Color(0xFF1E212B) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isDark ? const Color(0xFF2C303E) : const Color(0xFFE2E8F0),
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.keyboard_rounded,
                            size: 22,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '桌面端快捷键指南',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        splashRadius: 18,
                        color: isDark ? Colors.white54 : Colors.black54,
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildShortcutRow('Ctrl + N', '新建角色对话', isDark),
                  _buildShortcutRow('Ctrl + I', '展开 / 收起角色检查器', isDark),
                  _buildShortcutRow('Ctrl + K', '聚焦搜索栏', isDark),
                  _buildShortcutRow('Enter', '发送当前聊天消息', isDark),
                  _buildShortcutRow('Shift + Enter', '文本框内换行输入', isDark),
                  _buildShortcutRow('Esc', '关闭当前弹窗 / 对话框', isDark),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildShortcutRow(String keys, String description, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            description,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF2A2E3D) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: isDark ? const Color(0xFF383D4E) : const Color(0xFFE2E8F0),
              ),
            ),
            child: Text(
              keys,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                fontFamily: 'monospace',
                color: isDark ? const Color(0xFF20D5EC) : const Color(0xFF0284C7),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 弹出意见反馈对话框
  void _showFeedbackDialog(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final controller = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        return Dialog(
          backgroundColor: isDark ? const Color(0xFF1E212B) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isDark ? const Color(0xFF2C303E) : const Color(0xFFE2E8F0),
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 20,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '意见反馈与建议',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        splashRadius: 18,
                        color: isDark ? Colors.white54 : Colors.black54,
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '您的每一条建议都能帮助 Virtual 变得更好：',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? const Color(0xFF8C909F) : const Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: controller,
                    maxLines: 4,
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    decoration: InputDecoration(
                      hintText: '描述您遇到的问题或期望的功能...',
                      hintStyle: TextStyle(
                        fontSize: 12.5,
                        color: isDark ? Colors.white30 : Colors.black38,
                      ),
                      filled: true,
                      fillColor: isDark ? const Color(0xFF272A37) : const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.all(12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: isDark ? const Color(0xFF383D4E) : const Color(0xFFE2E8F0),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: isDark ? const Color(0xFF383D4E) : const Color(0xFFE2E8F0),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFF20D5EC)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: Text(
                          '取消',
                          style: TextStyle(
                            color: isDark ? Colors.white60 : Colors.black54,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('已收到您的宝贵反馈，感谢支持！'),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF20D5EC),
                          foregroundColor: const Color(0xFF0F141C),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        ),
                        child: const Text(
                          '提交反馈',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// 顶部工作台全局导航栏 (对标抖音 PC 桌面端顶栏：搜索框 + 快捷操作 + 醒目右上角登录/用户胶囊)
  Widget _buildDesktopHeader(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final borderColor = DesktopTheme.borderColor(context);
    final headerBg = DesktopTheme.activityBarBg(context);
    final auth = context.watch<AuthProvider>();
    final settings = context.watch<SettingsProvider>();
    final user = auth.user;

    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: headerBg,
        border: Border(
          bottom: BorderSide(color: borderColor, width: 1),
        ),
      ),
      child: Row(
        children: [
          // 仿抖音 PC 居中/居左搜索框 (带内嵌搜索按钮与快捷键提示)
          Container(
            width: 380,
            height: 36,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E212B) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isDark ? const Color(0xFF2C303E) : const Color(0xFFE2E8F0),
              ),
            ),
            padding: const EdgeInsets.only(left: 12, right: 3),
            child: Row(
              children: [
                Icon(
                  Icons.search_rounded,
                  size: 16,
                  color: isDark ? Colors.white38 : Colors.black38,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '搜索角色、世界书或对话...',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isDark ? Colors.white38 : Colors.black38,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  margin: const EdgeInsets.only(right: 6),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white10 : Colors.black.withOpacity(0.06),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'Ctrl K',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white38 : Colors.black45,
                    ),
                  ),
                ),
                // 内嵌“搜索”操作按钮 (抖音 PC 风格)
                Material(
                  color: isDark ? const Color(0xFF2E3242) : const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(15),
                  child: InkWell(
                    onTap: () => context.go('/discover'),
                    borderRadius: BorderRadius.circular(15),
                    child: Container(
                      height: 30,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      child: Text(
                        '搜索',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const Spacer(),

          // 快捷功能区：主题切换
          IconButton(
            icon: Icon(
              isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              size: 18,
            ),
            tooltip: isDark ? '切换浅色模式' : '切换深色模式',
            splashRadius: 18,
            color: isDark ? Colors.white70 : Colors.black54,
            onPressed: () {
              final newMode = isDark ? ThemeMode.light : ThemeMode.dark;
              settings.setThemeMode(newMode);
            },
          ),
          const SizedBox(width: 4),

          // 快捷功能区：设置
          IconButton(
            icon: const Icon(Icons.settings_outlined, size: 18),
            tooltip: '应用设置',
            splashRadius: 18,
            color: isDark ? Colors.white70 : Colors.black54,
            onPressed: () => context.push('/settings'),
          ),

          const SizedBox(width: 12),

          // 右上角：登录按钮 (未登录时仿抖音 PC 顶栏醒目渐变胶囊；登录后显示头像昵称胶囊)
          if (!auth.isLoggedIn)
            ElevatedButton(
              onPressed: () => showDesktopLoginDialog(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFE2C55),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                padding: EdgeInsets.zero,
              ),
              child: Ink(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFE2C55), Color(0xFFFF416C)],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFFE2C55).withOpacity(0.35),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.person_rounded, size: 15, color: Colors.white),
                      SizedBox(width: 6),
                      Text(
                        '登 录',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => context.go('/profile'),
                borderRadius: BorderRadius.circular(20),
                hoverColor: isDark
                    ? Colors.white.withOpacity(0.08)
                    : Colors.black.withOpacity(0.05),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withOpacity(0.06)
                        : Colors.black.withOpacity(0.04),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withOpacity(0.08)
                          : Colors.black.withOpacity(0.06),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 12,
                        backgroundColor:
                            theme.colorScheme.primary.withOpacity(0.2),
                        child: Text(
                          (user?.nickname != null && user!.nickname!.isNotEmpty)
                              ? user.nickname!.characters.first
                              : 'U',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        (user?.nickname != null && user!.nickname!.isNotEmpty)
                            ? user.nickname!
                            : (user?.email != null ? user!.email.split('@').first : '用户'),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: isDark ? Colors.white38 : Colors.black38,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 非聊天页面在桌面端工作台下的容器（去除移动端 560px 限宽，提供沉浸自适应画布）
  Widget _buildGenericDesktopCanvas(BuildContext context, Widget child) {
    return Container(
      color: DesktopTheme.canvasBg(context),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: child,
        ),
      ),
    );
  }
}
