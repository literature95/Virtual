import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/conversation.dart';
import '../../models/endpoint.dart';
import '../../providers/endpoint_provider.dart';
import '../../services/api_service.dart';
import 'desktop_theme.dart';

/// 桌面端双模型对比竞技场 (DesktopArenaView)
///
/// 采用 50% / 50% 真分屏双路并发对战布局：
/// - 模型 A / 模型 B 并行配置与模型切换
/// - 真实指标诊断看板：TTFT (首字时间)、吞吐速度 (tokens/s)、总生成量
/// - 底部统一广播输入栏、快捷对战预设与投票裁决
class DesktopArenaView extends StatefulWidget {
  const DesktopArenaView({super.key});

  @override
  State<DesktopArenaView> createState() => _DesktopArenaViewState();
}

class _DesktopArenaViewState extends State<DesktopArenaView> {
  final _promptController = TextEditingController();

  // 模型 A 状态
  String? _endpointIdA;
  String? _modelIdA;
  String _outputA = '';
  bool _isLoadingA = false;
  int? _ttftA; // ms
  double? _speedA; // tokens/s
  int _tokenCountA = 0;
  int _votesA = 0;

  // 模型 B 状态
  String? _endpointIdB;
  String? _modelIdB;
  String _outputB = '';
  bool _isLoadingB = false;
  int? _ttftB; // ms
  double? _speedB; // tokens/s
  int _tokenCountB = 0;
  int _votesB = 0;

  int _ties = 0;
  bool _isBroadcasting = false;

  final List<String> _presets = [
    '请用生动且具有性格特点的语气向我介绍你所处的赛博朋克世界观与你的黑客日常。',
    '设计一个高并发、低延迟的分布式角色卡与世界书同步系统的微服务架构方案。',
    '有三个箱子，分别装有苹果、橘子、苹果和橘子的混合。所有标签都是错的。你只允许从其中一个箱子拿出一个水果，如何判断所有箱子的正确水果？给出严谨推导。',
    '写一首关于夜间降落在霓虹雨夜都市里的仿生人的抒情诗，语言兼具未来感与情绪张力。',
  ];

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  void _initSelectedEndpoints(List<LlmEndpoint> endpoints) {
    if (endpoints.isEmpty) return;

    if (_endpointIdA == null || !endpoints.any((e) => e.id == _endpointIdA)) {
      _endpointIdA = endpoints.first.id;
      final epA = endpoints.first;
      _modelIdA = epA.defaultModelId.isNotEmpty
          ? epA.defaultModelId
          : (epA.models.isNotEmpty ? epA.models.first.id : null);
    }

    if (_endpointIdB == null || !endpoints.any((e) => e.id == _endpointIdB)) {
      final epB = endpoints.length > 1 ? endpoints[1] : endpoints.first;
      _endpointIdB = epB.id;
      _modelIdB = epB.defaultModelId.isNotEmpty
          ? epB.defaultModelId
          : (epB.models.isNotEmpty ? epB.models.first.id : null);
    }
  }

  Future<void> _broadcast() async {
    final prompt = _promptController.text.trim();
    if (prompt.isEmpty || _isBroadcasting) return;

    final endpointProv = Provider.of<EndpointProvider>(context, listen: false);
    final epA = endpointProv.llmEndpoints.where((e) => e.id == _endpointIdA).firstOrNull;
    final epB = endpointProv.llmEndpoints.where((e) => e.id == _endpointIdB).firstOrNull;

    if (epA == null || epB == null || _modelIdA == null || _modelIdB == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先为两侧选择有效的模型端点')),
      );
      return;
    }

    setState(() {
      _isBroadcasting = true;
      _outputA = '';
      _outputB = '';
      _isLoadingA = true;
      _isLoadingB = true;
      _ttftA = null;
      _ttftB = null;
      _speedA = null;
      _speedB = null;
      _tokenCountA = 0;
      _tokenCountB = 0;
    });

    final messages = [
      {'role': 'user', 'content': prompt},
    ];

