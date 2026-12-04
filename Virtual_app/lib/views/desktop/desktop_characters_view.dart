// ignore_for_file: deprecated_member_use

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/character.dart';
import '../../providers/character_provider.dart';
import '../../providers/chat_provider.dart';

/// 桌面端专属角色库视图 (DesktopCharactersView)
///
/// 严格对标现代桌面客户端标准：
/// - 顶栏：分类过滤 Tabs (全部 / 原创 / 热门 / 二次元 / 现代 / 历史 / 游戏 / 收藏)、搜索框、新建与导入角色
/// - 核心展示区：3:4 比例角色立绘卡片网格，鼠标 Hover 沉浸式浮起交互
/// - 交互行为：【核心逻辑】点击任意角色卡片，直接进入对话；提供快捷编辑与管理菜单
class DesktopCharactersView extends StatefulWidget {
  final String? initialCharacterId;

  const DesktopCharactersView({
    super.key,
    this.initialCharacterId,
  });

  @override
  State<DesktopCharactersView> createState() => _DesktopCharactersViewState();
}

class _DesktopCharactersViewState extends State<DesktopCharactersView> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _selectedCategory = '全部';

  static const List<String> _categories = [
    '全部',
    '原创',
    '热门',
    '二次元',
    '现代',
    '历史',
    '游戏',
    '收藏',
  ];

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      setState(() {
        _searchQuery = _searchCtrl.text.trim().toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  /// 点击角色卡片，直接开启或进入对话会话
  Future<void> _enterCharacterChat(Character character) async {
    final chatProv = context.read<ChatProvider>();
    
    // 若已有与该角色的会话，直接恢复最新一次会话
    var conv = chatProv.latestConversationOf(character.id);
    conv ??= await chatProv.createConversation(
        characterId: character.id,
        title: character.name,
      );

    if (!mounted) return;
    context.go('/chat/${conv.id}');
  }

  List<Character> _filterCharacters(List<Character> all) {
    var list = all;

    // 1. 搜索过滤
    if (_searchQuery.isNotEmpty) {
      list = list.where((c) {
        final matchName = c.name.toLowerCase().contains(_searchQuery);
        final matchNick = (c.nickname ?? '').toLowerCase().contains(_searchQuery);
        final matchDesc = (c.description ?? '').toLowerCase().contains(_searchQuery);
        final matchTag = c.tags.any((t) => t.toLowerCase().contains(_searchQuery));
        return matchName || matchNick || matchDesc || matchTag;
      }).toList();
    }

    // 2. 分类过滤
    if (_selectedCategory == '全部') {
      return list;
    } else if (_selectedCategory == '收藏') {
      // 过滤收藏标签或属性
      return list.where((c) => c.tags.contains('收藏')).toList();
    } else {
      return list.where((c) {
        return c.tags.any((t) => t.contains(_selectedCategory)) ||
            (c.description ?? '').contains(_selectedCategory);
      }).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final charProv = context.watch<CharacterProvider>();
    final allCharacters = charProv.characters;
    final filtered = _filterCharacters(allCharacters);

    return Container(
      color: const Color(0xFF000000),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── 1. 角色库顶栏操作区（标题 + 搜索 + 分类 Tabs + 动作按钮） ──
          _buildHeaderBar(context, allCharacters.length),

          // ── 2. 角色卡片网格列表 ──
          Expanded(
            child: filtered.isEmpty
                ? _buildEmptyState(context, allCharacters.isEmpty)
                : _buildCharacterGrid(context, filtered),
          ),
        ],
      ),
    );
  }

  /// 顶栏操作区
  Widget _buildHeaderBar(BuildContext context, int totalCount) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
      decoration: const BoxDecoration(
        color: Color(0xFF000000),
        border: Border(
          bottom: BorderSide(color: Color(0xFF1E1E1E), width: 1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 第一行：标题 + 总数角标 + 搜索栏 + 新建/导入按钮
          Row(
            children: [
              // 标题与数量
              const Text(
                '角色库',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFEDEDED),
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1A1A),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF2C2C2C)),
                ),
                child: Text(
                  '$totalCount',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF888888),
                  ),
                ),
              ),
              const SizedBox(width: 24),

              // 搜索框
              Expanded(
                child: Container(
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFF121212),
                    borderRadius: BorderRadius.circular(19),
                    border: Border.all(color: const Color(0xFF242424)),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.search_rounded,
                        size: 18,
                        color: Color(0xFF777777),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFFEDEDED),
                          ),
                          decoration: const InputDecoration(
                            hintText: '搜索角色名称、外号、设定或标签…',
                            hintStyle: TextStyle(
                              fontSize: 13,
                              color: Color(0xFF555555),
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      if (_searchCtrl.text.isNotEmpty)
                        GestureDetector(
                          onTap: () => _searchCtrl.clear(),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: Color(0xFF777777),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),

              // 右侧快捷按钮：新建角色 & 导入
              OutlinedButton.icon(
                icon: const Icon(Icons.file_upload_outlined, size: 16),
                label: const Text('导入角色卡'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFCCCCCC),
                  side: const BorderSide(color: Color(0xFF333333)),
                  backgroundColor: const Color(0xFF141414),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                ),
                onPressed: () => _showImportCardDialog(context),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('新建角色'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF20D5EC),
                  foregroundColor: Colors.black,
                  textStyle: const TextStyle(fontWeight: FontWeight.w600),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
                onPressed: () => context.push('/character/new'),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // 第二行：分类 Tab 栏
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _categories.map((cat) {
                final isSelected = cat == _selectedCategory;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => setState(() => _selectedCategory = cat),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0x2420D5EC)
                              : const Color(0x0AFFFFFF),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isSelected
                                ? const Color(0xFF20D5EC)
                                : const Color(0xFF222222),
                            width: 1,
                          ),
                        ),
                        child: Text(
                          cat,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight:
                                isSelected ? FontWeight.w600 : FontWeight.w400,
                            color: isSelected
                                ? const Color(0xFF20D5EC)
                                : const Color(0xFFA0A0A0),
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

  /// 角色卡片网格
  Widget _buildCharacterGrid(BuildContext context, List<Character> characters) {
    return GridView.builder(
      padding: const EdgeInsets.all(24),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 230,
        mainAxisSpacing: 20,
        crossAxisSpacing: 20,
        childAspectRatio: 0.60, // 3:4 比例加上文本区域
      ),
      itemCount: characters.length,
      itemBuilder: (context, index) {
        final character = characters[index];
        return _CharacterCardItem(
          character: character,
          onTap: () => _enterCharacterChat(character),
          onEdit: () => context.push('/character/${character.id}/edit'),
          onDelete: () => _confirmDeleteCharacter(context, character),
        );
      },
    );
  }

  /// 空状态提示
  Widget _buildEmptyState(BuildContext context, bool isTotalEmpty) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF141414),
              border: Border.all(color: const Color(0xFF282828)),
            ),
            child: const Icon(
              Icons.face_retouching_natural_rounded,
              size: 36,
              color: Color(0xFF555555),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            isTotalEmpty ? '角色库暂无角色' : '未找到匹配的角色',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFFCCCCCC),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isTotalEmpty
                ? '立即创建您的专属 AI 伙伴，或前往广场发现优质角色卡'
                : '请尝试更换搜索关键字或切换分类标签',
            style: const TextStyle(
              fontSize: 13,
              color: Color(0xFF777777),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.explore_outlined, size: 16),
                label: const Text('发现角色广场'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF20D5EC),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
                onPressed: () => context.go('/home'),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('新建自定义角色'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFF333333)),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
                onPressed: () => context.push('/character/new'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 导入角色卡对话框
  void _showImportCardDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161616),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFF2C2C2C)),
        ),
        title: const Text('导入角色卡', style: TextStyle(color: Colors.white)),
        content: const Text(
          '支持 Tavern / Character.AI / JSON 格式角色卡文件。\n您可以直接从文件管理器拖入文件或点击选择。',
          style: TextStyle(color: Color(0xFFA0A0A0), fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消', style: TextStyle(color: Color(0xFF888888))),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF20D5EC),
              foregroundColor: Colors.black,
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('已准备导入，请选择角色卡文件')),
              );
            },
            child: const Text('选择文件'),
          ),
        ],
      ),
    );
  }

  /// 确认删除角色
  Future<void> _confirmDeleteCharacter(
      BuildContext context, Character character) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF181818),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFF2C2C2C)),
        ),
        title: Text('删除角色「${character.name}」？',
            style: const TextStyle(color: Colors.white, fontSize: 16)),
        content: const Text(
          '删除后角色数据与本地人设将无法恢复，已产生的聊天历史记录仍将保留。',
          style: TextStyle(color: Color(0xFFA0A0A0), fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消', style: TextStyle(color: Color(0xFF888888))),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFE5484D),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认删除'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      await context.read<CharacterProvider>().deleteCharacter(character.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已删除角色「${character.name}」')),
        );
      }
    }
  }
}

