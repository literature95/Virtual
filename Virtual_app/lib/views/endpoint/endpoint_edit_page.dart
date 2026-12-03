import 'dart:async';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';

import '../../config/app_feature_flags.dart';
import '../../providers/endpoint_provider.dart';
import '../../models/endpoint.dart';
import '../../models/conversation.dart';
import '../../services/api_service.dart';
import '../../services/builtin_model_service.dart';
import '../../services/local_model_service.dart';
import '../../services/model_registry_service.dart';
import '../auth/legal_docs.dart';

/// 端点编辑/新建页面
class EndpointEditPage extends StatefulWidget {
  final String? endpointId;

  const EndpointEditPage({super.key, this.endpointId});

  @override
  State<EndpointEditPage> createState() => _EndpointEditPageState();
}

class _EndpointEditPageState extends State<EndpointEditPage> {
  final _nameController = TextEditingController();
  final _baseUrlController = TextEditingController();
  final _apiKeyController = TextEditingController();
  final _modelSearchController = TextEditingController();
  final _customModelIdController = TextEditingController();
  final _customModelNameController = TextEditingController();

  String _selectedPlatform = 'openai';
  bool _isDefault = false;
  bool _enabled = true;
  bool _obscureApiKey = true;
  bool _isEditing = false;
  bool _isLoading = true;
  bool _isFetchingModels = false;
  bool _isDetectingLocal = false;
  bool _showAdvanced = false;

  List<LlmModelDescriptor> _selectedModels = [];

  /// 接口默认模型（从已添加模型中点选；对话未显式选模型时优先用它）
  String _defaultModelId = '';
  bool _testingConnection = false;
  Map<String, String> _customParams = {};

  // ===== 部署型（本地模型）字段 =====
  EndpointMode _mode = EndpointMode.access;

  /// 本地提示词组装模式（精简 / 完整），仅部署型生效
  LocalPromptMode _localPromptMode = LocalPromptMode.concise;

  /// 当前模型文件状态（是否存在 / 字节数）与是否位于 App 模型目录
  LocalModelStatus? _modelStatus;
  bool _modelManaged = false;
  Timer? _modelStatusTimer;

  final _localModelPathController = TextEditingController();
  final _contextSizeController = TextEditingController();
  final _maxTokensController = TextEditingController();
  final _temperatureController = TextEditingController();
  final _topPController = TextEditingController();
  int _contextSize = LlmEndpoint.kDefaultContextSize;
  bool _useGpu = true;
  int _threadCount = 0;
  double _temperature = LlmEndpoint.kDefaultTemperature;
  double _topP = LlmEndpoint.kDefaultTopP;
  int _maxTokens = LlmEndpoint.kDefaultMaxTokens;
  double _repetitionPenalty = LlmEndpoint.kDefaultRepetitionPenalty;

  /// 同步部署型数值字段到 controller（仅初始化/加载时调用）
  void _syncDeployControllers() {
    _contextSizeController.text = '$_contextSize';
    _maxTokensController.text = '$_maxTokens';
    _temperatureController.text = _temperature.toStringAsFixed(2);
    _topPController.text = _topP.toStringAsFixed(2);
  }

  static const List<Map<String, String>> _platforms = [
    {'key': 'openai', 'name': 'OpenAI 兼容', 'url': 'https://api.openai.com/v1'},
    {
      'key': 'anthropic',
      'name': 'Anthropic',
      'url': 'https://api.anthropic.com/v1'
    },
    {
      'key': 'gemini',
      'name': 'Google Gemini',
      'url': 'https://generativelanguage.googleapis.com/v1beta'
    },
    {'key': 'deepseek', 'name': 'DeepSeek', 'url': 'https://api.deepseek.com'},
    {
      'key': 'vertex_ai',
      'name': 'Google Vertex AI',
      'url': 'https://aiplatform.googleapis.com'
    },
    {'key': 'groq', 'name': 'Groq', 'url': 'https://api.groq.com/openai/v1'},
    {
      'key': 'moonshot',
      'name': 'Kimi (月之暗面)',
      'url': 'https://api.moonshot.cn/v1'
    },
    {
      'key': 'qwen',
      'name': 'Qwen (通义千问)',
      'url': 'https://dashscope.aliyuncs.com/compatible-mode/v1'
    },
    {
      'key': 'glm',
      'name': 'GLM (智谱清言)',
      'url': 'https://open.bigmodel.cn/api/paas/v4'
    },
    {'key': 'ollama', 'name': 'Ollama', 'url': 'http://localhost:11434/v1'},
    {
      'key': 'openrouter',
      'name': 'OpenRouter',
      'url': 'https://openrouter.ai/api/v1'
    },
    {'key': 'xai', 'name': 'xAI (Grok)', 'url': 'https://api.x.ai/v1'},
    {
      'key': 'poprouter',
      'name': 'PopRouter',
      'url': 'https://api.poprouter.ai'
    },
    {'key': 'volink', 'name': 'Volink', 'url': 'https://api.volink.org'},
    {'key': 'novelai', 'name': 'NovelAI', 'url': 'https://image.novelai.net'},
    {'key': 'custom', 'name': '自定义', 'url': ''},
  ];

  @override
  void initState() {
    super.initState();
    _isEditing = widget.endpointId != null;
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    // 加载模型注册表
    final registry = ModelRegistryService();
    if (!registry.isLoaded) {
      await registry.load();
    }

    // 如果是编辑模式，加载端点数据
    if (_isEditing && widget.endpointId != null) {
      if (!mounted) return;
      final provider = context.read<EndpointProvider>();
      final endpoint = provider.llmEndpoints.firstWhere(
        (e) => e.id == widget.endpointId,
        orElse: () => throw 'Endpoint not found',
      );
      _nameController.text = endpoint.name;
      _baseUrlController.text = endpoint.baseUrl;
      _apiKeyController.text = endpoint.apiKey;
      _selectedPlatform = endpoint.platform;
      _isDefault = endpoint.isDefault;
      _enabled = endpoint.enabled;
      _selectedModels = List.from(endpoint.models);
      _defaultModelId = endpoint.defaultModelId;
      _customParams = Map.from(endpoint.customParams);
      _mode = AppFeatureFlags.localDeployEnabled
          ? endpoint.mode
          : EndpointMode.access;
      _localModelPathController.text = endpoint.localModelPath;
      _localPromptMode = endpoint.localPromptMode;
      _contextSize = endpoint.contextSize;
      _useGpu = endpoint.useGpu;
      _threadCount = endpoint.threadCount;
      _temperature = endpoint.temperature;
      _topP = endpoint.topP;
      _maxTokens = endpoint.maxTokens;
      _repetitionPenalty = endpoint.repetitionPenalty;
    }
    _syncDeployControllers();
    _refreshModelStatus();

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _baseUrlController.dispose();
    _apiKeyController.dispose();
    _modelSearchController.dispose();
    _customModelIdController.dispose();
    _customModelNameController.dispose();
    _localModelPathController.dispose();
    _modelStatusTimer?.cancel();
    _contextSizeController.dispose();
    _maxTokensController.dispose();
    _temperatureController.dispose();
    _topPController.dispose();
    super.dispose();
  }

