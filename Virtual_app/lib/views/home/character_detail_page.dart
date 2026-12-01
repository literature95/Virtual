import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../common/cached_app_image.dart';

import '../../models/character.dart';
import '../../models/lorebook.dart';
import '../../data/app_database.dart';
import '../../providers/auth_provider.dart';
import '../../providers/character_provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/avatar_storage_service.dart';
import '../../services/online_character_service.dart';
import '../../theme/tavo_brand.dart';
import '../common/cosmos_background.dart';

/// 在线角色卡详情页
///
/// 沉浸式布局：立绘作为视觉主角固定不滚动，立绘上直接叠 CTA「开始对话」，
/// 下方依次为互动条（点赞/转发/评分）、创作人区、详情卡片（描述/人设/场景/
/// 创作者备注/开场白）。导入闭环与原详情页一致：拉详情→建本地卡→建会话→跳聊天。
class CharacterDetailPage extends StatefulWidget {
  final String characterId;
  final OnlineCharacter? preview;

  const CharacterDetailPage({
    super.key,
    required this.characterId,
    this.preview,
  });

  @override
  State<CharacterDetailPage> createState() => _CharacterDetailPageState();
}

class _CharacterDetailPageState extends State<CharacterDetailPage> {
  final OnlineCharacterService _service = OnlineCharacterService();
  OnlineCharacter? _character;
  bool _loading = true;
  bool _importing = false;
  /// 角色库切换中（导入 + 入库是异步链路，防连点）
  bool _shelfBusy = false;
  String? _error;
  int _greetingIndex = 0;

  // ── 互动数据（mock，后续接后端 API）──
  bool _liked = false;
  int _likeCount = 0;
  int _shareCount = 0;
  double _rating = 0.0;
  int _ratingCount = 0;
  bool _followingCreator = false;

  @override
  void initState() {
    super.initState();
    if (widget.preview != null) {
      _character = widget.preview;
      _loading = false;
      _seedMockInteractions(widget.preview!);
    }
    _loadDetail();
  }

  /// 根据 characterId 生成稳定的 mock 互动数据
  /// （后端暂无该字段，先做 UI 占位，避免每次打开数字跳动）
  void _seedMockInteractions(OnlineCharacter c) {
    final hash = c.id.hashCode.abs();
    _likeCount = 120 + (hash % 5) * 87; // 120 ~ 468
    _shareCount = 18 + (hash % 3) * 14; // 18 ~ 46
    _rating = 4.0 + (hash % 10) / 10.0; // 4.0 ~ 4.9
    _ratingCount = 34 + (hash % 11) * 9; // 34 ~ 133
  }

  Future<void> _loadDetail() async {
    final backend = context.read<SettingsProvider>().backendBaseUrl;
    try {
      final full = await _service.fetchCharacter(backend, widget.characterId);
      if (!mounted) return;
      setState(() {
        _character = full;
        _loading = false;
        _error = null;
        _greetingIndex = 0;
        _seedMockInteractions(full);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        // 有 preview 数据时静默回退：保留 preview 展示，不打扰用户
        // 仅在无任何数据兜底时才进入错误视图
        if (_character == null) {
          _error = _friendlyError(e);
        }
      });
    }
  }

  /// 把底层异常翻译成用户能看懂的提示
  String _friendlyError(Object e) {
    final s = e.toString();
    if (s.contains('SocketException') ||
        s.contains('Failed host lookup') ||
        s.contains('Connection refused') ||
        s.contains('Connection timed out')) {
      return '无法连接到后端，请检查网络或后端地址设置';
    }
    if (s.contains('404')) return '角色卡不存在或已下架';
    if (s.contains('401') || s.contains('403')) {
      return '没有权限访问该角色卡';
    }
    // 5xx 服务端错误
    if (s.contains('500') ||
        s.contains('502') ||
        s.contains('503') ||
        s.contains('504')) {
      return '后端服务暂时不可用，请稍后重试';
    }
    return '加载失败，请稍后重试';
  }

