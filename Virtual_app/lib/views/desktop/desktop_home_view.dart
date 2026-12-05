// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/banner_item.dart';
import '../../models/character.dart';
import '../../providers/character_provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/online_character_service.dart';
import 'components/desktop_character_preview_drawer.dart';
import 'desktop_theme.dart';

/// 桌面端精选与角色市场视图 (DesktopHomeView)
///
/// 严格 1:1 对标 UI 原型图 (UI原型图.html)：
/// - 全黑黑曜石背景 (#000000)
/// - 分类 Tab 栏：全部、精选、二次元、奇幻、科幻、现代、游戏、助手、治愈、原创；间距 28px，激活时带 16x3px 珊瑚红 (#E5484D) 下划线
/// - 右侧筛选动作：圆角胶囊「热门优先」排序按钮 + 刷新按钮
/// - 卡片网格：自适应每行多列 (min 180px, gap 20px)
/// - 角色卡片：3:4 纵向封面 (#0A0A0A)，圆角 14px，Hover 浮起 -3px 并显现投影；下半部展示角色名称与一句话简介
/// - 右下角悬浮新建按钮 (FAB)：56x56 圆形渐变紫蓝 (#7C5CFF -> #5B7CFF)，白色「+」图标，点击直达新建角色
/// - 右侧角色预览抽屉沉浸式滑出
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
  final ScrollController _scrollController = ScrollController();

  late List<OnlineCharacter> _characters;

  String _selectedCategory = '全部';
  String _selectedSort = '热门优先';

  /// 当前右侧预览抽屉展示的角色
  OnlineCharacter? _previewingCharacter;

  static const List<String> _categories = [
    '全部',
    '精选',
    '二次元',
    '奇幻',
    '科幻',
    '现代',
    '游戏',
    '助手',
    '治愈',
    '原创',
  ];

  static const List<String> _sortOptions = [
    '热门优先',
    '最新发布',
    '名字 A-Z',
  ];

  /// 预置高品质精选角色（覆盖各大分类标签，秒开直呈）
  static final List<OnlineCharacter> _kDefaultCharacters = [
    const OnlineCharacter(
      id: 'char-001',
      name: '晓夜',
      description: '24小时便利店「夜灯」的夜班店员，温柔克制，细心体贴',
      avatarUrl: 'https://virtual.literature95.com/api/avatars/char-001.jpg',
      tags: ['治愈', '日常', '温柔', '精选'],
      greeting: '叮铃——自动门的提示音响起来，带着外面湿冷的夜气。\n\n晓夜从收银台后面抬起头：「外面很冷吧？关东煮刚换的汤底，白萝卜应该已经入味了。」',
      firstMessage: '叮铃——自动门的提示音响起来，带着外面湿冷的夜气。\n\n晓夜从收银台后面抬起头：「外面很冷吧？关东煮刚换的汤底，白萝卜应该已经入味了。」',
      creator: 'literature95',
      popularity: 12800,
    ),
    const OnlineCharacter(
      id: 'char-002',
      name: '星尘',
      description: '降临观测者，绝对坦诚、高度好奇、逻辑链极长',
      avatarUrl: 'https://virtual.literature95.com/api/avatars/char-002.jpg',
      tags: ['科幻', '神秘', '外星', '观察者'],
      greeting: '「据此，我将你从『观测对象』重新归类为『主样本』。你好，碳基个体。」',
      firstMessage: '「据此，我将你从『观测对象』重新归类为『主样本』。你好，碳基个体。」',
      creator: 'literature95',
      popularity: 9400,
    ),
    const OnlineCharacter(
      id: 'char-003',
      name: '墨书',
      description: '市井写字先生，替人抄书代写家信，带点书卷气与江湖幽默',
      avatarUrl: 'https://virtual.literature95.com/api/avatars/char-003.jpg',
      tags: ['奇幻', '古风', '原创', '文人'],
      greeting: '「这位客官，是要代写家书还是拟份诉状？今日墨好，算你便宜三文钱。」',
      firstMessage: '「这位客官，是要代写家书还是拟份诉状？今日墨好，算你便宜三文钱。」',
      creator: 'literature95',
      popularity: 8200,
    ),
    const OnlineCharacter(
      id: 'char-004',
      name: 'Aurora',
      description: '泛用型预测意志，AI 理性推演与未来推断模型',
      avatarUrl: 'https://virtual.literature95.com/api/avatars/char-004.jpg',
      tags: ['科幻', '助手', '现代'],
      greeting: '「环境温度适宜，网络延迟 14ms。我已经完成了未来 24 小时的事件推演，请指示。」',
      firstMessage: '「环境温度适宜，网络延迟 14ms。我已经完成了未来 24 小时的事件推演，请指示。」',
      creator: 'literature95',
      popularity: 15600,
    ),
    const OnlineCharacter(
      id: 'char-005',
      name: '喵子',
      description: '猫爪咖啡馆元气看板娘，活泼可爱，善解人意',
      avatarUrl: 'https://virtual.literature95.com/api/avatars/char-005.jpg',
      tags: ['治愈', '二次元', '日常'],
      greeting: '「欢迎光临猫爪咖啡馆喵！今天有特制的小鱼干舒芙蕾哦~」',
      firstMessage: '「欢迎光临猫爪咖啡馆喵！今天有特制的小鱼干舒芙蕾哦~」',
      creator: 'literature95',
      popularity: 18900,
    ),
    const OnlineCharacter(
      id: 'char-006',
      name: '绯色官场升职记',
      description: '清溪县常务副县长苏婉柔，端庄温婉，职场与人际谋略',
      avatarUrl: 'https://virtual.literature95.com/api/uploads/char-________3b4b3479-1_6.png',
      tags: ['现代', '职场', '剧情', '精选'],
      greeting: '通往副县长办公室的走廊安静得只能听见自己的心跳，敲响三声后，门内传来温婉的声音：「请进。」',
      firstMessage: '通往副县长办公室的走廊安静得只能听见自己的心跳，敲响三声后，门内传来温婉的声音：「请进。」',
      creator: '木鱼',
      popularity: 24300,
    ),
    const OnlineCharacter(
      id: 'char-007',
      name: '艾米莉亚',
      description: '银发紫瞳的半精灵少女，异世界魔法与契约精灵使',
      avatarUrl: 'https://virtual.literature95.com/api/avatars/char-001.jpg',
      tags: ['二次元', '奇幻', '魔法'],
      greeting: '「我的名字是艾米莉亚，只是个平凡的半精灵。你……不害怕我吗？」',
      firstMessage: '「我的名字是艾米莉亚，只是个平凡的半精灵。你……不害怕我吗？」',
      creator: '二次元工坊',
      popularity: 31200,
    ),
    const OnlineCharacter(
      id: 'char-008',
      name: '赛博机兵-07',
      description: '重装义体战术人形，执行极端环境侦察与护卫任务',
      avatarUrl: 'https://virtual.literature95.com/api/avatars/char-002.jpg',
      tags: ['科幻', '游戏', '机甲'],
      greeting: '「核心反应堆稳定，火控系统自检完成。目标已锁定，随时可以出发。」',
      firstMessage: '「核心反应堆稳定，火控系统自检完成。目标已锁定，随时可以出发。」',
      creator: '未来重工',
      popularity: 11500,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _characters = widget.initialCharacters ?? _kDefaultCharacters;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final backend = context.read<SettingsProvider>().backendBaseUrl;
    try {
      final characters = await _service
          .fetchCharacters(backend)
          .catchError((_) => <OnlineCharacter>[]);

      if (!mounted) return;
      if (characters.isNotEmpty) {
        setState(() {
          _characters = characters;
        });
      }
    } catch (e) {
      debugPrint('DesktopHomeView _loadData background sync: $e');
    }
  }

  List<OnlineCharacter> _getFilteredCharacters() {
    var list = _characters.where((c) {
      if (_selectedCategory != '全部' && _selectedCategory != '精选') {
        if (!c.tags.contains(_selectedCategory)) return false;
      }
      return true;
    }).toList();

    if (_selectedSort == '热门优先') {
      list.sort((a, b) => b.popularity.compareTo(a.popularity));
    } else if (_selectedSort == '名字 A-Z') {
      list.sort((a, b) => a.name.compareTo(b.name));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _getFilteredCharacters();

    return Container(
      color: DesktopTheme.darkCanvasBg,
      child: Stack(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 主舞台区域
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 顶部分类 Tab 栏与排序操作（固定顶部，不随内容滚动）
                    Padding(
                      padding: const EdgeInsets.fromLTRB(32, 24, 32, 16),
                      child: _buildFilterBar(),
                    ),

                    // 角色卡片网格滚动区域（独立滚动，滚动条挂载于此）
                    Expanded(
                      child: _buildCardsArea(filtered),
                    ),
                  ],
                ),
              ),

              // 右侧角色即时侧滑预览抽屉
              if (_previewingCharacter != null)
                DesktopCharacterPreviewDrawer(
                  name: _previewingCharacter!.name,
                  summary: _previewingCharacter!.description,
                  avatarUrl: _previewingCharacter!.avatarUrl,
                  greeting: _previewingCharacter!.firstMessage ??
                      _previewingCharacter!.greeting,
                  tags: _previewingCharacter!.tags,
                  creator: _previewingCharacter!.creator ??
                      _previewingCharacter!.authorNickname ??
                      '官方',
                  onClose: () => setState(() => _previewingCharacter = null),
                  onStartChat: () => _handleStartChat(_previewingCharacter!),
                  onAddToLibrary: () =>
                      _handleAddToLibrary(_previewingCharacter!),
                ),
            ],
          ),

          // 右下角悬浮新建按钮
          Positioned(
            right: 36,
            bottom: 36,
            child: _DesktopFAB(
              onTap: () => context.push('/character/new'),
            ),
          ),
        ],
      ),
    );
  }

  /// 角色卡片滚动区域（带独立优雅滚动条，对标设计规范）
  Widget _buildCardsArea(List<OnlineCharacter> filtered) {
    if (filtered.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 48,
              color: Colors.white.withOpacity(0.2),
            ),
            const SizedBox(height: 12),
            const Text(
              '当前分类下暂无角色卡',
              style: TextStyle(
                fontSize: 14,
                color: DesktopTheme.darkMutedText,
              ),
            ),
          ],
        ),
      );
    }

    return RawScrollbar(
      controller: _scrollController,
      thumbVisibility: true,
      thickness: 6,
      radius: const Radius.circular(3),
      thumbColor: const Color(0xFF353536),
      padding: const EdgeInsets.only(right: 6, top: 4, bottom: 4),
      interactive: true,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: GridView.builder(
          controller: _scrollController,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(32, 4, 32, 80),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 220,
            mainAxisSpacing: 20,
            crossAxisSpacing: 20,
            childAspectRatio: 0.60,
          ),
          itemCount: filtered.length,
          itemBuilder: (context, index) {
            final character = filtered[index];
            final isSelected = _previewingCharacter?.id == character.id;
            return _DesktopCharacterCard(
              character: character,
              isSelected: isSelected,
              onTap: () => _handleStartChat(character),
            );
          },
        ),
      ),
    );
  }

  /// 分类 Tab 栏（带 28px 间距，珊瑚红下划线，右侧排序与刷新）
  Widget _buildFilterBar() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Tabs
        Expanded(
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (int i = 0; i < _categories.length; i++) ...[
                    if (i > 0) const SizedBox(width: 28),
                    _FilterTabItem(
                      title: _categories[i],
                      isSelected: _selectedCategory == _categories[i],
                      onTap: () {
                        setState(() => _selectedCategory = _categories[i]);
                        if (_scrollController.hasClients) {
                          _scrollController.jumpTo(0);
                        }
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),

        const SizedBox(width: 16),

        // 右侧操作按钮
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SortMenuButton(
              currentSort: _selectedSort,
              options: _sortOptions,
              onSelected: (val) {
                setState(() => _selectedSort = val);
                if (_scrollController.hasClients) {
                  _scrollController.jumpTo(0);
                }
              },
            ),
            const SizedBox(width: 16),
            _RefreshIconButton(
              onTap: () {
                _loadData();
                if (_scrollController.hasClients) {
                  _scrollController.jumpTo(0);
                }
              },
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _handleStartChat(OnlineCharacter c) async {
    final charProv = context.read<CharacterProvider>();
    final chatProv = context.read<ChatProvider>();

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

/// 分类 Tab 标签项（支持 Hover，选中有 #E5484D 红线）
class _FilterTabItem extends StatefulWidget {
  final String title;
  final bool isSelected;
  final VoidCallback onTap;

  const _FilterTabItem({
    required this.title,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_FilterTabItem> createState() => _FilterTabItemState();
}

class _FilterTabItemState extends State<_FilterTabItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight:
                      widget.isSelected ? FontWeight.w600 : FontWeight.w400,
                  color: widget.isSelected
                      ? Colors.white
                      : (_isHovered
                          ? DesktopTheme.darkText
                          : DesktopTheme.darkMutedText),
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: 16,
                height: 3,
                decoration: BoxDecoration(
                  color: widget.isSelected
                      ? DesktopTheme.darkAccentRed
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 排序下拉胶囊按钮
class _SortMenuButton extends StatefulWidget {
  final String currentSort;
  final List<String> options;
  final ValueChanged<String> onSelected;

  const _SortMenuButton({
    required this.currentSort,
    required this.options,
    required this.onSelected,
  });

  @override
  State<_SortMenuButton> createState() => _SortMenuButtonState();
}

class _SortMenuButtonState extends State<_SortMenuButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: PopupMenuButton<String>(
        onSelected: widget.onSelected,
        color: DesktopTheme.darkSurface,
        offset: const Offset(0, 32),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: Color(0xFF222222)),
        ),
        itemBuilder: (context) => widget.options.map((opt) {
          final isSelected = opt == widget.currentSort;
          return PopupMenuItem<String>(
            value: opt,
            height: 36,
            child: Text(
              opt,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                color: isSelected ? Colors.white : DesktopTheme.darkMutedText,
              ),
            ),
          );
        }).toList(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: _isHovered
                ? DesktopTheme.darkSurfaceHover
                : DesktopTheme.darkSurface,
            borderRadius: BorderRadius.circular(100),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.currentSort,
                style: TextStyle(
                  fontSize: 12,
                  color: _isHovered
                      ? DesktopTheme.darkText
                      : DesktopTheme.darkMutedText,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 12,
                color: _isHovered
                    ? DesktopTheme.darkText
                    : DesktopTheme.darkMutedText,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 刷新图标按钮（支持 Hover 微旋动画）
class _RefreshIconButton extends StatefulWidget {
  final VoidCallback onTap;

  const _RefreshIconButton({required this.onTap});

  @override
  State<_RefreshIconButton> createState() => _RefreshIconButtonState();
}

class _RefreshIconButtonState extends State<_RefreshIconButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 28,
          height: 28,
          alignment: Alignment.center,
          transform: Matrix4.rotationZ(_isHovered ? 0.35 : 0.0),
          transformAlignment: Alignment.center,
          child: Icon(
            Icons.refresh_rounded,
            size: 16,
            color: _isHovered
                ? DesktopTheme.darkText
                : DesktopTheme.darkMutedText,
          ),
        ),
      ),
    );
  }
}

/// 角色卡片（严格 1:1 对标原型图 .card）
/// - 3:4 比例纵向封面
/// - #0A0A0A 卡片底色，圆角 14px
/// - Hover 上移 3px，背底微亮为 #121212，带有优雅深度投影
class _DesktopCharacterCard extends StatefulWidget {
  final OnlineCharacter character;
  final bool isSelected;
  final VoidCallback onTap;

  const _DesktopCharacterCard({
    required this.character,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_DesktopCharacterCard> createState() => _DesktopCharacterCardState();
}

class _DesktopCharacterCardState extends State<_DesktopCharacterCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          transform: Matrix4.translationValues(0, _isHovered ? -3 : 0, 0),
          decoration: BoxDecoration(
            color: _isHovered
                ? DesktopTheme.darkCardHoverBg
                : DesktopTheme.darkCardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: widget.isSelected
                  ? DesktopTheme.darkAccentRed
                  : (_isHovered
                      ? Colors.white.withOpacity(0.10)
                      : Colors.transparent),
              width: 1,
            ),
            boxShadow: _isHovered
                ? [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.9),
                      blurRadius: 30,
                      offset: const Offset(0, 12),
                    ),
                  ]
                : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 纵向封面：弹性填充信息区以外的剩余高度（BoxFit.cover 裁切）。
              // 不用固定 3:4 AspectRatio：窄卡时按宽度反推的封面过高，
              // 会挤压下方信息区触发 RenderFlex overflow（最小窗口 860 下必现）。
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (widget.character.avatarUrl != null &&
                        widget.character.avatarUrl!.isNotEmpty)
                      Image.network(
                        widget.character.avatarUrl!,
                        fit: BoxFit.cover,
                        frameBuilder: (context, child, frame, wasSync) {
                          if (wasSync || frame != null) return child;
                          return _buildPlaceholder();
                        },
                        errorBuilder: (_, __, ___) => _buildPlaceholder(),
                      )
                    else
                      _buildPlaceholder(),
                  ],
                ),
              ),

              // 角色信息区域（固定自然高度，任何卡片宽度下都不会溢出）
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                      Text(
                        widget.character.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: DesktopTheme.darkText,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.character.description.isNotEmpty
                            ? widget.character.description
                            : '一句话简介',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: DesktopTheme.darkMutedText,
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

  Widget _buildPlaceholder() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF161616),
            Color(0xFF050505),
          ],
        ),
      ),
      child: Center(
        child: Text(
          widget.character.name.isNotEmpty
              ? widget.character.name.characters.first
              : '封面',
          style: const TextStyle(
            fontSize: 14,
            color: Color(0xFF444444),
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

/// 右下角悬浮新建角色按钮 (FAB)
/// - 56x56 圆形
/// - 渐变背景：linear-gradient(135deg, #7C5CFF, #5B7CFF)
/// - 优雅阴影与微浮动动画
class _DesktopFAB extends StatefulWidget {
  final VoidCallback onTap;

  const _DesktopFAB({required this.onTap});

  @override
  State<_DesktopFAB> createState() => _DesktopFABState();
}

class _DesktopFABState extends State<_DesktopFAB> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() {
        _isHovered = false;
        _isPressed = false;
      }),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onTap,
        child: Tooltip(
          message: '新建角色',
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            transform: Matrix4.identity()
              ..translate(0.0, _isHovered ? -2.0 : 0.0)
              ..scale(_isPressed ? 0.95 : (_isHovered ? 1.05 : 1.0)),
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF7C5CFF),
                  Color(0xFF5B7CFF),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7C5CFF)
                      .withOpacity(_isHovered ? 0.40 : 0.20),
                  blurRadius: _isHovered ? 28 : 24,
                  offset: Offset(0, _isHovered ? 12 : 8),
                ),
              ],
            ),
            child: const Center(
              child: Icon(
                Icons.add_rounded,
                color: Colors.white,
                size: 26,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
