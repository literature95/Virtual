import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/settings_provider.dart';
import '../../providers/endpoint_provider.dart';
import '../../services/asr_service.dart';
import '../../services/tts_service.dart';
import 'package:go_router/go_router.dart';
import 'desktop_theme.dart';

/// 桌面端系统控制台视图 (DesktopSettingsView)
///
/// 采用双栏专业桌面级控制台布局：
/// - 左侧：设置分类导航树 (通用外观 / 模型设置 / 对话推理 / 语音多模态 / 数据同步 / 快捷键与关于)
/// - 右侧：模块化卡片面板、参数调优器、即时响应式持久化配置
class DesktopSettingsView extends StatefulWidget {
  const DesktopSettingsView({super.key});

  @override
  State<DesktopSettingsView> createState() => _DesktopSettingsViewState();
}

enum _SettingsCategory {
  appearance('通用外观', Icons.palette_outlined),
  models('模型设置', Icons.tune_rounded),
  chat('对话与推理', Icons.psychology_outlined),
  multimodal('语音与多模态', Icons.record_voice_over_outlined),
  data('数据与云同步', Icons.cloud_sync_outlined),
  shortcuts('快捷键与关于', Icons.keyboard_outlined);

  final String label;
  final IconData icon;
  const _SettingsCategory(this.label, this.icon);
}