  Future<void> _startChat() async {
    if (_importing || _character == null) return;

    final messenger = ScaffoldMessenger.of(context);
    final backend = context.read<SettingsProvider>().backendBaseUrl;
    final characters = context.read<CharacterProvider>();
    final chats = context.read<ChatProvider>();

    setState(() => _importing = true);
    try {
      final c = _character!;
      final local = characters.findBySourceId(c.id) ??
          await _importCharacter(characters, backend, c);
      if (!mounted) return;

      final allGreetings = <String>[
        if (c.firstMessage != null && c.firstMessage!.isNotEmpty) c.firstMessage!,
        ...c.alternateGreetings,
      ];
      final activeGreeting = allGreetings.isNotEmpty && _greetingIndex < allGreetings.length
          ? allGreetings[_greetingIndex]
          : null;

      final existingConv = chats.latestConversationOf(local.id);
      if (existingConv != null && _greetingIndex > 0 && activeGreeting != null) {
        // 用户显式选中了副开场白情境，且已有历史会话：提示是开启新情境还是继续历史
        final title = _extractScenarioTitle(activeGreeting, _greetingIndex + 1);
        final choice = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('选择对话情境'),
            content: Text('您当前选中了【$title】。\n\n是否为该情境开启全新对话，还是继续此前的历史会话？'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'continue'),
                child: const Text('继续历史对话'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, 'new'),
                child: const Text('开启新情境'),
              ),
            ],
          ),
        );
        if (!mounted) return;
        if (choice == null) return;
        if (choice == 'continue') {
          context.push('/chat/${existingConv.id}');
          return;
        }
        final newConv = await chats.createConversation(
          characterId: local.id,
          title: '${local.name} · $title',
          initialGreeting: activeGreeting,
        );
        if (!mounted) return;
        context.push('/chat/${newConv.id}');
        return;
      }

      final conv = existingConv ??
          await chats.createConversation(
            characterId: local.id,
            title: local.name,
            initialGreeting: activeGreeting,
          );
      if (!mounted) return;
      context.push('/chat/${conv.id}');
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('导入失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  String _extractScenarioTitle(String greeting, int index) {
    final match =
        RegExp(r'[［【](?:情境背景[ /·\-_]*)?([^］】\n]+)[］】]').firstMatch(greeting);
    if (match != null && match.group(1)!.trim().isNotEmpty) {
      return match.group(1)!.trim();
    }
    final firstLine = greeting.trim().split('\n').first.trim();
    if (firstLine.length > 14) {
      return '${firstLine.substring(0, 12)}...';
    }
    return firstLine.isNotEmpty ? firstLine : '情境 $index';
  }

  Future<Character> _importCharacter(
    CharacterProvider characters,
    String backend,
    OnlineCharacter c,
  ) async {
    // 列表精简条目不含世界书，且「角色全在世界书」的卡必须拉详情才能拿到
    // characterBook；已有完整卡且带世界书时直接复用，避免无谓网络往返。
    final full = (c.isFullCard && c.characterBook != null)
        ? c
        : await _service.fetchCharacter(backend, c.id);

    // 世界书：详情下发的 characterBook 先落库为独立 Lorebook，拿到 id 后绑定到角色，
    // 避免「角色全在世界书里」这类卡的 15 条设定在加入角色库时被静默丢弃。
    String? lorebookId;
    final book = full.characterBook;
    if (book != null && (book['entries'] as List? ?? []).isNotEmpty) {
      try {
        final lorebook = Lorebook.fromCharacterBook(
          Map<String, dynamic>.from(book),
          fallbackName: '${full.name} 的世界书',
        );
        await AppDatabase.instance.saveLorebook(lorebook);
        lorebookId = lorebook.id;
      } catch (_) {
        // 世界书解析失败不阻断角色导入
      }
    }

    // 立绘完全离线化：将在线立绘持久化下载到本地应用存储目录（README #308）
    // 离线/断网时角色库仍能正常展示高清立绘；同时保留原网络 URL 作为远端来源追溯。
    String? localAvatar = full.avatarUrl;
    if (full.avatarUrl != null && full.avatarUrl!.isNotEmpty) {
      try {
        final saved = await AvatarStorageService.instance.ensureLocalAvatar(
          full.avatarUrl,
          targetId: full.id,
        );
        if (saved != null) localAvatar = saved;
      } catch (_) {
        // 网络或 IO 异常降级使用原 URL
      }
    }

    final extensions = Map<String, dynamic>.from(full.importExtensions);
    if (full.avatarUrl != null) {
      extensions['remoteAvatarUrl'] = full.avatarUrl;
    }

    return characters.createCharacter(
      name: full.name,
      nickname: full.nickname,
      description: full.description,
      personality: full.personality,
      scenario: full.scenario,
      firstMessage: full.firstMessage,
      avatarPath: localAvatar,
      creatorNotes: full.creatorNotes,
      systemPrompt: full.systemPrompt,
      postHistoryInstructions: full.postHistoryInstructions,
      creator: full.creator,
      characterVersion: full.characterVersion,
      source: full.source,
      tags: full.tags,
      alternateGreetings: full.alternateGreetings,
      exampleMessages: full.exampleMessages,
      groupOnlyGreetings: full.groupOnlyGreetings,
      creatorNotesMultilingual: full.creatorNotesMultilingual,
      extensions: extensions,
      lorebookId: lorebookId,
    );
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  /// 「加入角色库 / 已加入」切换按钮（叠在立绘上的次级 CTA）
  ///
  /// 角色库是「角色」Tab 首段的内容来源：只有加入角色库的卡才出现在库里，
  /// 因此这里是角色库的唯一入口（用户设计要求）。
  ///
  /// 关键点：列表接口给的是**后端卡 ID**（如「希露妲」），而角色库存的是
  /// **本地角色 UUID**。在线卡未导入本地库时二者对不上 → 必须先把卡导入本地
  /// （复用 [_importCharacter] / `findBySourceId` 查重），再用本地 id 入库存档，
  /// 否则库里永远查不到这张卡（历史 bug 根因）。
  Widget _shelfToggle(BuildContext context, ColorScheme scheme) {
    final chars = context.watch<CharacterProvider>();
    // 用本地 id 判定「已加入」，没有本地副本时自然为 false
    final local = chars.findBySourceId(widget.characterId);
    final inShelf = local != null && chars.isInShelf(local.id);
    return Material(
      color: inShelf
          ? TavoColors.violet.withValues(alpha: 0.9)
          : Colors.black.withValues(alpha: 0.42),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _shelfBusy ? null : () => _toggleShelf(chars),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: Colors.white.withValues(alpha: inShelf ? 0.0 : 0.34),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_shelfBusy)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: Colors.white,
                  ),
                )
              else
                Icon(
                  inShelf
                      ? Icons.bookmark_added_rounded
                      : Icons.bookmark_add_outlined,
                  size: 20,
                  color: Colors.white,
                ),
              const SizedBox(width: 6),
              Text(
                inShelf ? '已加入' : '加入角色库',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 切换角色库：先确保本地存在该卡（必要时从后端导入），再入库/出库
  Future<void> _toggleShelf(CharacterProvider chars) async {
    final c = _character;
    if (c == null || _shelfBusy) return;

    final backend = context.read<SettingsProvider>().backendBaseUrl;

    // 已在库 → 直接移出（用本地 id）
    final existing = chars.findBySourceId(widget.characterId);
    if (existing != null && chars.isInShelf(existing.id)) {
      await chars.removeFromShelf(existing.id);
      if (!mounted) return;
      _toast('已移出角色库');
      return;
    }

    setState(() => _shelfBusy = true);
    try {
      final local =
          existing ?? await _importCharacter(chars, backend, c);
      await chars.addToShelf(local.id);
      if (!mounted) return;
      _toast('已加入角色库');
    } catch (e) {
      if (!mounted) return;
      _toast('加入失败：$e');
    } finally {
      if (mounted) setState(() => _shelfBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Hero 区高度：竖版立绘原图比例约 2:3 (0.667)，取屏宽 × 1.25
    // 让立绘作为视觉主角占满首屏主体；clamp [420, 580] 控制窄/宽屏边界。
    final heroHeight =
        (MediaQuery.of(context).size.width * 1.25).clamp(420.0, 580.0);

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: isDark ? TavoColors.cosmosBg : scheme.surface,
      body: CosmosBackground(
        child: _loading && _character == null
            ? const Center(
                child: CircularProgressIndicator(color: TavoColors.violet),
              )
            : _error != null
                ? _buildErrorView(scheme)
                : CustomScrollView(
                    slivers: [
                      _buildHeroSection(scheme, heroHeight: heroHeight),
                      _buildInteractionBar(scheme),
                      _buildCreatorCard(scheme),
                      _buildDetailsSection(scheme),
                      const SliverToBoxAdapter(child: SizedBox(height: 32)),
                    ],
                  ),
      ),
    );
  }

  // ════════════════════════════════════════════════════
  // 立绘区（固定不滚动，底部叠 CTA）
  // ════════════════════════════════════════════════════

  Widget _buildHeroSection(ColorScheme scheme, {required double heroHeight}) {
    final c = _character!;
    final hasImage = c.avatarUrl != null && c.avatarUrl!.isNotEmpty;

    return SliverToBoxAdapter(
      child: SizedBox(
        height: heroHeight,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // ── 立绘铺满 + contain 保留完整主体（cover 会切掉人脸）──
            if (hasImage)
              CachedAppImage(
                path: c.avatarUrl,
                fit: BoxFit.cover,
                // 详情页允许解原图（列表页才降采样）
                decodeWidth: 0,
                placeholderColor: TavoColors.cosmosElev,
                fallback: _buildFallbackHero(c.name),
              )
            else
              _buildFallbackHero(c.name),

            // ── 底部渐变遮罩：从透明到深，承载文字与 CTA ──
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.0, 0.45, 0.72, 1.0],
                    colors: [
                      Colors.transparent,
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.55),
                      Colors.black.withValues(alpha: 0.92),
                    ],
                  ),
                ),
              ),
            ),

            // ── 返回按钮（左上） ──
            Positioned(
              top: MediaQuery.of(context).padding.top + 8,
              left: 12,
              child: GestureDetector(
                onTap: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/home');
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
            ),

            // ── 快捷操作按钮（右上）：原作者编辑、复制卡片 JSON、复制角色 ID ──
            Positioned(
              top: MediaQuery.of(context).padding.top + 8,
              right: 12,
              child: Builder(
                builder: (context) {
                  final authUser = context.watch<AuthProvider?>()?.user;
                  final isAuthor = authUser != null &&
                      c.authorUserId != null &&
                      authUser.id.toLowerCase() == c.authorUserId!.toLowerCase();
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isAuthor) ...[
                        _buildHeroAction(
                          icon: Icons.edit_rounded,
                          tooltip: '编辑角色卡',
                          onTap: () => context.push('/character/${c.id}/edit'),
                        ),
                        const SizedBox(width: 8),
                      ],
                      _buildHeroAction(
                        icon: Icons.code_rounded,
                        tooltip: '复制卡片标准 JSON',
                        onTap: () {
                          final jsonStr =
                              const JsonEncoder.withIndent('  ').convert(c.toJson());
                          Clipboard.setData(ClipboardData(text: jsonStr));
                          _toast('已复制角色卡标准 JSON');
                        },
                      ),
                      const SizedBox(width: 8),
                      _buildHeroAction(
                        icon: Icons.copy_rounded,
                        tooltip: '复制角色 ID',
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: c.id));
                          _toast('已复制角色 ID');
                        },
                      ),
                    ],
                  );
                },
              ),
            ),

            // ── 立绘底部信息块 + CTA ──
            Positioned(
              left: 20,
              right: 20,
              bottom: MediaQuery.of(context).padding.bottom + 18,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 角色名（大号）
                  Text(
                    c.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      height: 1.15,
                      shadows: [
                        Shadow(
                          color: Color(0x66000000),
                          blurRadius: 12,
                        ),
                      ],
                    ),
                  ),
                  if (c.nickname != null && c.nickname!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      c.nickname!,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  // 徽章与标签栏（版本、热度、标签）
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (c.characterVersion != null &&
                          c.characterVersion!.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: TavoColors.violet.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: TavoColors.violet.withValues(alpha: 0.6),
                            ),
                          ),
                          child: Text(
                            'v${c.characterVersion}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      if (c.popularity > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.orange.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.orange.withValues(alpha: 0.6),
                            ),
                          ),
                          child: Text(
                            '🔥 ${c.popularity}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ...c.tags.take(4).map(
                            (t) => Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Text(
                                '#$t',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // 「加入书架」+「开始对话」CTA（用户要求：立绘上加按钮）
                  Row(
                    children: [
                      // 加入书架（次级按钮，切换态）
                      _shelfToggle(context, scheme),
                      const SizedBox(width: 10),
                      // 开始对话（主按钮）
                      Expanded(
                        child: TavoBrand.gradientButton(
                          onPressed: _importing ? null : _startChat,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          child: _importing
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.4,
                                    color: Colors.white,
                                  ),
                                )
                              : Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: const [
                                    Icon(Icons.chat_bubble_rounded,
                                        size: 20, color: Colors.white),
                                    SizedBox(width: 8),
                                    Text(
                                      '开始对话',
                                      style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroAction({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Tooltip(
        message: tooltip,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.45),
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            color: Colors.white,
            size: 20,
          ),
        ),
      ),
    );
  }

  Widget _buildFallbackHero(String name) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0x4D7E4DF1),
            Color(0x29E3756E),
            Color(0xFF161519),
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        name.isNotEmpty ? name.characters.first : '?',
        style: TextStyle(
          fontSize: 96,
          fontWeight: FontWeight.w800,
          color: Colors.white.withValues(alpha: 0.12),
        ),
      ),
    );
  }

  Future<void> _forwardCharacter() async {
    final c = _character;
    if (c == null) return;

    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.dynamic_feed, color: TavoColors.violet),
                title: const Text('转发推荐到社区动态'),
                subtitle: const Text('生成角色卡推荐贴，与同好分享互动'),
                onTap: () => Navigator.pop(ctx, 'post'),
              ),
              ListTile(
                leading: const Icon(Icons.link, color: Color(0xFF6366F1)),
                title: const Text('复制角色卡分享口令'),
                subtitle: const Text('复制角色名与介绍至剪贴板'),
                onTap: () => Navigator.pop(ctx, 'copy'),
              ),
            ],
          ),
        ),
      ),
    );

    if (action == 'post' && mounted) {
      final title = '推荐角色：${c.name}';
      final intro = (c.personality?.isNotEmpty == true)
          ? c.personality!
          : (c.scenario ?? '');
      final content = '给大家推荐一个非常有意思的角色【${c.name}】！\n\n'
          '${intro.isNotEmpty ? intro : "快来看看TA的故事吧~"}\n\n'
          '#角色推荐 #${c.name}';
      context.push('/compose', extra: {
        'title': title,
        'content': content,
        'community': '讨论',
        'characterId': c.id,
      });
      setState(() => _shareCount++);
    } else if (action == 'copy' && mounted) {
      final intro = (c.personality?.isNotEmpty == true)
          ? c.personality!
          : (c.scenario ?? '');
      final shareText =
          '【Virtual 虚拟角色】推荐角色「${c.name}」：$intro';
      await Clipboard.setData(ClipboardData(text: shareText));
      if (mounted) {
        _toast('已复制角色推荐信息到剪贴板');
        setState(() => _shareCount++);
      }
    }
  }

  // ════════════════════════════════════════════════════
  // 互动条：点赞 / 转发 / 评分
  // ════════════════════════════════════════════════════

  Widget _buildInteractionBar(ColorScheme scheme) {
    return SliverToBoxAdapter(
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          children: [
            // 评分（左）
            Expanded(
              child: _RatingPill(
                rating: _rating,
                count: _ratingCount,
                scheme: scheme,
              ),
            ),
            // 分隔线
            Container(
              width: 1,
              height: 30,
              color: scheme.outlineVariant,
            ),
            // 点赞
            _InteractionButton(
              icon: _liked
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              color: _liked ? const Color(0xFFE3756E) : scheme.onSurfaceVariant,
              count: _likeCount + (_liked ? 1 : 0),
              active: _liked,
              onTap: () {
                setState(() => _liked = !_liked);
              },
              scheme: scheme,
            ),
            // 转发
            _InteractionButton(
              icon: Icons.repeat_rounded,
              color: scheme.onSurfaceVariant,
              count: _shareCount,
              onTap: _forwardCharacter,
              scheme: scheme,
            ),
          ],
        ),
      ),
    );
  }

  // ════════════════════════════════════════════════════
  // 创作人区
  // ════════════════════════════════════════════════════

  Widget _buildCreatorCard(ColorScheme scheme) {
    final c = _character;
    final creatorName =
        (c?.authorNickname != null && c!.authorNickname!.isNotEmpty)
            ? c.authorNickname!
            : ((c?.creator != null && c!.creator!.isNotEmpty)
                ? c.creator!
                : '匿名创作者');
    final creatorId = (c?.authorUserId != null && c!.authorUserId!.isNotEmpty)
        ? c.authorUserId!
        : (c?.id ?? '');
    final avatarUrl = c?.authorAvatar;

    return SliverToBoxAdapter(
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          children: [
            // 头像（网络头像或首字母占位）
            if (avatarUrl != null && avatarUrl.isNotEmpty)
              ClipOval(
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: CachedAppImage(
                    path: avatarUrl,
                    fit: BoxFit.cover,
                    fallback: _buildCreatorAvatarFallback(creatorName),
                  ),
                ),
              )
            else
              _buildCreatorAvatarFallback(creatorName),
            const SizedBox(width: 12),
            // 名字 + ID
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    creatorName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  if (creatorId.isNotEmpty)
                    Text(
                      'UID: $creatorId',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // 原作者直接进入可视化编辑
            Builder(
              builder: (context) {
                final authUser = context.watch<AuthProvider?>()?.user;
                final authorId = c?.authorUserId;
                final isAuthor = authUser != null &&
                    authorId != null &&
                    authUser.id.toLowerCase() == authorId.toLowerCase();
                if (isAuthor && c != null) {
                  return TextButton.icon(
                    onPressed: () => context.push('/character/${c.id}/edit'),
                    icon: const Icon(Icons.edit_rounded, size: 14),
                    label: const Text('编辑'),
                    style: TextButton.styleFrom(
                      foregroundColor: TavoColors.violet,
                      backgroundColor: TavoColors.violet.withValues(alpha: 0.15),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                        side: BorderSide(
                            color: TavoColors.violet.withValues(alpha: 0.4)),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                }
                // 关注按钮
                return TextButton(
                  onPressed: () {
                    setState(() => _followingCreator = !_followingCreator);
                    _toast(_followingCreator ? '已关注' : '已取消关注');
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: _followingCreator
                        ? scheme.outlineVariant
                        : TavoColors.violet,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text(_followingCreator ? '已关注' : '+ 关注'),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCreatorAvatarFallback(String name) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: TavoColors.signGradient,
      ),
      alignment: Alignment.center,
      child: Text(
        name.isNotEmpty ? name.characters.first : '?',
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 18,
        ),
      ),
    );
  }

  // ════════════════════════════════════════════════════
  // 详情卡片（问候语 / 描述 / 人设 / 场景 / 对话示例 / 提示词 / 世界书 / 备注）
  // ════════════════════════════════════════════════════

  Widget _buildDetailsSection(ColorScheme scheme) {
    final c = _character!;
    final cards = <Widget>[];

    // 1. 开场问候语（支持多开场白 Tab 切换）
    final allGreetings = <String>[
      if (c.firstMessage != null && c.firstMessage!.isNotEmpty) c.firstMessage!,
      ...c.alternateGreetings,
    ];
    if (allGreetings.isNotEmpty) {
      cards.add(_buildGreetingsCard(scheme, allGreetings));
    }

    // 2. 角色描述
    if (c.description.isNotEmpty) {
      cards.add(_buildDetailCard(
        scheme,
        _DetailSection(
          title: '角色描述',
          content: c.description,
          icon: Icons.description_outlined,
        ),
      ));
    }

    // 3. 人设
    final personality = c.personality;
    if (personality != null && personality.isNotEmpty) {
      cards.add(_buildDetailCard(
        scheme,
        _DetailSection(
          title: '人设',
          content: personality,
          icon: Icons.psychology_outlined,
        ),
      ));
    }

    // 4. 场景
    final scenario = c.scenario;
    if (scenario != null && scenario.isNotEmpty) {
      cards.add(_buildDetailCard(
        scheme,
        _DetailSection(
          title: '场景',
          content: scenario,
          icon: Icons.movie_outlined,
        ),
      ));
    }

    // 5. 对话示例
    if (c.exampleMessages.isNotEmpty) {
      cards.add(_buildExampleMessagesCard(scheme, c.exampleMessages, c.name));
    }

    // 6. 系统提示词与后置规则
    final hasSys = c.systemPrompt != null && c.systemPrompt!.isNotEmpty;
    final hasPost = c.postHistoryInstructions != null &&
        c.postHistoryInstructions!.isNotEmpty;
    if (hasSys || hasPost) {
      cards.add(_buildSystemPromptsCard(scheme, c));
    }

    // 7. 绑定世界书
    if (c.characterBook != null) {
      cards.add(_buildCharacterBookCard(scheme, c.characterBook!));
    }

    // 8. 思考模式与认知推理规则 (<think> Protocol)
    final thoughtPattern = c.thoughtPattern;
    if (thoughtPattern != null && thoughtPattern.isNotEmpty) {
      cards.add(_buildDetailCard(
        scheme,
        _DetailSection(
          title: '思考模式 (<think> 规则)',
          content: thoughtPattern,
          icon: Icons.psychology_alt_outlined,
        ),
      ));
    }

    // 9. 创作者备注（含多语言备注支持）
    final creatorNotes = c.creatorNotes;
    final multiNotes = c.creatorNotesMultilingual;
    if ((creatorNotes != null && creatorNotes.isNotEmpty) || multiNotes.isNotEmpty) {
      final buffer = StringBuffer();
      if (creatorNotes != null && creatorNotes.isNotEmpty) {
        buffer.writeln(creatorNotes);
      }
      if (multiNotes.isNotEmpty) {
        if (buffer.isNotEmpty) buffer.writeln('\n-- 多语言版本 --');
        multiNotes.forEach((lang, note) {
          buffer.writeln('[$lang] $note');
        });
      }
      cards.add(_buildDetailCard(
        scheme,
        _DetailSection(
          title: '创作者备注',
          content: buffer.toString().trim(),
          icon: Icons.edit_note,
        ),
      ));
    }

    // 10. 来源归属 (Source Attribution)
    final source = c.source;
    if (source != null && source.isNotEmpty && source != 'Virtual backend') {
      cards.add(_buildDetailCard(
        scheme,
        _DetailSection(
          title: '来源归属 (Source)',
          content: source,
          icon: Icons.link_rounded,
        ),
      ));
    }

    return SliverList.separated(
      itemCount: cards.length,
      itemBuilder: (context, i) => cards[i],
      separatorBuilder: (context, i) => const SizedBox(height: 14),
    );
  }

  Widget _buildGreetingsCard(ColorScheme scheme, List<String> greetings) {
    final activeIndex = _greetingIndex.clamp(0, greetings.length - 1);
    final activeText = greetings[activeIndex];

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  gradient: TavoColors.signGradient,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.chat_bubble_outline,
                    size: 16, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '开场问候语 (${greetings.length})',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.copy_rounded, size: 18),
                tooltip: '复制当前开场白',
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: activeText));
                  _toast('已复制当前开场白');
                },
              ),
            ],
          ),
          if (greetings.length > 1) ...[
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(greetings.length, (idx) {
                  final isSelected = idx == activeIndex;
                  final label = idx == 0 ? '主开场白' : '开场白 ${idx + 1}';
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: isSelected,
                      onSelected: (_) =>
                          setState(() => _greetingIndex = idx),
                      selectedColor:
                          TavoColors.violet.withValues(alpha: 0.25),
                      labelStyle: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            isSelected ? FontWeight.w600 : FontWeight.normal,
                        color: isSelected
                            ? TavoColors.violet
                            : scheme.onSurfaceVariant,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: isSelected
                              ? TavoColors.violet
                              : scheme.outlineVariant.withValues(alpha: 0.5),
                        ),
                      ),
                      showCheckmark: false,
                    ),
                  );
                }),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.4)),
            ),
            child: SelectableText(
              activeText,
              style: TextStyle(
                fontSize: 14,
                height: 1.85,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExampleMessagesCard(
    ColorScheme scheme,
    List<CharacterExampleMessage> examples,
    String charName,
  ) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  gradient: TavoColors.signGradient,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.forum_outlined,
                    size: 16, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Text(
                '对话示例 (${examples.length} 组)',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...examples.asMap().entries.map((entry) {
            final idx = entry.key;
            final item = entry.value;
            return Padding(
              padding: EdgeInsets.only(
                  bottom: idx == examples.length - 1 ? 0 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (item.note != null && item.note!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        '场景备注: ${item.note}',
                        style: TextStyle(
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                          color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                  if (item.userMessage.isNotEmpty)
                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 290),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: TavoColors.violet.withValues(alpha: 0.18),
                          border: Border.all(
                              color: TavoColors.violet.withValues(alpha: 0.35)),
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(14),
                            topRight: Radius.circular(4),
                            bottomLeft: Radius.circular(14),
                            bottomRight: Radius.circular(14),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text(
                              '{{user}}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: TavoColors.violet,
                              ),
                            ),
                            const SizedBox(height: 4),
                            SelectableText(
                              item.userMessage,
                              style: TextStyle(
                                fontSize: 13.5,
                                height: 1.6,
                                color: scheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (item.assistantMessage.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 300),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest
                              .withValues(alpha: 0.6),
                          border: Border.all(color: scheme.outlineVariant),
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(4),
                            topRight: Radius.circular(14),
                            bottomLeft: Radius.circular(14),
                            bottomRight: Radius.circular(14),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '{{char}} ($charName)',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: scheme.primary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            SelectableText(
                              item.assistantMessage,
                              style: TextStyle(
                                fontSize: 13.5,
                                height: 1.6,
                                color: scheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (idx < examples.length - 1)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Divider(
                          color: scheme.outlineVariant.withValues(alpha: 0.4)),
                    ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSystemPromptsCard(ColorScheme scheme, OnlineCharacter c) {
    final hasSys = c.systemPrompt != null && c.systemPrompt!.isNotEmpty;
    final hasPost = c.postHistoryInstructions != null &&
        c.postHistoryInstructions!.isNotEmpty;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  gradient: TavoColors.signGradient,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.tune_outlined,
                    size: 16, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Text(
                '系统指令与后置规则',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
          if (hasSys) ...[
            const SizedBox(height: 14),
            Text(
              '系统提示词 (System Prompt)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surface.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.4)),
              ),
              child: SelectableText(
                c.systemPrompt!,
                style: const TextStyle(
                  fontSize: 13,
                  fontFamily: 'monospace',
                  height: 1.7,
                ),
              ),
            ),
          ],
          if (hasPost) ...[
            const SizedBox(height: 14),
            Text(
              '后置历史指令 (Post-History Instructions)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surface.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.4)),
              ),
              child: SelectableText(
                c.postHistoryInstructions!,
                style: const TextStyle(
                  fontSize: 13,
                  fontFamily: 'monospace',
                  height: 1.7,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCharacterBookCard(ColorScheme scheme, Map<String, dynamic> book) {
    final name = book['name']?.toString() ?? '世界书';
    final description = book['description']?.toString() ?? '';
    final entries = book['entries'] as List? ?? [];

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  gradient: TavoColors.signGradient,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.menu_book_rounded,
                    size: 16, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '绑定世界书',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: TavoColors.violet.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color: TavoColors.violet.withValues(alpha: 0.3)),
                ),
                child: Text(
                  '${entries.length} 词条',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: TavoColors.violet,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            name,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              description,
              style: TextStyle(
                fontSize: 13,
                height: 1.6,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            '💡 该角色卡内置设定世界书，导入至本地角色库时将自动同步生成对应世界书。',
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailCard(ColorScheme scheme, _DetailSection section) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.32),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题行：图标 + 标题 + 渐变下划线
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  gradient: TavoColors.signGradient,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(section.icon, size: 16, color: Colors.white),
              ),
              const SizedBox(width: 10),
              Text(
                section.title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // 内容文本
          SelectableText(
            section.content,
            style: TextStyle(
              fontSize: 14,
              height: 1.85,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  // ════════════════════════════════════════════════════
  // 错误视图
  // ════════════════════════════════════════════════════

  Widget _buildErrorView(ColorScheme scheme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TavoBrand.emptyIllustration(Icons.cloud_off_outlined, size: 64),
            const SizedBox(height: 18),
            Text(
              _error ?? '',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13.5),
            ),
            const SizedBox(height: 20),
            TavoBrand.gradientButton(
              onPressed: () {
                setState(() {
                  _loading = true;
                  _error = null;
                });
                _loadDetail();
              },
              padding:
                  const EdgeInsets.symmetric(horizontal: 26, vertical: 12),
              child: const Text('重新加载', style: TextStyle(fontSize: 14)),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════
// 私有子组件
// ════════════════════════════════════════════════════

class _DetailSection {
  final String title;
  final String content;
  final IconData icon;
  const _DetailSection({
    required this.title,
    required this.content,
    required this.icon,
  });
}

/// 互动按钮（点赞/转发/评分）：图标 + 计数
class _InteractionButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final int count;
  final bool active;
  final VoidCallback onTap;
  final ColorScheme scheme;

  const _InteractionButton({
    required this.icon,
    required this.color,
    required this.count,
    required this.onTap,
    required this.scheme,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(height: 2),
            Text(
              _formatCount(count),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatCount(int n) {
    if (n >= 10000) return '${(n / 10000).toStringAsFixed(1)}w';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
    return n.toString();
  }
}

/// 评分胶囊：星 + 分数 + 评分数
class _RatingPill extends StatelessWidget {
  final double rating;
  final int count;
  final ColorScheme scheme;

  const _RatingPill({
    required this.rating,
    required this.count,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.star_rounded,
                  size: 20, color: const Color(0xFFFFB300)),
              const SizedBox(width: 4),
              Text(
                rating.toStringAsFixed(1),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '$count 人评分',
            style: TextStyle(
              fontSize: 11,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}




