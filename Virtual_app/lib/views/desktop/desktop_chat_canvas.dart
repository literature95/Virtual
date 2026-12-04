import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/character.dart';
import '../../models/chat_message.dart';
import '../../models/chat_theme.dart';
import '../../models/conversation.dart';
import '../../models/endpoint.dart';
import '../../data/app_database.dart';
import '../../providers/auth_provider.dart';
import '../../providers/character_provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/endpoint_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/chat_action_policy.dart' show kContinueInstruction;
import '../../services/chat_export_service.dart';
import '../../services/cloud_sync_service.dart';
import '../../services/edge_tts_service.dart';
import '../chat/chat_background.dart';
import '../chat/roleplay_message_view.dart';
import 'desktop_theme.dart';

/// 桌面端主对话工作台画布（Center Chat Stage）
class DesktopChatCanvas extends StatefulWidget {
  final String? conversationId;
  final bool isInspectorOpen;
  final VoidCallback onToggleInspector;
  final bool isHistoryOpen;
  final VoidCallback? onToggleHistory;
  final VoidCallback? onStartNewChat;

  const DesktopChatCanvas({
    super.key,
    required this.conversationId,
    required this.isInspectorOpen,
    required this.onToggleInspector,
    this.isHistoryOpen = false,
    this.onToggleHistory,
    this.onStartNewChat,
  });

  @override
  State<DesktopChatCanvas> createState() => _DesktopChatCanvasState();
}

class _DesktopChatCanvasState extends State<DesktopChatCanvas> {
  final TextEditingController _textCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final FocusNode _focusNode = FocusNode();
  final List<String> _pendingImages = [];