/// 3:4 比例角色立绘卡片（支持鼠标 Hover 浮起与直接点击进入对话）
class _CharacterCardItem extends StatefulWidget {
  final Character character;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _CharacterCardItem({
    required this.character,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<_CharacterCardItem> createState() => _CharacterCardItemState();
}

class _CharacterCardItemState extends State<_CharacterCardItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.character;
    final avatar = c.avatarPath;
    final tags = c.tags;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          transform: Matrix4.translationValues(0, _isHovered ? -4 : 0, 0),
          decoration: BoxDecoration(
            color: const Color(0xFF0D0D0D),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _isHovered
                  ? const Color(0xFF20D5EC).withValues(alpha: 0.6)
                  : const Color(0xFF1E1E1E),
              width: 1,
            ),
            boxShadow: _isHovered
                ? [
                    BoxShadow(
                      color: const Color(0xFF20D5EC).withValues(alpha: 0.12),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ]
                : [],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── 角色立绘封面 ──
                Expanded(
                  flex: 10,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // 立绘图片
                      if (avatar != null && avatar.isNotEmpty)
                        _buildAvatarImage(avatar)
                      else
                        Container(
                          color: const Color(0xFF181818),
                          child: Center(
                            child: Text(
                              c.name.isNotEmpty ? c.name[0] : '?',
                              style: const TextStyle(
                                fontSize: 36,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF444444),
                              ),
                            ),
                          ),
                        ),

                      // 底部渐变暗部蒙版
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: const [0.5, 0.85, 1.0],
                              colors: [
                                Colors.transparent,
                                const Color(0xFF0D0D0D).withValues(alpha: 0.7),
                                const Color(0xFF0D0D0D),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // 顶部管理快捷操作（仅在 Hover 时显现）
                      if (_isHovered)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildMiniIconButton(
                                icon: Icons.edit_outlined,
                                tooltip: '编辑角色',
                                onTap: widget.onEdit,
                              ),
                              const SizedBox(width: 6),
                              _buildMiniIconButton(
                                icon: Icons.delete_outline_rounded,
                                tooltip: '删除角色',
                                isDanger: true,
                                onTap: widget.onDelete,
                              ),
                            ],
                          ),
                        ),