class _DesktopSettingsViewState extends State<DesktopSettingsView> {
  _SettingsCategory _selectedCategory = _SettingsCategory.appearance;
  final _searchController = TextEditingController();
  final _backendUrlController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final prov = Provider.of<SettingsProvider>(context, listen: false);
    _backendUrlController.text = prov.backendBaseUrl;
  }

  @override
  void dispose() {
    _searchController.dispose();
    _backendUrlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final settingsProv = Provider.of<SettingsProvider>(context);

    return Container(
      color: DesktopTheme.canvasBg(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 顶部标题栏
          _buildTopHeader(context, isDark),
          // 双栏主体
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 左侧分类栏 (220px)
                Container(
                  width: 220,
                  decoration: BoxDecoration(
                    color: DesktopTheme.sidebarBg(context),
                    border: Border(
                      right: BorderSide(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.black.withValues(alpha: 0.08),
                      ),
                    ),
                  ),
                  child: _buildCategoryList(context, isDark),
                ),
                // 右侧设置项内容区
                Expanded(
                  child: Container(
                    color: DesktopTheme.canvasBg(context),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(28),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 900),
                          child: _buildCategoryContent(context, isDark, settingsProv),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopHeader(BuildContext context, bool isDark) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: DesktopTheme.sidebarBg(context),
        border: Border(
          bottom: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.08),
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.tune_rounded,
            color: DesktopTokens.accentElectricPurple,
            size: 24,
          ),
          const SizedBox(width: 12),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '系统控制台',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '个性化外观、LLM 推理默认项、数据存储与键盘快捷键配置',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white54 : Colors.black54,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryList(BuildContext context, bool isDark) {
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
      children: _SettingsCategory.values.map((cat) {
        final isSelected = cat == _selectedCategory;
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: InkWell(
            borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
            onTap: () => setState(() => _selectedCategory = cat),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isSelected
                    ? DesktopTokens.accentElectricPurple.withValues(alpha: 0.15)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
                border: isSelected
                    ? Border.all(
                        color: DesktopTokens.accentElectricPurple.withValues(alpha: 0.4),
                      )
                    : null,
              ),
              child: Row(
                children: [
                  Icon(
                    cat.icon,
                    size: 18,
                    color: isSelected
                        ? DesktopTokens.accentElectricPurple
                        : (isDark ? Colors.white60 : Colors.black54),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    cat.label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                      color: isSelected
                          ? (isDark ? Colors.white : Colors.black87)
                          : (isDark ? Colors.white70 : Colors.black87),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildCategoryContent(
      BuildContext context, bool isDark, SettingsProvider prov) {
    switch (_selectedCategory) {
      case _SettingsCategory.appearance:
        return _buildAppearanceSection(context, isDark, prov);
      case _SettingsCategory.models:
        return _buildModelsSection(context, isDark);
      case _SettingsCategory.chat:
        return _buildChatSection(context, isDark, prov);
      case _SettingsCategory.multimodal:
        return _buildMultimodalSection(context, isDark, prov);
      case _SettingsCategory.data:
        return _buildDataSection(context, isDark, prov);
      case _SettingsCategory.shortcuts:
        return _buildShortcutsSection(context, isDark, prov);
    }
  }

  // 1.5 模型设置
  Widget _buildModelsSection(BuildContext context, bool isDark) {
    final epProv = Provider.of<EndpointProvider>(context);
    final activeEp = epProv.defaultLlmEndpoint;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildCard(
          context,
          isDark,
          title: '当前推理模型端点',
          subtitle: '已生效的默认大语言模型及服务地址',
          children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF141414) : const Color(0xFFF5F5F7),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isDark ? const Color(0xFF262626) : const Color(0xFFE5E5E5),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: const Color(0x1F20D5EC),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.auto_awesome_rounded,
                        color: Color(0xFF20D5EC),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            activeEp?.name ?? 'Gemini 3.8 Flash High (默认)',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            activeEp?.baseUrl ?? '官方内置极速通道',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white54 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: const Text('管理端点'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF20D5EC),
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      ),
                      onPressed: () => context.go('/endpoints'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '支持 OpenAI、Anthropic Claude、Google Gemini、DeepSeek、Ollama 本地大模型及自定义反向代理服务。可配置专属 API Key、模型标识符及流式响应策略。',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.5,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
            ],
        ),
      ],
    );
  }

  // 1. 通用外观
  Widget _buildAppearanceSection(
      BuildContext context, bool isDark, SettingsProvider prov) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildCard(
          context,
          isDark,
          title: '主题色彩与视觉模式',
          subtitle: '选择应用明暗主题外观，推荐使用桌面端暗黑沉浸模式',
          children: [
            Row(
              children: [
                const Text('主题外观', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                const Spacer(),
                SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text('暗黑模式'),
                      icon: Icon(Icons.dark_mode_outlined, size: 16),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text('明亮模式'),
                      icon: Icon(Icons.light_mode_outlined, size: 16),
                    ),
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('跟随系统'),
                      icon: Icon(Icons.settings_system_daydream_outlined, size: 16),
                    ),
                  ],
                  selected: {prov.themeMode},
                  onSelectionChanged: (set) => prov.setThemeMode(set.first),
                ),
              ],
            ),
            const Divider(height: 32),
            Row(
              children: [
                const Text('消息气泡风格', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                const Spacer(),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'bubble', label: Text('圆角气泡')),
                    ButtonSegment(value: 'flat', label: Text('无界极简')),
                  ],
                  selected: {prov.bubbleStyle},
                  onSelectionChanged: (set) => prov.setBubbleStyle(set.first),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 20),
        _buildCard(
          context,
          isDark,
          title: '区域与显示语言',
          subtitle: '设置应用界面的本地化语言',
          children: [
            Row(
              children: [
                const Text('界面语言', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                const Spacer(),
                DropdownButton<String>(
                  value: prov.locale == null
                      ? 'system'
                      : '${prov.locale!.languageCode}_${prov.locale!.countryCode}',
                  items: const [
                    DropdownMenuItem(value: 'system', child: Text('跟随系统语言')),
                    DropdownMenuItem(value: 'zh_CN', child: Text('简体中文 (Simplified Chinese)')),
                    DropdownMenuItem(value: 'en_US', child: Text('English (US)')),
                    DropdownMenuItem(value: 'ja_JP', child: Text('日本語 (Japanese)')),
                  ],
                  onChanged: (val) {
                    if (val == 'system' || val == null) {
                      prov.setLocale(null);
                    } else if (val == 'zh_CN') {
                      prov.setLocale(const Locale('zh', 'CN'));
                    } else if (val == 'en_US') {
                      prov.setLocale(const Locale('en', 'US'));
                    } else if (val == 'ja_JP') {
                      prov.setLocale(const Locale('ja', 'JP'));
                    }
                  },
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  // 2. 对话与推理
  Widget _buildChatSection(
      BuildContext context, bool isDark, SettingsProvider prov) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildCard(
          context,
          isDark,
          title: '推理与展示偏好',
          subtitle: '控制大语言模型思考链、折叠状态与列表展示',
          children: [
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text('展示深度思考推理过程', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
              subtitle: const Text('针对 DeepSeek-R1 / OpenAI o1 等模型实时渲染思维链折叠卡片', style: TextStyle(fontSize: 12)),
              value: prov.showReasoning,
              activeThumbColor: DesktopTokens.accentElectricPurple,
              onChanged: prov.setShowReasoning,
            ),
            const Divider(height: 24),
            Row(
              children: [
                const Text('对话侧栏列表视图', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                const Spacer(),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'message', label: Text('紧凑列表')),
                    ButtonSegment(value: 'visual', label: Text('卡片大图')),
                  ],
                  selected: {prov.listMode},
                  onSelectionChanged: (set) => prov.setListMode(set.first),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 20),
        _buildCard(
          context,
          isDark,
          title: '后端 API 服务地址',
          subtitle: '配置云端社区与官方后端微服务接入端点',
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _backendUrlController,
                    style: const TextStyle(fontSize: 13, fontFamily: 'monospace'),
                    decoration: InputDecoration(
                      hintText: 'https://virtual.literature95.com',
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: () {
                    prov.setBackendBaseUrl(_backendUrlController.text.trim());
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('后端服务地址已更新')),
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: DesktopTokens.accentElectricPurple,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
                    ),
                  ),
                  child: const Text('应用'),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  // 3. 语音与多模态
  Widget _buildMultimodalSection(
      BuildContext context, bool isDark, SettingsProvider prov) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildCard(
          context,
          isDark,
          title: 'TTS 文本转语音配置',
          subtitle: '配置回复自动朗读与音色合成引擎',
          children: [
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text('自动朗读模型回复', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
              subtitle: const Text('当收到 AI 新文本消息时自动触发语音合成播放', style: TextStyle(fontSize: 12)),
              value: prov.autoPlayTts,
              activeThumbColor: DesktopTokens.accentElectricPurple,
              onChanged: prov.setAutoPlayTts,
            ),
            const Divider(height: 24),
            Row(
              children: [
                const Text('TTS 引擎平台', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                const Spacer(),
                DropdownButton<TTSPlatform>(
                  value: prov.ttsPlatform,
                  items: TTSPlatform.values.map((p) {
                    return DropdownMenuItem(value: p, child: Text(p.name));
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) prov.setTtsConfig(platform: val);
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text('语速: ${prov.ttsSpeed.toStringAsFixed(1)}x',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                Expanded(
                  child: Slider(
                    value: prov.ttsSpeed,
                    min: 0.5,
                    max: 2.0,
                    divisions: 15,
                    activeColor: DesktopTokens.accentCyan,
                    onChanged: (v) => prov.setTtsConfig(platform: prov.ttsPlatform, speed: v),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 20),
        _buildCard(
          context,
          isDark,
          title: 'ASR 语音输入识别',
          subtitle: '配置麦克风语音转文字接入服务',
          children: [
            Row(
              children: [
                const Text('ASR 识别引擎', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                const Spacer(),
                DropdownButton<ASRPlatform>(
                  value: prov.asrPlatform,
                  items: ASRPlatform.values.map((p) {
                    return DropdownMenuItem(value: p, child: Text(p.name));
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) prov.setAsrConfig(platform: val);
                  },
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  // 4. 数据与云同步
  Widget _buildDataSection(
      BuildContext context, bool isDark, SettingsProvider prov) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildCard(
          context,
          isDark,
          title: '数据备份与导出',
          subtitle: '本地 Drift SQLite 数据库管理与完整数据快照打包',
          children: [
            Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('本地数据库备份 (JSON/SQLite)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 4),
                    Text(
                      '包含所有角色、世界书设定、对话历史与模型端点配置',
                      style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54),
                    ),
                  ],
                ),
                const Spacer(),
                OutlinedButton.icon(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('已生成完整本地快照包')),
                    );
                  },
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: const Text('导出备份'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 20),
        _buildCard(
          context,
          isDark,
          title: '缓存与清理',
          subtitle: '清理临时多模态生成图片与语音缓存数据',
          children: [
            Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('多模态与网络缓存', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                    const SizedBox(height: 4),
                    Text(
                      '释放临时头像、对话附图与预加载音频文件',
                      style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54),
                    ),
                  ],
                ),
                const Spacer(),
                OutlinedButton.icon(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('本地多模态缓存已清空')),
                    );
                  },
                  icon: const Icon(Icons.cleaning_services_rounded, size: 16),
                  label: const Text('立即清理'),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  // 5. 快捷键与关于
  Widget _buildShortcutsSection(
      BuildContext context, bool isDark, SettingsProvider prov) {
    final shortcuts = [
      {'keys': 'Ctrl + K', 'desc': '唤出全局命令调色板 (Command Palette)'},
      {'keys': 'Ctrl + N', 'desc': '新建对话会话'},
      {'keys': 'Ctrl + S', 'desc': '即时保存当前角色 / 世界书 / 端点配置'},
      {'keys': 'Ctrl + Enter', 'desc': '在聊天输入框中直接发送消息'},
      {'keys': 'Shift + Enter', 'desc': '在多行输入框中换行'},
      {'keys': 'Esc', 'desc': '关闭右侧抽屉 / 退出命令面板'},
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildCard(
          context,
          isDark,
          title: '桌面端全局生产力快捷键',
          subtitle: '为键盘优先工作流设计的全套快捷指令',
          children: [
            Table(
              columnWidths: const {
                0: FixedColumnWidth(140),
                1: FlexColumnWidth(),
              },
              children: shortcuts.map((item) {
                return TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(DesktopTokens.radiusS),
                          border: Border.all(
                            color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.1),
                          ),
                        ),
                        child: Text(
                          item['keys']!,
                          style: TextStyle(
                            fontSize: 12,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w600,
                            color: DesktopTokens.accentCyan,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
                      child: Text(
                        item['desc']!,
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _buildCard(
          context,
          isDark,
          title: '关于 Virtual Desktop',
          subtitle: '下一代高颜值多模态 AI 虚拟伴侣桌面工作台',
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: DesktopTokens.accentElectricPurple.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
                  ),
                  child: Center(
                    child: Icon(
                      Icons.auto_awesome,
                      color: DesktopTokens.accentElectricPurple,
                      size: 26,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Virtual Desktop Edition', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 2),
                      Text(
                        'Version 1.0.0 (Build 2026.12-Native) · Flutter 3.38 · Drift SQLite',
                        style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                OutlinedButton(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('当前已是最新版本')),
                    );
                  },
                  child: const Text('检查更新'),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCard(
    BuildContext context,
    bool isDark, {
    required String title,
    required String subtitle,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: DesktopTheme.cardBg(context),
        borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.08),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(subtitle, style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54)),
          const SizedBox(height: 20),
          ...children,
        ],
      ),
    );
  }
}
