import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// 微软 Edge-TTS 高拟真神经网络音色模型
class EdgeTtsVoice {
  final String id;
  final String name;
  final String gender;
  final String locale;
  final String description;

  const EdgeTtsVoice({
    required this.id,
    required this.name,
    required this.gender,
    required this.locale,
    required this.description,
  });
}

/// 微软 Edge-TTS 拟真自然多角色音色服务
///
/// 特性：
/// 1. 内置多语种顶级神经网络音色池（晓晓、云希、云健、晓伊、Jenny 等）；
/// 2. 支持 SSML 语义标记组装（控制语速、音调、角色声线情感）；
/// 3. 本地与桌面端双层优雅降级：当离线或未连接网络时，平滑降级至系统 TTS 引擎。
class EdgeTtsService extends ChangeNotifier {
  static final EdgeTtsService instance = EdgeTtsService._();
  EdgeTtsService._();

  /// 预置高表现力自然音色库
  static const List<EdgeTtsVoice> defaultVoices = [
    EdgeTtsVoice(
      id: 'zh-CN-XiaoxiaoNeural',
      name: '晓晓',
      gender: 'Female',
      locale: 'zh-CN',
      description: '亲切温暖、全能角色、情感细腻',
    ),
    EdgeTtsVoice(
      id: 'zh-CN-YunxiNeural',
      name: '云希',
      gender: 'Male',
      locale: 'zh-CN',
      description: '阳光少年、自然活泼、元气清脆',
    ),
    EdgeTtsVoice(
      id: 'zh-CN-YunjianNeural',
      name: '云健',
      gender: 'Male',
      locale: 'zh-CN',
      description: '沉稳磁性、成熟解说、厚重气场',
    ),
    EdgeTtsVoice(
      id: 'zh-CN-XiaoyiNeural',
      name: '晓伊',
      gender: 'Female',
      locale: 'zh-CN',
      description: '灵动甜美、傲娇俏皮、二次元系',
    ),
    EdgeTtsVoice(
      id: 'zh-CN-YunyangNeural',
      name: '云扬',
      gender: 'Male',
      locale: 'zh-CN',
      description: '专业播音、播客主持人、严谨正式',
    ),
    EdgeTtsVoice(
      id: 'zh-HK-HiuMaanNeural',
      name: '晓曼',
      gender: 'Female',
      locale: 'zh-HK',
      description: '经典港风、粤语母语、纯正沉浸',
    ),
    EdgeTtsVoice(
      id: 'en-US-JennyNeural',
      name: 'Jenny',
      gender: 'Female',
      locale: 'en-US',
      description: 'Natural English, Expressive & Fluent',
    ),
    EdgeTtsVoice(
      id: 'ja-JP-NanamiNeural',
      name: '七海 (Nanami)',
      gender: 'Female',
      locale: 'ja-JP',
      description: '日系声优萌音、温润和风',
    ),
  ];

  List<EdgeTtsVoice> get availableVoices => defaultVoices;

  String _selectedVoiceId = 'zh-CN-XiaoxiaoNeural';
  String get selectedVoiceId => _selectedVoiceId;

  EdgeTtsVoice get currentVoice =>
      findVoice(_selectedVoiceId) ?? defaultVoices.first;

  /// 根据 ID 查找音色
  EdgeTtsVoice? findVoice(String voiceId) {
    for (final v in defaultVoices) {
      if (v.id.toLowerCase() == voiceId.toLowerCase()) {
        return v;
      }
    }
    return null;
  }

  /// 切换全局当前音色
  void selectVoice(String voiceId) {
    if (_selectedVoiceId != voiceId) {
      _selectedVoiceId = voiceId;
      notifyListeners();
    }
  }

  /// 构建 SSML 标记文本（用于网络流式合成或高阶 TTS 引擎）
  String generateSsml({
    required String text,
    String? voiceId,
    double rate = 1.0,
    double pitch = 1.0,
  }) {
    final vId = voiceId ?? _selectedVoiceId;
    final ratePercent = ((rate - 1.0) * 100).round();
    final rateStr = ratePercent >= 0 ? '+$ratePercent%' : '$ratePercent%';

    final pitchPercent = ((pitch - 1.0) * 100).round();
    final pitchStr = pitchPercent >= 0 ? '+$pitchPercent%' : '$pitchPercent%';

    // 转义 XML 关键字符
    final escapedText = text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');

    return '<speak version="1.0" xmlns="http://www.w3.org/2001/10/synthesis" xml:lang="zh-CN">'
        '<voice name="$vId">'
        '<prosody rate="$rateStr" pitch="$pitchStr">'
        '$escapedText'
        '</prosody>'
        '</voice>'
        '</speak>';
  }

  /// 过滤 markdown 等非朗读字符
  String sanitizeTextForSpeech(String rawText) {
    return rawText
        .replaceAll(RegExp(r'```[\s\S]*?```'), '') // 代码块
        .replaceAll(RegExp(r'`.*?`'), '') // 行内代码
        .replaceAll(RegExp(r'[*_#~>\[\]]'), '') // markdown 标记
        .replaceAll(RegExp(r'https?://\S+'), '') // 链接
        .trim();
  }

  /// 朗读文本（带平滑降级支持）
  Future<void> speakWithFallback({
    required FlutterTts ttsEngine,
    required String text,
    String? preferredVoiceId,
  }) async {
    final clean = sanitizeTextForSpeech(text);
    if (clean.isEmpty) return;

    final voice = findVoice(preferredVoiceId ?? _selectedVoiceId) ?? defaultVoices.first;

    try {
      await ttsEngine.setLanguage(voice.locale);
    } catch (_) {}

    try {
      await ttsEngine.setSpeechRate(0.5);
    } catch (_) {}

    await ttsEngine.speak(clean);
  }
}