                      // 封面内部浮动标签
                      if (tags.isNotEmpty)
                        Positioned(
                          bottom: 6,
                          left: 10,
                          right: 10,
                          child: Row(
                            children: tags.take(2).map((tag) {
                              return Container(
                                margin: const EdgeInsets.only(right: 6),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.15)),
                                ),
                                child: Text(
                                  tag,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: Color(0xFFCCCCCC),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                    ],
                  ),
                ),

                // ── 角色名称与简介 ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 名字与进入对话指示器
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              c.name,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFEDEDED),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          AnimatedOpacity(
                            duration: const Duration(milliseconds: 150),
                            opacity: _isHovered ? 1.0 : 0.3,
                            child: const Icon(
                              Icons.chat_bubble_outline_rounded,
                              size: 14,
                              color: Color(0xFF20D5EC),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        c.description?.isNotEmpty == true
                            ? c.description!
                            : (c.firstMessage?.isNotEmpty == true
                                ? c.firstMessage!
                                : '点击立即与 ${c.name} 开启沉浸式对话'),
                        style: const TextStyle(
                          fontSize: 11.5,
                          height: 1.35,
                          color: Color(0xFF777777),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAvatarImage(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return Image.network(
        path,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _buildFallback(),
      );
    } else if (path.startsWith('assets/')) {
      return Image.asset(
        path,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _buildFallback(),
      );
    } else {
      final file = File(path);
      if (file.existsSync()) {
        return Image.file(
          file,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildFallback(),
        );
      }
      return _buildFallback();
    }
  }

  Widget _buildFallback() {
    return Container(
      color: const Color(0xFF1A1A1A),
      child: const Center(
        child: Icon(Icons.person, size: 36, color: Color(0xFF444444)),
      ),
    );
  }

  Widget _buildMiniIconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool isDanger = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.7),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(
              icon,
              size: 14,
              color: isDanger ? const Color(0xFFE5484D) : Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}
