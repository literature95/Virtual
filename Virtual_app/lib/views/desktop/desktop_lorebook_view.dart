import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../data/app_database.dart';
import '../../models/lorebook.dart';
import 'components/desktop_context_menu.dart';
import 'desktop_theme.dart';

/// 桌面端世界书工坊视图 (DesktopLorebookView)
///
/// 遵循 IDE 风格的双栏工作台布局：
/// - 左侧 (340px)：世界书切换、条目大纲树、开关状态、Token 估算、检索过滤与快捷增删
/// - 右侧 (自适应 Flex)：条目触发策略、主副关键词、实时正则测试沙盒、Markdown 沉浸式编辑器与 Ctrl+S 保存
class DesktopLorebookView extends StatefulWidget {
  final String? initialLorebookId;

  const DesktopLorebookView({
    super.key,
    this.initialLorebookId,
  });

  @override
  State<DesktopLorebookView> createState() => _DesktopLorebookViewState();
}

class _DesktopLorebookViewState extends State<DesktopLorebookView> {
  static const _uuid = Uuid();

  List<Lorebook> _lorebooks = [];
  Lorebook? _selectedLorebook;
  LorebookEntry? _selectedEntry;

  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  // 编辑器表单控制器
  final TextEditingController _entryCommentCtrl = TextEditingController();
  final TextEditingController _entryKeyCtrl = TextEditingController();
  final TextEditingController _entrySecondaryKeysCtrl = TextEditingController();
  final TextEditingController _entryContentCtrl = TextEditingController();
  final TextEditingController _regexTestInputCtrl = TextEditingController();

