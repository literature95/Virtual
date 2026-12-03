import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/character.dart';
import '../../models/endpoint.dart';
import '../../providers/character_provider.dart';
import '../../providers/endpoint_provider.dart';
import '../common/cached_app_image.dart';
import 'desktop_theme.dart';

/// 桌面端右侧检查器面板（Inspector Column）
/// 包含：角色卡实时画像、模型超参数即时微调、世界书上下文洞察
class DesktopInspectorPanel extends StatefulWidget {
  final String? characterId;
  final VoidCallback onClose;

  const DesktopInspectorPanel({
    super.key,
    required this.characterId,
    required this.onClose,
  });

  @override
  State<DesktopInspectorPanel> createState() => _DesktopInspectorPanelState();
}

class _DesktopInspectorPanelState extends State<DesktopInspectorPanel>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderColor = DesktopTheme.borderColor(context);
    final inspectorBg = DesktopTheme.inspectorBg(context);

    final character = widget.characterId != null
        ? context.watch<CharacterProvider>().getCharacter(widget.characterId!)
        : null;

    return Container(
      width: DesktopTheme.inspectorWidth,
      decoration: BoxDecoration(
        color: inspectorBg,
        border: Border(
          left: BorderSide(color: borderColor, width: 1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 顶栏：标题 + 关闭按钮
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: borderColor)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.tune_outlined,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '工作台检查器',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  splashRadius: 16,
                  onPressed: widget.onClose,
                  tooltip: '折叠检查器 (Ctrl+I)',
                ),
              ],
            ),
          ),

          // Tab 切换条
          TabBar(
            controller: _tabController,
            labelPadding: const EdgeInsets.symmetric(vertical: 8),
            labelStyle:
                const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            unselectedLabelStyle: const TextStyle(fontSize: 12),
            indicatorSize: TabBarIndicatorSize.tab,
            tabs: const [
              Tab(text: '角色档案'),
              Tab(text: '模型调优'),
              Tab(text: '世界书'),
            ],
          ),
          const Divider(height: 1, thickness: 1),

          // Tab 内容
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildCharacterTab(context, character),
                _buildModelTuningTab(context),
                _buildLorebookTab(context, character),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Tab 1: 角色人设档案与立绘预览
  Widget _buildCharacterTab(BuildContext context, Character? character) {
    if (character == null) {
      return const Center(
        child: Text(
          '请先在左侧选择一个对话',
          style: TextStyle(color: Colors.grey, fontSize: 13),
        ),
      );
    }

    final theme = Theme.of(context);
    final avatarUrl = character.avatarPath ?? '';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 角色大头像与立绘展示
          Center(
            child: Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.15),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: avatarUrl.isNotEmpty
                  ? CachedAppImage(
                      path: avatarUrl,
                      fit: BoxFit.cover,
                      fallback: _avatarFallback(character),
                    )
                  : _avatarFallback(character),
            ),
          ),
          const SizedBox(height: 12),

          // 角色姓名与版本/作者
          Center(
            child: Column(
              children: [
                Text(
                  character.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (character.creator != null && character.creator!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    '创作者: @${character.creator}',
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 简短描述卡片
          if (character.description != null && character.description!.isNotEmpty) ...[
            _buildSectionHeader('角色简述'),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: DesktopTheme.cardBg(context),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: DesktopTheme.borderColor(context)),
              ),
              child: SelectableText(
                character.description!,
                style: const TextStyle(fontSize: 12, height: 1.45),
              ),
            ),
            const SizedBox(height: 14),
          ],

          // 人设设定详情 (Personality / Persona)
          if (character.personality != null && character.personality!.isNotEmpty) ...[
            _buildSectionHeader('性格与特征 (Personality)'),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: DesktopTheme.cardBg(context),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: DesktopTheme.borderColor(context)),
              ),
              child: SelectableText(
                character.personality!,
                style: const TextStyle(fontSize: 12, height: 1.45),
              ),
            ),
            const SizedBox(height: 14),
          ],

          // 开场白
          if (character.firstMessage != null && character.firstMessage!.isNotEmpty) ...[
            _buildSectionHeader('开场白 (First Message)'),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: DesktopTheme.cardBg(context),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: DesktopTheme.borderColor(context)),
              ),
              child: SelectableText(
                character.firstMessage!,
                style: const TextStyle(fontSize: 12, height: 1.45),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // 编辑角色卡按钮
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => context.push('/character/${character.id}/edit'),
              icon: const Icon(Icons.edit_note_outlined, size: 16),
              label: const Text('查看完整人设 / 编辑角色卡', style: TextStyle(fontSize: 12)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _avatarFallback(Character c) {
    return Container(
      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
      child: Center(
        child: Text(
          c.name.isNotEmpty ? c.name.characters.first : '?',
          style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  /// Tab 2: 运行时模型超参数即时微调
  Widget _buildModelTuningTab(BuildContext context) {
    final epProvider = context.watch<EndpointProvider>();
    final activeEp = epProvider.defaultLlmEndpoint;

    if (activeEp == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('暂无激活的 LLM 端点', style: TextStyle(fontSize: 13)),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () => context.push('/endpoints'),
              child: const Text('去配置端点'),
            ),
          ],
        ),
      );
    }

    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 当前端点选择
          _buildSectionHeader('当前接入模型端点'),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: DesktopTheme.cardBg(context),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: DesktopTheme.borderColor(context)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: activeEp.id,
                isExpanded: true,
                items: epProvider.llmEndpoints.map((ep) {
                  return DropdownMenuItem(
                    value: ep.id,
                    child: Row(
                      children: [
                        Icon(
                          ep.mode == EndpointMode.deploy
                              ? Icons.memory_outlined
                              : Icons.cloud_outlined,
                          size: 16,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            ep.name,
                            style: const TextStyle(fontSize: 12),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (newId) {
                  if (newId != null) epProvider.setDefaultLlm(newId);
                },
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Temperature 滑块
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildSectionHeader('随机性 (Temperature)'),
              Text(
                activeEp.temperature.toStringAsFixed(2),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ),
          Slider(
            value: activeEp.temperature,
            min: 0.0,
            max: 2.0,
            divisions: 40,
            onChanged: (val) {
              epProvider.saveLlmEndpoint(activeEp.copyWith(temperature: val));
            },
          ),
          Text(
            '数值越高回复越发散且具有创造力，越低回复越严谨稳定。',
            style: TextStyle(
              fontSize: 11,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: 16),

          // Top_P 滑块
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildSectionHeader('核采样 (Top P)'),
              Text(
                activeEp.topP.toStringAsFixed(2),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ),
          Slider(
            value: activeEp.topP,
            min: 0.0,
            max: 1.0,
            divisions: 20,
            onChanged: (val) {
              epProvider.saveLlmEndpoint(activeEp.copyWith(topP: val));
            },
          ),
          const SizedBox(height: 16),

          // Max Tokens 滑块
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildSectionHeader('最大单次输出 (Max Tokens)'),
              Text(
                '${activeEp.maxTokens}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ),
          Slider(
            value: activeEp.maxTokens.toDouble().clamp(256.0, 8192.0),
            min: 256.0,
            max: 8192.0,
            divisions: 31,
            onChanged: (val) {
              epProvider.saveLlmEndpoint(
                  activeEp.copyWith(maxTokens: val.toInt()));
            },
          ),
          const SizedBox(height: 16),

          // 重置默认参数按钮
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () {
                epProvider.saveLlmEndpoint(
                  activeEp.copyWith(
                    temperature: 0.8,
                    topP: 0.95,
                    maxTokens: 2048,
                  ),
                );
              },
              child: const Text('恢复推荐参数 (0.8 / 0.95 / 2048)',
                  style: TextStyle(fontSize: 12)),
            ),
          ),
        ],
      ),
    );
  }

  /// Tab 3: 世界书与上下文洞察
  Widget _buildLorebookTab(BuildContext context, Character? character) {
    final theme = Theme.of(context);
    final lorebookId = character?.lorebookId;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader('当前绑定世界书'),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: DesktopTheme.cardBg(context),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: DesktopTheme.borderColor(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.menu_book_outlined,
                      size: 20,
                      color: lorebookId != null && lorebookId.isNotEmpty
                          ? theme.colorScheme.primary
                          : Colors.grey,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        lorebookId != null && lorebookId.isNotEmpty
                            ? '已绑定世界书'
                            : '未绑定独立世界书',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  lorebookId != null && lorebookId.isNotEmpty
                      ? '对话过程中，命中的世界书条目将动态注入上下文。'
                      : '该角色卡使用内置的 character_book 设定或全局设定。',
                  style: TextStyle(
                    fontSize: 11,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // 上下文监控与优化建议
          _buildSectionHeader('上下文策略建议'),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: DesktopTheme.cardBg(context),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: DesktopTheme.borderColor(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.lightbulb_outline, size: 16, color: Colors.amber),
                    SizedBox(width: 6),
                    Text(
                      '桌面端高效率提示',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '• 支持按 Enter 发送消息，Shift+Enter 进行段落换行。\n'
                  '• 在输入框内可通过右键快捷粘贴或拖入图片与世界书文件。\n'
                  '• 可随时在上方切换模型端点，实时无缝生效。',
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.5,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // 世界书管理入口
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => context.push('/lorebooks'),
              icon: const Icon(Icons.library_books_outlined, size: 16),
              label: const Text('管理世界书库', style: TextStyle(fontSize: 12)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        title,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}
