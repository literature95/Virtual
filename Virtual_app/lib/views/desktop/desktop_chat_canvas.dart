import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../models/character.dart';
import '../../models/chat_message.dart';
import '../../models/chat_theme.dart';
import '../../models/conversation.dart';
import '../../models/endpoint.dart';
import '../../providers/character_provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/endpoint_provider.dart';
import '../../services/chat_action_policy.dart' show kContinueInstruction;
import '../chat/chat_background.dart';
import '../chat/roleplay_message_view.dart';
import 'desktop_theme.dart';

/// 桌面端主对话工作台画布（Center Chat Stage）
class DesktopChatCanvas extends StatefulWidget {
  final String? conversationId;
  final bool isInspectorOpen;
  final VoidCallback onToggleInspector;
  final VoidCallback? onStartNewChat;

  const DesktopChatCanvas({
    super.key,
    required this.conversationId,
    required this.isInspectorOpen,
    required this.onToggleInspector,
    this.onStartNewChat,
  });

  @override
  State<DesktopChatCanvas> createState() => _DesktopChatCanvasState();
}

class _DesktopChatCanvasState extends State<DesktopChatCanvas> {
  final TextEditingController _textCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final FocusNode _focusNode = FocusNode();
  final ImagePicker _imagePicker = ImagePicker();
  final List<String> _pendingImages = [];

  String? _loadedConversationId;

