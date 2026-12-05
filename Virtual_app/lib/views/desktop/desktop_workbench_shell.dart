// ignore_for_file: deprecated_member_use, unused_element

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/character_provider.dart';
import '../../providers/chat_provider.dart';
import '../../services/desktop_window_service.dart';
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
  bool _isMaximized = false;
  bool _isSidebarCollapsed = false;
  bool _isConversationSidebarOpen = false;

  /// 原生桌面：窗口最大化状态事件订阅（Web 壳无事件流，走本地翻转兜底）
  StreamSubscription<bool>? _maximizedSub;

  @override
  void initState() {
    super.initState();
    if (DesktopWindowService.supportsStateEvents) {
      _maximizedSub =
          DesktopWindowService.maximizedChanges.listen((maximized) {
        if (mounted) setState(() => _isMaximized = maximized);
      });
    }
  }

  @override
  void dispose() {
    _maximizedSub?.cancel();
    super.dispose();
  }

  void _toggleInspector() {
    setState(() {
      _isInspectorOpen = !_isInspectorOpen;
    });
  }

  void _toggleConversationSidebar() {
    setState(() {
      _isConversationSidebarOpen = !_isConversationSidebarOpen;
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

    // 快捷键支持：Ctrl + I 切换检查器，Ctrl + N 新建对话，Ctrl + K 快捷指令搜索，Ctrl + H 切换会话历史
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyI, control: true):
            _toggleInspector,
        const SingleActivator(LogicalKeyboardKey.keyH, control: true):
            _toggleConversationSidebar,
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
          body: Column(
            children: [
              // ── 顶部全局通栏导航栏 (Logo靠左 + 搜索栏居中 + 右侧登录与窗口控制，对标抖音 PC) ──
              _buildGlobalTopBar(context),

              // ── 下方多列工作台区域（左侧活动栏 + 会话列表 + 主舞台 + 检查器） ──
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── 第一列：左侧现代桌面导航栏 (从导航项直接开始) ──
                    _buildActivityBar(context),

                    // ── 第二列：会话列表栏 (按需展开，默认收拢以保持对话全屏纯净沉浸) ──
                    if (isChatRoute && _isConversationSidebarOpen)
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
                              isHistoryOpen: _isConversationSidebarOpen,
                              onToggleHistory: _toggleConversationSidebar,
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
      ),
    );
  }

  /// 第一列：左侧现代桌面导航栏 (严格匹配原型图：200px/64px可折叠黑曜石风格)
  Widget _buildActivityBar(BuildContext context) {
    final path = widget.currentPath;

    final isHome = path == '/home' || path == '/';
    final isDiscover = path == '/discover' && !path.contains('tab=');
    final isCommunity = path.contains('community');
    final isMoments = path.contains('moments');
    final isCharacters =
        (path.startsWith('/characters') || path.startsWith('/character/')) &&
            !path.contains('favorites');
    final isChat = path.startsWith('/chat');
    final isEndpoints = path.startsWith('/endpoint');
    final isFavorites = path.contains('favorites');
    final isArena = path.startsWith('/arena');
    final isLorebooks = path.startsWith('/lorebook');

    final width = _isSidebarCollapsed ? 64.0 : 200.0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
      width: width,
      color: const Color(0xFF000000),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 顶部导航区 (16px 12px 0)
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildActivityItem(
                    context: context,
                    icon: Icons.home_outlined,
                    activeIcon: Icons.home_rounded,
                    label: '首页',
                    isActive: isHome,
                    isCollapsed: _isSidebarCollapsed,
                    onTap: () => context.go('/home'),
                  ),
                  _buildActivityItem(
                    context: context,
                    icon: Icons.explore_outlined,
                    activeIcon: Icons.explore_rounded,
                    label: '发现',
                    isActive: isDiscover,
                    isCollapsed: _isSidebarCollapsed,
                    onTap: () => context.go('/discover'),
                  ),
                  _buildActivityItem(
                    context: context,
                    icon: Icons.people_outline_rounded,
                    activeIcon: Icons.people_rounded,
                    label: '社区',
                    isActive: isCommunity,
                    isCollapsed: _isSidebarCollapsed,
                    onTap: () => context.go('/discover?tab=community'),
                  ),
                  _buildActivityItem(
                    context: context,
                    icon: Icons.bolt_outlined,
                    activeIcon: Icons.bolt_rounded,
                    label: '动态',
                    isActive: isMoments,
                    isCollapsed: _isSidebarCollapsed,
                    onTap: () => context.go('/discover?tab=moments'),
                  ),
                  _buildActivityItem(
                    context: context,
                    icon: Icons.face_outlined,
                    activeIcon: Icons.face_rounded,
                    label: '角色库',
                    isActive: isCharacters,
                    isCollapsed: _isSidebarCollapsed,
                    onTap: () => context.go('/characters'),
                  ),
                  _buildActivityItem(
                    context: context,
                    icon: Icons.chat_bubble_outline_rounded,
                    activeIcon: Icons.chat_bubble_rounded,
                    label: '对话',
                    isActive: isChat,
                    isCollapsed: _isSidebarCollapsed,
                    trailing: _isSidebarCollapsed
                        ? null
                        : Container(
                            margin: const EdgeInsets.only(left: 6),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2A2A2A),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text(
                              '3',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFA0A0A0),
                              ),
                            ),
                          ),
                    onTap: () => context.go('/chat'),
                  ),
                  _buildActivityItem(
                    context: context,
                    icon: Icons.tune_outlined,
                    activeIcon: Icons.tune_rounded,
                    label: '模型设置',
                    isActive: isEndpoints,
                    isCollapsed: _isSidebarCollapsed,
                    onTap: () => context.go('/endpoints'),
                  ),
                  _buildActivityItem(
                    context: context,
                    icon: Icons.star_outline_rounded,
                    activeIcon: Icons.star_rounded,
                    label: '收藏',
                    isActive: isFavorites,
                    isCollapsed: _isSidebarCollapsed,
                    onTap: () =>
                        context.go('/characters?filter=favorites'),
                  ),
                  _buildActivityItem(
                    context: context,
                    icon: Icons.grid_view_rounded,
                    activeIcon: Icons.grid_view_sharp,
                    label: '委托广场',
                    isActive: isArena,
                    isCollapsed: _isSidebarCollapsed,
                    onTap: () => context.go('/arena'),
                  ),
                  _buildActivityItem(
                    context: context,
                    icon: Icons.edit_note_rounded,
                    activeIcon: Icons.edit_rounded,
                    label: '创作者中心',
                    isActive: isLorebooks,
                    isCollapsed: _isSidebarCollapsed,
                    onTap: () => context.go('/lorebooks'),
                  ),
                ],
              ),
            ),
          ),

          // 底部固定区 (padding: 16px 12px 20px)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildActivityItem(
                  context: context,
                  icon: _isSidebarCollapsed
                      ? Icons.chevron_right_rounded
                      : Icons.chevron_left_rounded,
                  activeIcon: _isSidebarCollapsed
                      ? Icons.chevron_right_rounded
                      : Icons.chevron_left_rounded,
                  label: '折叠菜单',
                  isActive: false,
                  isCollapsed: _isSidebarCollapsed,
                  onTap: () {
                    setState(() {
                      _isSidebarCollapsed = !_isSidebarCollapsed;
                    });
                  },
                ),
                _buildActivityItem(
                  context: context,
                  icon: Icons.settings_outlined,
                  activeIcon: Icons.settings_rounded,
                  label: '设置',
                  isActive: path.startsWith('/settings'),
                  isCollapsed: _isSidebarCollapsed,
                  onTap: () => context.push('/settings'),
                ),
                const SizedBox(height: 4),
                _buildUserCard(context, _isSidebarCollapsed),
              ],
            ),
          ),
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
    bool isCollapsed = false,
  }) {
    const activeBg = Color(0x14FFFFFF); // rgba(255, 255, 255, 0.08)
    const hoverColor = Color(0x0AFFFFFF); // rgba(255, 255, 255, 0.04)
    const activeColor = Color(0xFFFFFFFF);
    const inactiveColor = Color(0xFF888888);

    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          hoverColor: hoverColor,
          child: Container(
            height: 40,
            width: isCollapsed ? 40 : double.infinity,
            alignment: isCollapsed ? Alignment.center : Alignment.centerLeft,
            padding: EdgeInsets.symmetric(horizontal: isCollapsed ? 0 : 12),
            decoration: BoxDecoration(
              color: isActive ? activeBg : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: isCollapsed
                ? Center(
                    child: Icon(
                      isActive ? activeIcon : icon,
                      size: 20,
                      color: isActive ? activeColor : inactiveColor,
                    ),
                  )
                : Row(
                    children: [
                      Icon(
                        isActive ? activeIcon : icon,
                        size: 20,
                        color: isActive ? activeColor : inactiveColor,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight:
                                isActive ? FontWeight.w500 : FontWeight.w400,
                            color: isActive ? activeColor : inactiveColor,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.clip,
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

  Widget _buildUserCard(BuildContext context, bool isCollapsed) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user;
    final isLoggedIn = auth.isLoggedIn;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: () {
          if (isLoggedIn) {
            context.go('/profile');
          } else {
            showDesktopLoginDialog(context);
          }
        },
        borderRadius: BorderRadius.circular(8),
        hoverColor: const Color(0x0AFFFFFF),
        child: Container(
          height: 48,
          width: isCollapsed ? 40 : double.infinity,
          alignment: isCollapsed ? Alignment.center : Alignment.centerLeft,
          padding: EdgeInsets.symmetric(horizontal: isCollapsed ? 0 : 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
          ),
          child: isCollapsed
              ? Center(
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [Color(0xFF7C5CFF), Color(0xFF4DA3FF)],
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      isLoggedIn &&
                              user?.nickname != null &&
                              user!.nickname!.isNotEmpty
                          ? user.nickname!.characters.first
                          : 'V',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                )
              : Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [Color(0xFF7C5CFF), Color(0xFF4DA3FF)],
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        isLoggedIn &&
                                user?.nickname != null &&
                                user!.nickname!.isNotEmpty
                            ? user.nickname!.characters.first
                            : 'V',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isLoggedIn
                                ? (user?.nickname ?? user?.email ?? '已登录')
                                : '未登录',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFFEDEDED),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            isLoggedIn ? '在线' : '点击登录账号',
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF888888),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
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
                          ClipRRect(
                            borderRadius: BorderRadius.circular(5),
                            child: Image.asset(
                              'assets/images/app_icon_square.png',
                              width: 24,
                              height: 24,
                              fit: BoxFit.cover,
                            ),
                          ),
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

  /// 顶部全局通栏导航栏 (对标原型图：高度60px，黑曜石纯黑背景，Logo靠左+搜索居中+右侧登录与窗口控制)
  Widget _buildGlobalTopBar(BuildContext context) {
    // 原生桌面：包一层拖拽移动区域（双击切换最大化），对标系统标题栏行为；
    // 顶栏内的按钮/搜索栏点击不受影响（拖拽仅响应平移手势）。
    return DesktopWindowService.windowDragArea(
      child: Container(
        height: 60,
        color: const Color(0xFF000000),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // 两端内容：左侧 Logo 靠左 + 右侧 登录与窗口控制
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _buildTopBarBrand(context),
                const Spacer(),
                _buildTopBarActions(context),
              ],
            ),

            // 中间居中搜索栏 (绝对居中)
            Center(
              child: _buildCenterSearchBar(context),
            ),
          ],
        ),
      ),
    );
  }

  /// 顶栏左侧品牌展示区 (官方 App 图标 + "Virtual" 16px w700，左内边距24px)
  Widget _buildTopBarBrand(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 24),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => context.go('/home'),
          borderRadius: BorderRadius.circular(8),
          hoverColor: Colors.white.withOpacity(0.04),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.asset(
                    'assets/images/app_icon_grad.png',
                    width: 24,
                    height: 24,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.high,
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Virtual',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: Color(0xFFEDEDED),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 顶栏居中搜索栏 (宽度 min(520px, 40vw)，高度38px，圆角10px，#121212底色，Ctrl K 标签)
  Widget _buildCenterSearchBar(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => _showCommandPalette(context),
            child: Container(
              constraints: const BoxConstraints(
                minWidth: 360,
                maxWidth: 520,
              ),
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFF121212),
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  const Icon(
                    Icons.search_rounded,
                    size: 15,
                    color: Color(0xFF888888),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '搜索角色、标签、作者…',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: Color(0xFF888888),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: const Text(
                      'Ctrl K',
                      style: TextStyle(
                        fontSize: 11,
                        color: Color(0xFF888888),
                        fontWeight: FontWeight.w500,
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

  /// 顶栏右侧操作区 (登录按钮 + 原生级高度60px窗口控制键群)
  Widget _buildTopBarActions(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // 登录按钮 (未登录显示#121212圆角胶囊；登录后显示小头像与昵称)
        if (!auth.isLoggedIn)
          Material(
            color: const Color(0xFF121212),
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              onTap: () => showDesktopLoginDialog(context),
              borderRadius: BorderRadius.circular(8),
              hoverColor: const Color(0xFF1A1A1A),
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                margin: const EdgeInsets.only(right: 12),
                alignment: Alignment.center,
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.person_outline_rounded,
                      size: 14,
                      color: Color(0xFFEDEDED),
                    ),
                    SizedBox(width: 7),
                    Text(
                      '登录',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFFEDEDED),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          Material(
            color: const Color(0xFF121212),
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              onTap: () => context.go('/profile'),
              borderRadius: BorderRadius.circular(8),
              hoverColor: const Color(0xFF1A1A1A),
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                margin: const EdgeInsets.only(right: 12),
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [Color(0xFF7C5CFF), Color(0xFF4DA3FF)],
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        (user?.nickname != null && user!.nickname!.isNotEmpty)
                            ? user.nickname!.characters.first
                            : 'V',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      (user?.nickname != null && user!.nickname!.isNotEmpty)
                          ? user.nickname!
                          : (user?.email != null
                              ? user!.email.split('@').first
                              : '用户'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFFEDEDED),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

        // 顶栏分割线与窗口控制区域 (精致圆角悬浮态，对标主流桌面端)
        Container(
          width: 1,
          height: 14,
          margin: const EdgeInsets.only(left: 2, right: 8),
          color: const Color(0xFF2A2A2A),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _WindowControlButton(
                icon: Icons.remove,
                iconSize: 14,
                tooltip: '最小化',
                onTap: () => DesktopWindowService.minimize(),
              ),
              _WindowControlButton(
                icon: _isMaximized
                    ? Icons.filter_none_rounded
                    : Icons.crop_square_rounded,
                iconSize: 13,
                tooltip: _isMaximized ? '还原' : '最大化',
                onTap: () {
                  // 原生桌面由事件流回填状态；Web 壳无事件流，本地翻转兜底
                  if (!DesktopWindowService.supportsStateEvents) {
                    setState(() => _isMaximized = !_isMaximized);
                  }
                  DesktopWindowService.maximize();
                },
              ),
              _WindowControlButton(
                icon: Icons.close_rounded,
                iconSize: 15,
                tooltip: '关闭',
                isClose: true,
                onTap: () => DesktopWindowService.close(),
              ),
            ],
          ),
        ),
      ],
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
      final openComments = path.contains('comments=1') || path.contains('comments=true');
      return DesktopDiscoverView(initialOpenComment: openComments);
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

/// 桌面端窗口控制按钮 (最小化、最大化/还原、关闭，宽度46px，高度60px)
class _WindowControlButton extends StatefulWidget {
  final IconData icon;
  final double iconSize;
  final String tooltip;
  final VoidCallback onTap;
  final bool isClose;

  const _WindowControlButton({
    required this.icon,
    this.iconSize = 14,
    required this.tooltip,
    required this.onTap,
    this.isClose = false,
  });

  @override
  State<_WindowControlButton> createState() => _WindowControlButtonState();
}

class _WindowControlButtonState extends State<_WindowControlButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    Color bg = Colors.transparent;
    Color iconColor = const Color(0xFF888888);

    if (_isHovered) {
      if (widget.isClose) {
        bg = const Color(0xFFE5484D);
        iconColor = Colors.white;
      } else {
        bg = Colors.white.withValues(alpha: 0.1);
        iconColor = const Color(0xFFEDEDED);
      }
    }

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 300),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 32,
            height: 30,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(6),
            ),
            alignment: Alignment.center,
            child: Icon(
              widget.icon,
              size: widget.iconSize,
              color: iconColor,
            ),
          ),
        ),
      ),
    );
  }
}

