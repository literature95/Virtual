import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/banner_item.dart';
import '../../models/character.dart';
import '../../providers/character_provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/banner_service.dart';
import '../../services/online_character_service.dart';
import 'components/desktop_character_preview_drawer.dart';
import 'desktop_theme.dart';

/// 桌面端广场与角色市场视图 (DesktopHomeView)
///
/// 采用高密度自适应 3~5 列卡片瀑布流，带悬停微动效、即时搜索与多维分类标签，
/// 并支持右侧平滑滑出角色即时预览抽屉，彻底消灭移动端单列卡片与切页跳跃感。
class DesktopHomeView extends StatefulWidget {
  final List<OnlineCharacter>? initialCharacters;
  final List<BannerItem>? initialBanners;

  const DesktopHomeView({
    super.key,
    this.initialCharacters,
    this.initialBanners,
  });

  @override
  State<DesktopHomeView> createState() => _DesktopHomeViewState();
}

class _DesktopHomeViewState extends State<DesktopHomeView> {
  final OnlineCharacterService _service = OnlineCharacterService();
  final BannerService _bannerService = BannerService();
  final TextEditingController _searchCtrl = TextEditingController();

  List<OnlineCharacter>? _characters;
  List<BannerItem> _banners = const [];
  bool _loading = true;
  String? _error;

  String _searchQuery = '';
  String _selectedCategory = '全部';
  String _selectedSort = '热门优先';

  /// 当前右侧预览抽屉展示的角色
  OnlineCharacter? _previewingCharacter;

  static const List<String> _categories = [
    '全部',
    '二次元',
    '奇幻',
    '科幻',
    '现代',
    '游戏',
    '助手',
    '原创',
  ];