  String? _loadedConversationId;
  bool _isDualMode = false;
  String? _secondaryConvId;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _checkAndLoadMessages();
    _textCtrl.addListener(() {
      final has = _textCtrl.text.trim().isNotEmpty || _pendingImages.isNotEmpty;
      if (has != _hasText) {
        setState(() => _hasText = has);
      }
    });
  }

  @override
  void didUpdateWidget(covariant DesktopChatCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversationId != widget.conversationId) {
      _checkAndLoadMessages();
    }
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    _scrollCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _checkAndLoadMessages() {
    final convId = widget.conversationId;
    if (convId != null && convId.isNotEmpty && convId != _loadedConversationId) {
      _loadedConversationId = convId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.read<ChatProvider>().loadMessages(convId);
        }
      });
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty && _pendingImages.isEmpty) return;

    final chatProvider = context.read<ChatProvider>();
    if (chatProvider.isGenerating ||
        chatProvider.isCurrentConversationBusy) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('正在生成中，请稍候…'),
          duration: Duration(seconds: 1),
        ),
      );
      return;
    }

    _textCtrl.clear();
    final images = _pendingImages.isEmpty ? null : List.of(_pendingImages);
    setState(() => _pendingImages.clear());

    final ok = await chatProvider.sendMessage(text, images: images);
    if (!ok && mounted) {
      _textCtrl.text = text;
    }
    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final convId = widget.conversationId;
    final chatProvider = context.watch<ChatProvider>();

    if (convId == null || convId.isEmpty) {
      return _buildEmptyWorkbench(context);
    }

    Conversation? conversation;
    try {
      conversation = chatProvider.conversations.firstWhere((c) => c.id == convId);
    } catch (_) {
      conversation = null;
    }

    final charProvider = context.watch<CharacterProvider>();
    final character = conversation != null
        ? charProvider.getCharacter(conversation.characterId)
        : null;

    final theme = Theme.of(context);
    final borderColor = DesktopTheme.borderColor(context);
    final canvasBg = DesktopTheme.canvasBg(context);

    // 对话背景
    final bg = conversation != null
        ? chatProvider.conversationBackground(convId)
        : null;
    final chatTheme = bg ?? ChatTheme(id: 'desktop-canvas', name: '桌面工作台');

    return Container(
      color: canvasBg,
      child: Stack(
        children: [
          // 1. 角色背景立绘或渐变图层
          Positioned.fill(
            child: ChatBackgroundLayer(
              theme: chatTheme,
              portraitPath: ChatBackgroundLayer.usablePortraitPath(
                  character?.avatarPath),
            ),
          ),

          // 2. 核心工作台界面
          Column(
            children: [
              // 桌面顶部工具栏
              _buildDesktopChatHeader(
                context,
                chatProvider,
                conversation,
                character,
                theme,
                borderColor,
              ),

              // 消息历史流水（支持常规单栏 / 双栏分屏对比竞技场）
              Expanded(
                child: _isDualMode
                    ? _buildDualArena(
                        context,
                        chatProvider,
                        conversation,
                        character,
                        chatTheme,
                        borderColor,
                      )
                    : _buildMessageList(
                        context,
                        chatProvider,
                        conversation,
                        character,
                        chatTheme,
                      ),
              ),

              // 桌面富文本输入区 (Enter 发送 / Shift+Enter 换行)
              _buildDesktopComposer(context, chatProvider, borderColor),
            ],
          ),
        ],
      ),
    );
  }

  /// 顶部工作台状态栏：角色头像/名称、模型端点快速切换器、云同步徽标、音色选择、导出、双栏模式与检查器切换
  Widget _buildDesktopChatHeader(
    BuildContext context,
    ChatProvider chatProvider,
    Conversation? conversation,
    Character? character,
    ThemeData theme,
    Color borderColor,
  ) {
    final epProvider = context.watch<EndpointProvider>();
    final activeEp = epProvider.defaultLlmEndpoint;
    final title = conversation?.title ?? (character?.name ?? '对话');

    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: DesktopTheme.sidebarBg(context).withValues(alpha: 0.9),
        border: Border(bottom: BorderSide(color: borderColor)),
      ),
      child: Row(
        children: [
          // 会话列表折叠/展开开关 (Ctrl + H)
          if (widget.onToggleHistory != null) ...[
            IconButton(
              icon: Icon(
                widget.isHistoryOpen
                    ? Icons.menu_open_rounded
                    : Icons.menu_rounded,
                size: 20,
                color: const Color(0xFFCCCCCC),
              ),
              tooltip: widget.isHistoryOpen
                  ? '收起会话列表 (Ctrl+H)'
                  : '展开会话列表 (Ctrl+H)',
              onPressed: widget.onToggleHistory,
            ),
            const SizedBox(width: 4),
          ],

          // 角色头像
          CircleAvatar(
            radius: 18,
            backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.2),
            child: Text(
              character?.name.isNotEmpty == true
                  ? character!.name.characters.first
                  : 'V',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(width: 12),

          // 标题与角色人设标签
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (character != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          character.name,
                          style: TextStyle(
                            fontSize: 11,
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (character?.description?.isNotEmpty == true) ...[
                  const SizedBox(height: 2),
                  Text(
                    character!.description!,
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),

          // 模型端点快捷切换 Chip
          if (activeEp != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: DesktopTheme.cardBg(context),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    activeEp.mode == EndpointMode.deploy
                        ? Icons.memory
                        : Icons.cloud,
                    size: 14,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    activeEp.name,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
          ],

          // 方向二：云端同步状态指示徽标
          _buildSyncStatusBadge(context),
          const SizedBox(width: 6),

          // 方向三：Edge-TTS 高拟真自然音色快捷切换器
          _buildEdgeTtsVoiceSelector(context, theme),
          const SizedBox(width: 4),

          // 对话背景设置
          if (widget.conversationId != null)
            IconButton(
              icon: const Icon(Icons.wallpaper_outlined, size: 18),
              tooltip: '对话背景',
              onPressed: () =>
                  context.push('/chat/background/${widget.conversationId}'),
            ),

          // 方向一：导出聊天记录 (Markdown / JSON / 纯文本)
          if (widget.conversationId != null)
            IconButton(
              icon: const Icon(Icons.file_download_outlined, size: 19),
              tooltip: '导出对话记录 (Markdown / JSON / TXT)',
              onPressed: () => _showExportDialog(
                context,
                conversation,
                character,
                chatProvider.messages,
              ),
            ),

          // 方向一：双栏分屏对比模式 (Dual-Chat Arena)
          IconButton(
            icon: Icon(
              _isDualMode ? Icons.vertical_split : Icons.splitscreen_outlined,
              size: 19,
              color: _isDualMode ? theme.colorScheme.primary : null,
            ),
            tooltip: _isDualMode ? '退出分屏对比 (当前为双栏模式)' : '分屏对比竞技场 (Dual Arena)',
            onPressed: () {
              setState(() {
                _isDualMode = !_isDualMode;
                if (_isDualMode && _secondaryConvId == null) {
                  final others = chatProvider.conversations
                      .where((c) => c.id != widget.conversationId)
                      .toList();
                  if (others.isNotEmpty) {
                    _secondaryConvId = others.first.id;
                  }
                }
              });
            },
          ),

          // 切换右侧检查器按钮
          IconButton(
            icon: Icon(
              widget.isInspectorOpen
                  ? Icons.view_sidebar
                  : Icons.view_sidebar_outlined,
              size: 20,
              color: widget.isInspectorOpen
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurface,
            ),
            tooltip: widget.isInspectorOpen ? '折叠检查器' : '展开检查器 (Ctrl+I)',
            onPressed: widget.onToggleInspector,
          ),
        ],
      ),
    );
  }

  /// 云端同步状态指示徽标（支持多端同步状态提示与一键重试）
  Widget _buildSyncStatusBadge(BuildContext context) {
    return ListenableBuilder(
      listenable: CloudSyncService.instance,
      builder: (context, _) {
        final syncService = CloudSyncService.instance;
        final auth = context.watch<AuthProvider>();
        final settings = context.watch<SettingsProvider>();
        final isLoggedIn = auth.isLoggedIn;
        final isSyncing = syncService.isSyncing;
        final hasError = syncService.lastError != null;

        Color badgeColor;
        IconData iconData;
        String tooltipText;

        if (!isLoggedIn) {
          badgeColor = Colors.grey;
          iconData = Icons.cloud_off_outlined;
          tooltipText = '未登录云同步（数据仅保存在当前设备本地）';
        } else if (isSyncing) {
          badgeColor = Theme.of(context).colorScheme.primary;
          iconData = Icons.sync;
          tooltipText = '正在与云端服务器进行双向差量同步...';
        } else if (hasError) {
          badgeColor = Colors.orange;
          iconData = Icons.cloud_sync_outlined;
          tooltipText = '同步异常，点击立即重试: ${syncService.lastError}';
        } else {
          badgeColor = Colors.green;
          iconData = Icons.cloud_done_outlined;
          final lastTime = syncService.lastSyncTime;
          final timeStr = lastTime != null
              ? '${lastTime.hour.toString().padLeft(2, '0')}:${lastTime.minute.toString().padLeft(2, '0')}'
              : '就绪';
          tooltipText = '双端数据已对齐 (上次同步: $timeStr) 点击立即触发云同步';
        }

        return Tooltip(
          message: tooltipText,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              if (!isLoggedIn) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('请先登录账号以启用多端数据漫游同步'),
                    duration: Duration(seconds: 2),
                  ),
                );
              } else if (!isSyncing) {
                final backend = settings.backendBaseUrl;
                final token = auth.token ?? '';
                if (backend.isNotEmpty && token.isNotEmpty && AppDatabase.isInitialized) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('正在执行多端数据漫游同步...'),
                      duration: Duration(seconds: 1),
                    ),
                  );
                  syncService.syncAll(
                    backendUrl: backend,
                    token: token,
                    db: AppDatabase.instance,
                  ).then((success) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(success ? '多端数据漫游同步完成' : '同步失败，请检查网络或后端配置'),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  });
                }
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: badgeColor.withValues(alpha: 0.35)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  isSyncing
                      ? SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(badgeColor),
                          ),
                        )
                      : Icon(iconData, size: 13, color: badgeColor),
                  const SizedBox(width: 4),
                  Text(
                    isSyncing
                        ? '同步中'
                        : (!isLoggedIn
                            ? '本地'
                            : (hasError ? '重试' : '云同步')),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: badgeColor,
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

  /// Edge-TTS 高拟真自然音色快捷选择菜单
  Widget _buildEdgeTtsVoiceSelector(BuildContext context, ThemeData theme) {
    return ListenableBuilder(
      listenable: EdgeTtsService.instance,
      builder: (context, _) {
        final edgeService = EdgeTtsService.instance;
        final currentVoice = edgeService.currentVoice;

        return PopupMenuButton<String>(
          tooltip: '切换 Edge-TTS 拟真自然音色',
          initialValue: currentVoice.id,
          onSelected: (voiceId) {
            edgeService.selectVoice(voiceId);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('已切换音色为：${edgeService.currentVoice.name} (${edgeService.currentVoice.description})'),
                duration: const Duration(seconds: 1),
              ),
            );
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: DesktopTheme.cardBg(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: DesktopTheme.borderColor(context)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.record_voice_over_outlined,
                  size: 14,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 4),
                Text(
                  currentVoice.name,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          itemBuilder: (ctx) {
            return EdgeTtsService.defaultVoices.map((v) {
              return PopupMenuItem<String>(
                value: v.id,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          v.name,
                          style: TextStyle(
                            fontWeight: v.id == currentVoice.id
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: v.id == currentVoice.id
                                ? theme.colorScheme.primary
                                : null,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '(${v.gender} · ${v.locale})',
                          style: TextStyle(
                            fontSize: 11,
                            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      v.description,
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              );
            }).toList();
          },
        );
      },
    );
  }

  /// 导出对话弹窗 (Markdown / JSON / 纯文本)
  void _showExportDialog(
    BuildContext context,
    Conversation? conversation,
    Character? character,
    List<ChatMessage> messages,
  ) {
    if (conversation == null) return;
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.download_for_offline_outlined),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '导出对话 - ${conversation.title}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '选择您想要导出的文件格式，点击直接复制导出内容到剪贴板：',
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(ctx).colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: const Icon(Icons.description, color: Colors.blue),
                  title: const Text('Markdown 格式 (.md)'),
                  subtitle: const Text('包含角色立意、时间戳和结构化气泡，适合归档与分享'),
                  trailing: OutlinedButton.icon(
                    icon: const Icon(Icons.copy, size: 14),
                    label: const Text('复制'),
                    onPressed: () async {
                      final md = ChatExportService.exportToMarkdown(
                        conversation: conversation,
                        messages: messages,
                        characterName: character?.name,
                      );
                      await ChatExportService.copyToClipboard(md);
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text('已复制 Markdown 格式对话记录到剪贴板'),
                            duration: Duration(milliseconds: 1200),
                          ),
                        );
                        Navigator.of(ctx).pop();
                      }
                    },
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.data_object, color: Colors.amber),
                  title: const Text('标准 JSON 格式 (.json)'),
                  subtitle: const Text('包含完整元数据、思考链与消息字段，适合导入导出迁移'),
                  trailing: OutlinedButton.icon(
                    icon: const Icon(Icons.copy, size: 14),
                    label: const Text('复制'),
                    onPressed: () async {
                      final jsonStr = ChatExportService.exportToJson(
                        conversation: conversation,
                        messages: messages,
                        characterName: character?.name,
                      );
                      await ChatExportService.copyToClipboard(jsonStr);
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text('已复制 JSON 格式对话数据到剪贴板'),
                            duration: Duration(milliseconds: 1200),
                          ),
                        );
                        Navigator.of(ctx).pop();
                      }
                    },
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.article_outlined, color: Colors.green),
                  title: const Text('纯文本格式 (.txt)'),
                  subtitle: const Text('精简对话剧本流，方便快速阅读与打印'),
                  trailing: OutlinedButton.icon(
                    icon: const Icon(Icons.copy, size: 14),
                    label: const Text('复制'),
                    onPressed: () async {
                      final txt = ChatExportService.exportToPlainText(
                        conversation: conversation,
                        messages: messages,
                        characterName: character?.name,
                      );
                      await ChatExportService.copyToClipboard(txt);
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text('已复制纯文本格式对话记录到剪贴板'),
                            duration: Duration(milliseconds: 1200),
                          ),
                        );
                        Navigator.of(ctx).pop();
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('关闭'),
            ),
          ],
        );
      },
    );
  }

  /// 双栏分屏对比竞技场 (Dual Arena)
  Widget _buildDualArena(
    BuildContext context,
    ChatProvider chatProvider,
    Conversation? conversation,
    Character? character,
    ChatTheme chatTheme,
    Color borderColor,
  ) {
    final otherConvs = chatProvider.conversations
        .where((c) => c.id != widget.conversationId)
        .toList();

    return Row(
      children: [
        // 左栏：主会话
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.06),
                child: Row(
                  children: [
                    const Icon(Icons.looks_one_outlined, size: 16),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '主对话: ${conversation?.title ?? (character?.name ?? "当前")}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _buildMessageList(
                  context,
                  chatProvider,
                  conversation,
                  character,
                  chatTheme,
                ),
              ),
            ],
          ),
        ),

        // 分割线
        VerticalDivider(width: 1, thickness: 1, color: borderColor),

        // 右栏：对比会话
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                color: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.06),
                child: Row(
                  children: [
                    const Icon(Icons.looks_two_outlined, size: 16),
                    const SizedBox(width: 6),
                    const Text(
                      '对比会话: ',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 8),
                    if (otherConvs.isEmpty)
                      const Text('暂无其他会话供对比', style: TextStyle(fontSize: 12, color: Colors.grey))
                    else
                      Expanded(
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: otherConvs.any((c) => c.id == _secondaryConvId)
                                ? _secondaryConvId
                                : (otherConvs.isNotEmpty ? otherConvs.first.id : null),
                            isDense: true,
                            isExpanded: true,
                            style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface),
                            items: otherConvs.map((c) {
                              return DropdownMenuItem<String>(
                                value: c.id,
                                child: Text(c.title, overflow: TextOverflow.ellipsis),
                              );
                            }).toList(),
                            onChanged: (newId) {
                              if (newId != null) {
                                setState(() {
                                  _secondaryConvId = newId;
                                });
                              }
                            },
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: _buildSecondaryArenaMessageList(context, chatTheme),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 竞技场副会话消息列表
  Widget _buildSecondaryArenaMessageList(BuildContext context, ChatTheme chatTheme) {
    if (_secondaryConvId == null) {
      return const Center(
        child: Text('请在顶部选择对比会话', style: TextStyle(fontSize: 12, color: Colors.grey)),
      );
    }

    final charProvider = context.watch<CharacterProvider>();
    final chatProvider = context.watch<ChatProvider>();
    final now = DateTime.now();
    final secConv = chatProvider.conversations.firstWhere(
      (c) => c.id == _secondaryConvId,
      orElse: () => Conversation(
        id: _secondaryConvId!,
        title: '对比会话',
        characterId: '',
        createdAt: now,
        updatedAt: now,
        settings: ChatSettings(),
      ),
    );
    final secChar = charProvider.getCharacter(secConv.characterId);
    final msgs = AppDatabase.instance.getMessages(_secondaryConvId!);

    if (msgs.isEmpty) {
      return Center(
        child: Text(
          '「${secChar?.name ?? secConv.title}」暂无消息记录',
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: msgs.length,
      itemBuilder: (context, idx) {
        final msg = msgs[idx];
        return _DesktopMessageBubble(
          message: msg,
          character: secChar,
          onDelete: () {},
        );
      },
    );
  }

  /// 消息历史流水（居中限宽 920px，提供优雅桌面阅读流）
  Widget _buildMessageList(
    BuildContext context,
    ChatProvider chatProvider,
    Conversation? conversation,
    Character? character,
    ChatTheme chatTheme,
  ) {
    final messages = chatProvider.messages;

    if (messages.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.chat_bubble_outline,
              size: 48,
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.2),
            ),
            const SizedBox(height: 12),
            Text(
              '准备好和「${character?.name ?? '角色'}」交流了吗？',
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              '在下方输入消息并按 Enter 发送',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: DesktopTheme.chatCanvasMaxWidth,
        ),
        child: ListView.builder(
          controller: _scrollCtrl,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          itemCount: messages.length + 1, // 最后一项放剧情选项卡片
          itemBuilder: (context, index) {
            if (index == messages.length) {
              return _buildPlotOptionsSection(context, chatProvider);
            }
            final message = messages[index];
            final isUserMsg = message.role == MessageRole.user;
            return _DesktopMessageBubble(
              message: message,
              character: character,
              onDelete: () => chatProvider.deleteMessage(message.id),
              onRegenerate: index == messages.length - 1 && !isUserMsg
                  ? () => chatProvider.regenerateMessage(message.id)
                  : null,
            );
          },
        ),
      ),
    );
  }

  /// 剧情选项与分支生成区域
  Widget _buildPlotOptionsSection(
      BuildContext context, ChatProvider provider) {
    final messages = provider.messages;
    if (messages.isEmpty) return const SizedBox.shrink();
    final last = messages.last;
    if (last.role == MessageRole.user || last.isGenerating || last.isError) {
      return const SizedBox.shrink();
    }

    final options = provider.plotOptionsFor(last.id);
    final loading = provider.isPlotOptionsLoading(last.id);
    final busy = provider.isGenerating || provider.isGeneratingOptions;

    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 剧情选项胶囊列表
          if (options.isNotEmpty) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: options.map((opt) {
                return ActionChip(
                  avatar: const Icon(Icons.arrow_right, size: 16),
                  label: Text(opt, style: const TextStyle(fontSize: 12)),
                  onPressed: busy
                      ? null
                      : () {
                          provider.sendPlotOption(opt);
                          _scrollToBottom();
                        },
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
          ],

          // 操作按钮行：生成选项 / 继续生成
          Row(
            children: [
              OutlinedButton.icon(
                icon: loading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.casino_outlined, size: 14),
                label: Text(
                  loading
                      ? '生成选项中…'
                      : (options.isNotEmpty ? '换一批选项' : '生成剧情选项'),
                  style: const TextStyle(fontSize: 11),
                ),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                onPressed: busy
                    ? null
                    : () => provider.generatePlotOptions(
                          refresh: options.isNotEmpty,
                        ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.fast_forward_outlined, size: 14),
                label: const Text('继续生成', style: TextStyle(fontSize: 11)),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                onPressed: busy
                    ? null
                    : () {
                        provider.sendMessage(kContinueInstruction, hidden: true);
                        _scrollToBottom();
                      },
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 桌面富文本输入区：统一样式为底栏悬浮输入框
  Widget _buildDesktopComposer(
    BuildContext context,
    ChatProvider chatProvider,
    Color borderColor,
  ) {
    return _buildFloatingPromptBox(context, isEmptyState: false);
  }

  /// 桌面端未选择对话时的欢迎舞台画布 (严格对标 Antigravity / Cursor 极简全黑美学)
  Widget _buildEmptyWorkbench(BuildContext context) {
    final authProv = context.watch<AuthProvider>();
    final userName = authProv.user?.nickname ?? '程文学';

    return Container(
      color: const Color(0xFF000000),
      child: Stack(
        children: [
          // 顶部轻量工具条（展开会话历史按钮）
          if (widget.onToggleHistory != null)
            Positioned(
              top: 16,
              left: 16,
              child: IconButton(
                icon: Icon(
                  widget.isHistoryOpen
                      ? Icons.menu_open_rounded
                      : Icons.menu_rounded,
                  size: 20,
                  color: const Color(0xFF666666),
                ),
                tooltip: widget.isHistoryOpen
                    ? '收起会话历史 (Ctrl+H)'
                    : '展开会话历史 (Ctrl+H)',
                onPressed: widget.onToggleHistory,
              ),
            ),

          // 核心居中视觉区：极简深灰拱形 Logo + "Hey 程文学, what should we build today?"
          Center(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 110),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CustomPaint(
                    size: const Size(48, 42),
                    painter: _AntigravityLogoPainter(),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Hey $userName, what should we build today?',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w400,
                      color: Color(0xFFEDEDED),
                      letterSpacing: -0.3,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 底部悬浮输入框
          _buildFloatingPromptBox(context, isEmptyState: true),
        ],
      ),
    );
  }

  /// 悬浮输入框（极简纯粹模式：仅保留多行文本输入框与发送按钮）
  Widget _buildFloatingPromptBox(BuildContext context,
      {required bool isEmptyState}) {
    final chatProvider = context.watch<ChatProvider>();
    final isGenerating = chatProvider.isGenerating;

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Container(
          margin: EdgeInsets.fromLTRB(20, 0, 20, isEmptyState ? 36 : 16),
          decoration: BoxDecoration(
            color: const Color(0xFF141414),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF262626), width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.6),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 待发送图片预览（若存在）
              if (_pendingImages.isNotEmpty) ...[
                _buildPendingImagesBar(),
                const Divider(height: 1, color: Color(0xFF222222)),
              ],

              // 纯文本输入框
              Focus(
                onKeyEvent: (node, event) {
                  if (event is KeyDownEvent &&
                      event.logicalKey == LogicalKeyboardKey.enter &&
                      !HardwareKeyboard.instance.isShiftPressed) {
                    if (isEmptyState) {
                      _sendPromptFromEmpty();
                    } else {
                      _sendMessage();
                    }
                    return KeyEventResult.handled;
                  }
                  return KeyEventResult.ignored;
                },
                child: TextField(
                  controller: _textCtrl,
                  focusNode: _focusNode,
                  maxLines: 6,
                  minLines: 1,
                  cursorColor: const Color(0xFF20D5EC),
                  style: const TextStyle(
                    color: Color(0xFFEDEDED),
                    fontSize: 14.5,
                    height: 1.5,
                  ),
                  decoration: const InputDecoration(
                    hintText: '输入消息，Enter 发送，Shift + Enter 换行...',
                    hintStyle: TextStyle(
                      color: Color(0xFF555555),
                      fontSize: 14,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.fromLTRB(18, 16, 18, 12),
                  ),
                ),
              ),

              // 底部操作栏：仅保留发送/停止按钮
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 14, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    _buildCircularSendButton(
                      isGenerating: isGenerating,
                      onTap: isGenerating
                          ? () => chatProvider.stopGeneration()
                          : (isEmptyState
                              ? _sendPromptFromEmpty
                              : _sendMessage),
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

  Widget _buildPendingImagesBar() {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _pendingImages.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, idx) {
          final path = _pendingImages[idx];
          return Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: kIsWeb
                    ? Image.network(path,
                        width: 48, height: 48, fit: BoxFit.cover)
                    : Image.file(File(path),
                        width: 48, height: 48, fit: BoxFit.cover),
              ),
              Positioned(
                top: -2,
                right: -2,
                child: GestureDetector(
                  onTap: () => setState(() => _pendingImages.removeAt(idx)),
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Colors.black87,
                      shape: BoxShape.circle,
                    ),
                    child:
                        const Icon(Icons.close, size: 14, color: Colors.white),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCircularSendButton({
    required bool isGenerating,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: isGenerating ? '停止生成' : '发送消息 (Enter)',
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isGenerating
                  ? const Color(0xFFE5484D)
                  : (_hasText
                      ? const Color(0xFFEDEDED)
                      : const Color(0x1AFFFFFF)),
            ),
            child: Icon(
              isGenerating
                  ? Icons.stop_rounded
                  : Icons.arrow_forward_rounded,
              size: 16,
              color: isGenerating
                  ? Colors.white
                  : (_hasText ? Colors.black : const Color(0xFF666666)),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _sendPromptFromEmpty() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty && _pendingImages.isEmpty) return;

    final chatProv = context.read<ChatProvider>();
    final charProv = context.read<CharacterProvider>();

    Character target;
    if (charProv.characters.isNotEmpty) {
      target = charProv.characters.first;
    } else {
      target = await charProv.createCharacter(
        name: 'Virtual 助手',
        description: '全能 AI 伴侣与创作助手',
        firstMessage: '你好！我是 Virtual 助手，很高兴为你服务。今天想聊些什么？',
      );
    }

    final conv = await chatProv.createConversation(
      characterId: target.id,
      title: text.length > 20 ? '${text.substring(0, 20)}…' : text,
    );

    _textCtrl.clear();
    final images =
        _pendingImages.isEmpty ? null : List<String>.from(_pendingImages);
    setState(() {
      _pendingImages.clear();
      _hasText = false;
    });

    if (!mounted) return;
    context.go('/chat/${conv.id}');

    await chatProv.sendMessage(text, images: images);
  }
}

/// 桌面单条消息气泡（集成 RoleplayMessageView、悬停操作栏、复制与重新生成）
class _DesktopMessageBubble extends StatefulWidget {
  final ChatMessage message;
  final Character? character;
  final VoidCallback onDelete;
  final VoidCallback? onRegenerate;

  const _DesktopMessageBubble({
    required this.message,
    required this.character,
    required this.onDelete,
    this.onRegenerate,
  });

  @override
  State<_DesktopMessageBubble> createState() => _DesktopMessageBubbleState();
}

/// 桌面端全局 TTS 播放管理器（单例，互斥播放与生命周期回收）
class _DesktopTtsPlayer {
  static final _DesktopTtsPlayer instance = _DesktopTtsPlayer._();
  _DesktopTtsPlayer._();

  FlutterTts? _tts;
  String? _activeMessageId;
  final Set<VoidCallback> _listeners = {};

  String? get activeMessageId => _activeMessageId;

  void addListener(VoidCallback listener) => _listeners.add(listener);
  void removeListener(VoidCallback listener) => _listeners.remove(listener);

  void _notify() {
    for (final listener in _listeners.toList()) {
      listener();
    }
  }

  Future<void> toggle({required String messageId, required String text}) async {
    if (_activeMessageId == messageId) {
      await stop();
      return;
    }

    await stop();

    _activeMessageId = messageId;
    _notify();

    _tts ??= FlutterTts();
    _tts!.setCompletionHandler(() {
      _activeMessageId = null;
      _notify();
    });
    _tts!.setCancelHandler(() {
      _activeMessageId = null;
      _notify();
    });
    _tts!.setErrorHandler((_) {
      _activeMessageId = null;
      _notify();
    });

    await EdgeTtsService.instance.speakWithFallback(
      ttsEngine: _tts!,
      text: text,
    );
  }

  Future<void> stop() async {
    if (_tts != null) {
      await _tts!.stop();
    }
    _activeMessageId = null;
    _notify();
  }
}

class _DesktopMessageBubbleState extends State<_DesktopMessageBubble> {
  bool _isHovering = false;

  @override
  void initState() {
    super.initState();
    _DesktopTtsPlayer.instance.addListener(_onTtsUpdate);
  }

  @override
  void dispose() {
    _DesktopTtsPlayer.instance.removeListener(_onTtsUpdate);
    super.dispose();
  }

  void _onTtsUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _toggleTts(String text) async {
    await _DesktopTtsPlayer.instance.toggle(
      messageId: widget.message.id,
      text: text,
    );
  }

  bool get _isPlayingTts =>
      _DesktopTtsPlayer.instance.activeMessageId == widget.message.id;

  @override
  Widget build(BuildContext context) {
    final msg = widget.message;
    final isUser = msg.role == MessageRole.user;
    final theme = Theme.of(context);

    // 隐藏消息不渲染
    if (msg.isHidden) return const SizedBox.shrink();

    final bubbleBg = isUser
        ? theme.colorScheme.primary.withValues(alpha: 0.18)
        : DesktopTheme.cardBg(context);

    final borderColor = isUser
        ? theme.colorScheme.primary.withValues(alpha: 0.35)
        : DesktopTheme.borderColor(context);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovering = true),
      onExit: (_) => setState(() => _isHovering = false),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment:
              isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
          children: [
            // AI 角色头像
            if (!isUser) ...[
              CircleAvatar(
                radius: 16,
                backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.2),
                child: Text(
                  widget.character?.name.isNotEmpty == true
                      ? widget.character!.name.characters.first
                      : 'AI',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: 10),
            ],

            // 消息主体容器
            Flexible(
              child: Column(
                crossAxisAlignment:
                    isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  // 角色名 / 用户名与时间
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4, left: 4, right: 4),
                    child: Text(
                      isUser ? '我' : (widget.character?.name ?? '角色'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                      ),
                    ),
                  ),

                  // 消息气泡卡片
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: bubbleBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor),
                    ),
                    child: RoleplayMessageView(
                      content: msg.content,
                      isUser: isUser,
                      characterName: widget.character?.name,
                    ),
                  ),

                  // 悬停操作栏（复制、重新生成、TTS 朗读、删除）
                  if (_isHovering || _isPlayingTts) ...[
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(
                            _isPlayingTts
                                ? Icons.stop_circle_outlined
                                : Icons.volume_up_outlined,
                            size: 15,
                            color: _isPlayingTts
                                ? theme.colorScheme.primary
                                : null,
                          ),
                          tooltip: _isPlayingTts ? '停止朗读' : '朗读消息 (TTS)',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () => _toggleTts(msg.content),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.copy_outlined, size: 14),
                          tooltip: '复制内容',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: msg.content));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('已复制到剪贴板'),
                                duration: Duration(milliseconds: 800),
                              ),
                            );
                          },
                        ),
                        if (widget.onRegenerate != null) ...[
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.refresh_outlined, size: 14),
                            tooltip: '重新生成',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: widget.onRegenerate,
                          ),
                        ],
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.delete_outline,
                              size: 14, color: Colors.grey),
                          tooltip: '删除此消息',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: widget.onDelete,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            // 用户头像
            if (isUser) ...[
              const SizedBox(width: 10),
              CircleAvatar(
                radius: 16,
                backgroundColor: theme.colorScheme.secondary.withValues(alpha: 0.2),
                child: const Icon(Icons.person, size: 16),
              ),
            ],
          ],
        ),
      ),
    );
  }
}


/// Antigravity 标志性拱形深灰质感 Logo Painter
class _AntigravityLogoPainter extends CustomPainter {
  const _AntigravityLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF555555), Color(0xFF262626)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final path = Path();
    path.moveTo(size.width * 0.15, size.height * 0.95);
    path.quadraticBezierTo(size.width * 0.15, size.height * 0.1, size.width * 0.5, size.height * 0.05);
    path.quadraticBezierTo(size.width * 0.85, size.height * 0.1, size.width * 0.85, size.height * 0.95);
    path.lineTo(size.width * 0.72, size.height * 0.95);
    path.quadraticBezierTo(size.width * 0.72, size.height * 0.35, size.width * 0.5, size.height * 0.32);
    path.quadraticBezierTo(size.width * 0.28, size.height * 0.35, size.width * 0.28, size.height * 0.95);
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
