import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/community_post.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/community_api_service.dart';
import 'desktop_theme.dart';

/// 桌面端社区发现视图 (DesktopDiscoverView)
///
/// 采用现代桌面级多列卡片信息流，带多维分类筛选、即时动态发布、
/// 点赞/转发动效以及右侧平滑滑出的评论对话抽屉 (Slide-over Drawer)。
class DesktopDiscoverView extends StatefulWidget {
  final List<CommunityPost>? initialPosts;

  const DesktopDiscoverView({
    super.key,
    this.initialPosts,
  });

  @override
  State<DesktopDiscoverView> createState() => _DesktopDiscoverViewState();
}

class _DesktopDiscoverViewState extends State<DesktopDiscoverView> {
  final CommunityApiService _api = CommunityApiService();
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _commentCtrl = TextEditingController();

  List<CommunityPost> _posts = [];
  bool _loading = false;
  String? _error;

  String _searchQuery = '';
  String _selectedCategory = '全部';
  CommunityPost? _activeCommentPost;
  List<Comment> _comments = [];
  bool _loadingComments = false;

  static const List<String> _categories = [
    '全部',
    '综合',
    '二次元',
    '奇幻',
    '科幻',
    '日常',
    '游戏',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialPosts != null) {
      _posts = List.from(widget.initialPosts!);
    } else {
      _loadPosts();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadPosts() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final backend = context.read<SettingsProvider>().backendBaseUrl;
    final token = context.read<AuthProvider>().token;

    try {
      final res = await _api.getPosts(backend, token: token);
      if (!mounted) return;
      setState(() {
        _posts = res;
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

  Future<void> _handleToggleLike(CommunityPost post) async {
    final backend = context.read<SettingsProvider>().backendBaseUrl;
    final token = context.read<AuthProvider>().token;

    final idx = _posts.indexWhere((p) => p.id == post.id);
    if (idx < 0) return;

    final newLiked = !post.likedByMe;
    final newCount = newLiked ? post.likes + 1 : (post.likes > 0 ? post.likes - 1 : 0);

    setState(() {
      _posts[idx] = post.copyWith(
        likedByMe: newLiked,
        likes: newCount,
      );
    });

    if (token != null && token.isNotEmpty) {
      try {
        await _api.toggleLike(backend, token, post.id);
      } catch (_) {
        // 静默恢复或保留乐观更新
      }
    }
  }

  Future<void> _openCommentDrawer(CommunityPost post) async {
    setState(() {
      _activeCommentPost = post;
      _loadingComments = true;
      _comments = [];
    });

    final backend = context.read<SettingsProvider>().backendBaseUrl;
    try {
      final comments = await _api.getComments(backend, post.id);
      if (!mounted) return;
      setState(() {
        _comments = comments;
        _loadingComments = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingComments = false);
    }
  }

  Future<void> _submitComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty || _activeCommentPost == null) return;

    final backend = context.read<SettingsProvider>().backendBaseUrl;
    final auth = context.read<AuthProvider>();
    final token = auth.token;

    if (token == null || token.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先登录账号后再发表评论')),
      );
      return;
    }

    try {
      final newC = await _api.addComment(
        backend,
        token,
        _activeCommentPost!.id,
        text,
      );
      _commentCtrl.clear();
      if (!mounted) return;
      setState(() {
        _comments.insert(0, newC);
        final idx = _posts.indexWhere((p) => p.id == _activeCommentPost!.id);
        if (idx >= 0) {
          _posts[idx] = _posts[idx].copyWith(comments: _posts[idx].comments + 1);
        }
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('发表评论失败: $e')),
      );
    }
  }

  void _showComposeDialog() {
    final titleCtrl = TextEditingController();
    final contentCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E222B) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
          ),
          title: Row(
            children: [
              const Icon(Icons.edit_note_rounded,
                  color: DesktopTokens.accentElectricPurple),
              const SizedBox(width: 8),
              Text(
                '发布新动态',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: '动态标题',
                    hintText: '写一个引人注目的标题...',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: contentCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: '动态正文',
                    hintText: '分享你的角色卡、故事或探索心得...',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: DesktopTokens.accentElectricPurple,
              ),
              onPressed: () async {
                final title = titleCtrl.text.trim();
                final content = contentCtrl.text.trim();
                if (title.isEmpty) return;

                Navigator.of(ctx).pop();
                final backend = context.read<SettingsProvider>().backendBaseUrl;
                final auth = context.read<AuthProvider>();
                final token = auth.token;

                if (token == null || token.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('请先登录后再发布动态')),
                  );
                  return;
                }

                try {
                  final created = await _api.createPost(
                    backend,
                    token,
                    title: title,
                    content: content,
                    type: 'text',
                  );
                  if (!mounted) return;
                  setState(() => _posts.insert(0, created));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('动态发布成功！')),
                  );
                } catch (e) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('发布失败: $e')),
                  );
                }
              },
              child: const Text('发布'),
            ),
          ],
        );
      },
    );
  }

  List<CommunityPost> _getFilteredPosts() {
    return _posts.where((p) {
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchTitle = p.title.toLowerCase().contains(q);
        final matchContent = p.content.toLowerCase().contains(q);
        final matchAuthor = p.author.name.toLowerCase().contains(q);
        if (!matchTitle && !matchContent && !matchAuthor) return false;
      }
      if (_selectedCategory != '全部') {
        if (p.community != _selectedCategory &&
            !p.tags.contains(_selectedCategory)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      color: DesktopTheme.canvasBg(context),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── 左侧主体：顶部操作栏与多列瀑布流 ──
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildTopFilterBar(context, isDark),
                Expanded(
                  child: _loading
                      ? const Center(
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : _error != null
                          ? _buildErrorState(isDark)
                          : _buildPostsGrid(context, isDark),
                ),
              ],
            ),
          ),

          // ── 右侧：平滑滑出的评论抽屉 ──
          if (_activeCommentPost != null) _buildCommentDrawer(context, isDark),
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '社区发现',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(width: DesktopTokens.space20),

              // 搜索输入框
              Expanded(
                child: Container(
                  height: 36,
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
                      fontSize: 12.5,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    decoration: InputDecoration(
                      hintText: '搜索社区动态、话题或创作者...',
                      hintStyle: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white38 : Colors.black38,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: 16,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 14),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    onChanged: (val) =>
                        setState(() => _searchQuery = val.trim()),
                  ),
                ),
              ),

              const SizedBox(width: DesktopTokens.space16),

              // 发布动态按钮
              ElevatedButton.icon(
                onPressed: _showComposeDialog,
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('发布动态'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: DesktopTokens.accentElectricPurple,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.circular(DesktopTokens.radiusM),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: DesktopTokens.space12),

          // 分类标签胶囊条
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _categories.map((cat) {
                final isSelected = _selectedCategory == cat;
                return Padding(
                  padding: const EdgeInsets.only(right: DesktopTokens.space8),
                  child: InkWell(
                    borderRadius:
                        BorderRadius.circular(DesktopTokens.radiusPill),
                    onTap: () => setState(() => _selectedCategory = cat),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? DesktopTokens.accentElectricPurple
                            : (isDark
                                ? const Color(0xFF1E222B)
                                : const Color(0xFFE2E8F0)),
                        borderRadius:
                            BorderRadius.circular(DesktopTokens.radiusPill),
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
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPostsGrid(BuildContext context, bool isDark) {
    final filtered = _getFilteredPosts();
    if (filtered.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.dynamic_feed_rounded,
              size: 48,
              color: isDark ? Colors.white24 : Colors.black26,
            ),
            const SizedBox(height: DesktopTokens.space12),
            Text(
              '当前分类暂无动态',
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
        final crossAxisCount = constraints.maxWidth > 1200 ? 3 : 2;
        return GridView.builder(
          padding: const EdgeInsets.all(DesktopTokens.space20),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: DesktopTokens.space16,
            mainAxisSpacing: DesktopTokens.space16,
            childAspectRatio: 1.15,
          ),
          itemCount: filtered.length,
          itemBuilder: (context, index) {
            final post = filtered[index];
            return _buildPostCard(context, post, isDark);
          },
        );
      },
    );
  }

  Widget _buildPostCard(
      BuildContext context, CommunityPost post, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF181B22) : Colors.white,
        borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
        border: Border.all(color: DesktopTheme.borderColor(context)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(DesktopTokens.space16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 作者行
            Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: DesktopTokens.accentElectricPurple
                      .withValues(alpha: 0.2),
                  backgroundImage: post.author.avatarUrl != null
                      ? NetworkImage(post.author.avatarUrl!)
                      : null,
                  child: post.author.avatarUrl == null
                      ? Text(
                          post.author.name.isNotEmpty
                              ? post.author.name[0]
                              : '?',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: DesktopTokens.accentElectricPurple,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: DesktopTokens.space10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.author.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      Text(
                        post.timeAgo.isNotEmpty ? post.timeAgo : '刚刚',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: isDark ? Colors.white38 : Colors.black38,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: DesktopTokens.space10),

            // 标题与正文
            Text(
              post.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: Text(
                post.content,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.45,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
            ),

            // 底部互动操作行
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    // 点赞按钮
                    InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: () => _handleToggleLike(post),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 4),
                        child: Row(
                          children: [
                            Icon(
                              post.likedByMe
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              size: 15,
                              color: post.likedByMe
                                  ? Colors.redAccent
                                  : (isDark ? Colors.white38 : Colors.black38),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${post.likes}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: isDark ? Colors.white54 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(width: DesktopTokens.space12),

                    // 评论抽屉触发按钮
                    InkWell(
                      borderRadius: BorderRadius.circular(4),
                      onTap: () => _openCommentDrawer(post),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 4),
                        child: Row(
                          children: [
                            Icon(
                              Icons.chat_bubble_outline_rounded,
                              size: 14,
                              color: isDark ? Colors.white38 : Colors.black38,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${post.comments}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: isDark ? Colors.white54 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                if (post.community.isNotEmpty)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1E222B)
                          : const Color(0xFFF1F5F9),
                      borderRadius:
                          BorderRadius.circular(DesktopTokens.radiusPill),
                    ),
                    child: Text(
                      '#${post.community}',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCommentDrawer(BuildContext context, bool isDark) {
    final post = _activeCommentPost!;

    return Container(
      width: 380,
      decoration: BoxDecoration(
        color: DesktopTheme.sidebarBg(context),
        border: Border(
          left: BorderSide(
            color: DesktopTheme.borderColor(context),
            width: 1,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 抽屉头部
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: DesktopTokens.space16,
              vertical: DesktopTokens.space12,
            ),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: DesktopTheme.borderColor(context),
                  width: 1,
                ),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.chat_rounded,
                        size: 16, color: DesktopTokens.accentElectricPurple),
                    const SizedBox(width: 8),
                    Text(
                      '评论 (${post.comments})',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => setState(() => _activeCommentPost = null),
                ),
              ],
            ),
          ),

          // 帖子简报
          Container(
            padding: const EdgeInsets.all(DesktopTokens.space12),
            color: isDark ? const Color(0xFF181B22) : const Color(0xFFF8FAFC),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundImage: post.author.avatarUrl != null
                      ? NetworkImage(post.author.avatarUrl!)
                      : null,
                  child: post.author.avatarUrl == null
                      ? Text(post.author.name[0],
                          style: const TextStyle(fontSize: 10))
                      : null,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    post.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 评论列表
          Expanded(
            child: _loadingComments
                ? const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : _comments.isEmpty
                    ? Center(
                        child: Text(
                          '暂无评论，留下第一条留言吧',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.white38 : Colors.black38,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(DesktopTokens.space16),
                        itemCount: _comments.length,
                        separatorBuilder: (_, __) =>
                            const Divider(height: DesktopTokens.space16),
                        itemBuilder: (context, index) {
                          final c = _comments[index];
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                radius: 12,
                                backgroundImage: c.author.avatarUrl != null
                                    ? NetworkImage(c.author.avatarUrl!)
                                    : null,
                                child: c.author.avatarUrl == null
                                    ? Text(
                                        c.author.name.isNotEmpty
                                            ? c.author.name[0]
                                            : '?',
                                        style: const TextStyle(fontSize: 10),
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c.author.name,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      c.content,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.black87,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
          ),

          // 底部输入框
          Container(
            padding: const EdgeInsets.all(DesktopTokens.space12),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: DesktopTheme.borderColor(context),
                  width: 1,
                ),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 36,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1E222B)
                          : const Color(0xFFF1F5F9),
                      borderRadius:
                          BorderRadius.circular(DesktopTokens.radiusCard),
                      border:
                          Border.all(color: DesktopTheme.borderColor(context)),
                    ),
                    child: TextField(
                      controller: _commentCtrl,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      decoration: const InputDecoration(
                        hintText: '写下你的评论...',
                        border: InputBorder.none,
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.send_rounded,
                      size: 18, color: DesktopTokens.accentElectricPurple),
                  onPressed: _submitComment,
                ),
              ],
            ),
          ),
        ],
      ),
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
            '加载社区动态失败',
            style: TextStyle(
              fontSize: 14,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: DesktopTokens.space16),
          ElevatedButton.icon(
            onPressed: _loadPosts,
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('重新加载'),
          ),
        ],
      ),
    );
  }
}