  @override
  void initState() {
    super.initState();
    _checkAndLoadMessages();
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

  Future<void> _pickImage() async {
    try {
      final xfile = await _imagePicker.pickImage(source: ImageSource.gallery);
      if (xfile != null && mounted) {
        setState(() => _pendingImages.add(xfile.path));
      }
    } catch (_) {}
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
                conversation,
                character,
                theme,
                borderColor,
              ),

              // 消息历史流水
              Expanded(
                child: _buildMessageList(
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

  /// 顶部工作台状态栏：角色头像/名称、模型端点快速切换器、检查器切换按钮
  Widget _buildDesktopChatHeader(
    BuildContext context,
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
        color: DesktopTheme.sidebarBg(context).withOpacity(0.9),
        border: Border(bottom: BorderSide(color: borderColor)),
      ),
      child: Row(
        children: [
          // 角色头像
          CircleAvatar(
            radius: 18,
            backgroundColor: theme.colorScheme.primary.withOpacity(0.2),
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
                          color: theme.colorScheme.primary.withOpacity(0.12),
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

          // 对话背景设置
          if (widget.conversationId != null)
            IconButton(
              icon: const Icon(Icons.wallpaper_outlined, size: 18),
              tooltip: '对话背景',
              onPressed: () =>
                  context.push('/chat/background/${widget.conversationId}'),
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
              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.2),
            ),
            const SizedBox(height: 12),
            Text(
              '准备好和「${character?.name ?? '角色'}」交流了吗？',
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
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

  /// 桌面富文本输入区 (Enter 发送 / Shift+Enter 换行)
  Widget _buildDesktopComposer(
    BuildContext context,
    ChatProvider chatProvider,
    Color borderColor,
  ) {
    final theme = Theme.of(context);
    final isGenerating = chatProvider.isGenerating;

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: DesktopTheme.chatCanvasMaxWidth,
        ),
        child: Container(
          margin: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          decoration: BoxDecoration(
            color: DesktopTheme.inputBg(context),
            borderRadius: BorderRadius.circular(DesktopTheme.radiusCard),
            border: Border.all(color: borderColor, width: 1.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 待发送图片预览条
              if (_pendingImages.isNotEmpty) ...[
                Container(
                  height: 70,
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
                                ? Image.network(path, width: 54, height: 54, fit: BoxFit.cover)
                                : Image.file(File(path), width: 54, height: 54, fit: BoxFit.cover),
                          ),
                          Positioned(
                            top: -2,
                            right: -2,
                            child: GestureDetector(
                              onTap: () => setState(() => _pendingImages.removeAt(idx)),
                              child: Container(
                                decoration: const BoxDecoration(
                                  color: Colors.black54,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.close, size: 14, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const Divider(height: 1),
              ],

              // 文本输入核心 (键盘监听：Enter 发送，Shift+Enter 换行)
              Focus(
                onKeyEvent: (node, event) {
                  if (event is KeyDownEvent &&
                      event.logicalKey == LogicalKeyboardKey.enter &&
                      !HardwareKeyboard.instance.isShiftPressed) {
                    _sendMessage();
                    return KeyEventResult.handled;
                  }
                  return KeyEventResult.ignored;
                },
                child: TextField(
                  controller: _textCtrl,
                  focusNode: _focusNode,
                  maxLines: 5,
                  minLines: 1,
                  style: const TextStyle(fontSize: 14, height: 1.45),
                  decoration: InputDecoration(
                    hintText: '输入消息… (Enter 发送，Shift + Enter 换行)',
                    hintStyle: TextStyle(
                      fontSize: 13,
                      color: theme.colorScheme.onSurface.withOpacity(0.4),
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  ),
                ),
              ),

              // 底部工具栏与操作按钮
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // 左侧工具：插入图片 / 提示文案
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.image_outlined, size: 20),
                          tooltip: '添加图片附件',
                          onPressed: _pickImage,
                          splashRadius: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Enter 发送 · Shift+Enter 换行',
                          style: TextStyle(
                            fontSize: 11,
                            color: theme.colorScheme.onSurface.withOpacity(0.35),
                          ),
                        ),
                      ],
                    ),

                    // 右侧发送 / 停止按钮
                    if (isGenerating)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.stop, size: 16),
                        label: const Text('停止', style: TextStyle(fontSize: 12)),
                        onPressed: () => chatProvider.stopGeneration(),
                      )
                    else
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          visualDensity: VisualDensity.compact,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        icon: const Icon(Icons.send_rounded, size: 16),
                        label: const Text('发送', style: TextStyle(fontSize: 12)),
                        onPressed: _sendMessage,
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

  /// 桌面端未选择对话时的欢迎舞台画布
  Widget _buildEmptyWorkbench(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580),
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      theme.colorScheme.primary,
                      theme.colorScheme.secondary,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: theme.colorScheme.primary.withOpacity(0.3),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Icon(Icons.auto_stories,
                    size: 36, color: Colors.white),
              ),
              const SizedBox(height: 20),
              Text(
                'Virtual 桌面创作工作台',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '沉浸式 AI 角色扮演与互动叙事客户端',
                style: TextStyle(
                  fontSize: 13,
                  color: theme.colorScheme.onSurface.withOpacity(0.55),
                ),
              ),
              const SizedBox(height: 28),

              // 快捷操作卡片
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FilledButton.icon(
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('开启新对话'),
                    onPressed: widget.onStartNewChat,
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.explore_outlined, size: 18),
                    label: const Text('发现角色广场'),
                    onPressed: () => context.go('/home'),
                  ),
                ],
              ),
              const SizedBox(height: 32),

              // 桌面端快捷键提示指南
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: DesktopTheme.cardBg(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: DesktopTheme.borderColor(context)),
                ),
                child: Column(
                  children: [
                    _buildShortcutRow('Enter', '发送消息'),
                    const Divider(height: 12),
                    _buildShortcutRow('Shift + Enter', '输入框换行'),
                    const Divider(height: 12),
                    _buildShortcutRow('Ctrl + I', '展开/折叠右侧人设与参数检查器'),
                    const Divider(height: 12),
                    _buildShortcutRow('鼠标右键', '置顶、重命名、导出 Markdown 或删除会话'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildShortcutRow(String keys, String desc) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.08),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: Colors.grey.withOpacity(0.3)),
          ),
          child: Text(
            keys,
            style: const TextStyle(
              fontSize: 11,
              fontFamily: 'monospace',
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Text(
          desc,
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.7),
          ),
        ),
      ],
    );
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
    try {
      await _tts!.setLanguage('zh-CN');
    } catch (_) {}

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

    final cleanText = text.replaceAll(RegExp(r'[*_#`~]'), '');
    await _tts!.speak(cleanText);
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
                backgroundColor: theme.colorScheme.primary.withOpacity(0.2),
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
                        color: theme.colorScheme.onSurface.withOpacity(0.55),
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
                backgroundColor: theme.colorScheme.secondary.withOpacity(0.2),
                child: const Icon(Icons.person, size: 16),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
