// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/character_provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/settings_provider.dart';
import '../../theme/tavo_brand.dart';
import '../common/app_dialogs.dart';
import 'desktop_arena_view.dart';
import 'desktop_characters_view.dart';
import 'desktop_chat_canvas.dart';
import 'desktop_discover_view.dart';
import 'desktop_endpoints_view.dart';
import 'desktop_settings_view.dart';
import 'desktop_conversation_sidebar.dart';
import 'desktop_home_view.dart';
import 'desktop_inspector_panel.dart';
import 'desktop_login_dialog.dart';
import 'desktop_lorebook_view.dart';
import 'desktop_profile_view.dart';
import 'desktop_secondary_page_host.dart';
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

    // 快捷键支持：Ctrl + I 切换检查器，Ctrl + N 新建对话，Ctrl + K 快捷指令搜索
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyI, control: true):
            _toggleInspector,
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): () {
          // 触发新建对话
          context.go('/chat');
        },
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
          _showCommandPalette(context);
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
                                : _dispatchDesktopView(
                                    context, widget.currentPath, widget.child),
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
    final isArena = path.startsWith('/arena');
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

          // 导航项区域（支持低分辨率屏幕滚动防溢出）
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                      color: borderColor.withValues(alpha: 0.6),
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
                    icon: Icons.compare_arrows_outlined,
                    activeIcon: Icons.compare_arrows_rounded,
                    label: '竞技对战',
                    isActive: isArena,
                    onTap: () => context.go('/arena'),
                  ),
                  _buildActivityItem(
                    context: context,
                    icon: Icons.settings_outlined,
                    activeIcon: Icons.settings_rounded,
                    label: '设置',
                    isActive: isSettings,
                    onTap: () => context.push('/settings'),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 6),

          // 仿抖音 PC：底部移动端 App 下载指引卡片
          _buildAppDownloadCard(context),
          const SizedBox(height: 4),

          // 仿抖音 PC：底部版权与版本号
          _buildCopyrightInfo(context),
          const SizedBox(height: 4),

          // 桌面端底部实用工具栏 (意见反馈, 快捷键, 设置)
          _buildBottomUtilityBar(context),
          const SizedBox(height: 10),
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
              color: textColor.withValues(alpha: 0.8),
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }

  /// 弹出移动端下载对话框（真机可扫码、直接下载与复制直链）
  void _showAppDownloadDialog(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    const downloadUrl = 'https://virtual.literature95.com/download/virtual.apk';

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
                    width: 148,
                    height: 148,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF20D5EC), width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF20D5EC).withValues(alpha: 0.2),
                          blurRadius: 12,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.asset(
                        'assets/images/app_download_qr.png',
                        width: 132,
                        height: 132,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.qr_code_2_rounded,
                              size: 80,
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
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '手机扫码直接下载 Android 安装包',
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white : Colors.black87,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '支持 Android / iOS PWA / Web 多端数据漫游',
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? const Color(0xFF8C909F) : const Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Clipboard.setData(const ClipboardData(
                              text: downloadUrl,
                            ));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('已复制 Android APK 下载地址到剪贴板！'),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('复制直链'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                            side: BorderSide(
                              color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            await openExternalUrl(downloadUrl);
                          },
                          icon: const Icon(Icons.download_rounded, size: 16),
                          label: const Text('立即下载'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF20D5EC),
                            foregroundColor: const Color(0xFF0F141C),
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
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

  /// 底部三联功能图标栏 (意见反馈, 快捷键, 设置)
  Widget _buildBottomUtilityBar(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final iconColor = isDark ? const Color(0xFF7E8494) : const Color(0xFF64748B);
    final hoverColor = isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05);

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
          // 桌面级 Command Palette / 全局搜索入口 (支持鼠标点击与 Ctrl+K 快捷键)
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => _showCommandPalette(context),
              child: Container(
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
                      color: isDark ? const Color(0xFF20D5EC) : const Color(0xFF7C3AED),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '快捷指令与全局搜索...',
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
                          color: isDark ? const Color(0xFF20D5EC) : const Color(0xFF7C3AED),
                        ),
                      ),
                    ),
                    // 内嵌“搜索”操作按钮
                    Material(
                      color: isDark ? const Color(0xFF282D3D) : const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(15),
                      child: InkWell(
                        onTap: () => _showCommandPalette(context),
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

          // 右上角：登录按钮 (未登录时显示品牌渐变胶囊；登录后显示头像昵称胶囊)
          if (!auth.isLoggedIn)
            ElevatedButton(
              onPressed: () => showDesktopLoginDialog(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF7C3AED),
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
                    colors: [Color(0xFF7C3AED), Color(0xFF20D5EC)],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF7C3AED).withOpacity(0.35),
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

  /// 弹出桌面端快捷指令与全局搜索模态框 (Command Palette)
  void _showCommandPalette(BuildContext context) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withOpacity(0.55),
      builder: (ctx) => const _DesktopCommandPaletteDialog(),
    );
  }

  /// 桌面端主舞台分发器：核心页面在 Task 3-10 中接入专属视图，次级工具页面接入 DesktopSecondaryPageHost
  Widget _dispatchDesktopView(
      BuildContext context, String path, Widget fallbackChild) {
    if (path == '/home' || path == '/') {
      return const DesktopHomeView();
    }
    if (path.startsWith('/characters')) {
      return const DesktopCharactersView();
    }
    if (path.startsWith('/discover')) {
      return const DesktopDiscoverView();
    }
    if (path.startsWith('/lorebook')) {
      return const DesktopLorebookView();
    }
    if (path.startsWith('/endpoint')) {
      return const DesktopEndpointsView();
    }
    if (path.startsWith('/arena')) {
      return const DesktopArenaView();
    }
    if (path.startsWith('/settings')) {
      return const DesktopSettingsView();
    }
    if (path.startsWith('/profile')) {
      return const DesktopProfileView();
    }
    if (path.startsWith('/regex')) {
      return DesktopSecondaryPageHost(
        title: '正则表达式',
        breadcrumb: '工具 / 规则管理',
        child: fallbackChild,
      );
    }
    if (path.startsWith('/preset')) {
      return DesktopSecondaryPageHost(
        title: '模型预设',
        breadcrumb: '工具 / 预设模板',
        child: fallbackChild,
      );
    }
    if (path.startsWith('/plugin')) {
      return DesktopSecondaryPageHost(
        title: '扩展插件',
        breadcrumb: '工具 / 插件库',
        child: fallbackChild,
      );
    }
    if (path.startsWith('/order')) {
      return DesktopSecondaryPageHost(
        title: '委托订单',
        breadcrumb: '交易 / 订单管理',
        child: fallbackChild,
      );
    }
    if (path.startsWith('/wallet')) {
      return DesktopSecondaryPageHost(
        title: '钱包明细',
        breadcrumb: '个人 / 资产与账单',
        child: fallbackChild,
      );
    }
    return _buildGenericDesktopCanvas(context, fallbackChild);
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

class _CommandPaletteEntry {
  final IconData icon;
  final String title;
  final String subtitle;
  final String category;
  final VoidCallback onTap;

  const _CommandPaletteEntry({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.onTap,
  });
}

class _DesktopCommandPaletteDialog extends StatefulWidget {
  const _DesktopCommandPaletteDialog();

  @override
  State<_DesktopCommandPaletteDialog> createState() =>
      _DesktopCommandPaletteDialogState();
}

class _DesktopCommandPaletteDialogState
    extends State<_DesktopCommandPaletteDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      setState(() {
        _selectedIndex = 0;
      });
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  List<_CommandPaletteEntry> _getEntries(BuildContext context) {
    final query = _searchCtrl.text.trim().toLowerCase();
    final results = <_CommandPaletteEntry>[];

    // 1. 快捷动作与导航
    final navActions = [
      _CommandPaletteEntry(
        icon: Icons.add_comment_outlined,
        title: '新建会话',
        subtitle: '开启全新多轮智能对话',
        category: '操作',
        onTap: () => context.go('/chat'),
      ),
      _CommandPaletteEntry(
        icon: Icons.storefront_outlined,
        title: '社区广场',
        subtitle: '探索热门角色与精选创作',
        category: '导航',
        onTap: () => context.go('/home'),
      ),
      _CommandPaletteEntry(
        icon: Icons.face_3_outlined,
        title: '角色管理库',
        subtitle: '查看、编辑与管理我的角色',
        category: '导航',
        onTap: () => context.go('/characters'),
      ),
      _CommandPaletteEntry(
        icon: Icons.explore_outlined,
        title: '动态社区',
        subtitle: '浏览互动分享与社群动态',
        category: '导航',
        onTap: () => context.go('/discover'),
      ),
      _CommandPaletteEntry(
        icon: Icons.auto_stories_outlined,
        title: '世界书 (Lorebooks)',
        subtitle: '世界观设定集与背景记忆库',
        category: '工具',
        onTap: () => context.go('/lorebooks'),
      ),
      _CommandPaletteEntry(
        icon: Icons.hub_outlined,
        title: '模型端点配置',
        subtitle: '配置大语言模型 API 接入与参数',
        category: '工具',
        onTap: () => context.go('/endpoints'),
      ),
      _CommandPaletteEntry(
        icon: Icons.compare_arrows_rounded,
        title: '双模型对战竞技场 (Arena)',
        subtitle: '并发对比两路模型推理与流式性能指标',
        category: '工具',
        onTap: () => context.go('/arena'),
      ),
      _CommandPaletteEntry(
        icon: Icons.settings_outlined,
        title: '应用偏好设置',
        subtitle: '外观、网络与系统设置',
        category: '设置',
        onTap: () => context.push('/settings'),
      ),
    ];

    if (query.isEmpty) {
      results.addAll(navActions);
    } else {
      results.addAll(navActions.where((a) =>
          a.title.toLowerCase().contains(query) ||
          a.subtitle.toLowerCase().contains(query)));
    }

    // 2. 匹配已有角色 (来自 CharacterProvider)
    try {
      final charProvider = context.read<CharacterProvider>();
      final characters = charProvider.characters;
      for (final c in characters) {
        final matches = query.isEmpty ||
            c.name.toLowerCase().contains(query) ||
            (c.description ?? '').toLowerCase().contains(query) ||
            c.tags.any((t) => t.toLowerCase().contains(query));
        if (matches) {
          results.add(
            _CommandPaletteEntry(
              icon: Icons.face_rounded,
              title: c.name,
              subtitle: (c.description != null && c.description!.trim().isNotEmpty)
                  ? c.description!
                  : (c.tags.isNotEmpty ? c.tags.join(' · ') : '专属角色卡片'),
              category: '角色',
              onTap: () => context.go('/home/character/${c.id}'),
            ),
          );
        }
      }
    } catch (_) {}

    // 3. 匹配已有会话 (来自 ChatProvider)
    try {
      final chatProvider = context.read<ChatProvider>();
      final conversations = chatProvider.conversations;
      for (final conv in conversations) {
        final matches = query.isEmpty
            ? results.length < 12
            : conv.title.toLowerCase().contains(query);
        if (matches) {
          results.add(
            _CommandPaletteEntry(
              icon: Icons.chat_bubble_outline_rounded,
              title: conv.title,
              subtitle: '最近会话',
              category: '会话',
              onTap: () => context.go('/chat/${conv.id}'),
            ),
          );
        }
      }
    } catch (_) {}

    return results;
  }

  void _handleKey(KeyEvent event, List<_CommandPaletteEntry> entries) {
    if (event is! KeyDownEvent) return;

    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      if (entries.isNotEmpty && _selectedIndex < entries.length - 1) {
        setState(() => _selectedIndex++);
      }
    } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      if (_selectedIndex > 0) {
        setState(() => _selectedIndex--);
      }
    } else if (event.logicalKey == LogicalKeyboardKey.enter) {
      if (entries.isNotEmpty && _selectedIndex < entries.length) {
        final item = entries[_selectedIndex];
        Navigator.of(context).pop();
        item.onTap();
      }
    } else if (event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final entries = _getEntries(context);

    if (_selectedIndex >= entries.length && entries.isNotEmpty) {
      _selectedIndex = entries.length - 1;
    }

    final dialogBg = isDark ? const Color(0xFF161922) : Colors.white;
    final borderColor = isDark ? const Color(0xFF2E3344) : const Color(0xFFE2E8F0);
    final inputBg = isDark ? const Color(0xFF1E222F) : const Color(0xFFF1F5F9);

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      alignment: Alignment.topCenter,
      child: KeyboardListener(
        focusNode: _focusNode,
        onKeyEvent: (evt) => _handleKey(evt, entries),
        child: Container(
          width: 580,
          margin: const EdgeInsets.only(top: 40),
          decoration: BoxDecoration(
            color: dialogBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isDark ? 0.55 : 0.2),
                blurRadius: 36,
                offset: const Offset(0, 14),
              ),
              BoxShadow(
                color: const Color(0xFF7C3AED).withOpacity(0.08),
                blurRadius: 20,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 顶部搜索输入框
              Padding(
                padding: const EdgeInsets.all(14),
                child: TextField(
                  controller: _searchCtrl,
                  autofocus: true,
                  style: TextStyle(
                    fontSize: 14.5,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                  decoration: InputDecoration(
                    hintText: '搜索角色、会话、页面或输入快捷指令...',
                    hintStyle: TextStyle(
                      fontSize: 13.5,
                      color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: Color(0xFF20D5EC),
                    ),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            color: isDark ? Colors.white54 : Colors.black45,
                            onPressed: () => _searchCtrl.clear(),
                          )
                        : Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF282D3D)
                                        : const Color(0xFFE2E8F0),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'ESC 关闭',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? const Color(0xFF94A3B8)
                                          : const Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                    filled: true,
                    fillColor: inputBg,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: borderColor),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: borderColor),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                          color: Color(0xFF7C3AED), width: 1.5),
                    ),
                  ),
                ),
              ),

              Divider(height: 1, thickness: 1, color: borderColor),

              // 列表项
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 380),
                child: entries.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.search_off_rounded,
                                size: 40,
                                color: isDark ? Colors.white24 : Colors.black26,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                '未找到匹配的角色、会话或指令',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: isDark ? Colors.white38 : Colors.black38,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: entries.length,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 6),
                        itemBuilder: (ctx, index) {
                          final item = entries[index];
                          final isSelected = index == _selectedIndex;

                          return InkWell(
                            onTap: () {
                              Navigator.of(context).pop();
                              item.onTap();
                            },
                            onHover: (hovered) {
                              if (hovered) {
                                setState(() => _selectedIndex = index);
                              }
                            },
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 9),
                              margin: const EdgeInsets.symmetric(vertical: 2),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? (isDark
                                        ? const Color(0xFF222838)
                                        : const Color(0xFFEEF2F6))
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                                border: isSelected
                                    ? Border.all(
                                        color: const Color(0xFF7C3AED)
                                            .withOpacity(0.5),
                                        width: 1,
                                      )
                                    : null,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? const Color(0xFF7C3AED)
                                              .withOpacity(0.2)
                                          : (isDark
                                              ? const Color(0xFF1E222F)
                                              : const Color(0xFFF1F5F9)),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(
                                      item.icon,
                                      size: 16,
                                      color: isSelected
                                          ? const Color(0xFF20D5EC)
                                          : (isDark
                                              ? const Color(0xFF94A3B8)
                                              : const Color(0xFF64748B)),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.title,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: isSelected
                                                ? FontWeight.w600
                                                : FontWeight.w500,
                                            color: isDark
                                                ? Colors.white
                                                : Colors.black87,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          item.subtitle,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: isDark
                                                ? const Color(0xFF94A3B8)
                                                : const Color(0xFF64748B),
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? const Color(0xFF282D3D)
                                          : const Color(0xFFE2E8F0),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      item.category,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: isDark
                                            ? const Color(0xFF94A3B8)
                                            : const Color(0xFF64748B),
                                      ),
                                    ),
                                  ),
                                  if (isSelected) ...[
                                    const SizedBox(width: 8),
                                    const Icon(
                                      Icons.keyboard_return_rounded,
                                      size: 14,
                                      color: Color(0xFF20D5EC),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),

              Divider(height: 1, thickness: 1, color: borderColor),

              // 底部快捷键提示
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: [
                    _buildKeyHint('↑↓', '导航', isDark),
                    const SizedBox(width: 14),
                    _buildKeyHint('Enter', '确认打开', isDark),
                    const SizedBox(width: 14),
                    _buildKeyHint('Esc', '关闭', isDark),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKeyHint(String keyLabel, String action, bool isDark) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF222838) : const Color(0xFFE2E8F0),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            keyLabel,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: isDark ? const Color(0xFF20D5EC) : const Color(0xFF7C3AED),
            ),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          action,
          style: TextStyle(
            fontSize: 11,
            color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
          ),
        ),
      ],
    );
  }
}
