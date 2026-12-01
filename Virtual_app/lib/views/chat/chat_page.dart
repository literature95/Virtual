import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../models/character.dart';
import '../../models/chat_message.dart';
import '../../models/chat_theme.dart';
import '../../models/endpoint.dart';
import '../../providers/chat_provider.dart';
import '../../providers/character_provider.dart';
import '../../providers/endpoint_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/app_image_cache.dart';
import '../../services/chat_action_policy.dart' show kContinueInstruction;
import '../common/inset_app_bar.dart';
import 'chat_background.dart';
import 'roleplay_message_view.dart';

/// 聊天页面
///
/// 展示消息列表、输入框，支持 Markdown 渲染、推理过程显示、
/// 消息操作菜单等功能。
class ChatPage extends StatefulWidget {
  final String conversationId;

  const ChatPage({super.key, required this.conversationId});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();
  final _imagePicker = ImagePicker();
  bool _isInputModeKeyboard = true;

  /// 待发送的图片（本地路径）
  final List<String> _pendingImages = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ChatProvider>().loadMessages(widget.conversationId);
    });
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _textController.text.trim();
    if (text.isEmpty && _pendingImages.isEmpty) return;

    final chatProvider = context.read<ChatProvider>();
    // 同一对话串行：已有请求在跑时直接提示，不排队（排队会让用户以为
    // 消息丢失，并在长等待后突然连出两条回复）。
    if (chatProvider.isGenerating || chatProvider.isCurrentConversationBusy) {
      _showBusyHint();
      return;
    }

    _textController.clear();
    final images = _pendingImages.isEmpty ? null : List.of(_pendingImages);
    if (mounted) setState(_pendingImages.clear);
    final accepted = await chatProvider.sendMessage(text, images: images);
    if (!accepted) {
      // 极窄的并发窗口（检查与占锁之间）：把文本还给输入框，避免内容丢失。
      if (mounted) {
        if (_textController.text.isEmpty) _textController.text = text;
        _showBusyHint();
      }
      return;
    }
    _scrollToBottom();
  }

  void _showBusyHint() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('上一条还在生成，请稍候或点击停止')),
    );
  }

  Future<void> _stopGeneration() async {
    context.read<ChatProvider>().stopGeneration();
  }

  /// 选择图片加入待发送列表
  Future<void> _pickImages() async {
    try {
      final files = await _imagePicker.pickMultiImage(
        imageQuality: 85,
        limit: 4,
      );
      if (files.isNotEmpty && mounted) {
        setState(() => _pendingImages.addAll(files.map((f) => f.path)));
      }
    } catch (_) {
      // 用户取消或选择器不可用
    }
  }

  /// 输入栏上方的待发送图片预览条
  Widget _buildPendingImagesBar() {
    if (_pendingImages.isEmpty) return const SizedBox.shrink();
    return Container(
      height: 84,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: _pendingImages
            .map((path) => Stack(
                  children: [
                    Container(
                      margin: const EdgeInsets.only(right: 8),
                      width: 72,
                      height: 72,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color:
                            Theme.of(context).colorScheme.surfaceContainerHigh,
                      ),
                      child: Image.file(File(path),
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Icon(
                              Icons.broken_image_outlined,
                              size: 24)),
                    ),
                    Positioned(
                      top: 0,
                      right: 8,
                      child: GestureDetector(
                        onTap: () =>
                            setState(() => _pendingImages.remove(path)),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.close,
                              size: 13, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ))
            .toList(),
      ),
    );
  }

  /// 聊天页右上角「更多」菜单
  ///
  /// 以 `PopupMenuButton` 从按钮下方**右侧下拉弹出**（不再用底部弹层），
  /// 条目按使用频率排序：角色信息 / 对话背景 / 导出 / 模型信息 / 清空消息。
  void _onMenuSelected(_ChatMenuAction action) {
    switch (action) {
      case _ChatMenuAction.characterInfo:
        _openCharacterInfo();
      case _ChatMenuAction.switchScenario:
        _showScenarioSwitcher(context);
      case _ChatMenuAction.background:
        _openChatBackground();
      case _ChatMenuAction.exportMarkdown:
        _exportMarkdown();
      case _ChatMenuAction.modelInfo:
        _showModelInfo();
      case _ChatMenuAction.clearMessages:
        _confirmClearMessages();
    }
  }

  PopupMenuItem<_ChatMenuAction> _menuItem(
    _ChatMenuAction action,
    IconData icon,
    String label, {
    bool danger = false,
  }) {
    final color = danger ? Theme.of(context).colorScheme.error : null;
    return PopupMenuItem<_ChatMenuAction>(
      value: action,
      height: 44,
      child: Row(
        children: [
          Icon(icon, size: 19, color: color),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(color: color)),
        ],
      ),
    );
  }

  /// 打开当前对话所用角色的「角色信息」只读页
  void _openCharacterInfo() {
    final conv = context.read<ChatProvider>().currentConversation;
    if (conv == null) return;
    // 角色 id 可能是中文（角色卡的 slugify 有意保留 CJK），拼进路径前必须编码
    context.push('/chat/info/${Uri.encodeComponent(conv.characterId)}');
  }

  /// 打开当前对话的「对话背景」设置页
  void _openChatBackground() {
    final conv = context.read<ChatProvider>().currentConversation;
    if (conv == null) return;
    context.push('/chat/background/${conv.id}');
  }

  /// 导出当前对话为 Markdown（复制到剪贴板 + 可选保存为文件）
  Future<void> _exportMarkdown() async {
    final chat = context.read<ChatProvider>();
    final charProvider = context.read<CharacterProvider>();
    final conv = chat.currentConversation;
    final messages = chat.messages;
    if (conv == null || messages.isEmpty) return;

    final character = charProvider.getCharacter(conv.characterId);
    final charName = character?.name ?? 'AI';
    final buf = StringBuffer()
      ..writeln('# ${conv.title}')
      ..writeln()
      ..writeln('> 角色：$charName · 导出于 ${DateTime.now()}')
      ..writeln();
    for (final m in messages) {
      final who = m.role == MessageRole.user ? '我' : charName;
      buf.writeln('**$who**');
      buf.writeln();
      // 隐藏消息（如「继续上文」指令）仍在导出里标注，便于调试核对上下文
      if (m.isHidden) buf.writeln('> [隐藏消息，不显示于聊天]');
      if (m.content.trim().isNotEmpty) buf.writeln(m.content);
      final imgs = m.attachments
          .where((a) => a.type == MessageAttachmentType.image)
          .toList();
      if (imgs.isNotEmpty) {
        for (final a in imgs) {
          buf.writeln('![图片](${a.path})');
        }
      }
      buf.writeln();
    }
    final markdown = buf.toString();

    await Clipboard.setData(ClipboardData(text: markdown));
    if (!mounted) return;
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('已复制到剪贴板'),
        content: const Text('是否同时保存为 .md 文件？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('不用了')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('保存文件')),
        ],
      ),
    );
    if (save == true && mounted) {
      final name =
          'chat-${conv.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')}.md';
      final path = await FilePicker.platform.saveFile(
        fileName: name,
        type: FileType.custom,
        allowedExtensions: const ['md'],
      );
      if (path != null) {
        File(path).writeAsStringSync(markdown);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('已保存到 $path'),
            ),
          );
        }
      }
    }
  }

  /// 清空当前对话消息（二次确认）
  Future<void> _confirmClearMessages() async {
    final chat = context.read<ChatProvider>();
    final conv = chat.currentConversation;
    if (conv == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空消息'),
        content: const Text('确定清空当前对话的所有消息吗？此操作无法撤销。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (ok == true) await chat.clearMessages(conv.id);
  }

  /// 模型选择面板：接入点 + 该接入点下的模型，选中即写入当前对话并持久化
  ///
  /// 此前这里是只读的「模型信息」——对话实际一直用 endpoint.models.first，
  /// 用户获取了模型却没有任何地方能选。现在把 setCurrentModel /
  /// setCurrentEndpoint（均已持久化到会话）接到 UI 上。
  void _showModelInfo() {
    final chat = context.read<ChatProvider>();
    final endpoints = context.read<EndpointProvider>().llmEndpoints;

    if (endpoints.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('尚未配置 API 接入点，请先到「我的 API」添加')),
      );
      return;
    }

    // 当前生效值（与 _resolveEndpoint/_resolveModelId 同口径）
    LlmEndpoint currentEndpoint() {
      final endpointId =
          chat.currentConversation?.endpointId ?? chat.currentEndpointId;
      return endpoints.firstWhere(
        (e) => e.id == endpointId,
        orElse: () => endpoints.first,
      );
    }

    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final endpoint = currentEndpoint();
          // 未显式选过模型时，端点的默认模型就是生效模型
          final modelId =
              chat.currentConversation?.modelId ?? chat.currentModelId;
          final effectiveModelId =
              modelId?.isNotEmpty == true ? modelId : endpoint.effectiveModel?.id;
          final scheme = Theme.of(ctx).colorScheme;

          return SafeArea(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('模型选择',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface)),
                ),

                // ── 接入点 ──
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text('接入点',
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant)),
                ),
                for (final ep in endpoints)
                  ListTile(
                    dense: true,
                    leading: Icon(ep.id == endpoint.id
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off),
                    title: Text(ep.name),
                    subtitle: Text('${ep.platform} · ${ep.models.length} 个模型',
                        style: const TextStyle(fontSize: 12)),
                    onTap: () {
                      chat.setCurrentEndpoint(ep.id);
                      // 切换接入点后旧模型多半不存在，落到新接入点的默认模型
                      if (ep.models.isNotEmpty &&
                          !ep.models.any((m) => m.id == modelId)) {
                        final target = ep.effectiveModel?.id;
                        if (target != null) chat.setCurrentModel(target);
                      }
                      setSheetState(() {});
                    },
                  ),

                const Divider(height: 20),

                // ── 模型 ──
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                      '模型（${endpoint.name}）',
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant)),
                ),
                if (endpoint.models.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('该接入点还没有模型，请到「我的 API → 编辑接口」获取或添加',
                        style: TextStyle(
                            fontSize: 13, color: scheme.onSurfaceVariant)),
                  )
                else
                  for (final m in endpoint.models)
                    ListTile(
                      dense: true,
                      leading: Icon(m.id == effectiveModelId
                          ? Icons.check_circle
                          : Icons.circle_outlined),
                      title: Text(m.name.isNotEmpty ? m.name : m.id,
                          style: const TextStyle(fontSize: 14)),
                      subtitle: m.name.isNotEmpty && m.name != m.id
                          ? Text(m.id,
                              style: const TextStyle(fontSize: 11.5))
                          : null,
                      onTap: () {
                        chat.setCurrentModel(m.id);
                        setSheetState(() {});
                      },
                    ),

                // ── 当前生效提示 ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text(
                    '当前：${endpoint.name} · ${effectiveModelId ?? '未选择'}',
                    style: TextStyle(
                        fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 背景有两个来源：角色立绘（默认开启，可在「对话背景」里关掉）
    // 与自定义背景（渐变/图片）。立绘优先；立绘缺失或开关关闭时用自定义背景。
    // 注意：ChatTheme 每次从持久化反序列化都是新对象，不能直接 select 对象，
    // 否则每来一个 token 都会因「对象不等」重建整页；这里 select 字段签名。
    final bgSignature = context.select<ChatProvider, String>((p) {
      final bg = p.conversationBackground(widget.conversationId);
      if (bg == null) return '';
      return '${bg.backgroundImage ?? ''}|${bg.backgroundOpacity}'
          '|${bg.backgroundBlur.name}|${bg.useCharacterPortrait}'
          '|${bg.portraitScrimOpacity}';
    });
    final background = bgSignature.isEmpty
        ? null
        : context.read<ChatProvider>().conversationBackground(widget.conversationId);
    final characterId = context.select<ChatProvider, String?>(
      (p) => p.currentConversation?.characterId,
    );
    final character = characterId == null
        ? null
        : context.select<CharacterProvider, Character?>(
            (p) => p.findById(characterId),
          );
    final portraitPath = (background?.useCharacterPortrait ?? true)
        ? ChatBackgroundLayer.usablePortraitPath(character?.avatarPath)
        : null;
    final hasBg = background != null || portraitPath != null;

    // 「顶栏避让 + 背景全屏」：用 InsetAppBar 把工具栏下推状态栏；
    // 设了背景时 AppBar 区透明，背景 Positioned.fill 铺到状态栏后面。
    // viewPadding 不受 shell 零高 AppBar 的 removeTopPadding 影响。
    final viewTop = InsetAppBar.statusBarTop(context);
    final topInset = hasBg ? viewTop + kToolbarHeight : 0.0;

    return Scaffold(
      extendBodyBehindAppBar: hasBg,
      appBar: InsetAppBar(
        transparent: hasBg,
        // 左上角返回图标：对话页经 ShellRoute 进入，home_shell 的 AppBar 对其隐藏，
        // 故对话页必须自带返回键。用显式 leading 保证「无论 go 还是 push 进入都显示」，
        // 点按优先 pop 回上一页（push 进入时回到来源页），无可 pop 时回角色 Tab 根。
        leading: BackButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/characters');
            }
          },
        ),
        title: Consumer2<ChatProvider, CharacterProvider>(
          builder: (context, chatProvider, charProvider, _) {
            final conv = chatProvider.currentConversation;
            if (conv == null) return const Text('对话');
            final character = charProvider.findById(conv.characterId);
            return Text(character?.name ?? conv.title);
          },
        ),
        centerTitle: true,
        actions: [
          PopupMenuButton<_ChatMenuAction>(
            icon: const Icon(Icons.more_horiz),
            tooltip: '更多',
            position: PopupMenuPosition.under,
            offset: const Offset(0, 4),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onSelected: _onMenuSelected,
            itemBuilder: (context) => [
              _menuItem(
                  _ChatMenuAction.characterInfo, Icons.badge_outlined, '角色信息'),
              _menuItem(_ChatMenuAction.switchScenario,
                  Icons.auto_stories_outlined, '切换情境 / 开场白'),
              _menuItem(_ChatMenuAction.background, Icons.wallpaper_outlined,
                  '对话背景'),
              _menuItem(_ChatMenuAction.exportMarkdown,
                  Icons.text_snippet_outlined, '导出为 Markdown'),
              _menuItem(
                  _ChatMenuAction.modelInfo, Icons.memory_outlined, '模型选择'),
              const PopupMenuDivider(),
              _menuItem(_ChatMenuAction.clearMessages,
                  Icons.delete_sweep_outlined, '清空消息',
                  danger: true),
            ],
          ),
        ],
      ),
      body: Stack(
        children: [
          if (hasBg)
            Positioned.fill(
              child: ChatBackgroundLayer(
                theme: background ?? ChatTheme(id: 'portrait', name: '角色立绘'),
                portraitPath: portraitPath,
              ),
            ),
          Column(
            children: [
              Expanded(
                child: Consumer<ChatProvider>(
                  builder: (context, provider, _) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      _scrollToBottom();
                    });

                    final Widget content;
                    if (provider.visibleMessages.isEmpty) {
                      content = Center(
                        child: Padding(
                          padding: EdgeInsets.only(top: topInset),
                          child: const Text('开始你们的对话吧'),
                        ),
                      );
                    } else {
                      content = ListView.builder(
                        controller: _scrollController,
                        padding: EdgeInsets.only(
                          left: 12,
                          right: 12,
                          top: 8 + topInset,
                          bottom: 8,
                        ),
                        itemCount: provider.visibleMessages.length,
                        itemBuilder: (context, index) {
                          final msg = provider.visibleMessages[index];
                          return _MessageBubble(message: msg);
                        },
                      );
                    }
                    return content;
                  },
                ),
              ),
              _buildPendingImagesBar(),
              _buildStoryAssistBar(),
              _buildInputBar(transparent: hasBg),
            ],
          ),
        ],
      ),
    );
  }

  /// AI 回复下方的「剧情选项 / 继续」条。
  ///
  /// 只在最后一条是已完成的 AI 回复且无进行中的请求时显示：
  /// - 选项是一次独立轻量请求，按 AI 消息 id 缓存，可「换一批」；
  /// - 点选项 = 以普通用户消息发送该条文字；
  /// - 继续 = 发送一条隐藏指令（列表不渲染，但进上下文）。
  Widget _buildStoryAssistBar() {
    return Consumer<ChatProvider>(
      builder: (context, provider, _) {
        final visible = provider.visibleMessages;
        if (visible.isEmpty) return const SizedBox.shrink();
        final last = visible.last;
        if (last.role != MessageRole.assistant) {
          return const SizedBox.shrink();
        }
        final scheme = Theme.of(context).colorScheme;
        final busy = provider.isGenerating ||
            provider.isGeneratingOptions ||
            provider.isCurrentConversationBusy;

        // 上一条还在生成：按钮整体禁用，并明确提示（避免用户以为按钮坏了）
        if (provider.isGenerating) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 2),
            child: Text(
              '上一条还在生成，请稍候…',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          );
        }
        if (last.isGenerating || last.isError) {
          return const SizedBox.shrink();
        }

        final options = provider.plotOptionsFor(last.id);
        final loading = provider.isPlotOptionsLoading(last.id);
        final error = provider.plotOptionsErrorFor(last.id);

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (loading)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: scheme.primary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text('正在生成选项…',
                          style: TextStyle(
                              fontSize: 12.5, color: scheme.onSurfaceVariant)),
                    ],
                  ),
                )
              else if (options.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final o in options)
                      ActionChip(
                        label: Text(o, style: const TextStyle(fontSize: 12.5)),
                        onPressed: busy ? null : () => _sendPlotOption(o),
                      ),
                  ],
                ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    error,
                    style: TextStyle(fontSize: 12, color: scheme.error),
                  ),
                ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    TextButton.icon(
                      onPressed: busy
                          ? null
                          : () => provider.generatePlotOptions(
                                refresh: options.isNotEmpty,
                              ),
                      icon: const Icon(Icons.auto_awesome, size: 17),
                      label: Text(options.isEmpty ? '生成选项' : '换一批',
                          style: const TextStyle(fontSize: 12.5)),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    const SizedBox(width: 2),
                    TextButton.icon(
                      onPressed: busy ? null : _continueGeneration,
                      icon: const Icon(Icons.play_arrow, size: 19),
                      label: const Text('继续',
                          style: TextStyle(fontSize: 12.5)),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    const SizedBox(width: 2),
                    TextButton.icon(
                      onPressed: busy ? null : () => _retryReply(provider),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('重试',
                          style: TextStyle(fontSize: 12.5)),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    const SizedBox(width: 2),
                    TextButton.icon(
                      onPressed: busy ? null : () => _undoRound(provider),
                      icon: const Icon(Icons.undo_rounded, size: 18),
                      label: const Text('撤销',
                          style: TextStyle(fontSize: 12.5)),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    const SizedBox(width: 2),
                    TextButton.icon(
                      onPressed:
                          busy ? null : () => _showScenarioSwitcher(context),
                      icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                      label: const Text('切换情境',
                          style: TextStyle(fontSize: 12.5)),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 点击选项：作为普通用户消息发送（与手输完全同一条链路）。
  Future<void> _sendPlotOption(String option) async {
    final ok = await context.read<ChatProvider>().sendPlotOption(option);
    if (!ok) {
      _showBusyHint();
      return;
    }
    _scrollToBottom();
  }

  /// 继续生成：追加隐藏指令后走 sendMessage（含重试与并发锁）。
  Future<void> _continueGeneration() async {
    final provider = context.read<ChatProvider>();
    if (provider.isGenerating || provider.isCurrentConversationBusy) {
      _showBusyHint();
      return;
    }
    final ok = await provider.sendMessage(kContinueInstruction, hidden: true);
    if (!ok) {
      _showBusyHint();
      return;
    }
    _scrollToBottom();
  }

  /// 重新生成最新一条 AI 回复
  Future<void> _retryReply(ChatProvider provider) async {
    final ok = await provider.retryLastReply();
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('当前正在生成中，请稍候')),
      );
    }
  }

  /// 撤销上一轮对话并将用户输入恢复到输入框
  Future<void> _undoRound(ChatProvider provider) async {
    final recalled = await provider.undoLastRound();
    if (recalled != null && mounted) {
      _textController.text = recalled;
      _textController.selection = TextSelection.fromPosition(
        TextPosition(offset: recalled.length),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('已撤销上一轮对话，内容已恢复至输入框'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  /// 弹出情境 / 开场白切换面板
  void _showScenarioSwitcher(BuildContext context) {
    final chat = context.read<ChatProvider>();
    final conv = chat.currentConversation;
    if (conv == null) return;
    final charProvider = context.read<CharacterProvider>();
    final character = charProvider.getCharacter(conv.characterId);
    if (character == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('未找到当前角色信息')),
      );
      return;
    }

    final greetings = <String>[
      if (character.firstMessage != null &&
          character.firstMessage!.trim().isNotEmpty)
        character.firstMessage!.trim(),
      ...character.alternateGreetings
          .map((g) => g.trim())
          .where((g) => g.isNotEmpty),
    ];

    if (greetings.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('当前角色暂无可切换的情境或开场白')),
      );
      return;
    }

    final scheme = Theme.of(context).colorScheme;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetCtx).size.height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Row(
                  children: [
                    Icon(Icons.auto_stories_rounded,
                        color: scheme.primary, size: 22),
                    const SizedBox(width: 8),
                    Text(
                      '切换情境 / 开场白 (${greetings.length})',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: scheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  '选择不同剧情情境可体验不同的人物状态与开场走向',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ),
              const Divider(height: 16),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  itemCount: greetings.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (ctx, idx) {
                    final greeting = greetings[idx];
                    final title = _extractScenarioTitle(greeting, idx);
                    final preview = greeting.length > 90
                        ? '${greeting.substring(0, 90)}…'
                        : greeting;

                    return Material(
                      color: scheme.surfaceContainerHigh.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          _confirmSwitchScenario(greeting, title);
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: idx == 0
                                          ? scheme.primary.withValues(alpha: 0.15)
                                          : scheme.secondary.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      idx == 0 ? '默认开场' : '情境 $idx',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: idx == 0
                                            ? scheme.primary
                                            : scheme.secondary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      title,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Icon(Icons.chevron_right,
                                      size: 18, color: scheme.onSurfaceVariant),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                preview,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: scheme.onSurfaceVariant,
                                  height: 1.4,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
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

  /// 二次确认切换情境
  void _confirmSwitchScenario(String greeting, String title) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('切换情境'),
        content: Text('切换至「$title」将重置当前对话并以该情境重新开场。确定切换吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final chat = context.read<ChatProvider>();
              await chat.switchScenario(greeting);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('已切换至情境：$title'),
                    duration: const Duration(seconds: 2),
                  ),
                );
              }
            },
            child: const Text('切换'),
          ),
        ],
      ),
    );
  }

  /// 提取情境标题
  String _extractScenarioTitle(String greeting, int index) {
    final bracketMatch = RegExp(r'[【\[]([^】\]]+)[】\]]').firstMatch(greeting);
    if (bracketMatch != null && bracketMatch.group(1)!.trim().isNotEmpty) {
      return bracketMatch.group(1)!.trim();
    }
    final firstLine = greeting.trim().split('\n').first.trim();
    if (firstLine.isNotEmpty && firstLine.length <= 18) {
      return firstLine;
    }
    return index == 0 ? '默认开场白' : '分支情境 $index';
  }

  Widget _buildInputBar({required bool transparent}) {
    return Consumer<ChatProvider>(
      builder: (context, provider, _) {
        final canSend = !provider.isGenerating &&
            !provider.isGeneratingOptions &&
            (_textController.text.trim().isNotEmpty ||
                _pendingImages.isNotEmpty);

        return Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            // 设置了对话背景时，输入栏透明，让背景透到栏之后（铺满整个对话界面）
            color: transparent
                ? Colors.transparent
                : Theme.of(context).colorScheme.surface,
            border: transparent
                ? null
                : Border(
                    top: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                      width: 0.5,
                    ),
                  ),
          ),
          child: SafeArea(
            top: false,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  icon: Icon(_isInputModeKeyboard
                      ? Icons.keyboard_alt_outlined
                      : Icons.mic_none),
                  onPressed: () {
                    setState(() {
                      _isInputModeKeyboard = !_isInputModeKeyboard;
                    });
                  },
                ),
                Expanded(
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 150),
                    decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: TextField(
                      controller: _textController,
                      focusNode: _focusNode,
                      maxLines: null,
                      keyboardType: TextInputType.multiline,
                      textInputAction: TextInputAction.newline,
                      decoration: InputDecoration(
                        hintText: '输入消息...',
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.add_circle_outline),
                          onPressed: _pickImages,
                        ),
                      ),
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) {
                        if (canSend) _sendMessage();
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                provider.isGenerating
                    ? IconButton(
                        icon: const Icon(Icons.stop_circle),
                        color: Theme.of(context).colorScheme.error,
                        onPressed: _stopGeneration,
                      )
                    : IconButton(
                        icon: const Icon(Icons.send),
                        color: canSend
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.outline,
                        onPressed: canSend ? _sendMessage : null,
                      ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 消息气泡组件
///
/// 根据消息角色渲染不同样式的气泡，支持 Markdown、
/// 推理过程折叠、长按操作菜单。
class _MessageBubble extends StatefulWidget {
  final ChatMessage message;

  const _MessageBubble({required this.message});

  @override
  State<_MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<_MessageBubble> {
  bool _showReasoning = false;

  @override
  Widget build(BuildContext context) {
    final msg = widget.message;
    final isUser = msg.role == MessageRole.user;
    final settings = context.watch<SettingsProvider>();
    final isBubbleStyle = settings.bubbleStyle == 'bubble';
    final showReasoningGlobal = settings.showReasoning;

    final hasReasoning =
        msg.reasoning != null && msg.reasoning!.trim().isNotEmpty;

    return GestureDetector(
      onLongPress: () => _showMessageActions(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment:
              isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isUser) _buildAvatar(context),
            if (!isUser) const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment:
                    isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  // 推理过程（折叠面板）
                  if (hasReasoning && showReasoningGlobal)
                    _buildReasoningPanel(context),
                  // 消息内容
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: _buildBubbleDecoration(
                        context, isBubbleStyle, isUser, msg.isError),
                    constraints: BoxConstraints(
                      minWidth: 40,
                      maxWidth: MediaQuery.of(context).size.width * 0.75,
                    ),
                    child: _buildMessageContent(
                        context, msg, isBubbleStyle, isUser),
                  ),
                  // 本地模型性能行（云端不填这些字段，因此不显示）
                  if (!isUser && msg.firstTokenMs != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      '首字 ${(msg.firstTokenMs! / 1000).toStringAsFixed(2)}s · '
                      '${msg.tokensPerSecond?.toStringAsFixed(1) ?? '-'} tok/s',
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant
                            .withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (isUser) const SizedBox(width: 8),
            if (isUser) _buildAvatar(context),
          ],
        ),
      ),
    );
  }

  /// 构建气泡装饰
  BoxDecoration _buildBubbleDecoration(
    BuildContext context,
    bool isBubbleStyle,
    bool isUser,
    bool isError,
  ) {
    if (isBubbleStyle) {
      return BoxDecoration(
        color: isError
            ? Theme.of(context).colorScheme.errorContainer
            : isUser
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(18),
      );
    } else {
      return BoxDecoration(
        border: Border(
          left: BorderSide(
            color: isError
                ? Theme.of(context).colorScheme.error
                : isUser
                    ? Theme.of(context).colorScheme.primary
                    : Colors.transparent,
            width: 3,
          ),
        ),
      );
    }
  }

  /// 构建消息内容
  Widget _buildMessageContent(
    BuildContext context,
    ChatMessage msg,
    bool isBubbleStyle,
    bool isUser,
  ) {
    if (msg.isGenerating && msg.content.isEmpty) {
      return const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }

    final imageAttachments = msg.attachments
        .where((a) => a.type == MessageAttachmentType.image)
        .toList();

    if (msg.content.isEmpty && imageAttachments.isEmpty) {
      return const SizedBox.shrink();
    }

    final textColor = isBubbleStyle && isUser
        ? Theme.of(context).colorScheme.onPrimary
        : Theme.of(context).colorScheme.onSurface;

    // 图片附件（多模态消息）
    final imageWidgets = imageAttachments.isEmpty
        ? null
        : Wrap(
            spacing: 6,
            runSpacing: 6,
            children: imageAttachments
                .map((a) => ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.file(
                        File(a.path),
                        width: 150,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          width: 150,
                          height: 90,
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHigh,
                          child:
                              const Icon(Icons.broken_image_outlined, size: 28),
                        ),
                      ),
                    ))
                .toList(),
          );

    if (msg.content.isEmpty && imageWidgets != null) {
      return imageWidgets;
    }

    final charProvider = context.watch<CharacterProvider>();
    final chatProvider = context.watch<ChatProvider>();
    final conv = chatProvider.currentConversation;
    final character =
        conv != null ? charProvider.getCharacter(conv.characterId) : null;

    final roleplayBody = RoleplayMessageView(
      content: msg.content,
      isUser: isUser,
      characterName: character?.name,
      textColor: textColor,
      isBubbleStyle: isBubbleStyle,
    );

    if (imageWidgets != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          imageWidgets,
          const SizedBox(height: 6),
          roleplayBody,
        ],
      );
    }
    return roleplayBody;
  }

  /// 构建推理过程折叠面板
  Widget _buildReasoningPanel(BuildContext context) {
    final msg = widget.message;

    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .tertiaryContainer
            .withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              setState(() {
                _showReasoning = !_showReasoning;
              });
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.psychology_alt,
                    size: 16,
                    color: Theme.of(context).colorScheme.onTertiaryContainer,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '推理过程',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onTertiaryContainer,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    _showReasoning ? Icons.expand_less : Icons.expand_more,
                    size: 16,
                    color: Theme.of(context).colorScheme.onTertiaryContainer,
                  ),
                ],
              ),
            ),
          ),
          if (_showReasoning)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: MarkdownBody(
                data: msg.reasoning!,
                shrinkWrap: true,
                styleSheet: MarkdownStyleSheet(
                  p: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: Theme.of(context)
                        .colorScheme
                        .onTertiaryContainer
                        .withValues(alpha: 0.85),
                    fontStyle: FontStyle.italic,
                  ),
                  code: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    backgroundColor: Colors.black.withValues(alpha: 0.1),
                  ),
                ),
              ),
            ),
          if (msg.isGenerating && _showReasoning)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    Theme.of(context).colorScheme.onTertiaryContainer,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 构建头像
  Widget _buildAvatar(BuildContext context) {
    final msg = widget.message;
    final isUser = msg.role == MessageRole.user;
    final charProvider = context.watch<CharacterProvider>();
    final chatProvider = context.watch<ChatProvider>();
    final conv = chatProvider.currentConversation;

    String? avatarPath;
    String initial = '';

    if (isUser) {
      initial = 'U';
    } else if (conv != null) {
      final character = charProvider.getCharacter(conv.characterId);
      avatarPath = character?.avatarPath;
      initial = character?.name.isNotEmpty == true
          ? character!.name.substring(0, 1).toUpperCase()
          : 'AI';
    } else {
      initial = 'AI';
    }

    return CircleAvatar(
      radius: 16,
      backgroundColor: isUser
          ? Theme.of(context).colorScheme.secondaryContainer
          : Theme.of(context).colorScheme.primaryContainer,
      // avatarPath 可能是在线卡 http(s) 外链 / data URL / 本地文件路径，
      // 统一走 AppImageCache（网络图带磁盘缓存，按头像尺寸解码）
      backgroundImage: AppImageCache.providerFor(avatarPath, decodeWidth: 160),
      child: Text(
        initial,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: isUser
              ? Theme.of(context).colorScheme.onSecondaryContainer
              : Theme.of(context).colorScheme.onPrimaryContainer,
        ),
      ),
    );
  }

  /// 显示消息操作菜单
  void _showMessageActions(BuildContext context) {
    final msg = widget.message;
    final chatProvider = context.read<ChatProvider>();

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.copy),
              title: const Text('复制内容'),
              onTap: () {
                Clipboard.setData(ClipboardData(text: msg.content));
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('已复制到剪贴板'),
                    duration: Duration(seconds: 1),
                  ),
                );
              },
            ),
            if (msg.role == MessageRole.assistant && !msg.isGenerating)
              ListTile(
                leading: const Icon(Icons.refresh),
                title: const Text('重新生成'),
                onTap: () {
                  final messenger = ScaffoldMessenger.of(context);
                  Navigator.pop(context);
                  chatProvider.regenerateMessage(msg.id).then((ok) {
                    if (!ok) {
                      messenger.showSnackBar(const SnackBar(
                        content: Text('上一条还在生成，请稍候或点击停止'),
                      ));
                    }
                  });
                },
              ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('编辑消息'),
              onTap: () {
                Navigator.pop(context);
                _showEditMessageDialog(context, chatProvider, msg);
              },
            ),
            ListTile(
              leading: Icon(
                Icons.dynamic_feed_rounded,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: const Text('分享对话到社区动态'),
              onTap: () {
                Navigator.pop(context);
                final conv = chatProvider.currentConversation;
                final character = conv != null
                    ? context.read<CharacterProvider>().getCharacter(conv.characterId)
                    : null;
                final charName = character?.name ?? '虚拟角色';
                final title = '与$charName的精彩对白';
                final content = '分享一段与【$charName】的心动互动高光：\n\n'
                    '${msg.content}\n\n'
                    '#对话高光 #$charName';
                context.push('/compose', extra: {
                  'title': title,
                  'content': content,
                  'community': '讨论',
                  'characterId': character?.id,
                  'type': 'dialogue',
                });
              },
            ),
            ListTile(
              leading: Icon(Icons.delete,
                  color: Theme.of(context).colorScheme.error),
              title: Text('删除消息',
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
              onTap: () {
                Navigator.pop(context);
                _confirmDelete(context, chatProvider);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// 确认删除消息
  void _confirmDelete(BuildContext context, ChatProvider chatProvider) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除消息'),
        content: const Text('确定要删除这条消息吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              chatProvider.deleteMessage(widget.message.id);
              Navigator.pop(context);
            },
            child: Text(
              '删除',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
  }

  /// 弹出编辑消息对话框
  void _showEditMessageDialog(
    BuildContext context,
    ChatProvider chatProvider,
    ChatMessage msg,
  ) {
    final editController = TextEditingController(text: msg.content);
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(msg.role == MessageRole.user ? '编辑用户消息' : '编辑角色回复'),
        content: SizedBox(
          width: double.maxFinite,
          child: TextField(
            controller: editController,
            maxLines: 8,
            minLines: 3,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: '修改消息内容...',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () async {
              final newText = editController.text.trim();
              if (newText.isNotEmpty && newText != msg.content) {
                await chatProvider.editMessage(msg.id, newText);
              }
              if (dialogCtx.mounted) Navigator.pop(dialogCtx);
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }
}

/// 聊天页右上角「更多」菜单的条目
enum _ChatMenuAction {
  characterInfo,
  switchScenario,
  background,
  exportMarkdown,
  modelInfo,
  clearMessages,
}
