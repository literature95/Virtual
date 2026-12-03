import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:dio/dio.dart';

import '../../models/endpoint.dart';
import '../../providers/endpoint_provider.dart';
import 'components/desktop_context_menu.dart';
import 'desktop_theme.dart';

/// 桌面端端点与基准工坊 (DesktopEndpointsView)
///
/// 采用双栏桌面级工坊布局：
/// - 左侧：高密度端点服务卡片网格 / 列表、延迟仪表盘、默认端点快速切换与一键批量测速
/// - 右侧：端点参数深度调优、连通性实时诊断、API 密钥托管与远端模型拉取
class DesktopEndpointsView extends StatefulWidget {
  const DesktopEndpointsView({super.key});

  @override
  State<DesktopEndpointsView> createState() => _DesktopEndpointsViewState();
}

class _DesktopEndpointsViewState extends State<DesktopEndpointsView> {
  final _searchController = TextEditingController();
  final _uuid = const Uuid();
  final _dio = Dio();

  String? _selectedEndpointId;
  bool _isBatchTesting = false;
  final Map<String, int?> _latencies = {}; // endpointId -> ms (null means error, missing means untested)
  final Map<String, String> _testStatusMessages = {};
  final Set<String> _testingIds = {};

  // 编辑器状态
  final _nameController = TextEditingController();
  final _baseUrlController = TextEditingController();
  final _apiKeyController = TextEditingController();
  final _customModelIdController = TextEditingController();
  final _customModelNameController = TextEditingController();

  String _selectedPlatform = 'openai';
  EndpointMode _selectedMode = EndpointMode.access;
  bool _obscureApiKey = true;
  bool _isNewEndpoint = false;
  List<LlmModelDescriptor> _currentModels = [];
  String _selectedDefaultModelId = '';
  bool _isFetchingModels = false;
  bool _isTestingCurrent = false;