  LorebookEntryMatchStrategy _matchStrategy = LorebookEntryMatchStrategy.partial;
  LorebookEntryPosition _position = LorebookEntryPosition.bottom;
  bool _entryEnabled = true;
  bool _caseSensitive = false;
  bool _selective = false;
  bool _constant = false;
  int _priority = 10;
  int _depth = 4;
  bool _isDirty = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadLorebooks();
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _entryCommentCtrl.dispose();
    _entryKeyCtrl.dispose();
    _entrySecondaryKeysCtrl.dispose();
    _entryContentCtrl.dispose();
    _regexTestInputCtrl.dispose();
    super.dispose();
  }

  void _loadLorebooks() {
    final db = context.read<AppDatabase>();
    final books = db.getLorebooks();
    setState(() {
      _lorebooks = books;
      if (_lorebooks.isNotEmpty) {
        if (widget.initialLorebookId != null) {
          final found = _lorebooks.firstWhere(
            (b) => b.id == widget.initialLorebookId,
            orElse: () => _lorebooks.first,
          );
          _selectLorebook(found);
        } else {
          _selectLorebook(_lorebooks.first);
        }
      }
    });
  }

  void _selectLorebook(Lorebook book) {
    _selectedLorebook = book;
    if (book.entries.isNotEmpty) {
      _selectEntry(book.entries.first);
    } else {
      _selectedEntry = null;
    }
    setState(() {});
  }

  void _selectEntry(LorebookEntry entry) {
    _selectedEntry = entry;
    _entryCommentCtrl.text = entry.comment ?? '';
    _entryKeyCtrl.text = entry.keys.join(', ');
    _entrySecondaryKeysCtrl.text = entry.secondaryKeys.join(', ');
    _entryContentCtrl.text = entry.content;
    _matchStrategy = entry.matchStrategy;
    _position = entry.position;
    _entryEnabled = entry.enabled;
    _caseSensitive = entry.caseSensitive;
    _selective = entry.selective;
    _constant = entry.constant;
    _priority = entry.priority;
    _depth = entry.depth;
    _isDirty = false;
    setState(() {});
  }

  void _markDirty() {
    if (!_isDirty) {
      setState(() => _isDirty = true);
    }
  }

  Future<void> _handleNewLorebook() async {
    final nameCtrl = TextEditingController(text: '新世界书');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('创建世界书'),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: '世界书名称'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: DesktopTokens.accentElectricPurple,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('创建'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final now = DateTime.now();
      final newBook = Lorebook(
        id: _uuid.v4(),
        name: nameCtrl.text.trim().isNotEmpty ? nameCtrl.text.trim() : '未命名世界书',
        createdAt: now,
        updatedAt: now,
      );
      final db = context.read<AppDatabase>();
      await db.saveLorebook(newBook);
      _loadLorebooks();
      _selectLorebook(newBook);
    }
  }

  Future<void> _handleNewEntry() async {
    if (_selectedLorebook == null) return;
    final nowEntry = LorebookEntry(
      id: _uuid.v4(),
      key: '关键词',
      content: '在此编写条目触发时插入的设定正文...',
      comment: '新条目',
    );

    final updatedEntries = List<LorebookEntry>.from(_selectedLorebook!.entries)
      ..add(nowEntry);
    final updatedBook = _selectedLorebook!.copyWith(
      entries: updatedEntries,
      updatedAt: DateTime.now(),
    );

    final db = context.read<AppDatabase>();
    await db.saveLorebook(updatedBook);
    _selectedLorebook = updatedBook;
    _selectEntry(nowEntry);
  }

  Future<void> _saveCurrentLorebook() async {
    if (_selectedLorebook == null || _selectedEntry == null) return;

    final parsedKeys = _entryKeyCtrl.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final parsedSecondary = _entrySecondaryKeysCtrl.text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final updatedEntry = _selectedEntry!.copyWith(
      comment: _entryCommentCtrl.text.trim(),
      key: parsedKeys.isNotEmpty ? parsedKeys.first : '',
      keys: parsedKeys,
      secondaryKeys: parsedSecondary,
      content: _entryContentCtrl.text,
      matchStrategy: _matchStrategy,
      position: _position,
      enabled: _entryEnabled,
      caseSensitive: _caseSensitive,
      selective: _selective,
      constant: _constant,
      priority: _priority,
      depth: _depth,
    );

    final updatedEntries = _selectedLorebook!.entries.map((e) {
      return e.id == updatedEntry.id ? updatedEntry : e;
    }).toList();

    final updatedBook = _selectedLorebook!.copyWith(
      entries: updatedEntries,
      updatedAt: DateTime.now(),
    );

    final db = context.read<AppDatabase>();
    await db.saveLorebook(updatedBook);
    _selectedLorebook = updatedBook;
    _selectedEntry = updatedEntry;
    setState(() => _isDirty = false);

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('条目「${updatedEntry.comment ?? updatedEntry.key}」已保存 (Ctrl+S)'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _handleDeleteEntry(LorebookEntry entry) async {
    if (_selectedLorebook == null) return;
    final updatedEntries = _selectedLorebook!.entries
        .where((e) => e.id != entry.id)
        .toList();
    final updatedBook = _selectedLorebook!.copyWith(
      entries: updatedEntries,
      updatedAt: DateTime.now(),
    );

    final db = context.read<AppDatabase>();
    await db.saveLorebook(updatedBook);
    _selectedLorebook = updatedBook;
    if (_selectedEntry?.id == entry.id) {
      if (updatedEntries.isNotEmpty) {
        _selectEntry(updatedEntries.first);
      } else {
        setState(() {
          _selectedEntry = null;
          _isDirty = false;
        });
      }
    }
  }

  bool _evaluateRegexMatch(String pattern, String input) {
    if (pattern.isEmpty || input.isEmpty) return false;
    try {
      final reg = RegExp(pattern, caseSensitive: _caseSensitive);
      return reg.hasMatch(input);
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    var entries = _selectedLorebook?.entries ?? <LorebookEntry>[];
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      entries = entries.where((e) {
        final matchKey = e.keys.any((k) => k.toLowerCase().contains(q));
        final matchComment = (e.comment ?? '').toLowerCase().contains(q);
        final matchContent = e.content.toLowerCase().contains(q);
        return matchKey || matchComment || matchContent;
      }).toList();
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true):
            _saveCurrentLorebook,
      },
      child: Focus(
        autofocus: true,
        child: Container(
          color: DesktopTheme.canvasBg(context),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── 左侧大纲与条目树 (340px) ──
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
                      _buildLeftHeader(context, isDark),
                      _buildWorldbookSelector(context, isDark),
                      _buildSearchBar(context, isDark),
                      Expanded(
                        child: entries.isEmpty
                            ? _buildEmptyEntries(isDark)
                            : ListView.builder(
                                padding: const EdgeInsets.symmetric(
                                  vertical: DesktopTokens.space8,
                                  horizontal: DesktopTokens.space12,
                                ),
                                itemCount: entries.length,
                                itemBuilder: (context, index) {
                                  final entry = entries[index];
                                  final isSelected =
                                      _selectedEntry?.id == entry.id;
                                  return _buildEntryListTile(
                                      context, entry, isSelected, isDark);
                                },
                              ),
                      ),
                      _buildLeftBottomAction(context),
                    ],
                  ),
                ),
              ),

              // ── 右侧：条目深度设计检查器与测试沙盒 ──
              Expanded(
                child: _selectedEntry == null
                    ? _buildNoSelectionPlaceholder(isDark)
                    : _buildEntryStudio(context, isDark),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLeftHeader(BuildContext context, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(DesktopTokens.space16),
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
              const Icon(Icons.menu_book_rounded,
                  size: 20, color: DesktopTokens.accentElectricPurple),
              const SizedBox(width: DesktopTokens.space8),
              Text(
                '世界书工坊',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
          ElevatedButton.icon(
            onPressed: _handleNewLorebook,
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('新建世界书'),
            style: ElevatedButton.styleFrom(
              backgroundColor: DesktopTokens.accentElectricPurple,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
              ),
              textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWorldbookSelector(BuildContext context, bool isDark) {
    if (_lorebooks.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(
        DesktopTokens.space12,
        DesktopTokens.space10,
        DesktopTokens.space12,
        0,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E222B) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
          border: Border.all(color: DesktopTheme.borderColor(context)),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            isExpanded: true,
            value: _selectedLorebook?.id,
            dropdownColor: isDark ? const Color(0xFF1E222B) : Colors.white,
            items: _lorebooks.map((b) {
              return DropdownMenuItem<String>(
                value: b.id,
                child: Text(
                  '${b.name} (${b.entries.length} 条目)',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              );
            }).toList(),
            onChanged: (id) {
              if (id == null) return;
              final b = _lorebooks.firstWhere((item) => item.id == id);
              _selectLorebook(b);
            },
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar(BuildContext context, bool isDark) {
    return Padding(
      padding: const EdgeInsets.all(DesktopTokens.space12),
      child: Container(
        height: 36,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E222B) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
          border: Border.all(color: DesktopTheme.borderColor(context)),
        ),
        child: TextField(
          controller: _searchCtrl,
          style: TextStyle(
            fontSize: 12,
            color: isDark ? Colors.white : Colors.black87,
          ),
          decoration: InputDecoration(
            hintText: '搜索条目名、关键词或正文...',
            hintStyle: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white38 : Colors.black38,
            ),
            prefixIcon: Icon(
              Icons.search_rounded,
              size: 16,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 8),
          ),
          onChanged: (val) => setState(() => _searchQuery = val.trim()),
        ),
      ),
    );
  }

  Widget _buildEntryListTile(
      BuildContext context, LorebookEntry entry, bool isSelected, bool isDark) {
    final title = (entry.comment != null && entry.comment!.isNotEmpty)
        ? entry.comment!
        : (entry.keys.isNotEmpty ? entry.keys.first : '未命名条目');

    return GestureDetector(
      onSecondaryTapUp: (details) {
        showDesktopContextMenu(
          context: context,
          position: details.globalPosition,
          items: [
            DesktopContextMenuItem(
              title: entry.enabled ? '停用条目' : '启用条目',
              icon: entry.enabled
                  ? Icons.pause_circle_outline_rounded
                  : Icons.play_circle_outline_rounded,
              onTap: () {
                final updated = entry.copyWith(enabled: !entry.enabled);
                final list = _selectedLorebook!.entries
                    .map((e) => e.id == entry.id ? updated : e)
                    .toList();
                final b = _selectedLorebook!.copyWith(entries: list);
                context.read<AppDatabase>().saveLorebook(b);
                _selectedLorebook = b;
                if (_selectedEntry?.id == entry.id) {
                  _selectedEntry = updated;
                  _entryEnabled = updated.enabled;
                }
                setState(() {});
              },
            ),
            const DesktopContextMenuItem.divider(),
            DesktopContextMenuItem(
              title: '删除条目',
              icon: Icons.delete_outline_rounded,
              isDestructive: true,
              onTap: () => _handleDeleteEntry(entry),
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
            onTap: () => _selectEntry(entry),
            child: Padding(
              padding: const EdgeInsets.all(DesktopTokens.space10),
              child: Row(
                children: [
                  Icon(
                    entry.enabled
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 16,
                    color: entry.enabled
                        ? DesktopTokens.statusSuccess
                        : (isDark ? Colors.white24 : Colors.black26),
                  ),
                  const SizedBox(width: DesktopTokens.space10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          entry.keys.isNotEmpty
                              ? '触发词: ${entry.keys.join(', ')}'
                              : '常驻激活',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: isDark ? Colors.white54 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '~${(entry.content.length / 2).round()}t',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: isDark ? Colors.white38 : Colors.black38,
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

  Widget _buildLeftBottomAction(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(DesktopTokens.space12),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: DesktopTheme.borderColor(context),
            width: 1,
          ),
        ),
      ),
      child: OutlinedButton.icon(
        onPressed: _handleNewEntry,
        icon: const Icon(Icons.add_rounded, size: 16),
        label: const Text('添加条目'),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 10),
          side: const BorderSide(color: DesktopTokens.accentElectricPurple),
          foregroundColor: DesktopTokens.accentElectricPurple,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyEntries(bool isDark) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.menu_book_outlined,
            size: 40,
            color: isDark ? Colors.white24 : Colors.black26,
          ),
          const SizedBox(height: DesktopTokens.space8),
          Text(
            '世界书暂无条目',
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
            Icons.auto_stories_outlined,
            size: 64,
            color: isDark ? Colors.white24 : Colors.black26,
          ),
          const SizedBox(height: DesktopTokens.space16),
          Text(
            '选择或新建世界书条目',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: DesktopTokens.space8),
          Text(
            '在左侧列表中点击条目，或点击下方「添加条目」进行设定',
            style: TextStyle(
              fontSize: 12.5,
              color: isDark ? Colors.white38 : Colors.black45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEntryStudio(BuildContext context, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 顶部控制条
        _buildEntryTopBar(context, isDark),

        // 核心表单与编辑器
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(DesktopTokens.space24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 第一行：条目标签与主关键词
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: _buildTextField(
                        label: '条目备注 / 标题',
                        hint: '如：艾尔登法环的世界起源',
                        controller: _entryCommentCtrl,
                        isDark: isDark,
                        onChanged: (_) => _markDirty(),
                      ),
                    ),
                    const SizedBox(width: DesktopTokens.space16),
                    Expanded(
                      flex: 3,
                      child: _buildTextField(
                        label: '触发关键词 (以英文逗号分隔)',
                        hint: '如：交界地, 黄金树, 艾尔登之王',
                        controller: _entryKeyCtrl,
                        isDark: isDark,
                        onChanged: (_) => _markDirty(),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: DesktopTokens.space16),

                // 第二行：次要关键词与匹配模式
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: _buildTextField(
                        label: '次要关键词 (Selective 过滤模式)',
                        hint: '如：玛莉卡, 拉达冈',
                        controller: _entrySecondaryKeysCtrl,
                        isDark: isDark,
                        onChanged: (_) => _markDirty(),
                      ),
                    ),
                    const SizedBox(width: DesktopTokens.space16),
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '匹配策略 (Strategy)',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: DesktopTokens.space6),
                          Container(
                            height: 42,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF1E222B)
                                  : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(
                                  DesktopTokens.radiusCard),
                              border: Border.all(
                                  color: DesktopTheme.borderColor(context)),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<LorebookEntryMatchStrategy>(
                                isExpanded: true,
                                value: _matchStrategy,
                                dropdownColor: isDark
                                    ? const Color(0xFF1E222B)
                                    : Colors.white,
                                items: const [
                                  DropdownMenuItem(
                                    value: LorebookEntryMatchStrategy.partial,
                                    child: Text('部分匹配 (Partial)'),
                                  ),
                                  DropdownMenuItem(
                                    value: LorebookEntryMatchStrategy.exact,
                                    child: Text('精确匹配 (Exact)'),
                                  ),
                                  DropdownMenuItem(
                                    value: LorebookEntryMatchStrategy.regex,
                                    child: Text('正则表达式 (Regex)'),
                                  ),
                                ],
                                onChanged: (val) {
                                  if (val == null) return;
                                  setState(() => _matchStrategy = val);
                                  _markDirty();
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: DesktopTokens.space16),

                // 交互开关栏
                Wrap(
                  spacing: DesktopTokens.space16,
                  runSpacing: DesktopTokens.space8,
                  children: [
                    _buildSwitchTile('大小写敏感', _caseSensitive, (val) {
                      setState(() => _caseSensitive = val);
                      _markDirty();
                    }, isDark),
                    _buildSwitchTile('双向严苛选择 (Selective)', _selective, (val) {
                      setState(() => _selective = val);
                      _markDirty();
                    }, isDark),
                    _buildSwitchTile('常驻注入 (Constant)', _constant, (val) {
                      setState(() => _constant = val);
                      _markDirty();
                    }, isDark),
                  ],
                ),

                const SizedBox(height: DesktopTokens.space20),

                // 实时正则沙盒测试区
                _buildRegexSandbox(context, isDark),

                const SizedBox(height: DesktopTokens.space20),

                // 设定正文 Markdown 沉浸式编辑器
                _buildContentEditor(context, isDark),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEntryTopBar(BuildContext context, bool isDark) {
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
          Row(
            children: [
              Text(
                _selectedEntry?.comment?.isNotEmpty == true
                    ? _selectedEntry!.comment!
                    : '编辑条目',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              if (_isDirty) ...[
                const SizedBox(width: DesktopTokens.space8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(DesktopTokens.radiusPill),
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
          Row(
            children: [
              ElevatedButton.icon(
                onPressed: _isDirty ? _saveCurrentLorebook : null,
                icon: const Icon(Icons.save_rounded, size: 16),
                label: const Text('保存条目 (Ctrl+S)'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: DesktopTokens.accentElectricPurple,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: isDark
                      ? const Color(0xFF2C223C)
                      : const Color(0xFFE2E8F0),
                  disabledForegroundColor:
                      isDark ? Colors.white30 : Colors.black26,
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

  Widget _buildRegexSandbox(BuildContext context, bool isDark) {
    final pattern = _entryKeyCtrl.text.trim();
    final input = _regexTestInputCtrl.text;
    final isMatched = _evaluateRegexMatch(pattern, input);

    return Container(
      padding: const EdgeInsets.all(DesktopTokens.space16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF14171E) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
        border: Border.all(color: DesktopTheme.borderColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.science_outlined,
                      size: 16, color: DesktopTokens.accentCyan),
                  const SizedBox(width: 6),
                  Text(
                    '正则触发沙盒演练 (Live Regex Playground)',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: (input.isEmpty)
                      ? Colors.transparent
                      : (isMatched
                          ? DesktopTokens.statusSuccess.withValues(alpha: 0.15)
                          : DesktopTokens.statusDanger.withValues(alpha: 0.15)),
                  borderRadius: BorderRadius.circular(DesktopTokens.radiusPill),
                ),
                child: Text(
                  input.isEmpty
                      ? '等待输入'
                      : (isMatched ? '✓ 规则命中' : '✕ 未匹配'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: input.isEmpty
                        ? (isDark ? Colors.white38 : Colors.black38)
                        : (isMatched
                            ? DesktopTokens.statusSuccess
                            : DesktopTokens.statusDanger),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: DesktopTokens.space8),
          TextField(
            controller: _regexTestInputCtrl,
            style: TextStyle(
              fontSize: 12.5,
              color: isDark ? Colors.white : Colors.black87,
            ),
            decoration: InputDecoration(
              hintText: '在此输入一段测试对话，实时检验当前触发词/正则表达式是否成功激活...',
              hintStyle: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
              border: InputBorder.none,
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    );
  }

  Widget _buildContentEditor(BuildContext context, bool isDark) {
    final tokenEstimate = (_entryContentCtrl.text.length / 2).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '条目注入正文 (Markdown / PlainText)',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
            Text(
              '~$tokenEstimate Tokens (${_entryContentCtrl.text.length} 字符)',
              style: TextStyle(
                fontSize: 11,
                color: isDark ? Colors.white38 : Colors.black45,
              ),
            ),
          ],
        ),
        const SizedBox(height: DesktopTokens.space8),
        Container(
          height: 280,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E222B) : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
            border: Border.all(color: DesktopTheme.borderColor(context)),
          ),
          child: TextField(
            controller: _entryContentCtrl,
            maxLines: null,
            expands: true,
            style: TextStyle(
              fontSize: 13,
              height: 1.5,
              color: isDark ? Colors.white : Colors.black87,
            ),
            decoration: InputDecoration(
              hintText: '编写条目内容... 当对话历史中出现匹配关键词时，此内容将被注入到上下文指定深度。',
              hintStyle: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.all(DesktopTokens.space16),
            ),
            onChanged: (_) {
              _markDirty();
              setState(() {});
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSwitchTile(
      String label, bool value, ValueChanged<bool> onChanged, bool isDark) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Switch(
          value: value,
          activeThumbColor: DesktopTokens.accentElectricPurple,
          onChanged: onChanged,
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: isDark ? Colors.white70 : Colors.black87,
          ),
        ),
      ],
    );
  }

  Widget _buildTextField({
    required String label,
    required String hint,
    required TextEditingController controller,
    required bool isDark,
    required ValueChanged<String> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white70 : Colors.black87,
          ),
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
