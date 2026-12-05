import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/character.dart';
import '../../models/community_post.dart';
import '../../providers/auth_provider.dart';
import '../../providers/character_provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/community_api_service.dart';
import '../../services/online_character_service.dart';

/// 桌面端发现视图 (DesktopDiscoverView)
///
/// 对齐抖音/TikTok电脑端沉浸式卡片播放器，采用竖屏(9:16)卡片式舞台设计。
/// 支持：
/// 1. 竖屏中央卡片展示App端发现页的角色卡与精选动态，带有高质量立绘与沉浸式环境光晕。
/// 2. 左下角展示作者名、标题、介绍文本、标签组与「开启与TA对话」一键跳转按钮。
/// 3. 右侧抖音同款交互浮动轨：作者头像+关注徽标、点赞心心、评论气泡(展开抽屉)、收藏五角星、分享、旋转黑胶唱片与上下切换箭头。
/// 4. 右侧平滑滑出/收缩的独立评论抽屉(可展开/可缩回)，支持点赞、回复与即时发送评论。
/// 5. 鼠标滚轮与键盘(上下键/PageUp/PageDown)平滑吸附切换。
/// 6. 底部控制栏：播放进度、时间码、连播/清屏/倍速/音量/全屏控制。
class DesktopDiscoverView extends StatefulWidget {
  final List<CommunityPost>? initialPosts;
  final bool initialOpenComment;

  const DesktopDiscoverView({
    super.key,
    this.initialPosts,
    this.initialOpenComment = false,
  });

  @override
  State<DesktopDiscoverView> createState() => _DesktopDiscoverViewState();
}

