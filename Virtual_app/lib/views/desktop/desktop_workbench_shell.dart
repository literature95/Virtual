import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/cloud_sync_service.dart';
import '../../theme/tavo_brand.dart';
import 'desktop_chat_canvas.dart';
import 'desktop_conversation_sidebar.dart';
import 'desktop_inspector_panel.dart';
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
              // ── 第一列：左侧极窄活动导航栏 (Activity Bar, 68px) ──
              _buildActivityBar(context),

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
                    : _buildGenericDesktopCanvas(context, widget.child),
              ),

              // ── 第四列：右侧检查器面板 (可平滑折叠) ──
              if (isChatRoute && activeConvId != null)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeInOut,
                  width: _isInspectorOpen ? DesktopTheme.inspectorWidth : 0,
                  child: _isInspectorOpen
                      ? DesktopInspectorPanel(
                          characterId: activeCharId,
                          onClose: () => setState(() => _isInspectorOpen = false),
                        )
                      : const SizedBox.shrink(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 第一列：左侧活动栏 (Activity Bar)
  Widget _buildActivityBar(BuildContext context) {
    final borderColor = DesktopTheme.borderColor(context);
    final activityBg = DesktopTheme.activityBarBg(context);
    final path = widget.currentPath;

    final isChat = path.startsWith('/chat');
    final isCharacters = path.startsWith('/characters');
    final isHome = path.startsWith('/home');
    final isDiscover = path.startsWith('/discover');
    final isSettings = path.startsWith('/settings') ||
        path.startsWith('/endpoints') ||
        path.startsWith('/lorebooks') ||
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
        children: [
          const SizedBox(height: 16),
          // 顶部 Brand 图标
          TavoBrand.logo(size: 38),
          const SizedBox(height: 20),

          // 核心导航项列表
          _buildActivityItem(
            icon: Icons.chat_bubble_outline,
            activeIcon: Icons.chat_bubble,
            label: '对话',
            isActive: isChat,
            onTap: () => context.go('/chat'),
          ),
          _buildActivityItem(
            icon: Icons.face_3_outlined,
            activeIcon: Icons.face_3,
            label: '角色',
            isActive: isCharacters,
            onTap: () => context.go('/characters'),
          ),
          _buildActivityItem(
            icon: Icons.storefront_outlined,
            activeIcon: Icons.storefront,
            label: '广场',
            isActive: isHome,
            onTap: () => context.go('/home'),
          ),
          _buildActivityItem(
            icon: Icons.explore_outlined,
            activeIcon: Icons.explore,
            label: '社区',
            isActive: isDiscover,
            onTap: () => context.go('/discover'),
          ),
          _buildActivityItem(
            icon: Icons.settings_outlined,
            activeIcon: Icons.settings,
            label: '设置',
            isActive: isSettings,
            onTap: () => context.push('/settings'),
          ),

          const Spacer(),

          // 底部云同步状态指示器
          _buildSyncStatusIndicator(context),
          const SizedBox(height: 10),

          // 底部个人头像
          _buildProfileButton(context, isProfile),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildActivityItem({
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return Tooltip(
      message: label,
      preferBelow: false,
      waitDuration: const Duration(milliseconds: 300),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 52,
          height: 52,
          margin: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: isActive
                ? theme.colorScheme.primary.withOpacity(0.18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isActive ? activeIcon : icon,
                size: 22,
                color: isActive
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurface.withOpacity(0.65),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                  color: isActive
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurface.withOpacity(0.65),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 云端漫游双向同步状态指示器
  Widget _buildSyncStatusIndicator(BuildContext context) {
    return ListenableBuilder(
      listenable: CloudSyncService.instance,
      builder: (context, _) {
        final sync = CloudSyncService.instance;
        final isSyncing = sync.isSyncing;
        final hasError = sync.lastError != null;

        return Tooltip(
          message: isSyncing
              ? '正在同步云端数据…'
              : (hasError
                  ? '云同步异常: ${sync.lastError} (点击重试)'
                  : '云漫游就绪 (点击立即同步)'),
          child: IconButton(
            icon: isSyncing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    hasError ? Icons.sync_problem : Icons.cloud_done_outlined,
                    size: 20,
                    color: hasError ? Colors.amber : Colors.grey,
                  ),
            onPressed: () {
              final auth = context.read<AuthProvider>();
              final settings = context.read<SettingsProvider>();
              if (auth.token != null) {
                auth.triggerSync(settings.backendBaseUrl);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('请先登录账号以启用云漫游同步'),
                    duration: Duration(seconds: 2),
                  ),
                );
              }
            },
          ),
        );
      },
    );
  }

  Widget _buildProfileButton(BuildContext context, bool isProfile) {
    final auth = context.watch<AuthProvider>();
    final theme = Theme.of(context);
    final user = auth.user;

    return Tooltip(
      message: auth.isLoggedIn ? (user?.nickname ?? user?.email ?? '个人中心') : '登录账号',
      child: InkWell(
        onTap: () => context.go('/profile'),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: isProfile ? theme.colorScheme.primary : Colors.transparent,
              width: 2,
            ),
          ),
          child: CircleAvatar(
            radius: 16,
            backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.2),
            child: Text(
              (user?.nickname != null && user!.nickname!.isNotEmpty)
                  ? user.nickname!.characters.first
                  : (auth.isLoggedIn ? 'U' : '?'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        ),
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