  static const List<String> _sortOptions = [
    '热门优先',
    '最新发布',
    '名字 A-Z',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialCharacters != null) {
      _characters = widget.initialCharacters;
      _banners = widget.initialBanners ?? const [];
      _loading = false;
    } else {
      _loadData();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final backend = context.read<SettingsProvider>().backendBaseUrl;
    try {
      final banners = await _bannerService.fetchBanners(backend);
      final characters = await _service.fetchCharacters(backend);
      if (!mounted) return;
      setState(() {
        _banners = banners;
        _characters = characters;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  List<OnlineCharacter> _getFilteredCharacters() {
    if (_characters == null) return [];
    var list = _characters!.where((c) {
      // 搜索词过滤
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchName = c.name.toLowerCase().contains(q);
        final matchIntro = c.description.toLowerCase().contains(q);
        final matchTags = c.tags.any((t) => t.toLowerCase().contains(q));
        if (!matchName && !matchIntro && !matchTags) return false;
      }
      // 分类过滤
      if (_selectedCategory != '全部') {
        if (!c.tags.contains(_selectedCategory)) return false;
      }
      return true;
    }).toList();

    // 排序
    if (_selectedSort == '名字 A-Z') {
      list.sort((a, b) => a.name.compareTo(b.name));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      color: DesktopTheme.canvasBg(context),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── 左侧主舞台：顶部控制条 + 多列卡片网格 ──
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 顶部高级筛选控制栏
                _buildTopFilterBar(context, isDark),

                // 主内容区：加载/错误/卡片网格
                Expanded(
                  child: _loading
                      ? const Center(
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : _error != null
                          ? _buildErrorState(isDark)
                          : _buildCharacterGrid(isDark),
                ),
              ],
            ),
          ),

          // ── 右侧：角色即时侧滑预览抽屉 ──
          if (_previewingCharacter != null)
            DesktopCharacterPreviewDrawer(
              name: _previewingCharacter!.name,
              summary: _previewingCharacter!.description,
              avatarUrl: _previewingCharacter!.avatarUrl,
              greeting: _previewingCharacter!.firstMessage ?? _previewingCharacter!.greeting,
              tags: _previewingCharacter!.tags,
              creator: _previewingCharacter!.creator ?? _previewingCharacter!.authorNickname ?? '官方',
              onClose: () => setState(() => _previewingCharacter = null),
              onStartChat: () => _handleStartChat(_previewingCharacter!),
              onAddToLibrary: () => _handleAddToLibrary(_previewingCharacter!),
            ),
        ],
      ),
    );
  }

  Widget _buildTopFilterBar(BuildContext context, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: DesktopTokens.space20,
        vertical: DesktopTokens.space12,
      ),
      decoration: BoxDecoration(
        color: DesktopTheme.activityBarBg(context),
        border: Border(
          bottom: BorderSide(
            color: DesktopTheme.borderColor(context),
            width: 1,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // 快速搜索输入框
              Expanded(
                flex: 3,
                child: Container(
                  height: 38,
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF1E222B)
                        : const Color(0xFFF1F5F9),
                    borderRadius:
                        BorderRadius.circular(DesktopTokens.radiusPill),
                    border: Border.all(
                      color: DesktopTheme.borderColor(context),
                    ),
                  ),
                  child: TextField(
                    controller: _searchCtrl,
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    decoration: InputDecoration(
                      hintText: '按角色名、设定或关键词检索...',
                      hintStyle: TextStyle(
                        fontSize: 12.5,
                        color: isDark ? Colors.white38 : Colors.black38,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: 18,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 16),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding:
                          const EdgeInsets.symmetric(vertical: 9),
                    ),
                    onChanged: (val) => setState(() => _searchQuery = val.trim()),
                  ),
                ),
              ),
              const SizedBox(width: DesktopTokens.space16),

              // 排序下拉选单
              Container(
                height: 38,
                padding: const EdgeInsets.symmetric(
                  horizontal: DesktopTokens.space12,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E222B)
                      : const Color(0xFFF1F5F9),
                  borderRadius:
                      BorderRadius.circular(DesktopTokens.radiusM),
                  border: Border.all(
                    color: DesktopTheme.borderColor(context),
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedSort,
                    icon: Icon(
                      Icons.sort_rounded,
                      size: 16,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    dropdownColor: isDark
                        ? const Color(0xFF1E222B)
                        : Colors.white,
                    items: _sortOptions.map((s) {
                      return DropdownMenuItem(value: s, child: Text(s));
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedSort = val);
                    },
                  ),
                ),
              ),
              const SizedBox(width: DesktopTokens.space12),

              // 刷新按钮
              IconButton(
                icon: const Icon(Icons.refresh_rounded, size: 18),
                tooltip: '刷新广场',
                splashRadius: 18,
                onPressed: _loadData,
              ),
            ],
          ),
          const SizedBox(height: DesktopTokens.space10),

          // 多维分类胶囊选择条
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _categories.map((cat) {
                final isSelected = _selectedCategory == cat;
                return Padding(
                  padding: const EdgeInsets.only(right: DesktopTokens.space8),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius:
                        BorderRadius.circular(DesktopTokens.radiusPill),
                    child: InkWell(
                      borderRadius:
                          BorderRadius.circular(DesktopTokens.radiusPill),
                      onTap: () => setState(() => _selectedCategory = cat),
                      child: AnimatedContainer(
                        duration: DesktopTokens.durationFast,
                        padding: const EdgeInsets.symmetric(
                          horizontal: DesktopTokens.space12,
                          vertical: DesktopTokens.space4,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? DesktopTokens.accentElectricPurple
                              : (isDark
                                  ? const Color(0xFF1E222B)
                                  : const Color(0xFFF1F5F9)),
                          borderRadius:
                              BorderRadius.circular(DesktopTokens.radiusPill),
                          border: Border.all(
                            color: isSelected
                                ? Colors.transparent
                                : DesktopTheme.borderColor(context),
                          ),
                        ),
                        child: Text(
                          cat,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: isSelected
                                ? Colors.white
                                : (isDark ? Colors.white70 : Colors.black87),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCharacterGrid(bool isDark) {
    final filtered = _getFilteredCharacters();
    if (filtered.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 48,
              color: isDark ? Colors.white24 : Colors.black26,
            ),
            const SizedBox(height: DesktopTokens.space12),
            Text(
              '没有找到匹配的角色卡',
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.white54 : Colors.black54,
              ),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // 根据可用宽度动态计算 3~5 列
        final width = constraints.maxWidth;
        final int crossAxisCount = width > 1400
            ? 5
            : width > 1100
                ? 4
                : 3;

        return CustomScrollView(
          slivers: [
            if (_banners.isNotEmpty)
              SliverToBoxAdapter(
                child: Container(
                  height: 140,
                  margin: const EdgeInsets.fromLTRB(
                    DesktopTokens.space20,
                    DesktopTokens.space20,
                    DesktopTokens.space20,
                    0,
                  ),
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _banners.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(width: DesktopTokens.space12),
                    itemBuilder: (context, idx) {
                      final b = _banners[idx];
                      return ClipRRect(
                        borderRadius:
                            BorderRadius.circular(DesktopTokens.radiusCard),
                        child: Container(
                          width: 380,
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF1E222B)
                                : const Color(0xFFE2E8F0),
                          ),
                          child: (b.imageUrl != null && b.imageUrl!.isNotEmpty)
                              ? Image.network(
                                  b.imageUrl!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      const Center(child: Icon(Icons.image)),
                                )
                              : const Center(
                                  child: Icon(Icons.campaign_rounded, size: 36),
                                ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.all(DesktopTokens.space20),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: DesktopTokens.space16,
                  mainAxisSpacing: DesktopTokens.space16,
                  childAspectRatio: 0.72,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final character = filtered[index];
                    final isPreviewing =
                        _previewingCharacter?.id == character.id;
                    return _DesktopCharacterCard(
                      character: character,
                      isSelected: isPreviewing,
                      onTap: () {
                        setState(() => _previewingCharacter = character);
                      },
                      onQuickChat: () => _handleStartChat(character),
                    );
                  },
                  childCount: filtered.length,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildErrorState(bool isDark) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.wifi_off_rounded,
            size: 48,
            color: DesktopTokens.statusDanger,
          ),
          const SizedBox(height: DesktopTokens.space12),
          Text(
            '拉取广场角色失败: $_error',
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: DesktopTokens.space16),
          ElevatedButton.icon(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('重新加载'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleStartChat(OnlineCharacter c) async {
    final charProv = context.read<CharacterProvider>();
    final chatProv = context.read<ChatProvider>();

    // 检查本地库是否已有该角色，若无则快速入库
    Character? target;
    try {
      target = charProv.characters.firstWhere((item) => item.name == c.name);
    } catch (_) {
      target = await charProv.createCharacter(
        name: c.name,
        description: c.description,
        firstMessage: c.firstMessage ?? c.greeting,
        avatarPath: c.avatarUrl,
      );
    }

    if (!mounted) return;
    final conv = await chatProv.createConversation(characterId: target.id);
    if (!mounted) return;
    context.go('/chat/${conv.id}');
  }

  Future<void> _handleAddToLibrary(OnlineCharacter c) async {
    final charProv = context.read<CharacterProvider>();
    await charProv.createCharacter(
      name: c.name,
      description: c.description,
      firstMessage: c.firstMessage ?? c.greeting,
      avatarPath: c.avatarUrl,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已将「${c.name}」加入角色库')),
    );
  }
}

class _DesktopCharacterCard extends StatefulWidget {
  final OnlineCharacter character;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onQuickChat;

  const _DesktopCharacterCard({
    required this.character,
    required this.isSelected,
    required this.onTap,
    required this.onQuickChat,
  });

  @override
  State<_DesktopCharacterCard> createState() => _DesktopCharacterCardState();
}

class _DesktopCharacterCardState extends State<_DesktopCharacterCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return MouseRegion(
      cursor: DesktopTokens.clickCursor,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: DesktopTokens.durationFast,
          transform: Matrix4.translationValues(0, _isHovered ? -4 : 0, 0),
          decoration: BoxDecoration(
            color: isDark
                ? (_isHovered
                    ? const Color(0xFF222736)
                    : const Color(0xFF1A1D27))
                : (_isHovered
                    ? const Color(0xFFF1F5F9)
                    : Colors.white),
            borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
            border: Border.all(
              color: widget.isSelected
                  ? DesktopTokens.accentElectricPurple
                  : (_isHovered
                      ? DesktopTokens.accentCyan.withValues(alpha: 0.6)
                      : DesktopTheme.borderColor(context)),
              width: widget.isSelected ? 2 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: _isHovered ? (isDark ? 0.45 : 0.12) : 0.05,
                ),
                blurRadius: _isHovered ? 16 : 6,
                offset: Offset(0, _isHovered ? 6 : 2),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 卡片立绘与封面
              Expanded(
                flex: 5,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    (widget.character.avatarUrl != null &&
                            widget.character.avatarUrl!.isNotEmpty)
                        ? Image.network(
                            widget.character.avatarUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                _buildCardPlaceholder(),
                          )
                        : _buildCardPlaceholder(),
                    // 底部黑色半透明微渐变
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 48,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.75),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                    // 悬停时出现的快捷对话悬浮胶囊
                    if (_isHovered)
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(
                                DesktopTokens.radiusPill),
                            onTap: widget.onQuickChat,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: DesktopTokens.accentElectricPurple,
                                borderRadius: BorderRadius.circular(
                                    DesktopTokens.radiusPill),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.3),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.chat_bubble_rounded,
                                      size: 13, color: Colors.white),
                                  SizedBox(width: 4),
                                  Text(
                                    '对话',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // 卡片文字信息
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.all(DesktopTokens.space10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.character.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.character.description.isNotEmpty
                                ? widget.character.description
                                : '暂无人设介绍',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              height: 1.35,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                      // 标签展示
                      if (widget.character.tags.isNotEmpty)
                        Text(
                          '#${widget.character.tags.take(2).join(' #')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                            color: isDark
                                ? DesktopTokens.accentCyan
                                : DesktopTokens.accentElectricPurple,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCardPlaceholder() {
    return Container(
      color: const Color(0xFF232836),
      child: Center(
        child: Icon(
          Icons.face_3_rounded,
          size: 40,
          color: Colors.white.withValues(alpha: 0.25),
        ),
      ),
    );
  }
}
