import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../data/app_database.dart';
import '../../models/character.dart';
import '../../models/chat_message.dart';
import '../../models/conversation.dart';
import '../../providers/character_provider.dart';
import '../../providers/chat_provider.dart';
import 'desktop_theme.dart';

/// 桌面端会话列表侧边栏（Master Column）
class DesktopConversationSidebar extends StatefulWidget {
  final String? activeConversationId;
  final ValueChanged<String>? onSelectConversation;

  const DesktopConversationSidebar({
    super.key,
    this.activeConversationId,
    this.onSelectConversation,
  });

  @override
  State<DesktopConversationSidebar> createState() =>
      _DesktopConversationSidebarState();
}

class _DesktopConversationSidebarState
    extends State<DesktopConversationSidebar> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  int _filterIndex = 0; // 0: 全部, 1: 置顶

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Conversation> _filterConversations(List<Conversation> all) {
    var list = List<Conversation>.from(all);
    final q = _searchQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list.where((c) => c.title.toLowerCase().contains(q)).toList();
    }
    if (_filterIndex == 1) {
      list = list.where((c) => c.isPinned).toList();
    }
    list.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      final at = a.lastMessageAt ?? a.updatedAt;
      final bt = b.lastMessageAt ?? b.updatedAt;
      return bt.compareTo(at);
    });
    return list;
  }

  void _startNewChat() async {
    final charProvider = context.read<CharacterProvider>();
    final chatProvider = context.read<ChatProvider>();
    final characters = charProvider.characters;

    if (characters.isEmpty) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('先创建一个角色'),
          content: const Text('桌面端开始聊天前，请先创建或从广场导入一个角色卡。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('稍后'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('去创建角色'),
            ),
          ],
        ),
      );
      if (go == true && mounted) {
        context.push('/character/new');
      }
      return;
    }

    // 桌面端专属角色选择弹窗
    if (!mounted) return;
    final selected = await showDialog<Character>(
      context: context,
      builder: (ctx) => _DesktopCharacterPickerDialog(characters: characters),
    );

    if (selected != null && mounted) {
      final conv = await chatProvider.createConversation(
        characterId: selected.id,
      );
      if (widget.onSelectConversation != null) {
        widget.onSelectConversation!(conv.id);
      } else {
        context.go('/chat/${conv.id}');
      }
    }
  }

  void _showContextMenu(
      BuildContext context, Offset globalPos, Conversation conv) {
    final chat = context.read<ChatProvider>();
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;

    showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        globalPos & const Size(40, 40),
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem(
          value: 'pin',
          child: Row(
            children: [
              Icon(
                conv.isPinned ? Icons.push_pin_outlined : Icons.push_pin,
                size: 18,
              ),
              const SizedBox(width: 10),
              Text(conv.isPinned ? '取消置顶' : '置顶对话'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'rename',
          child: Row(
            children: [
              Icon(Icons.edit_outlined, size: 18),
              SizedBox(width: 10),
              Text('重命名'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'export',
          child: Row(
            children: [
              Icon(Icons.file_download_outlined, size: 18),
              SizedBox(width: 10),
              Text('导出为 Markdown'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: 'clear',
          child: Row(
            children: [
              Icon(Icons.cleaning_services_outlined, size: 18),
              SizedBox(width: 10),
              Text('清空消息'),
            ],
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
              SizedBox(width: 10),
              Text('删除对话', style: TextStyle(color: Colors.redAccent)),
            ],
          ),
        ),
      ],
    ).then((action) {
      if (action == null || !mounted) return;
      switch (action) {
        case 'pin':
          chat.pinConversation(conv.id, !conv.isPinned);
          break;
        case 'rename':
          _renameConversationDialog(context, conv);
          break;
        case 'export':
          _exportMarkdown(context, conv);
          break;
        case 'clear':
          _confirmClear(context, conv);
          break;
        case 'delete':
          _confirmDelete(context, conv);
          break;
      }
    });
  }

  void _renameConversationDialog(BuildContext context, Conversation conv) {
    final ctrl = TextEditingController(text: conv.title);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重命名对话'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '输入新对话名称',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (_) {
            final t = ctrl.text.trim();
            if (t.isNotEmpty) {
              context.read<ChatProvider>().renameConversation(conv.id, t);
            }
            Navigator.pop(ctx);
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final t = ctrl.text.trim();
              if (t.isNotEmpty) {
                context.read<ChatProvider>().renameConversation(conv.id, t);
              }
              Navigator.pop(ctx);
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  void _exportMarkdown(BuildContext context, Conversation conv) async {
    final charProvider = context.read<CharacterProvider>();
    final character = charProvider.getCharacter(conv.characterId);
    final charName = character?.name ?? 'AI';
    final msgs = AppDatabase.instance.getMessages(conv.id);

    final buf = StringBuffer()
      ..writeln('# ${conv.title}')
      ..writeln()
      ..writeln('> 角色：$charName · 导出于 ${DateTime.now()}')
      ..writeln();
    for (final m in msgs) {
      final who = m.role == MessageRole.user ? '我' : charName;
      buf.writeln('**$who**');
      buf.writeln();
      if (m.isHidden) buf.writeln('> [隐藏消息]');
      if (m.content.trim().isNotEmpty) buf.writeln(m.content);
      buf.writeln();
    }
    final md = buf.toString();
    await Clipboard.setData(ClipboardData(text: md));

    if (!context.mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('导出「${conv.title}」已复制'),
        content: SizedBox(
          width: 500,
          height: 350,
          child: SingleChildScrollView(
            child: SelectableText(
              md,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('完成'),
          ),
        ],
      ),
    );
  }

  void _confirmClear(BuildContext context, Conversation conv) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空历史消息'),
        content: Text('确定要清空「${conv.title}」的所有聊天记录吗？此操作无法撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () {
              context.read<ChatProvider>().clearMessages(conv.id);
              Navigator.pop(ctx);
            },
            child: const Text('清空'),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context, Conversation conv) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除对话'),
        content: Text('确定要永久删除对话「${conv.title}」吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () {
              context.read<ChatProvider>().deleteConversation(conv.id);
              Navigator.pop(ctx);
            },
            child: const Text('删除'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderColor = DesktopTheme.borderColor(context);
    final sidebarBg = DesktopTheme.sidebarBg(context);

    return Container(
      width: DesktopTheme.sidebarWidth,
      decoration: BoxDecoration(
        color: sidebarBg,
        border: Border(
          right: BorderSide(color: borderColor, width: 1),
        ),
      ),
      child: Column(
        children: [
          // 顶栏：标题 + "+ 新建对话" 按钮
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      '对话',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Consumer<ChatProvider>(
                      builder: (_, cp, __) => Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${cp.conversations.length}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                FilledButton.icon(
                  onPressed: _startNewChat,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('新建', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ),

          // 搜索与过滤栏
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: TextField(
              controller: _searchCtrl,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: '搜索对话标题…',
                hintStyle: TextStyle(
                    fontSize: 13,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.4)),
                isDense: true,
                prefixIcon: const Icon(Icons.search, size: 18),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 16),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: DesktopTheme.inputBg(context),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: borderColor),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: borderColor),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              ),
              onChanged: (v) => setState(() => _searchQuery = v),
            ),
          ),

          // 分段筛选 chips (全部 / 置顶)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: [
                _buildSegmentChip('全部', 0),
                const SizedBox(width: 8),
                _buildSegmentChip('置顶', 1),
              ],
            ),
          ),

          const Divider(height: 1, thickness: 1),

          // 会话列表
          Expanded(
            child: Consumer<ChatProvider>(
              builder: (context, chatProvider, _) {
                final list = _filterConversations(chatProvider.conversations);
                if (chatProvider.conversations.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.forum_outlined,
                            size: 44,
                            color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            '暂无会话',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color:
                                  theme.colorScheme.onSurface.withValues(alpha: 0.6),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '点击右上角新建按钮开启对话',
                            style: TextStyle(
                              fontSize: 12,
                              color:
                                  theme.colorScheme.onSurface.withValues(alpha: 0.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                if (list.isEmpty) {
                  return const Center(
                    child: Text(
                      '没有匹配的对话',
                      style: TextStyle(fontSize: 13, color: Colors.grey),
                    ),
                  );
                }

                return ListView.builder(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  itemCount: list.length,
                  itemBuilder: (context, index) {
                    final conv = list[index];
                    final isSelected = conv.id == widget.activeConversationId;
                    return _DesktopConversationCard(
                      conv: conv,
                      isSelected: isSelected,
                      onTap: () {
                        if (widget.onSelectConversation != null) {
                          widget.onSelectConversation!(conv.id);
                        } else {
                          context.go('/chat/${conv.id}');
                        }
                      },
                      onSecondaryTapUp: (details) {
                        _showContextMenu(
                            context, details.globalPosition, conv);
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentChip(String label, int index) {
    final isSelected = _filterIndex == index;
    final theme = Theme.of(context);
    return InkWell(
      onTap: () => setState(() => _filterIndex = index),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.primary.withValues(alpha: 0.18)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected
                ? theme.colorScheme.primary.withValues(alpha: 0.4)
                : Colors.transparent,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
            color: isSelected
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurface.withValues(alpha: 0.7),
          ),
        ),
      ),
    );
  }
}

/// 桌面端单条会话卡片（支持悬停、右键菜单、高亮选态）
class _DesktopConversationCard extends StatefulWidget {
  final Conversation conv;
  final bool isSelected;
  final VoidCallback onTap;
  final void Function(TapUpDetails) onSecondaryTapUp;

  const _DesktopConversationCard({
    required this.conv,
    required this.isSelected,
    required this.onTap,
    required this.onSecondaryTapUp,
  });

  @override
  State<_DesktopConversationCard> createState() =>
      _DesktopConversationCardState();
}

class _DesktopConversationCardState extends State<_DesktopConversationCard> {
  bool _isHovering = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final conv = widget.conv;
    final isSelected = widget.isSelected;

    final bgColor = isSelected
        ? theme.colorScheme.primary.withValues(alpha: 0.14)
        : (_isHovering
            ? DesktopTheme.cardHover(context)
            : Colors.transparent);

    final borderColor = isSelected
        ? theme.colorScheme.primary.withValues(alpha: 0.6)
        : (_isHovering
            ? DesktopTheme.borderColor(context)
            : Colors.transparent);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovering = true),
      onExit: (_) => setState(() => _isHovering = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        onSecondaryTapUp: widget.onSecondaryTapUp,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.symmetric(vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(DesktopTheme.radiusM),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Row(
            children: [
              // 角色头像缩略图
              CircleAvatar(
                radius: 18,
                backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.2),
                child: Text(
                  conv.title.isNotEmpty ? conv.title.characters.first : '?',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // 标题与摘要
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        if (conv.isPinned) ...[
                          Icon(
                            Icons.push_pin,
                            size: 13,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            conv.title,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: isSelected
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurface,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (conv.lastMessageAt != null)
                          Text(
                            _formatDesktopTime(conv.lastMessageAt!),
                            style: TextStyle(
                              fontSize: 11,
                              color:
                                  theme.colorScheme.onSurface.withValues(alpha: 0.4),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      conv.lastMessagePreview?.isNotEmpty == true
                          ? conv.lastMessagePreview!
                          : '开始新对话…',
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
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

  String _formatDesktopTime(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes}m';
    if (diff.inDays < 1) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return '${time.month}/${time.day}';
  }
}

/// 桌面端创建对话时的角色拾取弹窗
class _DesktopCharacterPickerDialog extends StatelessWidget {
  final List<Character> characters;

  const _DesktopCharacterPickerDialog({required this.characters});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 600),
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '选择角色开始对话',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: GridView.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 2.2,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: characters.length,
                  itemBuilder: (context, index) {
                    final c = characters[index];
                    return InkWell(
                      onTap: () => Navigator.pop(context, c),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: DesktopTheme.borderColor(context),
                          ),
                          color: DesktopTheme.cardBg(context),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 20,
                              child: Text(c.name.characters.first),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    c.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    (c.description != null && c.description!.isNotEmpty)
                                        ? c.description!
                                        : '暂无简介',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.5),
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
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