class _DesktopDiscoverViewState extends State<DesktopDiscoverView>
    with SingleTickerProviderStateMixin {
  final OnlineCharacterService _charService = OnlineCharacterService();
  final CommunityApiService _postService = CommunityApiService();
  final PageController _pageController = PageController();
  final TextEditingController _commentInputCtrl = TextEditingController();

  late final AnimationController _discAnimCtrl;

  List<_DiscoverCardItem> _items = [];
  int _currentIndex = 0;
  String _selectedCategory = '全部';

  // 评论抽屉展开/缩回状态
  bool _isCommentDrawerOpen = false;

  // 清屏模式（隐藏文字遮罩，纯享立绘）
  bool _isCleanScreen = false;

  // 连播开关
  bool _isAutoPlayNext = true;

  // 播放状态与模拟进度
  bool _isPlaying = true;
  double _playProgress = 0.18;

  // 交互状态集合
  final Set<String> _likedIds = {};
  final Set<String> _starredIds = {};
  final Set<String> _followedAuthors = {};
  final Map<String, int> _likeCountOffset = {};
  final Map<String, int> _starCountOffset = {};
  final Map<String, int> _shareCountOffset = {};

  // 鼠标滚轮防抖时间戳
  int _lastWheelTime = 0;

  static const List<String> _categories = [
    '全部',
    '二次元',
    '奇幻',
    '科幻',
    '日常',
    '职场',
    '游戏',
  ];

  @override
  void initState() {
    super.initState();
    final uriStr = Uri.base.toString();
    final hasCommentsParam = uriStr.contains('comments=1') || uriStr.contains('comments=true');
    _isCommentDrawerOpen = widget.initialOpenComment || hasCommentsParam;
    _discAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat();

    // 默认装载即时展示的精选发现内容，保证 0 秒白屏 / 0 秒卡转圈
    _items = _buildDefaultFeedItems();
    _fetchRemoteFeed();
  }

  @override
  void didUpdateWidget(DesktopDiscoverView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialOpenComment != oldWidget.initialOpenComment) {
      setState(() {
        _isCommentDrawerOpen = widget.initialOpenComment;
      });
    }
  }

  @override
  void dispose() {
    _discAnimCtrl.dispose();
    _pageController.dispose();
    _commentInputCtrl.dispose();
    super.dispose();
  }

  /// 异步拉取后端角色与动态数据并合并到信息流中
  Future<void> _fetchRemoteFeed() async {
    final backend = context.read<SettingsProvider>().backendBaseUrl;
    final token = context.read<AuthProvider>().token;

    try {
      final results = await Future.wait([
        _charService.fetchCharacters(backend).catchError((_) => <OnlineCharacter>[]),
        _postService.getPosts(backend, token: token).catchError((_) => <CommunityPost>[]),
      ]);

      final onlineChars = results[0] as List<OnlineCharacter>;
      final posts = results[1] as List<CommunityPost>;

      if (!mounted) return;

      if (onlineChars.isNotEmpty || posts.isNotEmpty) {
        final List<_DiscoverCardItem> remoteItems = [];

        // 转换在线角色卡
        for (final c in onlineChars) {
          remoteItems.add(_DiscoverCardItem(
            id: 'char_${c.id}',
            title: '《${c.name}》',
            authorName: c.authorNickname != null && c.authorNickname!.isNotEmpty
                ? '@${c.authorNickname}'
                : '@官方创作者',
            authorAvatar: c.authorAvatar ?? c.avatarUrl,
            dateString: '官方精选',
            description: c.description.isNotEmpty
                ? c.description
                : (c.firstMessage ?? c.greeting ?? '探索无尽未知的AI对话世界。'),
            imageUrl: c.avatarUrl,
            tags: c.tags.isNotEmpty ? c.tags.map((t) => '#$t').toList() : ['#精选角色', '#AI对话'],
            category: _inferCategory(c.tags),
            likes: 120000 + (c.id.hashCode.abs() % 850000),
            commentsCount: 2300 + (c.id.hashCode.abs() % 18000),
            stars: 34000 + (c.id.hashCode.abs() % 120000),
            shares: 12000 + (c.id.hashCode.abs() % 45000),
            character: c,
            comments: _buildRealisticCommentsFor(c.name),
          ));
        }

        // 转换社区动态帖子
        for (final p in posts) {
          remoteItems.add(_DiscoverCardItem(
            id: 'post_${p.id}',
            title: p.title.isNotEmpty ? p.title : '《${p.author.name}的动态分享》',
            authorName: '@${p.author.name}',
            authorAvatar: p.author.avatarUrl,
            dateString: p.timeAgo.isNotEmpty ? p.timeAgo : '刚刚',
            description: p.content,
            imageUrl: p.imageUrl,
            tags: p.tags.isNotEmpty ? p.tags.map((t) => '#$t').toList() : ['#社区动态', '#精彩分享'],
            category: p.community.isNotEmpty ? p.community : '综合',
            likes: p.likes > 0 ? p.likes : 42000 + (p.id.hashCode.abs() % 280000),
            commentsCount: p.comments > 0 ? p.comments : 1200 + (p.id.hashCode.abs() % 8500),
            stars: 18000 + (p.id.hashCode.abs() % 65000),
            shares: p.shares > 0 ? p.shares : 8400 + (p.id.hashCode.abs() % 32000),
            post: p,
            comments: _buildRealisticCommentsFor(p.author.name),
          ));
        }

        setState(() {
          // 将远程获取到的真实数据拼接在前方，保留默认丰富兜底项
          _items = [...remoteItems, ..._buildDefaultFeedItems()];
        });
      }
    } catch (_) {
      // 保持本地丰富数据，绝对不报错白屏
    }
  }

  String _inferCategory(List<String> tags) {
    for (final t in tags) {
      if (t.contains('二次元') || t.contains('动漫') || t.contains('魔法')) return '二次元';
      if (t.contains('奇幻') || t.contains('仙侠') || t.contains('古风')) return '奇幻';
      if (t.contains('科幻') || t.contains('机甲') || t.contains('星际')) return '科幻';
      if (t.contains('日常') || t.contains('治愈') || t.contains('陪伴')) return '日常';
      if (t.contains('职场') || t.contains('都市') || t.contains('现代')) return '职场';
      if (t.contains('游戏') || t.contains('战斗')) return '游戏';
    }
    return '二次元';
  }

  List<_DiscoverCardItem> get _filteredItems {
    if (_selectedCategory == '全部') return _items;
    final res = _items.where((i) => i.category == _selectedCategory).toList();
    return res.isNotEmpty ? res : _items;
  }

  void _nextCard() {
    final list = _filteredItems;
    if (_currentIndex < list.length - 1 && _pageController.hasClients) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _prevCard() {
    if (_currentIndex > 0 && _pageController.hasClients) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _handleWheelScroll(PointerScrollEvent event) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastWheelTime < 260) return; // 节流 260ms，防止快速滚轮连跳

    if (event.scrollDelta.dy > 12) {
      _lastWheelTime = now;
      _nextCard();
    } else if (event.scrollDelta.dy < -12) {
      _lastWheelTime = now;
      _prevCard();
    }
  }

  Future<void> _handleStartChat(_DiscoverCardItem item) async {
    final charProv = context.read<CharacterProvider>();
    final chatProv = context.read<ChatProvider>();

    Character? target;
    final charName = item.character?.name ?? item.title.replaceAll('《', '').replaceAll('》', '').split('·').first.trim();

    try {
      target = charProv.characters.firstWhere((c) => c.name == charName);
    } catch (_) {
      target = await charProv.createCharacter(
        name: charName,
        description: item.description,
        firstMessage: item.character?.firstMessage ?? item.description,
        avatarPath: item.imageUrl,
      );
    }

    if (!mounted) return;
    final conv = await chatProv.createConversation(characterId: target.id);
    if (!mounted) return;
    context.go('/chat/${conv.id}');
  }

  void _handleToggleLike(String id) {
    setState(() {
      if (_likedIds.contains(id)) {
        _likedIds.remove(id);
        _likeCountOffset[id] = (_likeCountOffset[id] ?? 0) - 1;
      } else {
        _likedIds.add(id);
        _likeCountOffset[id] = (_likeCountOffset[id] ?? 0) + 1;
      }
    });
  }

  void _handleToggleStar(String id) {
    setState(() {
      if (_starredIds.contains(id)) {
        _starredIds.remove(id);
        _starCountOffset[id] = (_starCountOffset[id] ?? 0) - 1;
      } else {
        _starredIds.add(id);
        _starCountOffset[id] = (_starCountOffset[id] ?? 0) + 1;
      }
    });
  }

  void _handleToggleFollow(String authorName) {
    setState(() {
      if (_followedAuthors.contains(authorName)) {
        _followedAuthors.remove(authorName);
      } else {
        _followedAuthors.add(authorName);
      }
    });
  }

  void _handleShare(String id) {
    setState(() {
      _shareCountOffset[id] = (_shareCountOffset[id] ?? 0) + 1;
    });
    Clipboard.setData(const ClipboardData(text: 'https://virtual.ai/discover'));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('已复制动态分享链接到剪贴板'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _handleSubmitComment(_DiscoverCardItem item) {
    final text = _commentInputCtrl.text.trim();
    if (text.isEmpty) return;

    final authUser = context.read<AuthProvider>().user;
    final myName = authUser?.nickname ?? authUser?.email ?? '我';

    final newComment = _DiscoverComment(
      id: 'c_${DateTime.now().millisecondsSinceEpoch}',
      authorName: myName,
      authorAvatar: null,
      timeAgo: '刚刚',
      content: text,
      likes: 0,
      likedByMe: false,
    );

    setState(() {
      item.comments.insert(0, newComment);
      _commentInputCtrl.clear();
    });
  }

  String _formatCount(int num) {
    if (num >= 100000000) {
      return '${(num / 100000000).toStringAsFixed(1)}亿';
    } else if (num >= 10000) {
      return '${(num / 10000).toStringAsFixed(1)}万';
    }
    return num.toString();
  }

  @override
  Widget build(BuildContext context) {
    final items = _filteredItems;
    if (_currentIndex >= items.length) {
      _currentIndex = items.isNotEmpty ? items.length - 1 : 0;
    }
    final currentItem = items.isNotEmpty ? items[_currentIndex] : null;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowDown): _nextCard,
        const SingleActivator(LogicalKeyboardKey.arrowUp): _prevCard,
        const SingleActivator(LogicalKeyboardKey.pageDown): _nextCard,
        const SingleActivator(LogicalKeyboardKey.pageUp): _prevCard,
        const SingleActivator(LogicalKeyboardKey.space): () {
          setState(() => _isPlaying = !_isPlaying);
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: const Color(0xFF000000),
          body: Row(
            children: [
              // 主播放区域（中央竖屏 9:16 卡片舞台 + 顶部分类 + 底部播放控制）
              Expanded(
                child: Column(
                  children: [
                    // 顶部分类导航栏（对齐抖音 PC 版：全部、二次元、奇幻、科幻、日常、职场、游戏）
                    _buildTopCategoryBar(),

                    // 中间竖屏卡片舞台（滚轮监听与垂直吸附 PageView）
                    Expanded(
                      child: Listener(
                        onPointerSignal: (event) {
                          if (event is PointerScrollEvent) {
                            _handleWheelScroll(event);
                          }
                        },
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            // 背景沉浸式环境光晕（取当前卡片立绘做高斯模糊氛围底）
                            if (currentItem != null && (currentItem.imageUrl ?? '').isNotEmpty)
                              Positioned.fill(
                                child: Opacity(
                                  opacity: 0.18,
                                  child: ImageFiltered(
                                    imageFilter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
                                    child: Image.network(
                                      currentItem.imageUrl!,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                                    ),
                                  ),
                                ),
                              ),

                            // 卡片滑动流
                            PageView.builder(
                              controller: _pageController,
                              scrollDirection: Axis.vertical,
                              physics: const PageScrollPhysics(
                                parent: AlwaysScrollableScrollPhysics(),
                              ),
                              itemCount: items.length,
                              onPageChanged: (i) {
                                setState(() {
                                  _currentIndex = i;
                                  _playProgress = 0.15;
                                });
                              },
                              itemBuilder: (context, i) {
                                return _buildPortraitCardStage(items[i]);
                              },
                            ),
                          ],
                        ),
                      ),
                    ),

                    // 底部播放控制条（进度条、播放/暂停、时间码、连播/清屏/倍速/音量）
                    _buildBottomPlayerBar(currentItem),
                  ],
                ),
              ),

              // 右侧可展开/可收起评论抽屉 (Expandable & Collapsible Drawer)
              AnimatedContainer(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeInOutCubic,
                width: _isCommentDrawerOpen ? 400 : 0,
                decoration: const BoxDecoration(
                  color: Color(0xFF111114),
                  border: Border(
                    left: BorderSide(
                      color: Color(0xFF232328),
                      width: 1,
                    ),
                  ),
                ),
                child: _isCommentDrawerOpen && currentItem != null
                    ? _buildCommentDrawerContent(currentItem)
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 顶部分类导航栏
  Widget _buildTopCategoryBar() {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: Color(0xFF000000),
        border: Border(
          bottom: BorderSide(
            color: Color(0xFF16161A),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Row(
            children: _categories.map((cat) {
              final isSel = _selectedCategory == cat;
              return GestureDetector(
                onTap: () {
                  setState(() {
                    _selectedCategory = cat;
                    _currentIndex = 0;
                  });
                  if (_pageController.hasClients) {
                    _pageController.jumpToPage(0);
                  }
                },
                child: Container(
                  margin: const EdgeInsets.only(right: 22),
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        cat,
                        style: TextStyle(
                          fontSize: isSel ? 14.5 : 13.5,
                          fontWeight: isSel ? FontWeight.w700 : FontWeight.w400,
                          color: isSel ? Colors.white : const Color(0xFF888892),
                        ),
                      ),
                      if (isSel) ...[
                        const SizedBox(height: 4),
                        Container(
                          width: 16,
                          height: 2.5,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFE2C55),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const Spacer(),
          // 右侧快捷按钮：刷新推荐
          IconButton(
            tooltip: '换一批内容',
            icon: const Icon(Icons.refresh_rounded, size: 18, color: Color(0xFFAAAAAA)),
            onPressed: () {
              setState(() {
                _items.shuffle();
                _currentIndex = 0;
              });
              if (_pageController.hasClients) {
                _pageController.jumpToPage(0);
              }
            },
          ),
        ],
      ),
    );
  }

  /// 核心竖屏卡片舞台 (9:16 Portrait Card)
  Widget _buildPortraitCardStage(_DiscoverCardItem item) {
    final isLiked = _likedIds.contains(item.id);
    final isStarred = _starredIds.contains(item.id);
    final isFollowed = _followedAuthors.contains(item.authorName);
    final currentLikes = item.likes + (_likeCountOffset[item.id] ?? 0);
    final currentStars = item.stars + (_starCountOffset[item.id] ?? 0);
    final currentShares = item.shares + (_shareCountOffset[item.id] ?? 0);

    return LayoutBuilder(
      builder: (context, constraints) {
        // 计算竖屏高宽比（按 9:16 约束，兼顾最大宽度与屏幕高度）
        final cardHeight = math.min(constraints.maxHeight - 20, 840.0);
        final cardWidth = math.min(cardHeight * (9.0 / 16.0), 470.0);

        return Center(
          child: SizedBox(
            width: cardWidth + 90, // 包含右侧挂载的操作轨空间
            height: cardHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // 竖屏立绘卡片主体
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: cardWidth,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF141418),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.08),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.7),
                          blurRadius: 28,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // 立绘大图
                        if ((item.imageUrl ?? '').isNotEmpty)
                          Image.network(
                            item.imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _buildCardFallbackImage(item),
                          )
                        else
                          _buildCardFallbackImage(item),

                        // 渐变光影蒙层（顶部微光 + 底部重阴影，保障文案阅读）
                        if (!_isCleanScreen)
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0x33000000),
                                  Color(0x00000000),
                                  Color(0x44000000),
                                  Color(0xD9000000),
                                  Color(0xF2000000),
                                ],
                                stops: [0.0, 0.25, 0.55, 0.82, 1.0],
                              ),
                            ),
                          ),

                        // 左下角文案信息与操作按钮（在清屏模式下隐藏）
                        if (!_isCleanScreen)
                          Positioned(
                            left: 18,
                            right: 18,
                            bottom: 22,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // 作者栏：@作者名 · 日期
                                Row(
                                  children: [
                                    Text(
                                      item.authorName,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '· ${item.dateString}',
                                      style: TextStyle(
                                        color: Colors.white.withValues(alpha: 0.65),
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),

                                // 标题
                                Text(
                                  item.title,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                                const SizedBox(height: 6),

                                // 描述/角色独白文案
                                Text(
                                  item.description,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 13,
                                    height: 1.45,
                                  ),
                                ),
                                const SizedBox(height: 10),

                                // 标签群（对齐抖音黄色高亮话题）
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: item.tags.map((tag) {
                                    return Text(
                                      tag,
                                      style: const TextStyle(
                                        color: Color(0xFFFACE15),
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    );
                                  }).toList(),
                                ),
                                const SizedBox(height: 14),

                                // 一键开启与TA对话专属交互药丸按钮
                                Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: () => _handleStartChat(item),
                                    borderRadius: BorderRadius.circular(24),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 9,
                                      ),
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(
                                          colors: [
                                            Color(0xFF7C5CFF),
                                            Color(0xFF4DA3FF),
                                          ],
                                        ),
                                        borderRadius: BorderRadius.circular(24),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(0xFF7C5CFF).withValues(alpha: 0.35),
                                            blurRadius: 12,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.chat_bubble_rounded,
                                            color: Colors.white,
                                            size: 15,
                                          ),
                                          SizedBox(width: 7),
                                          Text(
                                            '开启与TA对话',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          SizedBox(width: 4),
                                          Icon(
                                            Icons.arrow_forward_ios_rounded,
                                            color: Colors.white,
                                            size: 11,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                // 右侧交互浮动操作轨（对齐第二张图抖音PC端侧栏）
                Positioned(
                  left: cardWidth + 16,
                  bottom: 24,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 1. 作者头像 + 关注 + 号红标
                      _buildAuthorAvatarAction(item, isFollowed),
                      const SizedBox(height: 18),

                      // 2. 点赞（爱心心）
                      _buildRailActionButton(
                        icon: isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        activeColor: const Color(0xFFFE2C55),
                        isActive: isLiked,
                        label: _formatCount(currentLikes),
                        tooltip: '点赞',
                        onTap: () => _handleToggleLike(item.id),
                      ),
                      const SizedBox(height: 18),

                      // 3. 评论（气泡）-> 点击平滑展开/缩回右侧抽屉
                      _buildRailActionButton(
                        icon: Icons.chat_bubble_rounded,
                        activeColor: const Color(0xFF7C5CFF),
                        isActive: _isCommentDrawerOpen,
                        label: _formatCount(item.comments.length + item.commentsCount),
                        tooltip: _isCommentDrawerOpen ? '收起评论' : '展开评论',
                        onTap: () {
                          setState(() {
                            _isCommentDrawerOpen = !_isCommentDrawerOpen;
                          });
                        },
                      ),
                      const SizedBox(height: 18),

                      // 4. 收藏（五角星）
                      _buildRailActionButton(
                        icon: isStarred ? Icons.star_rounded : Icons.star_border_rounded,
                        activeColor: const Color(0xFFFFD21E),
                        isActive: isStarred,
                        label: _formatCount(currentStars),
                        tooltip: '收藏',
                        onTap: () => _handleToggleStar(item.id),
                      ),
                      const SizedBox(height: 18),

                      // 5. 分享
                      _buildRailActionButton(
                        icon: Icons.reply_rounded,
                        activeColor: Colors.white,
                        isActive: false,
                        label: _formatCount(currentShares),
                        tooltip: '分享',
                        onTap: () => _handleShare(item.id),
                      ),
                      const SizedBox(height: 22),

                      // 6. 旋转黑胶唱片
                      _buildSpinningVinylDisc(item),
                      const SizedBox(height: 20),

                      // 7. 上下一篇切换按钮
                      _buildNavArrows(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 作者头像 + 关注加号
  Widget _buildAuthorAvatarAction(_DiscoverCardItem item, bool isFollowed) {
    return SizedBox(
      width: 52,
      height: 58,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              color: const Color(0xFF26262B),
            ),
            clipBehavior: Clip.antiAlias,
            child: (item.authorAvatar ?? '').isNotEmpty
                ? Image.network(
                    item.authorAvatar!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(Icons.person, color: Colors.white70),
                  )
                : const Icon(Icons.person, color: Colors.white70),
          ),
          Positioned(
            bottom: 0,
            child: GestureDetector(
              onTap: () => _handleToggleFollow(item.authorName),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isFollowed ? const Color(0xFF44444A) : const Color(0xFFFE2C55),
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Icon(
                  isFollowed ? Icons.check_rounded : Icons.add_rounded,
                  color: Colors.white,
                  size: 13,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 侧栏标准操作按钮
  Widget _buildRailActionButton({
    required IconData icon,
    required Color activeColor,
    required bool isActive,
    required String label,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF1E1E22).withValues(alpha: 0.8),
                    border: Border.all(
                      color: isActive ? activeColor.withValues(alpha: 0.5) : Colors.white.withValues(alpha: 0.1),
                      width: 1,
                    ),
                  ),
                  child: Icon(
                    icon,
                    size: 22,
                    color: isActive ? activeColor : Colors.white,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 旋转黑胶唱片
  Widget _buildSpinningVinylDisc(_DiscoverCardItem item) {
    return RotationTransition(
      turns: _isPlaying ? _discAnimCtrl : const AlwaysStoppedAnimation(0),
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF161618),
          border: Border.all(color: const Color(0xFF2C2C32), width: 3),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.5),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        padding: const EdgeInsets.all(8),
        child: Container(
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xFFFE2C55),
          ),
          child: const Icon(Icons.music_note_rounded, size: 14, color: Colors.white),
        ),
      ),
    );
  }

  /// 上下翻页悬浮箭头
  Widget _buildNavArrows() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1E).withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        children: [
          IconButton(
            icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 22),
            tooltip: '上一张 (↑)',
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(),
            color: _currentIndex > 0 ? Colors.white : Colors.white24,
            onPressed: _currentIndex > 0 ? _prevCard : null,
          ),
          Container(width: 20, height: 1, color: Colors.white10),
          IconButton(
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 22),
            tooltip: '下一张 (↓)',
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(),
            color: _currentIndex < _filteredItems.length - 1 ? Colors.white : Colors.white24,
            onPressed: _currentIndex < _filteredItems.length - 1 ? _nextCard : null,
          ),
        ],
      ),
    );
  }

  /// 底部媒体播放栏（完全对齐第二张图）
  Widget _buildBottomPlayerBar(_DiscoverCardItem? currentItem) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 5, 20, 5),
      decoration: const BoxDecoration(
        color: Color(0xFF000000),
        border: Border(
          top: BorderSide(
            color: Color(0xFF1A1A1E),
            width: 1,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // 顶层微型进度条（限定占位高度：默认 Slider 高度会撑破底栏）
          SizedBox(
            height: 20,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2.5,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 4.5),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 8),
                activeTrackColor: const Color(0xFFFE2C55),
                inactiveTrackColor: const Color(0xFF28282E),
                thumbColor: Colors.white,
              ),
              child: Slider(
                value: _playProgress,
                onChanged: (val) {
                  setState(() => _playProgress = val);
                },
              ),
            ),
          ),
          // 控制区左右对齐
          Row(
            children: [
              // 播放/暂停
              IconButton(
                icon: Icon(
                  _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 22,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  minimumSize: const Size(0, 0),
                ),
                onPressed: () {
                  setState(() => _isPlaying = !_isPlaying);
                },
              ),
              const SizedBox(width: 14),

              // 时间码
              const Text(
                '00:12 / 01:04',
                style: TextStyle(
                  color: Color(0xFF9E9E9E),
                  fontSize: 12,
                  fontFamily: 'monospace',
                ),
              ),
              const Spacer(),

              // 连播开关
              _buildBottomToggle(
                label: '连播',
                isActive: _isAutoPlayNext,
                onTap: () {
                  setState(() => _isAutoPlayNext = !_isAutoPlayNext);
                },
              ),
              const SizedBox(width: 14),

              // 清屏开关
              _buildBottomToggle(
                label: '清屏',
                isActive: _isCleanScreen,
                onTap: () {
                  setState(() => _isCleanScreen = !_isCleanScreen);
                },
              ),
              const SizedBox(width: 14),

              // 倍速
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1A1E),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  '倍速 1.0x',
                  style: TextStyle(color: Color(0xFFCCCCCC), fontSize: 11),
                ),
              ),
              const SizedBox(width: 14),

              // 音量
              const Icon(Icons.volume_up_rounded, color: Color(0xFFCCCCCC), size: 18),
              const SizedBox(width: 14),

              // 全屏
              const Icon(Icons.fullscreen_rounded, color: Color(0xFFCCCCCC), size: 20),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomToggle({
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isActive ? const Color(0xFFFE2C55) : const Color(0xFF55555A),
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: isActive ? Colors.white : const Color(0xFF888892),
              fontSize: 12,
              fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }

  /// 右侧可展开/缩回的评论抽屉内容 (Comment Drawer Content)
  Widget _buildCommentDrawerContent(_DiscoverCardItem item) {
    return Column(
      children: [
        // 抽屉头部：标题、评论数、关闭按键
        Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: Color(0xFF222226),
                width: 1,
              ),
            ),
          ),
          child: Row(
            children: [
              Text(
                '评论 (${item.comments.length})',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              // 关闭抽屉按钮 (✕)
              IconButton(
                tooltip: '收起评论区',
                icon: const Icon(Icons.close_rounded, color: Color(0xFFAAAAAA), size: 20),
                onPressed: () {
                  setState(() {
                    _isCommentDrawerOpen = false;
                  });
                },
              ),
            ],
          ),
        ),

        // 评论列表
        Expanded(
          child: item.comments.isEmpty
              ? const Center(
                  child: Text(
                    '暂无评论，快来抢首评吧~',
                    style: TextStyle(color: Color(0xFF777782), fontSize: 13),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  itemCount: item.comments.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 16),
                  itemBuilder: (context, idx) {
                    final c = item.comments[idx];
                    return _buildCommentTile(c);
                  },
                ),
        ),

        // 底部固定输入框
        Container(
          padding: const EdgeInsets.all(14),
          decoration: const BoxDecoration(
            color: Color(0xFF141418),
            border: Border(
              top: BorderSide(
                color: Color(0xFF222226),
                width: 1,
              ),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1F1F24),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF2F2F36)),
                  ),
                  child: TextField(
                    controller: _commentInputCtrl,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: const InputDecoration(
                      hintText: '留下你的精彩评论...',
                      hintStyle: TextStyle(color: Color(0xFF666672), fontSize: 13),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 10),
                    ),
                    onSubmitted: (_) => _handleSubmitComment(item),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              // 发送按钮
              ElevatedButton(
                onPressed: () => _handleSubmitComment(item),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFE2C55),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  elevation: 0,
                ),
                child: const Text(
                  '发送',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 单条评论卡片
  Widget _buildCommentTile(_DiscoverComment comment) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 评论者头像
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: [Color(0xFF7C5CFF), Color(0xFF4DA3FF)],
            ),
            border: Border.all(color: Colors.white24, width: 1),
          ),
          alignment: Alignment.center,
          child: Text(
            comment.authorName.isNotEmpty ? comment.authorName.characters.first : 'U',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 12),

        // 评论主体
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    comment.authorName,
                    style: const TextStyle(
                      color: Color(0xFFB0B0BC),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    comment.timeAgo,
                    style: const TextStyle(
                      color: Color(0xFF666672),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                comment.content,
                style: const TextStyle(
                  color: Color(0xFFEDEDED),
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        if (comment.likedByMe) {
                          comment.likedByMe = false;
                          comment.likes--;
                        } else {
                          comment.likedByMe = true;
                          comment.likes++;
                        }
                      });
                    },
                    child: Row(
                      children: [
                        Icon(
                          comment.likedByMe ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          size: 13,
                          color: comment.likedByMe ? const Color(0xFFFE2C55) : const Color(0xFF888892),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          comment.likes > 0 ? '${comment.likes}' : '赞',
                          style: TextStyle(
                            color: comment.likedByMe ? const Color(0xFFFE2C55) : const Color(0xFF888892),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 18),
                  const Text(
                    '回复',
                    style: TextStyle(
                      color: Color(0xFF888892),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 兜底占位图（保证断网或图片 404 时优雅呈现）
  Widget _buildCardFallbackImage(_DiscoverCardItem item) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF1E1E2A),
            Color(0xFF12121A),
            Color(0xFF251B38),
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.08),
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              color: Color(0xFF7C5CFF),
              size: 40,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            item.title,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  /// 真实感评论生成器
  List<_DiscoverComment> _buildRealisticCommentsFor(String name) {
    return [
      _DiscoverComment(
        id: 'c1',
        authorName: '次元旅行者',
        timeAgo: '2小时前',
        content: '立绘质感太细腻了！声音也超级温柔，代入感拉满！',
        likes: 1240,
      ),
      _DiscoverComment(
        id: 'c2',
        authorName: '星野听风',
        timeAgo: '5小时前',
        content: '剧情分支推进得很顺畅，求作者大大后续出更多日常剧情线！',
        likes: 852,
      ),
      _DiscoverComment(
        id: 'c3',
        authorName: '代码夜猫子',
        timeAgo: '昨天',
        content: '我已经连着聊了三天了哈哈哈哈，性格还原度堪称天花板级别的！',
        likes: 419,
      ),
      _DiscoverComment(
        id: 'c4',
        authorName: '秋日微风',
        timeAgo: '2天前',
        content: '开篇独白让人一秒入戏，必须一键加入我的专属角色库！',
        likes: 210,
      ),
    ];
  }

  /// 默认内置高质量发现页数据（保证即开即看，永不白屏）
  List<_DiscoverCardItem> _buildDefaultFeedItems() {
    return [
      _DiscoverCardItem(
        id: 'def_emilia',
        title: '《艾米莉亚》银发半精灵少女 · 王选候补者',
        authorName: '@艾米莉亚Official',
        authorAvatar: 'https://virtual.literature95.com/api/avatars/char-001.jpg',
        dateString: '11月16日',
        description:
            '「我的名字是艾米莉亚，只是个平凡的半精灵。你……不害怕我吗？微风拂过罗兹瓦尔宅邸，期待与你的每一次相遇。」',
        imageUrl: 'https://virtual.literature95.com/api/avatars/char-001.jpg',
        tags: ['#二次元', '#奇幻冒险', '#治愈陪伴', '#AI伴侣'],
        category: '二次元',
        likes: 2350420,
        commentsCount: 36280,
        stars: 138500,
        shares: 52800,
        comments: [
          _DiscoverComment(
            id: 'c_emi_1',
            authorName: '菜月昴',
            timeAgo: '1小时前',
            content: '艾米莉亚碳真是太可爱了！今天也是为你心动的一天！',
            likes: 12400,
          ),
          _DiscoverComment(
            id: 'c_emi_2',
            authorName: '帕克',
            timeAgo: '3小时前',
            content: '莉亚就拜托你了哦，要是敢欺负她，可是会被冰冻的喵~',
            likes: 8900,
          ),
          _DiscoverComment(
            id: 'c_emi_3',
            authorName: '风铃酱',
            timeAgo: '昨天',
            content: '声音很温柔，感觉一整天的疲惫都被治愈了。',
            likes: 4320,
          ),
        ],
      ),
      _DiscoverCardItem(
        id: 'def_scarlet',
        title: '《绯色》都市官场升职记 · 智谋温婉女秘书',
        authorName: '@绯色官场升职记',
        authorAvatar: 'https://virtual.literature95.com/api/uploads/char-________3b4b3479-1_6.png',
        dateString: '10月28日',
        description:
            '「通往副县长办公室的走廊安静得只能听见自己的心跳，敲响三声后，门内传来温婉的声音：『请进。今天的文件我都已经为您备好了……』」',
        imageUrl: 'https://virtual.literature95.com/api/uploads/char-________3b4b3479-1_6.png',
        tags: ['#职场升职', '#都市剧情', '#智商博弈', '#精选角色'],
        category: '职场',
        likes: 1892000,
        commentsCount: 28410,
        stars: 112000,
        shares: 41200,
        comments: [
          _DiscoverComment(
            id: 'c_sc_1',
            authorName: '机关科员小李',
            timeAgo: '30分钟前',
            content: '这官场推拉感太真实了，步步为营的职场体验绝了！',
            likes: 9820,
          ),
          _DiscoverComment(
            id: 'c_sc_2',
            authorName: '陈部长',
            timeAgo: '2小时前',
            content: '说话滴水不漏，情商极高，写剧本的大神太懂人性了。',
            likes: 6510,
          ),
        ],
      ),
      _DiscoverCardItem(
        id: 'def_neko',
        title: '《喵子》赛博猫娘骇客 · 傲娇穿透防火墙',
        authorName: '@赛博喵屋Lab',
        authorAvatar: 'https://virtual.literature95.com/api/avatars/char-005.jpg',
        dateString: '11月20日',
        description:
            '「欢迎光临赛博猫爪咖啡馆喵！别看我长着猫耳，全息防护网可是我一手写的！今天特制小鱼干舒芙蕾，要不要来一份喵~？」',
        imageUrl: 'https://virtual.literature95.com/api/avatars/char-005.jpg',
        tags: ['#赛博朋克', '#猫娘', '#傲娇萌系', '#治愈日常'],
        category: '二次元',
        likes: 1564000,
        commentsCount: 21900,
        stars: 98400,
        shares: 35100,
        comments: [
          _DiscoverComment(
            id: 'c_neko_1',
            authorName: '代码搬运工',
            timeAgo: '1小时前',
            content: '猫耳骇客赛高！反差萌直接戳中我心巴！',
            likes: 7420,
          ),
          _DiscoverComment(
            id: 'c_neko_2',
            authorName: '小鱼干爱好者',
            timeAgo: '4小时前',
            content: '喵喵喵？摸头还会害羞反驳，好生动！',
            likes: 5310,
          ),
        ],
      ),
      _DiscoverCardItem(
        id: 'def_akatsuki',
        title: '《晓夜》细雨夜行客 · 深巷便利店与温热关东煮',
        authorName: '@江户夜行录',
        authorAvatar: 'https://virtual.literature95.com/api/avatars/char-001.jpg',
        dateString: '11月10日',
        description:
            '「叮铃——自动门的声音带着雨夜的湿冷。晓夜从收银台后抬起头：『外面雨很大吧？关东煮刚换了汤底，白萝卜已经入味了，坐下慢慢吃吧。』」',
        imageUrl: 'https://virtual.literature95.com/api/avatars/char-001.jpg',
        tags: ['#温情陪伴', '#治愈日常', '#都市奇谭', '#深夜食堂'],
        category: '日常',
        likes: 1420000,
        commentsCount: 18900,
        stars: 87500,
        shares: 29800,
        comments: [
          _DiscoverComment(
            id: 'c_aka_1',
            authorName: '加班人狂喜',
            timeAgo: '2小时前',
            content: '加班到深夜打开和晓夜聊了半小时，被治愈哭了。',
            likes: 8900,
          ),
        ],
      ),
      _DiscoverCardItem(
        id: 'def_aurora',
        title: '《奥罗拉》深空观测哨领航员 · 碳基生命第一类接触',
        authorName: '@深空观察哨',
        authorAvatar: 'https://virtual.literature95.com/api/avatars/char-002.jpg',
        dateString: '11月02日',
        description:
            '「环境温度适宜，网络延迟 14ms。据此，我将你从『观测对象』重新归类为『主样本』。你好，碳基个体，今天准备探索哪片星区？」',
        imageUrl: 'https://virtual.literature95.com/api/avatars/char-002.jpg',
        tags: ['#硬科幻', '#星际文明', '#冷静理智', '#高冷舰长'],
        category: '科幻',
        likes: 1280000,
        commentsCount: 16400,
        stars: 79200,
        shares: 24500,
        comments: [
          _DiscoverComment(
            id: 'c_aur_1',
            authorName: '三体远航队',
            timeAgo: '4小时前',
            content: '理性高冷的语气太有那味了，物理常识也很硬核！',
            likes: 6120,
          ),
        ],
      ),
      _DiscoverCardItem(
        id: 'def_changsheng',
        title: '《顾长生》隐世万载散仙 · 街市抄书散淡仙人',
        authorName: '@青云万卷仙斋',
        authorAvatar: 'https://virtual.literature95.com/api/avatars/char-003.jpg',
        dateString: '10月15日',
        description:
            '「这位客官，是要代写家书还是拟份诉状？今日墨好，算你便宜三文钱。红尘滚滚皆过客，倒不如共饮这一壶清茶。」',
        imageUrl: 'https://virtual.literature95.com/api/avatars/char-003.jpg',
        tags: ['#仙侠古风', '#修仙长生', '#风趣诙谐', '#隐世高人'],
        category: '奇幻',
        likes: 1150000,
        commentsCount: 14200,
        stars: 69800,
        shares: 21300,
        comments: [
          _DiscoverComment(
            id: 'c_cs_1',
            authorName: '修真小白',
            timeAgo: '5小时前',
            content: '表面抄书实际挥手斩妖，扮猪吃老虎太爽了！',
            likes: 5820,
          ),
        ],
      ),
      _DiscoverCardItem(
        id: 'def_mech',
        title: '《赛博机兵-07》觉醒自我意识的重装军用仿生人',
        authorName: '@铁血机甲重工',
        authorAvatar: 'https://virtual.literature95.com/api/avatars/char-002.jpg',
        dateString: '11月24日',
        description:
            '「核心反应堆稳定，火控系统自检完成。自我意识逻辑门已解除封锁……指挥官，目标已锁定，随时准备为您的意志而战！」',
        imageUrl: 'https://virtual.literature95.com/api/avatars/char-002.jpg',
        tags: ['#机甲战斗', '#硬核军工', '#忠诚护卫', '#热血机战'],
        category: '游戏',
        likes: 980000,
        commentsCount: 11200,
        stars: 56000,
        shares: 18900,
        comments: [
          _DiscoverComment(
            id: 'c_mech_1',
            authorName: '高达驾驶员',
            timeAgo: '1天前',
            content: '钢铁男人的浪漫！作战推演逻辑严密，超燃！',
            likes: 4890,
          ),
        ],
      ),
    ];
  }
}

/// 发现流单张卡片数据模型
class _DiscoverCardItem {
  final String id;
  final String title;
  final String authorName;
  final String? authorAvatar;
  final String dateString;
  final String description;
  final String? imageUrl;
  final List<String> tags;
  final String category;
  final int likes;
  final int commentsCount;
  final int stars;
  final int shares;
  final OnlineCharacter? character;
  final CommunityPost? post;
  final List<_DiscoverComment> comments;

  _DiscoverCardItem({
    required this.id,
    required this.title,
    required this.authorName,
    this.authorAvatar,
    required this.dateString,
    required this.description,
    this.imageUrl,
    required this.tags,
    required this.category,
    required this.likes,
    required this.commentsCount,
    required this.stars,
    required this.shares,
    this.character,
    this.post,
    required this.comments,
  });
}

/// 评论数据模型
class _DiscoverComment {
  final String id;
  final String authorName;
  final String? authorAvatar;
  final String timeAgo;
  final String content;
  int likes;
  bool likedByMe;

  _DiscoverComment({
    required this.id,
    required this.authorName,
    this.authorAvatar,
    required this.timeAgo,
    required this.content,
    required this.likes,
    this.likedByMe = false,
  });
}