  void _onPlatformChanged(String? platform) {
    if (platform == null) return;
    setState(() {
      _selectedPlatform = platform;
      // 自动填充默认 Base URL
      final plat = _platforms.firstWhere(
        (p) => p['key'] == platform,
        orElse: () => {'url': ''},
      );
      final defaultUrl = plat['url'] ?? '';
      if (defaultUrl.isNotEmpty) {
        _baseUrlController.text = defaultUrl;
      }
      // 自动填充名称（如果为空）
      if (_nameController.text.isEmpty) {
        _nameController.text = plat['name'] ?? platform;
      }
    });
  }

  /// 连接测试：用当前表单配置临时构建端点，发一条 1-token 请求验证连通性。
  /// 不依赖已保存的数据——未保存的新接口也能直接测。
  Future<void> _testConnection() async {
    final name = _nameController.text.trim();
    final baseUrl =
        _baseUrlController.text.trim().replaceAll(RegExp(r'/$'), '');
    final apiKey = _apiKeyController.text.trim();

    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入接口名称')),
      );
      return;
    }
    if (baseUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入 Base URL')),
      );
      return;
    }
    if (apiKey.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入 API Key')),
      );
      return;
    }
    if (_selectedModels.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先添加或获取模型')),
      );
      return;
    }

    final testModelId = _defaultModelId.isNotEmpty
        ? _defaultModelId
        : _selectedModels.first.id;

    setState(() => _testingConnection = true);

    // 临时端点：只用于本次测试，不落库（ApiService 用新实例避免适配器缓存）
    final testEndpoint = LlmEndpoint(
      id: 'conn-test-${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      platform: _selectedPlatform,
      baseUrl: baseUrl,
      apiKey: apiKey,
      models: _selectedModels,
      defaultModelId: _defaultModelId,
      customParams: _customParams,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    try {
      final adapter = ApiService().getAdapter(testEndpoint);
      final sw = Stopwatch()..start();
      // 预置思考类模型兼容值（kimi-k3 等要求 temperature=1、top_p=0.95）；
      // 若服务端仍报 "invalid <param>: only <v> is allowed" 类约束，
      // 解析出允许值后自动重试一次（连通性测试与采样随机性无关）。
      var settings = ChatSettings(maxTokens: 8, temperature: 1.0, topP: 0.95);
      dynamic resp;
      try {
        resp = await adapter.chatCompletions(
          model: testModelId,
          messages: const [
            {'role': 'user', 'content': 'Hi'},
          ],
          settings: settings,
        );
      } catch (e) {
        final m = RegExp(
          r'invalid\s+(\w+):\s*only\s+([\d.]+)\s+is\s+allowed',
          caseSensitive: false,
        ).firstMatch(e.toString());
        if (m == null) rethrow;
        final param = m.group(1)!.toLowerCase().replaceAll('_', '');
        final value = double.tryParse(m.group(2)!);
        if (value == null) rethrow;
        if (param == 'temperature') {
          settings = ChatSettings(
              maxTokens: 8, temperature: value, topP: settings.topP);
        } else if (param == 'topp') {
          settings = ChatSettings(
              maxTokens: 8, temperature: settings.temperature, topP: value);
        } else {
          rethrow;
        }
        resp = await adapter.chatCompletions(
          model: testModelId,
          messages: const [
            {'role': 'user', 'content': 'Hi'},
          ],
          settings: settings,
        );
      }
      sw.stop();

      if (mounted) {
        final ms = sw.elapsedMilliseconds;
        final preview = resp.content.trim();
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Row(
              children: [
                Icon(Icons.check_circle,
                    color: Theme.of(ctx).colorScheme.primary),
                const SizedBox(width: 8),
                const Text('连接成功'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _testInfoRow('耗时', '${(ms / 1000).toStringAsFixed(1)} 秒'),
                _testInfoRow('模型', testModelId),
                if (preview.isNotEmpty) _testInfoRow('回复', preview),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('好的'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        final msg = e.toString();
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Row(
              children: [
                Icon(Icons.error_outline,
                    color: Theme.of(ctx).colorScheme.error),
                const SizedBox(width: 8),
                const Text('连接失败'),
              ],
            ),
            content: SingleChildScrollView(
              child: Text(
                msg.length > 400 ? '${msg.substring(0, 400)}…' : msg,
                style: const TextStyle(fontSize: 13),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('关闭'),
              ),
            ],
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _testingConnection = false);
    }
  }

  Widget _testInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 56,
            child: Text(label,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 13.5)),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontSize: 13.5)),
          ),
        ],
      ),
    );
  }

  Future<void> _saveEndpoint() async {
    final name = _nameController.text.trim();
    final baseUrl =
        _baseUrlController.text.trim().replaceAll(RegExp(r'/$'), '');
    final apiKey = _apiKeyController.text.trim();

    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入接口名称')),
      );
      return;
    }
    if (_mode == EndpointMode.access) {
      if (baseUrl.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('请输入 Base URL')),
        );
        return;
      }
      if (apiKey.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('请输入 API Key')),
        );
        return;
      }
    } else if (_localModelPathController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写本地模型 GGUF 文件路径')),
      );
      return;
    }

    // 部署型端点没有远端模型列表：注入一个占位本地模型，
    // 避免对话页「未选择模型」校验拦截；上下文长度与端点配置保持一致。
    if (_mode == EndpointMode.deploy) {
      _selectedModels = [
        LlmModelDescriptor(
          id: 'local',
          name: '本地模型',
          contextLength: _contextSize,
        ),
      ];
      _defaultModelId = 'local';
    }

    final provider = context.read<EndpointProvider>();
    final now = DateTime.now();

    if (_isEditing && widget.endpointId != null) {
      final existing = provider.llmEndpoints.firstWhere(
        (e) => e.id == widget.endpointId,
        orElse: () => throw 'Endpoint not found',
      );
      final updated = existing.copyWith(
        name: name,
        platform: _selectedPlatform,
        baseUrl: baseUrl,
        apiKey: apiKey,
        models: _selectedModels,
        defaultModelId: _defaultModelId,
        isDefault: _isDefault,
        enabled: _enabled,
        customParams: _customParams,
        mode: _mode,
        localModelPath: _localModelPathController.text.trim(),
        localPromptMode: _localPromptMode,
        contextSize: _contextSize,
        useGpu: _useGpu,
        threadCount: _threadCount,
        temperature: _temperature,
        topP: _topP,
        maxTokens: _maxTokens,
        repetitionPenalty: _repetitionPenalty,
        updatedAt: now,
      );
      await provider.saveLlmEndpoint(updated);
    } else {
      final endpoint = LlmEndpoint(
        id: provider.generateId(),
        name: name,
        platform: _selectedPlatform,
        baseUrl: baseUrl,
        apiKey: apiKey,
        models: _selectedModels,
        defaultModelId: _defaultModelId,
        isDefault: _isDefault,
        enabled: _enabled,
        customParams: _customParams,
        mode: _mode,
        localModelPath: _localModelPathController.text.trim(),
        localPromptMode: _localPromptMode,
        contextSize: _contextSize,
        useGpu: _useGpu,
        threadCount: _threadCount,
        temperature: _temperature,
        topP: _topP,
        maxTokens: _maxTokens,
        repetitionPenalty: _repetitionPenalty,
        createdAt: now,
        updatedAt: now,
      );
      await provider.saveLlmEndpoint(endpoint);
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_isEditing ? '已保存' : '已创建')),
      );
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/endpoints');
      }
    }
  }

  Future<void> _deleteEndpoint() async {
    if (widget.endpointId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除接口'),
        content: const Text('确定要删除这个接口吗？此操作不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await context
          .read<EndpointProvider>()
          .deleteLlmEndpoint(widget.endpointId!);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已删除')),
        );
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/endpoints');
        }
      }
    }
  }

  Future<void> _fetchModelsFromRemote() async {
    final baseUrl = _baseUrlController.text.trim();
    final apiKey = _apiKeyController.text.trim();

    if (baseUrl.isEmpty || apiKey.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请先填写 Base URL 和 API Key')),
      );
      return;
    }

    setState(() => _isFetchingModels = true);

    try {
      final provider = context.read<EndpointProvider>();
      final tempEndpoint = LlmEndpoint(
        id: 'temp',
        name: 'temp',
        platform: _selectedPlatform,
        baseUrl: baseUrl.replaceAll(RegExp(r'/$'), ''),
        apiKey: apiKey,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final fetched = await provider.fetchModels(tempEndpoint);

      // 合并：已有的保留，新增的追加
      final existingIds = _selectedModels.map((m) => m.id).toSet();
      final newModels =
          fetched.where((m) => !existingIds.contains(m.id)).toList();
      _selectedModels = [..._selectedModels, ...newModels];
      // 尚未指定默认模型时，自动落到第一个，保证接口始终有明确的可用模型
      if (_defaultModelId.isEmpty && _selectedModels.isNotEmpty) {
        _defaultModelId = _selectedModels.first.id;
      }

      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content:
                  Text('获取到 ${fetched.length} 个模型，新增 ${newModels.length} 个')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('获取失败：$e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isFetchingModels = false);
      }
    }
  }

  /// 一键探测本地运行的开源大模型服务（优先探测 Ollama 11434，次优探测 LM Studio 1234）
  Future<void> _detectLocalModels() async {
    setState(() => _isDetectingLocal = true);
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(milliseconds: 2500),
        receiveTimeout: const Duration(milliseconds: 2500),
      ),
    );

    try {
      // 1. 优先探测本地 Ollama 服务 (默认端口 11434)
      try {
        final res = await dio.get('http://127.0.0.1:11434/api/tags');
        if (res.statusCode == 200 &&
            res.data is Map &&
            res.data['models'] is List) {
          final modelsList = res.data['models'] as List;
          final detected = <LlmModelDescriptor>[];
          for (final item in modelsList) {
            if (item is Map && item['name'] != null) {
              final modelName = item['name'].toString();
              detected.add(LlmModelDescriptor(
                id: modelName,
                name: modelName,
              ));
            }
          }
          if (mounted) {
            setState(() {
              _selectedPlatform = 'ollama';
              if (_nameController.text.trim().isEmpty ||
                  _nameController.text == '新接口') {
                _nameController.text = 'Ollama (本地)';
              }
              _baseUrlController.text = 'http://127.0.0.1:11434/v1';
              _apiKeyController.text = 'ollama';
              final existingIds = _selectedModels.map((m) => m.id).toSet();
              final newModels =
                  detected.where((m) => !existingIds.contains(m.id)).toList();
              _selectedModels = [..._selectedModels, ...newModels];
              if (_defaultModelId.isEmpty && _selectedModels.isNotEmpty) {
                _defaultModelId = _selectedModels.first.id;
              }
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content:
                    Text('已探测到本地 Ollama 服务！自动导入 ${detected.length} 个本地模型'),
                backgroundColor: Colors.green.shade800,
              ),
            );
            return;
          }
        }
      } catch (_) {}

      // 2. 次优探测本地 LM Studio 服务 (默认端口 1234)
      try {
        final res = await dio.get('http://127.0.0.1:1234/v1/models');
        if (res.statusCode == 200 &&
            res.data is Map &&
            res.data['data'] is List) {
          final modelsList = res.data['data'] as List;
          final detected = <LlmModelDescriptor>[];
          for (final item in modelsList) {
            if (item is Map && item['id'] != null) {
              final modelId = item['id'].toString();
              detected.add(LlmModelDescriptor(
                id: modelId,
                name: modelId,
              ));
            }
          }
          if (mounted) {
            setState(() {
              _selectedPlatform = 'openai';
              if (_nameController.text.trim().isEmpty ||
                  _nameController.text == '新接口') {
                _nameController.text = 'LM Studio (本地)';
              }
              _baseUrlController.text = 'http://127.0.0.1:1234/v1';
              _apiKeyController.text = 'lm-studio';
              final existingIds = _selectedModels.map((m) => m.id).toSet();
              final newModels =
                  detected.where((m) => !existingIds.contains(m.id)).toList();
              _selectedModels = [..._selectedModels, ...newModels];
              if (_defaultModelId.isEmpty && _selectedModels.isNotEmpty) {
                _defaultModelId = _selectedModels.first.id;
              }
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content:
                    Text('已探测到本地 LM Studio 服务！自动导入 ${detected.length} 个模型'),
                backgroundColor: Colors.green.shade800,
              ),
            );
            return;
          }
        }
      } catch (_) {}

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                '未探测到本地运行的 Ollama (11434) 或 LM Studio (1234)，请确认本地模型服务已启动。'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isDetectingLocal = false);
      }
    }
  }

  void _showRegistryDialog() {
    final registry = ModelRegistryService();
    showDialog(
      context: context,
      builder: (ctx) => _ModelRegistryDialog(
        registry: registry,
        selectedModelIds: _selectedModels.map((m) => m.id).toSet(),
        onModelsSelected: (models) {
          setState(() {
            final existingIds = _selectedModels.map((m) => m.id).toSet();
            final newModels = models.where((m) => !existingIds.contains(m.id));
            _selectedModels = [..._selectedModels, ...newModels];
            if (_defaultModelId.isEmpty && _selectedModels.isNotEmpty) {
              _defaultModelId = _selectedModels.first.id;
            }
          });
        },
      ),
    );
  }

  void _showCustomModelDialog() {
    _customModelIdController.clear();
    _customModelNameController.clear();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('手动添加模型'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _customModelIdController,
              decoration: const InputDecoration(
                labelText: '模型 ID',
                border: OutlineInputBorder(),
                hintText: '例如: my-model-v1',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _customModelNameController,
              decoration: const InputDecoration(
                labelText: '显示名称',
                border: OutlineInputBorder(),
                hintText: '例如: 我的模型 V1',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              final id = _customModelIdController.text.trim();
              final name = _customModelNameController.text.trim();
              if (id.isEmpty) return;

              setState(() {
                _selectedModels.add(LlmModelDescriptor(
                  id: id,
                  name: name.isEmpty ? id : name,
                ));
                if (_defaultModelId.isEmpty) {
                  _defaultModelId = id;
                }
              });
              Navigator.of(ctx).pop();
            },
            child: const Text('添加'),
          ),
        ],
      ),
    );
  }

  void _removeModel(String modelId) {
    setState(() {
      _selectedModels.removeWhere((m) => m.id == modelId);
      // 删掉的恰是默认模型：顺移到剩余第一个
      if (_defaultModelId == modelId) {
        _defaultModelId = _selectedModels.firstOrNull?.id ?? '';
      }
    });
  }

  void _addCustomParam() {
    setState(() {
      _customParams[''] = '';
    });
  }

  void _updateCustomParamKey(String oldKey, String newKey) {
    setState(() {
      final value = _customParams[oldKey] ?? '';
      _customParams.remove(oldKey);
      _customParams[newKey] = value;
    });
  }

  void _updateCustomParamValue(String key, String value) {
    _customParams[key] = value;
  }

  void _removeCustomParam(String key) {
    setState(() {
      _customParams.remove(key);
    });
  }

  // ===== 本地模型导入 / 状态 / 删除 =====

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _scheduleModelStatusRefresh() {
    _modelStatusTimer?.cancel();
    _modelStatusTimer = Timer(
      const Duration(milliseconds: 500),
      _refreshModelStatus,
    );
  }

  Future<void> _refreshModelStatus() async {
    final path = _localModelPathController.text.trim();
    if (path.isEmpty) {
      if (mounted) {
        setState(() {
          _modelStatus = null;
          _modelManaged = false;
        });
      }
      return;
    }
    final status = await localModelService.inspect(path);
    final managed = await localModelService.isManagedPath(path);
    if (!mounted) return;
    setState(() {
      _modelStatus = status;
      _modelManaged = managed;
    });
  }

  /// 选择 `.gguf` → 校验头 → 流式复制到 App 模型目录 → 回填路径。
  ///
  /// 这里不申请全盘存储权限：file_picker 走 SAF（ACTION_GET_CONTENT），
  /// 拿到的是系统授予的临时读取权限；复制目标为 App 私有外部目录
  /// `getExternalFilesDir(null)/models/`。
  Future<void> _pickLocalModel() async {
    if (!localModelService.supported) {
      _snack('当前平台不支持本地模型导入，请在 Android/iOS 客户端使用');
      return;
    }
    FilePickerResult? picked;
    try {
      picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['gguf'],
        withData: false,
      );
    } catch (e) {
      _snack('打开文件选择器失败：$e');
      return;
    }
    if (picked == null || picked.files.isEmpty) return; // 用户取消：静默返回
    final file = picked.files.single;
    final sourcePath = file.path;
    if (sourcePath == null || sourcePath.isEmpty) {
      _snack('无法读取所选文件路径，请改用「手填路径」');
      return;
    }

    final progress = ValueNotifier<double>(0);
    final cancelled = ValueNotifier<bool>(false);
    BuildContext? dialogContext;
    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        dialogContext = ctx;
        return PopScope(
          canPop: false,
          child: AlertDialog(
            title: const Text('正在导入模型'),
            content: ValueListenableBuilder<double>(
              valueListenable: progress,
              builder: (_, value, __) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(
                    value: value > 0 ? value : null,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${(value * 100).toStringAsFixed(0)}%  ${file.name}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '仅复制到 App 模型目录，不写入系统下载目录',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => cancelled.value = true,
                child: const Text('取消'),
              ),
            ],
          ),
        );
      },
    ));

    LocalModelImportResult? result;
    String? errorMessage;
    try {
      result = await localModelService.importGguf(
        sourcePath: sourcePath,
        sourceBytes: file.size,
        preferredName: file.name,
        onProgress: (p) => progress.value = p,
        isCancelled: () => cancelled.value,
      );
    } on LocalModelImportException catch (e) {
      errorMessage = e.message;
    } catch (e) {
      errorMessage = '导入失败：$e';
    }
    if (dialogContext != null && dialogContext!.mounted) {
      Navigator.of(dialogContext!).pop();
    }
    if (!mounted) return;

    if (errorMessage != null) {
      _snack(errorMessage);
      return;
    }
    if (result == null) return;
    final imported = result;
    if (imported.outcome == LocalModelImportOutcome.cancelled) {
      _snack('已取消导入');
      return;
    }

    setState(() {
      _localModelPathController.text = imported.path;
      _modelStatus = LocalModelStatus(
        path: imported.path,
        exists: true,
        bytes: imported.bytes,
      );
    });
    await _refreshModelStatus();
    if (imported.outcome == LocalModelImportOutcome.skipped) {
      _snack('已有同名同大小文件，跳过复制（路径已回填）');
    } else {
      final mb = (imported.bytes / (1024 * 1024)).toStringAsFixed(1);
      _snack('已导入 $mb MB，路径已回填');
    }
  }

  /// 下载官网托管的内置 GGUF（MiniCPM5-2B）到 App 模型目录并回填路径。
  ///
  /// dio 流式下载（内存占用恒定）：`.partial` 断点续传 → 大小校验 →
  /// SHA-256 校验 → 原子改名；取消/中断保留断点，可续传。
  Future<void> _downloadBundledModel() async {
    if (kBuiltInModels.isEmpty) return;
    final model = kBuiltInModels.first;
    if (!localModelService.supported) {
      _snack('当前平台不支持本地模型，请在 Android 客户端使用');
      return;
    }

    // 已下载（同名同大小）时直接回填，不重复下载
    try {
      final ready = await BuiltInModelService.installedPath(model);
      if (ready != null && ready.isNotEmpty) {
        setState(() => _localModelPathController.text = ready);
        await _refreshModelStatus();
        if (mounted) _snack('内置模型已就绪，路径已回填');
        return;
      }
    } catch (_) {
      // 查询失败不阻断：继续走下载，让其给出明确报错
    }

    final progress = ValueNotifier<double>(0);
    final stage = ValueNotifier<String>('downloading');
    final cancelled = ValueNotifier<bool>(false);
    BuildContext? dialogContext;
    unawaited(showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        dialogContext = ctx;
        return PopScope(
          canPop: false,
          child: AlertDialog(
            title: const Text('正在下载内置模型'),
            content: ValueListenableBuilder<double>(
              valueListenable: progress,
              builder: (_, value, __) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(value: value > 0 ? value : null),
                  const SizedBox(height: 12),
                  ValueListenableBuilder<String>(
                    valueListenable: stage,
                    builder: (_, s, __) => Text(
                      s == 'verifying'
                          ? '下载完成，正在校验完整性…'
                          : '${(value * 100).toStringAsFixed(0)}%  ${model.fileName}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '首次下载约 1.93 GB，支持断点续传；完成并校验后离线可用，'
                    '之后不再重复下载。',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
            actions: [
              ValueListenableBuilder<String>(
                valueListenable: stage,
                builder: (ctx2, s, __) => TextButton(
                  onPressed: s == 'verifying' ? null : () => cancelled.value = true,
                  child: Text(s == 'verifying' ? '校验中…' : '取消'),
                ),
              ),
            ],
          ),
        );
      },
    ));

    var wasCancelled = false;
    String? errorMessage;
    String? installedPath;
    try {
      installedPath = await BuiltInModelService.download(
        model,
        onProgress: (p) => progress.value = p,
        onStage: (s) => stage.value = s,
        isCancelled: () => cancelled.value,
      );
    } on BuiltInModelCancelled {
      wasCancelled = true;
    } on LocalModelImportException catch (e) {
      errorMessage = e.message;
    } catch (e) {
      errorMessage = '下载内置模型失败：$e';
    }
    if (dialogContext != null && dialogContext!.mounted) {
      Navigator.of(dialogContext!).pop();
    }
    if (!mounted) return;
    if (wasCancelled) {
      _snack('已取消下载；再次点击可从断点继续');
      return;
    }
    if (errorMessage != null) {
      _snack(errorMessage);
      return;
    }
    final path = installedPath;
    if (path == null || path.isEmpty) return;
    setState(() => _localModelPathController.text = path);
    await _refreshModelStatus();
    _snack('内置模型下载完成，路径已回填');
  }

  Future<void> _deleteLocalModel() async {
    final path = _localModelPathController.text.trim();
    if (path.isEmpty) return;
    if (!await localModelService.isManagedPath(path)) {
      _snack('该文件不在 App 模型目录内，为避免误删外部文件，请自行在文件管理器中删除');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除模型文件'),
        content: Text('将从 App 模型目录删除：\n$path\n\n此操作不可恢复，确定继续？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final deleted = await localModelService.deleteManaged(path);
    if (!mounted) return;
    if (!deleted) {
      _snack('删除失败：文件可能已被移动或占用');
      return;
    }
    setState(() {
      _localModelPathController.clear();
      _modelStatus = null;
      _modelManaged = false;
    });
    _snack('模型文件已删除');
  }

  List<Widget> _buildLocalModelSection() {
    final status = _modelStatus;
    final path = _localModelPathController.text.trim();
    final supported = localModelService.supported;
    final exists = status?.exists ?? false;
    return [
      const Text('本地模型', style: TextStyle(fontWeight: FontWeight.w500)),
      const SizedBox(height: 8),
      const Text(
        'App 提供内置模型 MiniCPM5-2B（约 1.93GB，首次使用需联网下载、断点续传）；'
        '也仍可导入你自己的 GGUF（校验文件头后流式复制到 App 私有目录，无需存储权限）。',
        style: TextStyle(fontSize: 12, color: Colors.grey),
      ),
      if (!supported) ...[
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.errorContainer,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '当前平台（Web）不支持本地推理，可在手机客户端导入模型；本页设置仍会保存。',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onErrorContainer,
            ),
          ),
        ),
      ],
      const SizedBox(height: 12),
      TextField(
        controller: _localModelPathController,
        onChanged: (_) => _scheduleModelStatusRefresh(),
        decoration: const InputDecoration(
          labelText: 'GGUF 模型文件路径',
          border: OutlineInputBorder(),
          hintText: '/storage/emulated/0/Android/data/.../files/models/model.gguf',
          prefixIcon: Icon(Icons.folder_outlined),
          helperText: '选择文件后自动回填；已用 adb 传过文件的也可手填绝对路径',
          helperMaxLines: 2,
        ),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: supported ? _pickLocalModel : null,
              icon: const Icon(Icons.upload_file, size: 18),
              label: Text(path.isEmpty ? '选择模型文件' : '更换模型'),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: exists ? _deleteLocalModel : null,
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('删除'),
          ),
        ],
      ),
      if (supported && kBuiltInModels.isNotEmpty) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _downloadBundledModel,
          icon: const Icon(Icons.download_outlined, size: 18),
          label: const Text('下载内置模型'),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            '内置 ${kBuiltInModels.first.displayName}（${kBuiltInModels.first.description}）：'
            '首次点击联网下载到 App 私有目录（断点续传、SHA-256 校验，'
            '需约 2 GB 流量与空间），之后离线可用；已下载时点击直接回填路径。',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: GestureDetector(
            onTap: () => LegalDocPage.open(
              context,
              LegalDocType.thirdPartyNotices,
            ),
            child: const Text(
              '内置模型以 Apache-2.0 许可提供 · 点此查看开源声明',
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ),
      ],
      if (status != null) ...[
        const SizedBox(height: 6),
        Row(
          children: [
            Icon(
              status.exists ? Icons.check_circle_outline : Icons.error_outline,
              size: 16,
              color: status.exists
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.error,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                status.exists
                    ? '${modelFileNameFrom(path)} · ${status.sizeLabel}'
                    : '文件不存在，请重新选择或检查路径',
                style: const TextStyle(fontSize: 12),
              ),
            ),
            if (status.exists)
              Text(
                _modelManaged ? 'App 目录' : '外部路径',
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
          ],
        ),
      ],
      const SizedBox(height: 20),
    ];
  }

  List<Widget> _buildPromptModeSection() {
    return [
      const Text('提示词模式', style: TextStyle(fontWeight: FontWeight.w500)),
      const SizedBox(height: 8),
      SegmentedButton<LocalPromptMode>(
        segments: const [
          ButtonSegment(
            value: LocalPromptMode.concise,
            label: Text('精简'),
            icon: Icon(Icons.compress, size: 18),
          ),
          ButtonSegment(
            value: LocalPromptMode.full,
            label: Text('完整'),
            icon: Icon(Icons.article_outlined, size: 18),
          ),
        ],
        selected: {_localPromptMode},
        showSelectedIcon: false,
        onSelectionChanged: (selection) {
          setState(() => _localPromptMode = selection.first);
        },
      ),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          '${_localPromptMode.description}。默认精简：≤2B 小模型塞满上下文容易答非所问；'
          '≥3B 且上下文窗口足够时可切「完整」，完整模式会带上世界书与完整角色卡。',
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.outline,
          ),
        ),
      ),
      const SizedBox(height: 16),
    ];
  }

  List<LlmModelDescriptor> get _filteredModels {
    final query = _modelSearchController.text.toLowerCase();
    if (query.isEmpty) return _selectedModels;
    return _selectedModels
        .where((m) =>
            m.id.toLowerCase().contains(query) ||
            m.name.toLowerCase().contains(query))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(
          title: Text(_isEditing ? '编辑接口' : '新接口'),
        centerTitle: true,
          leading: BackButton(
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/endpoints');
              }
            },
          ),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? '编辑接口' : '新接口'),
        centerTitle: true,
        leading: BackButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/endpoints');
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: _saveEndpoint,
            child: const Text('保存'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 端点类型：本地部署与云端接入并存（模型不打包，由用户自行导入）
          if (AppFeatureFlags.localDeployEnabled) ...[
            const Text('端点类型', style: TextStyle(fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            SegmentedButton<EndpointMode>(
              segments: const [
                ButtonSegment(
                  value: EndpointMode.access,
                  label: Text('接入'),
                  icon: Icon(Icons.cloud_outlined, size: 18),
                ),
                ButtonSegment(
                  value: EndpointMode.deploy,
                  label: Text('部署'),
                  icon: Icon(Icons.memory, size: 18),
                ),
              ],
              selected: {_mode},
              showSelectedIcon: false,
              onSelectionChanged: (selection) {
                setState(() => _mode = selection.first);
              },
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _mode.description,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],

          // 平台类型（仅接入型需要选择云端协议）
          if (_mode == EndpointMode.access) ...[
            const Text('平台类型',
                style: TextStyle(fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue:
                        _platforms.any((p) => p['key'] == _selectedPlatform)
                            ? _selectedPlatform
                            : 'custom',
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    items: _platforms.map((p) {
                      return DropdownMenuItem<String>(
                        value: p['key'],
                        child: Text(p['name'] ?? p['key']!),
                      );
                    }).toList(),
                    onChanged: _onPlatformChanged,
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _isDetectingLocal ? null : _detectLocalModels,
                  icon: _isDetectingLocal
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.radar_rounded, size: 18),
                  label: const Text('探测本地模型'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 14),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],

          // 名称
          TextField(
            controller: _nameController,
            decoration: const InputDecoration(
              labelText: '接口名称',
              border: OutlineInputBorder(),
              hintText: '给这个接口起个名字',
              prefixIcon: Icon(Icons.label_outline),
            ),
          ),
          const SizedBox(height: 16),

          // Base URL / API Key（仅接入型显示）
          if (_mode == EndpointMode.access) ...[
            const Text('Base URL',
                style: TextStyle(fontWeight: FontWeight.w500)),
            TextField(
              controller: _baseUrlController,
              decoration: const InputDecoration(
                labelText: 'Base URL',
                border: OutlineInputBorder(),
                hintText: 'https://api.example.com/v1',
                prefixIcon: Icon(Icons.link),
              ),
            ),
            const SizedBox(height: 16),

            // API Key
            TextField(
              controller: _apiKeyController,
              obscureText: _obscureApiKey,
              decoration: InputDecoration(
                labelText: 'API Key',
                border: const OutlineInputBorder(),
                hintText: 'sk-...',
                prefixIcon: const Icon(Icons.key),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureApiKey ? Icons.visibility_off : Icons.visibility,
                  ),
                  onPressed: () {
                    setState(() => _obscureApiKey = !_obscureApiKey);
                  },
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],

          // 部署型：用户自行导入模型 + 提示词模式 + 推理参数
          if (_mode == EndpointMode.deploy) ...[
            ..._buildLocalModelSection(),
            ..._buildPromptModeSection(),

            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _contextSizeController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '上下文长度',
                      border: OutlineInputBorder(),
                      hintText: '512~131072',
                      helperText: '默认 4096',
                    ),
                    onChanged: (v) {
                      final n = int.tryParse(v.trim());
                      if (n != null) _contextSize = n;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _maxTokensController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '最大生成',
                      border: OutlineInputBorder(),
                      hintText: '1~32768',
                      helperText: '默认 1024',
                    ),
                    onChanged: (v) {
                      final n = int.tryParse(v.trim());
                      if (n != null) _maxTokens = n;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _temperatureController,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true),
                    decoration: const InputDecoration(
                      labelText: '温度',
                      border: OutlineInputBorder(),
                      hintText: '0~2',
                      helperText: '默认 0.7',
                    ),
                    onChanged: (v) {
                      final d = double.tryParse(v.trim());
                      if (d != null) _temperature = d;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _topPController,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Top-P',
                      border: OutlineInputBorder(),
                      hintText: '0~1',
                      helperText: '默认 0.9',
                    ),
                    onChanged: (v) {
                      final d = double.tryParse(v.trim());
                      if (d != null) _topP = d;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // 重复惩罚：引擎侧 SamplerBuilder.penalties 的真实参数
            Row(
              children: [
                const Text('重复惩罚', style: TextStyle(fontSize: 14)),
                Expanded(
                  child: Slider(
                    value: _repetitionPenalty,
                    min: 1.0,
                    max: 1.3,
                    divisions: 30,
                    label: _repetitionPenalty.toStringAsFixed(2),
                    onChanged: (v) => setState(
                      () => _repetitionPenalty =
                          v.clamp(1.0, 1.3).toDouble(),
                    ),
                  ),
                ),
                Text(_repetitionPenalty.toStringAsFixed(2)),
              ],
            ),
            const Text(
              '数值越高越不易重复；过高（>1.25）会让语言变僵。默认 1.1',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 8),

            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('GPU 加速'),
              subtitle: Text(_useGpu ? '把模型层放到 GPU（不支持时自动回退 CPU）' : '仅用 CPU 推理'),
              value: _useGpu,
              onChanged: (v) => setState(() => _useGpu = v),
            ),

            Row(
              children: [
                const Text('线程数', style: TextStyle(fontSize: 14)),
                const SizedBox(width: 16),
                for (final t in const [0, 2, 4, 8])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(t == 0 ? '自动' : '$t'),
                      selected: _threadCount == t,
                      onSelected: (_) => setState(() => _threadCount = t),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 24),
          ],

          // 模型管理区域（仅接入型显示；部署型保存时自动注入占位本地模型）
          if (_mode == EndpointMode.access) ...[
          Row(
            children: [
              const Text(
                '模型列表',
                style: TextStyle(fontWeight: FontWeight.w500, fontSize: 16),
              ),
              const Spacer(),
              Text(
                _defaultModelId.isEmpty
                    ? '未选择模型'
                    : '当前使用：${_selectedModels.where((m) => m.id == _defaultModelId).firstOrNull?.name ?? _defaultModelId}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _defaultModelId.isEmpty
                      ? Theme.of(context).colorScheme.error
                      : Theme.of(context).colorScheme.primary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // 模型操作按钮
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _showRegistryDialog,
                  icon: const Icon(Icons.grid_view_outlined),
                  label: const Text('从注册表添加'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isFetchingModels ? null : _fetchModelsFromRemote,
                  icon: _isFetchingModels
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.cloud_download_outlined),
                  label: Text(_isFetchingModels ? '获取中...' : '从远端获取'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // 手动添加 & 搜索
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _modelSearchController,
                  decoration: InputDecoration(
                    hintText: '搜索模型...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: _showCustomModelDialog,
                icon: const Icon(Icons.add_circle_outline),
                tooltip: '手动添加',
              ),
            ],
          ),
          const SizedBox(height: 8),

          // 已选模型列表
          if (_filteredModels.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.extension_outlined,
                      size: 32,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '还没有添加模型',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _filteredModels.length,
                separatorBuilder: (_, __) => Divider(
                  height: 1,
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                itemBuilder: (context, index) {
                  final model = _filteredModels[index];
                  final isDefaultModel = model.id == _defaultModelId;
                  return ListTile(
                    dense: true,
                    // 点击模型行 = 设为该接口的默认模型
                    onTap: () =>
                        setState(() => _defaultModelId = model.id),
                    leading: CircleAvatar(
                      radius: 16,
                      child: Icon(
                        _getModelIcon(model),
                        size: 18,
                      ),
                    ),
                    title: Text(
                      model.name,
                      style: const TextStyle(fontSize: 14),
                    ),
                    subtitle: Text(
                      isDefaultModel ? '${model.id} · 当前使用' : model.id,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDefaultModel
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isDefaultModel)
                          Icon(Icons.check_circle,
                              size: 18,
                              color: Theme.of(context).colorScheme.primary)
                        else
                          Icon(Icons.circle_outlined,
                              size: 18,
                              color:
                                  Theme.of(context).colorScheme.outlineVariant),
                        const SizedBox(width: 6),
                        if (model.visionSupported)
                          const Icon(Icons.photo, size: 14),
                        const SizedBox(width: 4),
                        if (model.functionCallingSupported)
                          const Icon(Icons.build, size: 14),
                        const SizedBox(width: 4),
                        if (model.reasoningSupported)
                          const Icon(Icons.psychology, size: 14),
                        IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => _removeModel(model.id),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 24),

          // 高级设置折叠
          ExpansionTile(
            title: const Text('高级设置'),
            leading: const Icon(Icons.tune),
            initiallyExpanded: _showAdvanced,
            onExpansionChanged: (v) => setState(() => _showAdvanced = v),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 启用开关
                    SwitchListTile(
                      title: const Text('启用接口'),
                      subtitle: Text(
                        _enabled ? '接口可用' : '接口已禁用',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      value: _enabled,
                      onChanged: (v) => setState(() => _enabled = v),
                      contentPadding: EdgeInsets.zero,
                    ),

                    // 设为默认
                    SwitchListTile(
                      title: const Text('设为默认接口'),
                      subtitle: Text(
                        _isDefault ? '新对话默认使用此接口' : '点击设为默认',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      value: _isDefault,
                      onChanged: (v) => setState(() => _isDefault = v),
                      contentPadding: EdgeInsets.zero,
                    ),
                    const SizedBox(height: 12),

                    // 自定义请求参数
                    Row(
                      children: [
                        const Text(
                          '自定义请求参数',
                          style: TextStyle(fontWeight: FontWeight.w500),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: _addCustomParam,
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('添加'),
                        ),
                      ],
                    ),
                    if (_customParams.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          '暂无自定义参数',
                          style: TextStyle(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                      )
                    else
                      ..._customParams.entries.map((entry) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: TextEditingController(
                                    text: entry.key,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: '参数名',
                                    isDense: true,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  onChanged: (val) =>
                                      _updateCustomParamKey(entry.key, val),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 3,
                                child: TextField(
                                  controller: TextEditingController(
                                    text: entry.value,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: '参数值',
                                    isDense: true,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  onChanged: (val) =>
                                      _updateCustomParamValue(entry.key, val),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () => _removeCustomParam(entry.key),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // 连接测试按钮（仅接入型；本地模型不走 HTTP）
          if (_mode == EndpointMode.access)
            OutlinedButton.icon(
              onPressed: _testingConnection ? null : _testConnection,
              icon: _testingConnection
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.bolt),
              label: Text(_testingConnection ? '测试中…' : '测试连接'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
              ),
            ),

          const SizedBox(height: 12),

          // 保存按钮
          FilledButton.icon(
            onPressed: _saveEndpoint,
            icon: const Icon(Icons.check),
            label: Text(_isEditing ? '保存修改' : '创建接口'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
            ),
          ),

          // 删除按钮（编辑模式）
          if (_isEditing) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _deleteEndpoint,
              icon: Icon(
                Icons.delete_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              label: Text(
                '删除接口',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
                side: BorderSide(
                  color: Theme.of(context)
                      .colorScheme
                      .error
                      .withValues(alpha: 0.5),
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  IconData _getModelIcon(LlmModelDescriptor model) {
    switch (model.vendorFamily) {
      case ModelVendorFamily.openai:
        return Icons.smart_toy;
      case ModelVendorFamily.anthropic:
        return Icons.psychology;
      case ModelVendorFamily.google:
        return Icons.auto_awesome;
      case ModelVendorFamily.deepseek:
        return Icons.search;
      case ModelVendorFamily.xai:
        return Icons.bolt;
      case ModelVendorFamily.qwen:
        return Icons.auto_fix_high;
      default:
        return Icons.extension;
    }
  }
}

/// 模型注册表选择对话框
class _ModelRegistryDialog extends StatefulWidget {
  final ModelRegistryService registry;
  final Set<String> selectedModelIds;
  final ValueChanged<List<LlmModelDescriptor>> onModelsSelected;

  const _ModelRegistryDialog({
    required this.registry,
    required this.selectedModelIds,
    required this.onModelsSelected,
  });

  @override
  State<_ModelRegistryDialog> createState() => _ModelRegistryDialogState();
}

class _ModelRegistryDialogState extends State<_ModelRegistryDialog>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _searchController = TextEditingController();
  late List<String> _vendorKeys;
  final Set<String> _checkedIds = {};

  @override
  void initState() {
    super.initState();
    _vendorKeys = widget.registry.vendorKeys;
    _tabController = TabController(length: _vendorKeys.length, vsync: this);
    _checkedIds.addAll(widget.selectedModelIds);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  String _getVendorDisplayName(String key) {
    switch (key) {
      case 'openai':
        return 'OpenAI';
      case 'claude':
        return 'Claude';
      case 'gemini':
        return 'Gemini';
      case 'deepseek':
        return 'DeepSeek';
      case 'grok':
        return 'Grok';
      case 'doubao':
        return '豆包';
      case 'openrouter_popular':
        return 'OpenRouter';
      case 'vertex':
        return 'Vertex AI';
      default:
        return key;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: Container(
        width: 500,
        constraints: const BoxConstraints(maxHeight: 600),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 标题
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  const Text(
                    '从注册表添加模型',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '已选 ${_checkedIds.length}',
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),

            // 搜索框
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: '搜索模型...',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  contentPadding:
                      const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: 8),

            // Tab 栏
            TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: _vendorKeys
                  .map((k) => Tab(text: _getVendorDisplayName(k)))
                  .toList(),
            ),

            // 模型列表
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: _vendorKeys.map((vendorKey) {
                  final models = widget.registry.getModelsByVendor(vendorKey);
                  final query = _searchController.text.toLowerCase();
                  final filtered = query.isEmpty
                      ? models
                      : models
                          .where((m) =>
                              m.id.toLowerCase().contains(query) ||
                              m.name.toLowerCase().contains(query))
                          .toList();

                  if (filtered.isEmpty) {
                    return const Center(
                      child: Text('无匹配模型'),
                    );
                  }

                  return ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final model = filtered[index];
                      final isChecked = _checkedIds.contains(model.id);
                      return CheckboxListTile(
                        dense: true,
                        title: Text(model.name),
                        subtitle: Text(
                          model.id,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        value: isChecked,
                        onChanged: (val) {
                          setState(() {
                            if (val == true) {
                              _checkedIds.add(model.id);
                            } else {
                              _checkedIds.remove(model.id);
                            }
                          });
                        },
                        secondary: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (model.visionSupported)
                              const Icon(Icons.photo, size: 14),
                            const SizedBox(width: 2),
                            if (model.functionCallingSupported)
                              const Icon(Icons.build, size: 14),
                            const SizedBox(width: 2),
                            if (model.reasoningSupported)
                              const Icon(Icons.psychology, size: 14),
                          ],
                        ),
                      );
                    },
                  );
                }).toList(),
              ),
            ),

            // 底部按钮
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () {
                      setState(() {
                        // 全选/取消当前 tab
                        final currentVendor = _vendorKeys[_tabController.index];
                        final currentModels =
                            widget.registry.getModelsByVendor(currentVendor);
                        final currentIds =
                            currentModels.map((m) => m.id).toSet();
                        final allChecked =
                            currentIds.every((id) => _checkedIds.contains(id));
                        if (allChecked) {
                          _checkedIds.removeAll(currentIds);
                        } else {
                          _checkedIds.addAll(currentIds);
                        }
                      });
                    },
                    child: const Text('全选/取消'),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('取消'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () {
                      // 收集所有选中的模型
                      final allModels = widget.registry.allModels;
                      final selected = allModels
                          .where((m) => _checkedIds.contains(m.id))
                          .toList();
                      widget.onModelsSelected(selected);
                      Navigator.of(context).pop();
                    },
                    child: Text('添加 (${_checkedIds.length})'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
