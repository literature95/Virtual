import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../data/app_database.dart';
import '../../models/character.dart';
import '../../models/lorebook.dart';
import '../../models/persona.dart';
import '../../providers/character_provider.dart';
import '../../providers/chat_provider.dart';
import 'components/desktop_context_menu.dart';
import 'desktop_theme.dart';

/// 桌面端主从角色工坊视图 (DesktopCharactersView)
///
/// 遵循桌面 Master-Detail 架构：
/// - 左侧 (340px)：搜索过滤、标签分类、快速卡片列表、批量操作与新建
/// - 右侧 (自适应 Flex)：多 Tab 角色工坊检查器 (人设/开场白/世界书/高级元数据)，
///   支持 Ctrl+S 快速保存、Dirty Guard 离开保护与即时启动对话。
class DesktopCharactersView extends StatefulWidget {
  final String? initialCharacterId;

  const DesktopCharactersView({
    super.key,
    this.initialCharacterId,
  });

  @override
  State<DesktopCharactersView> createState() => _DesktopCharactersViewState();
}

class _DesktopCharactersViewState extends State<DesktopCharactersView>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchCtrl = TextEditingController();
  late TabController _tabController;

  String _searchQuery = '';
  String _selectedFilter = '全部';
  Character? _selectedCharacter;
  bool _isDirty = false;

  // 编辑器表单控制器
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _nicknameCtrl = TextEditingController();
  final TextEditingController _descriptionCtrl = TextEditingController();
  final TextEditingController _personalityCtrl = TextEditingController();
  final TextEditingController _scenarioCtrl = TextEditingController();
  final TextEditingController _systemPromptCtrl = TextEditingController();
  final TextEditingController _firstMessageCtrl = TextEditingController();
  final TextEditingController _thoughtPatternCtrl = TextEditingController();
  final TextEditingController _tagsCtrl = TextEditingController();
  final TextEditingController _postHistoryCtrl = TextEditingController();
  final TextEditingController _creatorNotesCtrl = TextEditingController();
  final TextEditingController _creatorCtrl = TextEditingController();
  final TextEditingController _versionCtrl = TextEditingController();

  String? _selectedLorebookId;
  String? _selectedPersonaId;

  List<Lorebook> _lorebooks = const [];
  List<Persona> _personas = const [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadAuxiliaryData();
      final charProv = context.read<CharacterProvider>();
      if (charProv.characters.isNotEmpty) {
        if (widget.initialCharacterId != null) {
          final target = charProv.findById(widget.initialCharacterId!);
          if (target != null) {
            _selectCharacter(target);
            return;
          }
        }
        _selectCharacter(charProv.characters.first);
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _tabController.dispose();
    _nameCtrl.dispose();
    _nicknameCtrl.dispose();
    _descriptionCtrl.dispose();
    _personalityCtrl.dispose();
    _scenarioCtrl.dispose();
    _systemPromptCtrl.dispose();
    _firstMessageCtrl.dispose();
    _thoughtPatternCtrl.dispose();
    _tagsCtrl.dispose();
    _postHistoryCtrl.dispose();
    _creatorNotesCtrl.dispose();
    _creatorCtrl.dispose();
    _versionCtrl.dispose();
    super.dispose();
  }

  void _loadAuxiliaryData() {
    final db = context.read<AppDatabase>();
    setState(() {
      _lorebooks = db.getLorebooks();
      _personas = db.getPersonas();
    });
  }

  void _markDirty() {
    if (!_isDirty) {
      setState(() => _isDirty = true);
    }
  }

  void _selectCharacter(Character c) {
    _selectedCharacter = c;
    _nameCtrl.text = c.name;
    _nicknameCtrl.text = c.nickname ?? '';
    _descriptionCtrl.text = c.description ?? '';
    _personalityCtrl.text = c.personality ?? '';
    _scenarioCtrl.text = c.scenario ?? '';
    _systemPromptCtrl.text = c.systemPrompt ?? '';
    _firstMessageCtrl.text = c.firstMessage ?? '';
    _thoughtPatternCtrl.text = c.thoughtPattern ?? '';
    _tagsCtrl.text = c.tags.join(', ');
    _postHistoryCtrl.text = c.postHistoryInstructions ?? '';
    _creatorNotesCtrl.text = c.creatorNotes ?? '';
    _creatorCtrl.text = c.creator ?? '';
    _versionCtrl.text = c.characterVersion ?? '1.0.0';
    _selectedLorebookId = c.lorebookId;
    _selectedPersonaId = c.personaId;
    _isDirty = false;
    setState(() {});
  }

  Future<bool> _confirmDiscardChanges() async {
    if (!_isDirty) return true;
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('放弃未保存的修改？'),
        content: const Text('当前角色有未保存的设定变更，离开后变更将会丢失。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: DesktopTokens.statusDanger,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('放弃修改'),
          ),
        ],
      ),
    );
    return res ?? false;
  }

  Future<void> _handleCharacterItemTap(Character c) async {
    if (_selectedCharacter?.id == c.id) return;
    if (_isDirty) {
      final canProceed = await _confirmDiscardChanges();
      if (!canProceed) return;
    }
    _selectCharacter(c);
  }

  Future<void> _handleNewCharacter() async {
    if (_isDirty) {
      final canProceed = await _confirmDiscardChanges();
      if (!canProceed) return;
    }
    final charProv = context.read<CharacterProvider>();
    final newChar = await charProv.createCharacter(
      name: '新角色',
      description: '角色人设简要描述',
      firstMessage: '你好！我是新角色。',
    );
    _selectCharacter(newChar);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('已创建新角色，请在右侧工坊进行详细设定'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _saveCurrentCharacter() async {
    if (_selectedCharacter == null) return;
    final charProv = context.read<CharacterProvider>();
    final parsedTags = _tagsCtrl.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final updated = _selectedCharacter!.copyWith(
      name: _nameCtrl.text.trim().isNotEmpty ? _nameCtrl.text.trim() : '未命名角色',
      nickname: _nicknameCtrl.text.trim(),
      description: _descriptionCtrl.text.trim(),
      personality: _personalityCtrl.text.trim(),
      scenario: _scenarioCtrl.text.trim(),
      systemPrompt: _systemPromptCtrl.text.trim(),
      firstMessage: _firstMessageCtrl.text.trim(),
      thoughtPattern: _thoughtPatternCtrl.text.trim(),
      tags: parsedTags,
      postHistoryInstructions: _postHistoryCtrl.text.trim(),
      creatorNotes: _creatorNotesCtrl.text.trim(),
      creator: _creatorCtrl.text.trim(),
      characterVersion: _versionCtrl.text.trim(),
      lorebookId: _selectedLorebookId,
      personaId: _selectedPersonaId,
      updatedAt: DateTime.now(),
    );

    await charProv.updateCharacter(updated);
    _selectedCharacter = updated;
    setState(() => _isDirty = false);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('角色「${updated.name}」已保存 (Ctrl+S)'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _handleStartChat() async {
    if (_selectedCharacter == null) return;
    if (_isDirty) {
      await _saveCurrentCharacter();
    }
    if (!mounted) return;
    final chatProv = context.read<ChatProvider>();
    final conv = await chatProv.createConversation(
      characterId: _selectedCharacter!.id,
    );
    if (!mounted) return;
    context.go('/chat/${conv.id}');
  }

  void _handleExportJson() {
    if (_selectedCharacter == null) return;
    final jsonStr = const JsonEncoder.withIndent('  ')
        .convert(_selectedCharacter!.toJson());
    Clipboard.setData(ClipboardData(text: jsonStr));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('已复制角色 CCv3 JSON 数据至剪贴板'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _handleDeleteCharacter(Character c) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('确认删除角色「${c.name}」？'),
        content: const Text('删除后该角色的本地人设与历史设置将无法恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: DesktopTokens.statusDanger,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final charProv = context.read<CharacterProvider>();
      await charProv.deleteCharacter(c.id);
      if (_selectedCharacter?.id == c.id) {
        final remaining = charProv.characters;
        if (remaining.isNotEmpty) {
          _selectCharacter(remaining.first);
        } else {
          setState(() {
            _selectedCharacter = null;
            _isDirty = false;
          });
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final charProv = context.watch<CharacterProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    var characters = charProv.characters;
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      characters = characters.where((c) {
        final matchName = c.name.toLowerCase().contains(q);
        final matchDesc = (c.description ?? '').toLowerCase().contains(q);
        final matchTags = c.tags.any((t) => t.toLowerCase().contains(q));
        return matchName || matchDesc || matchTags;
      }).toList();
    }
    if (_selectedFilter == '已收藏') {
      characters = characters.where((c) => c.isFavorite).toList();
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true):
            _saveCurrentCharacter,
      },
      child: Focus(
        autofocus: true,
        child: Container(
          color: DesktopTheme.canvasBg(context),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── 左侧栏：角色工坊主列表 (340px) ──
              SizedBox(
                width: 340,
                child: Container(
                  decoration: BoxDecoration(
                    color: DesktopTheme.sidebarBg(context),
                    border: Border(
                      right: BorderSide(
                        color: DesktopTheme.borderColor(context),
                        width: 1,
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 头部栏
                      _buildLeftHeader(context, isDark, charProv.characters.length),
                      // 搜索与过滤
                      _buildLeftSearchBar(context, isDark),
                      // 列表条目
                      Expanded(
                        child: characters.isEmpty
                            ? _buildLeftEmptyState(isDark)
                            : ListView.builder(
                                padding: const EdgeInsets.symmetric(
                                  vertical: DesktopTokens.space8,
                                  horizontal: DesktopTokens.space12,
                                ),
                                itemCount: characters.length,
                                itemBuilder: (context, index) {
                                  final c = characters[index];
                                  final isSelected =
                                      _selectedCharacter?.id == c.id;
                                  return _buildCharacterListTile(
                                      context, c, isSelected, isDark);
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ),

              // ── 右侧栏：角色设计与调整工坊 (Master-Detail Flex) ──
              Expanded(
                child: _selectedCharacter == null
                    ? _buildNoSelectionPlaceholder(isDark)
                    : _buildStudioInspector(context, isDark),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLeftHeader(BuildContext context, bool isDark, int totalCount) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        DesktopTokens.space16,
        DesktopTokens.space16,
        DesktopTokens.space12,
        DesktopTokens.space12,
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
              Text(
                '角色工坊',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(width: DesktopTokens.space8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: DesktopTokens.accentElectricPurple.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(DesktopTokens.radiusPill),
                ),
                child: Text(
                  '$totalCount',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: DesktopTokens.accentElectricPurple,
                  ),
                ),
              ),
            ],
          ),
          ElevatedButton.icon(
            onPressed: _handleNewCharacter,
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('新建角色'),
            style: ElevatedButton.styleFrom(
              backgroundColor: DesktopTokens.accentElectricPurple,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
              ),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeftSearchBar(BuildContext context, bool isDark) {
    return Padding(
      padding: const EdgeInsets.all(DesktopTokens.space12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 36,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E222B) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
              border: Border.all(color: DesktopTheme.borderColor(context)),
            ),
            child: TextField(
              controller: _searchCtrl,
              style: TextStyle(
                fontSize: 12.5,
                color: isDark ? Colors.white : Colors.black87,
              ),
              decoration: InputDecoration(
                hintText: '搜索角色名或标签...',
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
              onChanged: (val) => setState(() => _searchQuery = val.trim()),
            ),
          ),
          const SizedBox(height: DesktopTokens.space8),
          Row(
            children: [
              _buildFilterChip('全部', isDark),
              const SizedBox(width: DesktopTokens.space6),
              _buildFilterChip('已收藏', isDark),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, bool isDark) {
    final isSelected = _selectedFilter == label;
    return InkWell(
      borderRadius: BorderRadius.circular(DesktopTokens.radiusPill),
      onTap: () => setState(() => _selectedFilter = label),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
        decoration: BoxDecoration(
          color: isSelected
              ? DesktopTokens.accentElectricPurple
              : (isDark ? const Color(0xFF1E222B) : const Color(0xFFE2E8F0)),
          borderRadius: BorderRadius.circular(DesktopTokens.radiusPill),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
            color: isSelected
                ? Colors.white
                : (isDark ? Colors.white70 : Colors.black87),
          ),
        ),
      ),
    );
  }

  Widget _buildCharacterListTile(
      BuildContext context, Character c, bool isSelected, bool isDark) {
    return GestureDetector(
      onSecondaryTapUp: (details) {
        showDesktopContextMenu(
          context: context,
          position: details.globalPosition,
          items: [
            DesktopContextMenuItem(
              title: '开始对话',
              icon: Icons.chat_bubble_rounded,
              onTap: () async {
                final chatProv = context.read<ChatProvider>();
                final conv =
                    await chatProv.createConversation(characterId: c.id);
                if (!context.mounted) return;
                context.go('/chat/${conv.id}');
              },
            ),
            DesktopContextMenuItem(
              title: c.isFavorite ? '取消收藏' : '加入收藏',
              icon: c.isFavorite
                  ? Icons.star_rounded
                  : Icons.star_border_rounded,
              onTap: () {
                final charProv = context.read<CharacterProvider>();
                charProv.updateCharacter(
                  c.copyWith(isFavorite: !c.isFavorite),
                );
              },
            ),
            DesktopContextMenuItem(
              title: '导出 CCv3 JSON',
              icon: Icons.file_download_outlined,
              shortcut: 'Ctrl+E',
              onTap: () {
                final jsonStr = const JsonEncoder.withIndent('  ')
                    .convert(c.toJson());
                Clipboard.setData(ClipboardData(text: jsonStr));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('已复制「${c.name}」JSON 到剪贴板')),
                );
              },
            ),
            const DesktopContextMenuItem.divider(),
            DesktopContextMenuItem(
              title: '删除角色',
              icon: Icons.delete_outline_rounded,
              isDestructive: true,
              onTap: () => _handleDeleteCharacter(c),
            ),
          ],
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: DesktopTokens.space6),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? const Color(0xFF272138) : const Color(0xFFEDE9FE))
              : (isDark ? const Color(0xFF181B22) : Colors.white),
          borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
          border: Border.all(
            color: isSelected
                ? DesktopTokens.accentElectricPurple
                : DesktopTheme.borderColor(context),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
            onTap: () => _handleCharacterItemTap(c),
            child: Padding(
              padding: const EdgeInsets.all(DesktopTokens.space10),
              child: Row(
                children: [
                  // 头像
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: DesktopTokens.accentElectricPurple
                        .withValues(alpha: 0.2),
                    backgroundImage: (c.avatarPath != null &&
                            c.avatarPath!.isNotEmpty)
                        ? NetworkImage(c.avatarPath!)
                        : null,
                    child: (c.avatarPath == null || c.avatarPath!.isEmpty)
                        ? Text(
                            c.name.isNotEmpty ? c.name[0] : '?',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: DesktopTokens.accentElectricPurple,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(width: DesktopTokens.space10),

                  // 角色名与简介
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                c.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                            ),
                            if (c.isFavorite)
                              const Icon(
                                Icons.star_rounded,
                                size: 14,
                                color: Colors.amber,
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          (c.description != null && c.description!.isNotEmpty)
                              ? c.description!
                              : (c.firstMessage != null && c.firstMessage!.isNotEmpty)
                                  ? c.firstMessage!
                                  : '暂无设定介绍',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.white54 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLeftEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.people_outline_rounded,
            size: 40,
            color: isDark ? Colors.white24 : Colors.black26,
          ),
          const SizedBox(height: DesktopTokens.space8),
          Text(
            '未找到角色',
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoSelectionPlaceholder(bool isDark) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.psychology_outlined,
            size: 64,
            color: isDark ? Colors.white24 : Colors.black26,
          ),
          const SizedBox(height: DesktopTokens.space16),
          Text(
            '选择或新建角色开始编辑',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: DesktopTokens.space8),
          Text(
            '从左侧列表中选择一个角色卡，或点击左上方「新建角色」',
            style: TextStyle(
              fontSize: 12.5,
              color: isDark ? Colors.white38 : Colors.black45,
            ),
          ),
          const SizedBox(height: DesktopTokens.space24),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildShortcutBadge('Ctrl + S', '保存设定', isDark),
              const SizedBox(width: DesktopTokens.space16),
              _buildShortcutBadge('右键菜单', '快速操作', isDark),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildShortcutBadge(String shortcut, String desc, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E222B) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
        border: Border.all(color: DesktopTheme.borderColor(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: isDark ? Colors.white12 : Colors.black12,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              shortcut,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            desc,
            style: TextStyle(
              fontSize: 11.5,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStudioInspector(BuildContext context, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 顶部控制条：角色头图、名称、版本、Ctrl+S保存、导出与对话按钮
        _buildInspectorTopBar(context, isDark),

        // Tab 控制切换栏
        Container(
          decoration: BoxDecoration(
            color: DesktopTheme.activityBarBg(context),
            border: Border(
              bottom: BorderSide(
                color: DesktopTheme.borderColor(context),
                width: 1,
              ),
            ),
          ),
          child: TabBar(
            controller: _tabController,
            isScrollable: true,
            labelColor: DesktopTokens.accentElectricPurple,
            unselectedLabelColor: isDark ? Colors.white60 : Colors.black54,
            indicatorColor: DesktopTokens.accentElectricPurple,
            indicatorWeight: 2.5,
            labelStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
            tabs: const [
              Tab(text: '设定与人设'),
              Tab(text: '开场白与对话范例'),
              Tab(text: '世界书与关联'),
              Tab(text: '高级与元数据'),
            ],
          ),
        ),

        // Tab 内容展示区
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildTabPersonaSettings(context, isDark),
              _buildTabGreetingsAndExamples(context, isDark),
              _buildTabLorebookAndPersona(context, isDark),
              _buildTabAdvancedMetadata(context, isDark),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildInspectorTopBar(BuildContext context, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: DesktopTokens.space20,
        vertical: DesktopTokens.space12,
      ),
      decoration: BoxDecoration(
        color: DesktopTheme.sidebarBg(context),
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
          // 左侧：角色基础信息指示
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: DesktopTokens.accentElectricPurple
                    .withValues(alpha: 0.2),
                backgroundImage: (_selectedCharacter?.avatarPath != null &&
                        _selectedCharacter!.avatarPath!.isNotEmpty)
                    ? NetworkImage(_selectedCharacter!.avatarPath!)
                    : null,
                child: (_selectedCharacter?.avatarPath == null ||
                        _selectedCharacter!.avatarPath!.isEmpty)
                    ? Text(
                        _selectedCharacter!.name.isNotEmpty
                            ? _selectedCharacter!.name[0]
                            : '?',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: DesktopTokens.accentElectricPurple,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: DesktopTokens.space12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        _selectedCharacter!.name,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      if (_isDirty) ...[
                        const SizedBox(width: DesktopTokens.space8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(alpha: 0.15),
                            borderRadius:
                                BorderRadius.circular(DesktopTokens.radiusPill),
                          ),
                          child: const Text(
                            '未保存',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Colors.amber,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    'ID: ${_selectedCharacter!.id.substring(0, 8)}...',
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.white38 : Colors.black38,
                    ),
                  ),
                ],
              ),
            ],
          ),

          // 右侧：保存、导出与开启对话操作
          Row(
            children: [
              if (_isDirty)
                TextButton(
                  onPressed: () => _selectCharacter(_selectedCharacter!),
                  child: const Text('重置修改'),
                ),
              const SizedBox(width: DesktopTokens.space8),
              OutlinedButton.icon(
                onPressed: _handleExportJson,
                icon: const Icon(Icons.file_download_outlined, size: 16),
                label: const Text('导出 JSON'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: isDark ? Colors.white70 : Colors.black87,
                  side: BorderSide(color: DesktopTheme.borderColor(context)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
              ),
              const SizedBox(width: DesktopTokens.space8),
              ElevatedButton.icon(
                onPressed: _isDirty ? _saveCurrentCharacter : null,
                icon: const Icon(Icons.save_rounded, size: 16),
                label: const Text('保存 (Ctrl+S)'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: DesktopTokens.accentElectricPurple,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: isDark
                      ? const Color(0xFF2C223C)
                      : const Color(0xFFE2E8F0),
                  disabledForegroundColor: isDark
                      ? Colors.white30
                      : Colors.black26,
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
              ),
              const SizedBox(width: DesktopTokens.space8),
              ElevatedButton.icon(
                onPressed: _handleStartChat,
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: const Text('开始对话'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: DesktopTokens.accentCyan,
                  foregroundColor: const Color(0xFF0F141C),
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTabPersonaSettings(BuildContext context, bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(DesktopTokens.space24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                flex: 2,
                child: _buildTextField(
                  label: '角色名称 *',
                  hint: '角色的主要称呼，如 晓夜',
                  controller: _nameCtrl,
                  isDark: isDark,
                  onChanged: (_) => _markDirty(),
                ),
              ),
              const SizedBox(width: DesktopTokens.space16),
              Expanded(
                flex: 2,
                child: _buildTextField(
                  label: '昵称 / 简短称谓',
                  hint: '在特定场景下生效的昵称',
                  controller: _nicknameCtrl,
                  isDark: isDark,
                  onChanged: (_) => _markDirty(),
                ),
              ),
            ],
          ),
          const SizedBox(height: DesktopTokens.space16),
          _buildTextField(
            label: '一句话简介',
            hint: '简要介绍角色的身份与基本特质',
            controller: _descriptionCtrl,
            maxLines: 2,
            isDark: isDark,
            onChanged: (_) => _markDirty(),
          ),
          const SizedBox(height: DesktopTokens.space16),
          _buildTextField(
            label: '性格特点 (Personality)',
            hint: '角色的脾性、思维偏好、行为特征，如：外冷内热，逻辑清晰，不善社交...',
            controller: _personalityCtrl,
            maxLines: 3,
            isDark: isDark,
            onChanged: (_) => _markDirty(),
          ),
          const SizedBox(height: DesktopTokens.space16),
          _buildTextField(
            label: '所处情境 (Scenario)',
            hint: '故事发生的舞台背景与当前二人所处的环境状态',
            controller: _scenarioCtrl,
            maxLines: 3,
            isDark: isDark,
            onChanged: (_) => _markDirty(),
          ),
          const SizedBox(height: DesktopTokens.space16),
          _buildTextField(
            label: '系统提示词 (System Prompt)',
            hint: '注入 LLM 最前沿的元指令与行动准则',
            controller: _systemPromptCtrl,
            maxLines: 6,
            isDark: isDark,
            onChanged: (_) => _markDirty(),
            suffixBadge:
                '~${(_systemPromptCtrl.text.length / 2).round()} Tokens',
          ),
        ],
      ),
    );
  }

  Widget _buildTabGreetingsAndExamples(BuildContext context, bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(DesktopTokens.space24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTextField(
            label: '首条开场白 (First Message) *',
            hint: '启动全新对话时角色发送的第一条消息，支持 Markdown 与动作描写 *动作*',
            controller: _firstMessageCtrl,
            maxLines: 5,
            isDark: isDark,
            onChanged: (_) => _markDirty(),
          ),
          const SizedBox(height: DesktopTokens.space20),
          _buildTextField(
            label: '深度思考指令模式 (Thought Pattern)',
            hint: 'CCv3 / <think> 协议配置，如：<think>先梳理对话逻辑，再以角色的口吻回复</think>',
            controller: _thoughtPatternCtrl,
            maxLines: 4,
            isDark: isDark,
            onChanged: (_) => _markDirty(),
          ),
        ],
      ),
    );
  }

  Widget _buildTabLorebookAndPersona(BuildContext context, bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(DesktopTokens.space24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '关联世界书 (Lorebook)',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: DesktopTokens.space8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E222B) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
              border: Border.all(color: DesktopTheme.borderColor(context)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String?>(
                isExpanded: true,
                value: _selectedLorebookId,
                dropdownColor:
                    isDark ? const Color(0xFF1E222B) : Colors.white,
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('无世界书关联'),
                  ),
                  ..._lorebooks.map(
                    (book) => DropdownMenuItem<String?>(
                      value: book.id,
                      child: Text('${book.name} (${book.entries.length} 条目)'),
                    ),
                  ),
                ],
                onChanged: (val) {
                  setState(() => _selectedLorebookId = val);
                  _markDirty();
                },
              ),
            ),
          ),
          const SizedBox(height: DesktopTokens.space24),
          Text(
            '绑定用户人设 (User Persona)',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: DesktopTokens.space8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E222B) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
              border: Border.all(color: DesktopTheme.borderColor(context)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String?>(
                isExpanded: true,
                value: _selectedPersonaId,
                dropdownColor:
                    isDark ? const Color(0xFF1E222B) : Colors.white,
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('使用全局默认人设'),
                  ),
                  ..._personas.map(
                    (p) => DropdownMenuItem<String?>(
                      value: p.id,
                      child: Text(p.name),
                    ),
                  ),
                ],
                onChanged: (val) {
                  setState(() => _selectedPersonaId = val);
                  _markDirty();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabAdvancedMetadata(BuildContext context, bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(DesktopTokens.space24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTextField(
            label: '分类标签 (Tags)',
            hint: '以英文逗号分隔，如：二次元, 治愈, 助手',
            controller: _tagsCtrl,
            isDark: isDark,
            onChanged: (_) => _markDirty(),
          ),
          const SizedBox(height: DesktopTokens.space16),
          Row(
            children: [
              Expanded(
                child: _buildTextField(
                  label: '创作者 (Creator)',
                  hint: '作者署名',
                  controller: _creatorCtrl,
                  isDark: isDark,
                  onChanged: (_) => _markDirty(),
                ),
              ),
              const SizedBox(width: DesktopTokens.space16),
              Expanded(
                child: _buildTextField(
                  label: '角色卡版本 (Version)',
                  hint: '如 1.0.0',
                  controller: _versionCtrl,
                  isDark: isDark,
                  onChanged: (_) => _markDirty(),
                ),
              ),
            ],
          ),
          const SizedBox(height: DesktopTokens.space16),
          _buildTextField(
            label: '后置历史指令 (Post History Instructions)',
            hint: '插入在上下文最末尾的强指令',
            controller: _postHistoryCtrl,
            maxLines: 3,
            isDark: isDark,
            onChanged: (_) => _markDirty(),
          ),
          const SizedBox(height: DesktopTokens.space16),
          _buildTextField(
            label: '创作者备注 (Creator Notes)',
            hint: '写给使用该角色卡的其他用户的注意事项或使用建议',
            controller: _creatorNotesCtrl,
            maxLines: 3,
            isDark: isDark,
            onChanged: (_) => _markDirty(),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required String label,
    required String hint,
    required TextEditingController controller,
    required bool isDark,
    required ValueChanged<String> onChanged,
    int maxLines = 1,
    String? suffixBadge,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
            if (suffixBadge != null)
              Text(
                suffixBadge,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? Colors.white38 : Colors.black45,
                ),
              ),
          ],
        ),
        const SizedBox(height: DesktopTokens.space6),
        Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E222B) : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
            border: Border.all(color: DesktopTheme.borderColor(context)),
          ),
          child: TextField(
            controller: controller,
            maxLines: maxLines,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white : Colors.black87,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: DesktopTokens.space12,
                vertical: DesktopTokens.space10,
              ),
            ),
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