    // 并发启动双路推理
    await Future.wait([
      _executeGeneration(
        endpoint: epA,
        modelId: _modelIdA!,
        messages: messages,
        isSideA: true,
      ),
      _executeGeneration(
        endpoint: epB,
        modelId: _modelIdB!,
        messages: messages,
        isSideA: false,
      ),
    ]);

    if (mounted) {
      setState(() => _isBroadcasting = false);
    }
  }

  Future<void> _executeGeneration({
    required LlmEndpoint endpoint,
    required String modelId,
    required List<Map<String, dynamic>> messages,
    required bool isSideA,
  }) async {
    final sw = Stopwatch()..start();
    int? firstTokenTime;
    final buffer = StringBuffer();
    int tokens = 0;

    try {
      final adapter = ApiService().getAdapter(endpoint);
      final stream = adapter.chatCompletionsStream(
        model: modelId,
        messages: messages,
        settings: ChatSettings(maxTokens: 1024, temperature: 0.7),
      );

      await for (final chunk in stream) {
        if (!mounted) break;
        if (firstTokenTime == null && chunk.content.isNotEmpty) {
          firstTokenTime = sw.elapsedMilliseconds;
        }
        buffer.write(chunk.content);
        tokens += (chunk.content.length ~/ 2) + 1; // 粗略估算或使用真实 token

        setState(() {
          if (isSideA) {
            _outputA = buffer.toString();
            _ttftA = firstTokenTime;
            _tokenCountA = tokens;
          } else {
            _outputB = buffer.toString();
            _ttftB = firstTokenTime;
            _tokenCountB = tokens;
          }
        });
      }
      sw.stop();
      final totalSeconds = sw.elapsedMilliseconds / 1000.0;
      final speed = totalSeconds > 0 ? (tokens / totalSeconds) : 0.0;

      if (mounted) {
        setState(() {
          if (isSideA) {
            _speedA = speed;
            _isLoadingA = false;
          } else {
            _speedB = speed;
            _isLoadingB = false;
          }
        });
      }
    } catch (e) {
      sw.stop();
      if (mounted) {
        setState(() {
          final errText = '【生成失败】: ${e.toString().split("\n").first}';
          if (isSideA) {
            _outputA = errText;
            _isLoadingA = false;
          } else {
            _outputB = errText;
            _isLoadingB = false;
          }
        });
      }
    }
  }

  void _resetArena() {
    setState(() {
      _outputA = '';
      _outputB = '';
      _ttftA = null;
      _ttftB = null;
      _speedA = null;
      _speedB = null;
      _tokenCountA = 0;
      _tokenCountB = 0;
      _promptController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final endpointProv = Provider.of<EndpointProvider>(context);
    final allEndpoints = endpointProv.llmEndpoints;

    _initSelectedEndpoints(allEndpoints);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, control: true): _broadcast,
      },
      child: Focus(
        autofocus: true,
        child: Container(
          color: DesktopTheme.canvasBg(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. 顶部竞技场控制栏
              _buildTopHeader(context, isDark),
              // 2. 双屏 50% / 50% 对战画布
              Expanded(
                child: allEndpoints.isEmpty
                    ? _buildEmptyEndpointsGuide(context, isDark)
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 模型 A (左 50%)
                          Expanded(
                            child: _buildModelPane(
                              context,
                              isDark,
                              title: '模型 A',
                              isSideA: true,
                              allEndpoints: allEndpoints,
                              selectedEndpointId: _endpointIdA,
                              selectedModelId: _modelIdA,
                              output: _outputA,
                              isLoading: _isLoadingA,
                              ttft: _ttftA,
                              speed: _speedA,
                              tokenCount: _tokenCountA,
                              votes: _votesA,
                              onVote: () => setState(() => _votesA++),
                              onEndpointChanged: (id) {
                                final ep = allEndpoints.firstWhere((e) => e.id == id);
                                setState(() {
                                  _endpointIdA = id;
                                  _modelIdA = ep.models.isNotEmpty ? ep.models.first.id : null;
                                });
                              },
                              onModelChanged: (m) => setState(() => _modelIdA = m),
                            ),
                          ),
                          // 中轴分割线
                          Container(
                            width: 1,
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.black.withValues(alpha: 0.08),
                          ),
                          // 模型 B (右 50%)
                          Expanded(
                            child: _buildModelPane(
                              context,
                              isDark,
                              title: '模型 B',
                              isSideA: false,
                              allEndpoints: allEndpoints,
                              selectedEndpointId: _endpointIdB,
                              selectedModelId: _modelIdB,
                              output: _outputB,
                              isLoading: _isLoadingB,
                              ttft: _ttftB,
                              speed: _speedB,
                              tokenCount: _tokenCountB,
                              votes: _votesB,
                              onVote: () => setState(() => _votesB++),
                              onEndpointChanged: (id) {
                                final ep = allEndpoints.firstWhere((e) => e.id == id);
                                setState(() {
                                  _endpointIdB = id;
                                  _modelIdB = ep.models.isNotEmpty ? ep.models.first.id : null;
                                });
                              },
                              onModelChanged: (m) => setState(() => _modelIdB = m),
                            ),
                          ),
                        ],
                      ),
              ),
              // 3. 底部并发广播指令栏
              _buildBroadcastBottomBar(context, isDark),
            ],
          ),
        ),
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
            Icons.compare_arrows_rounded,
            color: DesktopTokens.accentElectricPurple,
            size: 26,
          ),
          const SizedBox(width: 12),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '双模型对比竞技场',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '同提示词并发双路推理 · 首字延迟 TTFT 与生成吞吐吞吐测速',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white54 : Colors.black54,
                ),
              ),
            ],
          ),
          const Spacer(),
          // 快捷对战预设
          PopupMenuButton<String>(
            tooltip: '加载经典对战预设',
            icon: const Icon(Icons.flash_on_rounded, size: 20),
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'preset_0', child: Text('角色拟真与情感表达')),
              const PopupMenuItem(value: 'preset_1', child: Text('架构设计与代码重构')),
              const PopupMenuItem(value: 'preset_2', child: Text('复杂推理与逻辑辨析')),
              const PopupMenuItem(value: 'preset_3', child: Text('创意世界观文学创作')),
            ],
            onSelected: (val) {
              final index = int.parse(val.replaceFirst('preset_', ''));
              setState(() {
                _promptController.text = _presets[index];
              });
            },
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: '清空对战画布',
            icon: const Icon(Icons.refresh_rounded, size: 20),
            onPressed: _resetArena,
          ),
        ],
      ),
    );
  }

  Widget _buildModelPane(
    BuildContext context,
    bool isDark, {
    required String title,
    required bool isSideA,
    required List<LlmEndpoint> allEndpoints,
    required String? selectedEndpointId,
    required String? selectedModelId,
    required String output,
    required bool isLoading,
    required int? ttft,
    required double? speed,
    required int tokenCount,
    required int votes,
    required VoidCallback onVote,
    required ValueChanged<String> onEndpointChanged,
    required ValueChanged<String> onModelChanged,
  }) {
    final currentEndpoint = allEndpoints
        .where((e) => e.id == selectedEndpointId)
        .firstOrNull;
    final availableModels = currentEndpoint?.models ?? [];

    return Container(
      color: isDark ? Colors.transparent : Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. 模型选择与诊断信息栏
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.02)
                  : Colors.black.withValues(alpha: 0.02),
              border: Border(
                bottom: BorderSide(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.06),
                ),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isSideA
                        ? DesktopTokens.accentElectricPurple.withValues(alpha: 0.15)
                        : DesktopTokens.accentCyan.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(DesktopTokens.radiusPill),
                  ),
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isSideA
                          ? DesktopTokens.accentElectricPurple
                          : DesktopTokens.accentCyan,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // 端点选择
                Flexible(
                  flex: 2,
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isDense: true,
                      isExpanded: true,
                      value: selectedEndpointId,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      items: allEndpoints.map((e) {
                        return DropdownMenuItem(
                          value: e.id,
                          child: Text(e.name, overflow: TextOverflow.ellipsis),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) onEndpointChanged(val);
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // 模型选择
                if (availableModels.isNotEmpty)
                  Flexible(
                    flex: 3,
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        isDense: true,
                        isExpanded: true,
                        value: availableModels.any((m) => m.id == selectedModelId)
                            ? selectedModelId
                            : availableModels.first.id,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                        items: availableModels.map((m) {
                          return DropdownMenuItem(
                            value: m.id,
                            child: Text(m.name, overflow: TextOverflow.ellipsis),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) onModelChanged(val);
                        },
                      ),
                    ),
                  ),
                const SizedBox(width: 8),
                // 投票按钮
                OutlinedButton.icon(
                  onPressed: output.isNotEmpty ? onVote : null,
                  icon: const Icon(Icons.thumb_up_alt_outlined, size: 14),
                  label: Text('胜出 ($votes)'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: isSideA
                        ? DesktopTokens.accentElectricPurple
                        : DesktopTokens.accentCyan,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                ),
              ],
            ),
          ),

          // 2. 实时性能诊断指标徽章
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.01)
                  : Colors.black.withValues(alpha: 0.01),
              border: Border(
                bottom: BorderSide(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.04)
                      : Colors.black.withValues(alpha: 0.04),
                ),
              ),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildMetricChip(
                    'TTFT (首字)',
                    ttft != null ? '$ttft ms' : (isLoading ? '等待首字…' : '--'),
                    Icons.timer_outlined,
                    isDark,
                  ),
                  const SizedBox(width: 16),
                  _buildMetricChip(
                    '吞吐速度',
                    speed != null ? '${speed.toStringAsFixed(1)} tok/s' : '--',
                    Icons.speed_rounded,
                    isDark,
                  ),
                  const SizedBox(width: 16),
                  _buildMetricChip(
                    '生成字数',
                    '$tokenCount 字/tok',
                    Icons.text_fields_rounded,
                    isDark,
                  ),
                ],
              ),
            ),
          ),

          // 3. 模型回复正文画布
          Expanded(
            child: output.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 36,
                          color: isDark ? Colors.white12 : Colors.black12,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          isLoading ? '正在并发实时接收流式响应…' : '就绪 · 底部输入提示词并发广播',
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark ? Colors.white38 : Colors.black38,
                          ),
                        ),
                      ],
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: SelectableText(
                      output,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.6,
                        color: isDark ? Colors.white.withValues(alpha: 0.9) : Colors.black87,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricChip(
      String label, String value, IconData icon, bool isDark) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: isDark ? Colors.white38 : Colors.black38),
        const SizedBox(width: 4),
        Text(
          '$label: ',
          style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black54),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            fontFamily: 'monospace',
            color: isDark ? Colors.white.withValues(alpha: 0.87) : Colors.black87,
          ),
        ),
      ],
    );
  }

  // 底部统一并发广播指令栏
  Widget _buildBroadcastBottomBar(BuildContext context, bool isDark) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      decoration: BoxDecoration(
        color: DesktopTheme.sidebarBg(context),
        border: Border(
          top: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.08),
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.1)
                      : Colors.black.withValues(alpha: 0.1),
                ),
              ),
              child: TextField(
                controller: _promptController,
                maxLines: 3,
                minLines: 1,
                style: const TextStyle(fontSize: 13),
                decoration: const InputDecoration(
                  hintText: '输入对战提示词 (Ctrl + Enter 双路并发广播)...',
                  contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: InputBorder.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(
            onPressed: (_outputA.isNotEmpty || _outputB.isNotEmpty)
                ? () => setState(() => _ties++)
                : null,
            child: Text('平局 ($_ties)'),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: _isBroadcasting ? null : _broadcast,
            icon: _isBroadcasting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.send_rounded, size: 16),
            label: const Text('并发广播'),
            style: FilledButton.styleFrom(
              backgroundColor: DesktopTokens.accentElectricPurple,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyEndpointsGuide(BuildContext context, bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.hub_outlined, size: 48, color: isDark ? Colors.white24 : Colors.black26),
          const SizedBox(height: 12),
          const Text('暂无可用模型端点，请先前往端点工坊配置至少 1 个大模型', style: TextStyle(fontSize: 14)),
        ],
      ),
    );
  }
}