  static const List<Map<String, String>> _platforms = [
    {'key': 'openai', 'name': 'OpenAI 兼容', 'url': 'https://api.openai.com/v1'},
    {'key': 'anthropic', 'name': 'Anthropic', 'url': 'https://api.anthropic.com/v1'},
    {'key': 'gemini', 'name': 'Google Gemini', 'url': 'https://generativelanguage.googleapis.com/v1beta'},
    {'key': 'deepseek', 'name': 'DeepSeek', 'url': 'https://api.deepseek.com'},
    {'key': 'ollama', 'name': 'Ollama 本地', 'url': 'http://localhost:11434/v1'},
    {'key': 'vllm', 'name': 'vLLM / LMDeploy', 'url': 'http://localhost:8000/v1'},
    {'key': 'custom', 'name': '自定义代理', 'url': ''},
  ];

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _searchController.dispose();
    _nameController.dispose();
    _baseUrlController.dispose();
    _apiKeyController.dispose();
    _customModelIdController.dispose();
    _customModelNameController.dispose();
    _dio.close();
    super.dispose();
  }

  void _selectEndpoint(LlmEndpoint ep) {
    setState(() {
      _selectedEndpointId = ep.id;
      _isNewEndpoint = false;
      _nameController.text = ep.name;
      _baseUrlController.text = ep.baseUrl;
      _apiKeyController.text = ep.apiKey;
      _selectedPlatform = ep.platform;
      _selectedMode = ep.mode;
      _currentModels = List.from(ep.models);
      _selectedDefaultModelId = ep.defaultModelId;
    });
  }

  void _createNewEndpoint() {
    setState(() {
      _selectedEndpointId = null;
      _isNewEndpoint = true;
      _nameController.text = '新端点配置';
      _selectedPlatform = 'openai';
      _baseUrlController.text = 'https://api.openai.com/v1';
      _apiKeyController.text = '';
      _selectedMode = EndpointMode.access;
      _currentModels = [
        LlmModelDescriptor(
          id: 'gpt-4o',
          name: 'GPT-4o',
          contextLength: 128000,
          visionSupported: true,
          functionCallingSupported: true,
        ),
      ];
      _selectedDefaultModelId = 'gpt-4o';
    });
  }

  Future<void> _testSingleEndpoint(LlmEndpoint ep) async {
    setState(() {
      _testingIds.add(ep.id);
      _testStatusMessages.remove(ep.id);
    });

    final sw = Stopwatch()..start();
    try {
      final targetUrl = ep.baseUrl.replaceAll(RegExp(r'/$'), '');
      await _dio.get(
        '$targetUrl/models',
        options: Options(
          headers: ep.apiKey.isNotEmpty ? {'Authorization': 'Bearer ${ep.apiKey}'} : null,
          sendTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
        ),
      );
      sw.stop();
      if (mounted) {
        setState(() {
          _latencies[ep.id] = sw.elapsedMilliseconds;
          _testStatusMessages[ep.id] = '正常响应 (${sw.elapsedMilliseconds} ms)';
        });
      }
    } catch (e) {
      sw.stop();
      if (mounted) {
        setState(() {
          // 若网络不可达或测试失败，记录测速时长并标记错误
          _latencies[ep.id] = sw.elapsedMilliseconds > 0 ? sw.elapsedMilliseconds : null;
          _testStatusMessages[ep.id] = '连接失败: ${e.toString().split('\n').first}';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _testingIds.remove(ep.id));
      }
    }
  }

  Future<void> _batchTestAll(List<LlmEndpoint> endpoints) async {
    if (_isBatchTesting || endpoints.isEmpty) return;
    setState(() => _isBatchTesting = true);

    for (final ep in endpoints) {
      if (!mounted) break;
      await _testSingleEndpoint(ep);
    }

    if (mounted) {
      setState(() => _isBatchTesting = false);
    }
  }

  Future<void> _saveCurrentEndpoint(EndpointProvider provider) async {
    final name = _nameController.text.trim();
    final baseUrl = _baseUrlController.text.trim();
    final apiKey = _apiKeyController.text.trim();

    if (name.isEmpty || baseUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写完整的端点名称与 Base URL')),
      );
      return;
    }

    final id = _selectedEndpointId ?? 'ep-${_uuid.v4().substring(0, 8)}';
    final isDefault = provider.llmEndpoints.isEmpty ||
        (_selectedEndpointId != null &&
            provider.llmEndpoints.any((e) => e.id == _selectedEndpointId && e.isDefault));

    final endpoint = LlmEndpoint(
      id: id,
      name: name,
      platform: _selectedPlatform,
      baseUrl: baseUrl,
      apiKey: apiKey,
      models: _currentModels,
      defaultModelId: _selectedDefaultModelId.isNotEmpty
          ? _selectedDefaultModelId
          : (_currentModels.isNotEmpty ? _currentModels.first.id : ''),
      isDefault: isDefault,
      enabled: true,
      mode: _selectedMode,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    await provider.saveLlmEndpoint(endpoint);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('端点「$name」已保存')),
      );
      _selectEndpoint(endpoint);
    }
  }

  Future<void> _fetchRemoteModels() async {
    final baseUrl = _baseUrlController.text.trim().replaceAll(RegExp(r'/$'), '');
    final apiKey = _apiKeyController.text.trim();

    if (baseUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先填写 Base URL')),
      );
      return;
    }

    setState(() => _isFetchingModels = true);

    try {
      final response = await _dio.get(
        '$baseUrl/models',
        options: Options(
          headers: apiKey.isNotEmpty ? {'Authorization': 'Bearer $apiKey'} : null,
          sendTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 8),
        ),
      );

      final data = response.data;
      final List<dynamic> list = data is Map ? (data['data'] as List? ?? []) : [];
      if (list.isNotEmpty) {
        final models = list.map((m) {
          final id = m['id']?.toString() ?? '';
          return LlmModelDescriptor(
            id: id,
            name: id,
            contextLength: (m['context_window'] as int?) ?? 4096,
            visionSupported: id.toLowerCase().contains('vision') || id.toLowerCase().contains('4o'),
            reasoningSupported: id.toLowerCase().contains('reasoner') || id.toLowerCase().contains('r1'),
          );
        }).toList();

        setState(() {
          _currentModels = models;
          if (_selectedDefaultModelId.isEmpty && models.isNotEmpty) {
            _selectedDefaultModelId = models.first.id;
          }
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('成功获取到 ${models.length} 个模型')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('拉取模型失败: ${e.toString().split('\n').first}')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isFetchingModels = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final endpointProv = Provider.of<EndpointProvider>(context);
    final allEndpoints = endpointProv.llmEndpoints;

    final query = _searchController.text.trim().toLowerCase();
    final filteredEndpoints = query.isEmpty
        ? allEndpoints
        : allEndpoints
            .where((e) =>
                e.name.toLowerCase().contains(query) ||
                e.platform.toLowerCase().contains(query) ||
                e.baseUrl.toLowerCase().contains(query))
            .toList();

    // 如果还没有选择且有列表，默认选中第一个
    if (_selectedEndpointId == null && !_isNewEndpoint && filteredEndpoints.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _selectedEndpointId == null && !_isNewEndpoint) {
          _selectEndpoint(filteredEndpoints.first);
        }
      });
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () =>
            _saveCurrentEndpoint(endpointProv),
      },
      child: Focus(
        autofocus: true,
        child: Container(
          color: DesktopTheme.canvasBg(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTopHeader(context, isDark, allEndpoints),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 左侧：端点卡片列表
                    Expanded(
                      flex: 6,
                      child: _buildEndpointsList(
                          context, isDark, filteredEndpoints, endpointProv),
                    ),
                    // 分隔线
                    Container(
                      width: 1,
                      color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.08),
                    ),
                    // 右侧：端点详情与基准调试面板
                    Expanded(
                      flex: 5,
                      child: _buildDetailPanel(context, isDark, endpointProv),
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

  Widget _buildTopHeader(
      BuildContext context, bool isDark, List<LlmEndpoint> endpoints) {
    final defaultEp = endpoints.where((e) => e.isDefault).firstOrNull;

    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: DesktopTheme.sidebarBg(context),
        border: Border(
          bottom: BorderSide(
            color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.08),
          ),
        ),
      ),
      child: Row(
        children: [
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.speed_rounded,
                  color: DesktopTokens.accentElectricPurple,
                  size: 26,
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '端点与基准工坊',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.3,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '已配置 ${endpoints.length} 个端点 · 默认: ${defaultEp?.name ?? "未指定"}',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // 搜索框
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: SizedBox(
              height: 34,
              child: TextField(
                controller: _searchController,
                style: const TextStyle(fontSize: 12),
                decoration: InputDecoration(
                  hintText: '搜索端点...',
                  prefixIcon: const Icon(Icons.search, size: 14),
                  filled: true,
                  fillColor: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.04),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          // 一键测速
          OutlinedButton.icon(
            onPressed: _isBatchTesting ? null : () => _batchTestAll(endpoints),
            icon: _isBatchTesting
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.bolt, size: 16),
            label: Text(_isBatchTesting ? '测速中…' : '一键测速'),
            style: OutlinedButton.styleFrom(
              foregroundColor: DesktopTokens.accentCyan,
              side: BorderSide(color: DesktopTokens.accentCyan.withValues(alpha: 0.5)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
              ),
            ),
          ),
          const SizedBox(width: 10),
          // 新建端点
          FilledButton.icon(
            onPressed: _createNewEndpoint,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('新建端点'),
            style: FilledButton.styleFrom(
              backgroundColor: DesktopTokens.accentElectricPurple,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEndpointsList(
    BuildContext context,
    bool isDark,
    List<LlmEndpoint> endpoints,
    EndpointProvider provider,
  ) {
    if (endpoints.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.dns_outlined, size: 48, color: isDark ? Colors.white24 : Colors.black26),
            const SizedBox(height: 12),
            Text(
              '暂无可用端点',
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.white54 : Colors.black54,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _createNewEndpoint,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('立即添加'),
              style: FilledButton.styleFrom(backgroundColor: DesktopTokens.accentElectricPurple),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: endpoints.length,
      itemBuilder: (context, index) {
        final ep = endpoints[index];
        final isSelected = ep.id == _selectedEndpointId;
        final isTesting = _testingIds.contains(ep.id);
        final latency = _latencies[ep.id];

        return _buildEndpointCard(
          context,
          isDark,
          ep,
          isSelected,
          isTesting,
          latency,
          provider,
        );
      },
    );
  }

  Widget _buildEndpointCard(
    BuildContext context,
    bool isDark,
    LlmEndpoint ep,
    bool isSelected,
    bool isTesting,
    int? latency,
    EndpointProvider provider,
  ) {
    Color latencyColor = Colors.grey;
    String latencyText = '未测速';

    if (isTesting) {
      latencyText = '测试中…';
      latencyColor = DesktopTokens.accentCyan;
    } else if (latency != null) {
      latencyText = '$latency ms';
      if (latency < 400) {
        latencyColor = DesktopTokens.statusSuccess;
      } else if (latency < 1200) {
        latencyColor = DesktopTokens.statusWarning;
      } else {
        latencyColor = DesktopTokens.statusDanger;
      }
    } else if (_latencies.containsKey(ep.id)) {
      latencyText = '失败';
      latencyColor = DesktopTokens.statusDanger;
    }

    return GestureDetector(
      onSecondaryTapUp: (details) {
        showDesktopContextMenu(
          context: context,
          position: details.globalPosition,
          items: [
            DesktopContextMenuItem(
              title: ep.isDefault ? '当前已是默认' : '设为默认端点',
              icon: Icons.check_circle_outline,
              onTap: ep.isDefault ? null : () => provider.setDefaultLlm(ep.id),
            ),
            DesktopContextMenuItem(
              title: '测试连通性与延迟',
              icon: Icons.bolt,
              onTap: () => _testSingleEndpoint(ep),
            ),
            const DesktopContextMenuItem.divider(),
            DesktopContextMenuItem(
              title: '删除该端点',
              icon: Icons.delete_outline,
              isDestructive: true,
              onTap: () => _confirmDeleteEndpoint(ep, provider),
            ),
          ],
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05))
              : DesktopTheme.cardBg(context),
          borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
          border: Border.all(
            color: isSelected
                ? DesktopTokens.accentElectricPurple.withValues(alpha: 0.8)
                : (isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.06)),
            width: isSelected ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
          onTap: () => _selectEndpoint(ep),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // 协议图标徽章
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: _getPlatformColor(ep.platform).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
                    border: Border.all(
                      color: _getPlatformColor(ep.platform).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Center(
                    child: Icon(
                      _getPlatformIcon(ep.platform),
                      color: _getPlatformColor(ep.platform),
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                // 中间信息
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              ep.name,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (ep.isDefault)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: DesktopTokens.accentElectricPurple.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(DesktopTokens.radiusPill),
                                border: Border.all(
                                  color: DesktopTokens.accentElectricPurple.withValues(alpha: 0.6),
                                ),
                              ),
                              child: const Text(
                                '默认',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: DesktopTokens.accentElectricPurple,
                                ),
                              ),
                            ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05),
                              borderRadius: BorderRadius.circular(DesktopTokens.radiusPill),
                            ),
                            child: Text(
                              ep.platform.toUpperCase(),
                              style: TextStyle(
                                fontSize: 10,
                                color: isDark ? Colors.white70 : Colors.black87,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        ep.baseUrl,
                        style: TextStyle(
                          fontSize: 12,
                          fontFamily: 'monospace',
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Text(
                            '${ep.models.length} 个模型',
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark ? Colors.white38 : Colors.black45,
                            ),
                          ),
                          const SizedBox(width: 10),
                          if (ep.defaultModelId.isNotEmpty)
                            Flexible(
                              child: Text(
                                '默认: ${ep.defaultModelId}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: DesktopTokens.accentCyan,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                // 延迟仪表与操作区
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: latencyColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(DesktopTokens.radiusPill),
                        border: Border.all(color: latencyColor.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: latencyColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            latencyText,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: latencyColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: '测速',
                          icon: const Icon(Icons.speed, size: 18),
                          onPressed: () => _testSingleEndpoint(ep),
                        ),
                        if (!ep.isDefault)
                          TextButton(
                            onPressed: () => provider.setDefaultLlm(ep.id),
                            child: const Text('设为默认', style: TextStyle(fontSize: 12)),
                          ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailPanel(
      BuildContext context, bool isDark, EndpointProvider provider) {
    if (_selectedEndpointId == null && !_isNewEndpoint) {
      return Center(
        child: Text(
          '请在左侧选择端点查看详情或配置',
          style: TextStyle(
            fontSize: 13,
            color: isDark ? Colors.white38 : Colors.black38,
          ),
        ),
      );
    }

    return Container(
      color: DesktopTheme.sidebarBg(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 面板顶部标题
          Container(
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.08),
                ),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _isNewEndpoint ? Icons.add_circle_outline : Icons.tune_rounded,
                  size: 18,
                  color: DesktopTokens.accentElectricPurple,
                ),
                const SizedBox(width: 8),
                Text(
                  _isNewEndpoint ? '新建端点配置' : '端点配置与诊断',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: () => _saveCurrentEndpoint(provider),
                  icon: const Icon(Icons.check, size: 16),
                  label: const Text('保存修改 (Ctrl+S)'),
                  style: FilledButton.styleFrom(
                    backgroundColor: DesktopTokens.accentElectricPurple,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // 表单内容
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. 基础连接参数
                  _buildSectionHeader('连接参数', Icons.settings_input_component_rounded, isDark),
                  const SizedBox(height: 12),
                  // 平台预设
                  Row(
                    children: [
                      const SizedBox(
                        width: 90,
                        child: Text('服务平台', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                      ),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _platforms.any((p) => p['key'] == _selectedPlatform)
                              ? _selectedPlatform
                              : 'custom',
                          items: _platforms.map((p) {
                            return DropdownMenuItem<String>(
                              value: p['key'],
                              child: Text(p['name']!),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() {
                                _selectedPlatform = val;
                                final found = _platforms.firstWhere((p) => p['key'] == val);
                                if (found['url']!.isNotEmpty) {
                                  _baseUrlController.text = found['url']!;
                                }
                              });
                            }
                          },
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // 端点名称
                  Row(
                    children: [
                      const SizedBox(
                        width: 90,
                        child: Text('端点名称', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _nameController,
                          style: const TextStyle(fontSize: 13),
                          decoration: InputDecoration(
                            hintText: '如：公司 OpenAI 代理 / 个人 DeepSeek',
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // Base URL
                  Row(
                    children: [
                      const SizedBox(
                        width: 90,
                        child: Text('Base URL', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _baseUrlController,
                          style: const TextStyle(fontSize: 13, fontFamily: 'monospace'),
                          decoration: InputDecoration(
                            hintText: 'https://api.openai.com/v1',
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // API Key
                  Row(
                    children: [
                      const SizedBox(
                        width: 90,
                        child: Text('API Key', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _apiKeyController,
                          obscureText: _obscureApiKey,
                          style: const TextStyle(fontSize: 13, fontFamily: 'monospace'),
                          decoration: InputDecoration(
                            hintText: 'sk-...',
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            suffixIcon: IconButton(
                              icon: Icon(_obscureApiKey ? Icons.visibility_off : Icons.visibility, size: 18),
                              onPressed: () => setState(() => _obscureApiKey = !_obscureApiKey),
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // 2. 诊断与延迟基准测试
                  _buildSectionHeader('连通性与基准测速', Icons.bolt_rounded, isDark),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.black.withValues(alpha: 0.02),
                      borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
                      border: Border.all(
                        color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.06),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            OutlinedButton.icon(
                              onPressed: _isTestingCurrent
                                  ? null
                                  : () async {
                                      setState(() => _isTestingCurrent = true);
                                      final tempEp = LlmEndpoint(
                                        id: _selectedEndpointId ?? 'temp',
                                        name: _nameController.text,
                                        platform: _selectedPlatform,
                                        baseUrl: _baseUrlController.text,
                                        apiKey: _apiKeyController.text,
                                        models: _currentModels,
                                        defaultModelId: _selectedDefaultModelId,
                                        isDefault: false,
                                        enabled: true,
                                        createdAt: DateTime.now(),
                                        updatedAt: DateTime.now(),
                                      );
                                      await _testSingleEndpoint(tempEp);
                                      if (mounted) {
                                        setState(() => _isTestingCurrent = false);
                                      }
                                    },
                              icon: _isTestingCurrent
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Icons.play_arrow_rounded, size: 16),
                              label: Text(_isTestingCurrent ? '诊断中…' : '立即测试连通性'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: DesktopTokens.accentCyan,
                                side: BorderSide(color: DesktopTokens.accentCyan.withValues(alpha: 0.6)),
                              ),
                            ),
                            const Spacer(),
                            if (_selectedEndpointId != null &&
                                _testStatusMessages.containsKey(_selectedEndpointId))
                              Flexible(
                                child: Text(
                                  _testStatusMessages[_selectedEndpointId]!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: _latencies[_selectedEndpointId] != null
                                        ? DesktopTokens.statusSuccess
                                        : DesktopTokens.statusDanger,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // 3. 模型托管与拉取
                  _buildSectionHeader('可用模型 (${_currentModels.length})', Icons.auto_awesome_rounded, isDark),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: _isFetchingModels ? null : _fetchRemoteModels,
                        icon: _isFetchingModels
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.cloud_download_outlined, size: 16),
                        label: Text(_isFetchingModels ? '拉取中…' : '从远端获取模型列表'),
                      ),
                      const Spacer(),
                      Text(
                        '默认模型: ${_selectedDefaultModelId.isEmpty ? "未指定" : _selectedDefaultModelId}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: DesktopTokens.accentElectricPurple,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // 模型列表展示
                  Container(
                    height: 220,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white.withValues(alpha: 0.02) : Colors.black.withValues(alpha: 0.02),
                      borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
                      border: Border.all(
                        color: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.06),
                      ),
                    ),
                    child: _currentModels.isEmpty
                        ? const Center(
                            child: Text(
                              '暂无模型，点击上方按钮从远端拉取或手动添加',
                              style: TextStyle(fontSize: 12, color: Colors.grey),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(8),
                            itemCount: _currentModels.length,
                            separatorBuilder: (context, _) => const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final m = _currentModels[index];
                              final isDefault = m.id == _selectedDefaultModelId;

                              return ListTile(
                                dense: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                                leading: Icon(
                                  isDefault ? Icons.radio_button_checked : Icons.radio_button_off,
                                  size: 16,
                                  color: isDefault ? DesktopTokens.accentElectricPurple : Colors.grey,
                                ),
                                title: Row(
                                  children: [
                                    Text(m.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                                    const SizedBox(width: 8),
                                    if (m.visionSupported)
                                      _buildSmallPill('Vision', DesktopTokens.accentCyan, isDark),
                                    if (m.reasoningSupported)
                                      _buildSmallPill('Reasoning', DesktopTokens.accentElectricPurple, isDark),
                                  ],
                                ),
                                subtitle: Text(
                                  'ID: ${m.id} · 上下文: ${m.contextLength}',
                                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.close, size: 14),
                                  onPressed: () {
                                    setState(() {
                                      _currentModels.removeAt(index);
                                      if (_selectedDefaultModelId == m.id && _currentModels.isNotEmpty) {
                                        _selectedDefaultModelId = _currentModels.first.id;
                                      }
                                    });
                                  },
                                ),
                                onTap: () {
                                  setState(() {
                                    _selectedDefaultModelId = m.id;
                                  });
                                },
                              );
                            },
                          ),
                  ),
                  const SizedBox(height: 12),
                  // 手动添加单个模型
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _customModelIdController,
                          style: const TextStyle(fontSize: 12),
                          decoration: InputDecoration(
                            hintText: '手动添加模型 ID (如 gpt-4o-mini)',
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () {
                          final id = _customModelIdController.text.trim();
                          if (id.isNotEmpty && !_currentModels.any((m) => m.id == id)) {
                            setState(() {
                              _currentModels.add(
                                LlmModelDescriptor(
                                  id: id,
                                  name: id,
                                  contextLength: 128000,
                                  visionSupported: id.contains('vision') || id.contains('4o'),
                                  reasoningSupported: id.contains('r1') || id.contains('o1'),
                                ),
                              );
                              if (_selectedDefaultModelId.isEmpty) {
                                _selectedDefaultModelId = id;
                              }
                              _customModelIdController.clear();
                            });
                          }
                        },
                        child: const Text('添加'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon, bool isDark) {
    return Row(
      children: [
        Icon(icon, size: 16, color: DesktopTokens.accentElectricPurple),
        const SizedBox(width: 6),
        Text(
          title,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  Widget _buildSmallPill(String label, Color color, bool isDark) {
    return Container(
      margin: const EdgeInsets.only(right: 4),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(DesktopTokens.radiusPill),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }

  void _confirmDeleteEndpoint(LlmEndpoint ep, EndpointProvider provider) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除端点'),
        content: Text('确定要删除端点「${ep.name}」吗？此操作无法撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: DesktopTokens.statusDanger),
            onPressed: () async {
              Navigator.pop(context);
              await provider.deleteLlmEndpoint(ep.id);
              if (_selectedEndpointId == ep.id) {
                setState(() {
                  _selectedEndpointId = null;
                });
              }
            },
            child: const Text('删除'),
          ),
        ],
      ),
    );
  }

  Color _getPlatformColor(String platform) {
    switch (platform.toLowerCase()) {
      case 'deepseek':
        return Colors.blue;
      case 'anthropic':
        return Colors.orange;
      case 'gemini':
        return Colors.purple;
      case 'openai':
        return Colors.teal;
      case 'ollama':
        return Colors.green;
      default:
        return Colors.indigo;
    }
  }

  IconData _getPlatformIcon(String platform) {
    switch (platform.toLowerCase()) {
      case 'deepseek':
      case 'openai':
      case 'anthropic':
      case 'gemini':
        return Icons.cloud_done_rounded;
      case 'ollama':
      case 'vllm':
        return Icons.computer_rounded;
      default:
        return Icons.hub_rounded;
    }
  }
}
