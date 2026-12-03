import 'package:flutter_test/flutter_test.dart';
import 'package:virtual/services/edge_tts_service.dart';

void main() {
  group('EdgeTtsService Tests', () {
    test('Default voice catalog contains neural voices', () {
      const voices = EdgeTtsService.defaultVoices;
      expect(voices.length, greaterThanOrEqualTo(6));
      expect(voices.any((v) => v.id == 'zh-CN-XiaoxiaoNeural'), isTrue);
      expect(voices.any((v) => v.id == 'zh-CN-YunxiNeural'), isTrue);
      expect(voices.any((v) => v.id == 'zh-CN-YunjianNeural'), isTrue);
      expect(voices.any((v) => v.locale == 'en-US'), isTrue);
    });

    test('findVoice matches case-insensitively', () {
      final service = EdgeTtsService.instance;
      final voice = service.findVoice('ZH-CN-XIAOXIAONEURAL');
      expect(voice, isNotNull);
      expect(voice!.name, '晓晓');

      final unknown = service.findVoice('non-existent-voice');
      expect(unknown, isNull);
    });

    test('selectVoice changes selectedVoiceId and notifies listeners', () {
      final service = EdgeTtsService.instance;
      bool notified = false;
      void listener() {
        notified = true;
      }

      service.addListener(listener);
      service.selectVoice('zh-CN-YunxiNeural');

      expect(service.selectedVoiceId, 'zh-CN-YunxiNeural');
      expect(service.currentVoice.name, '云希');
      expect(notified, isTrue);

      service.removeListener(listener);
      // Restore to default
      service.selectVoice('zh-CN-XiaoxiaoNeural');
    });

    test('generateSsml produces valid SSML with XML escaping', () {
      final service = EdgeTtsService.instance;
      final ssml = service.generateSsml(
        text: '你好 <世界> & 朋友 "Virtual"',
        voiceId: 'zh-CN-XiaoxiaoNeural',
        rate: 1.2,
        pitch: 0.9,
      );

      expect(ssml, contains('<speak version="1.0"'));
      expect(ssml, contains('<voice name="zh-CN-XiaoxiaoNeural">'));
      expect(ssml, contains('rate="+20%"'));
      expect(ssml, contains('pitch="-10%"'));
      expect(ssml, contains('&lt;世界&gt;'));
      expect(ssml, contains('&amp;'));
      expect(ssml, contains('&quot;Virtual&quot;'));
    });

    test('sanitizeTextForSpeech removes markdown and code blocks', () {
      final service = EdgeTtsService.instance;
      const raw = '这是一段文本 ```dart print("hello"); ``` 包含 *斜体* 和 [链接](https://example.com)';
      final sanitized = service.sanitizeTextForSpeech(raw);

      expect(sanitized, isNot(contains('```')));
      expect(sanitized, isNot(contains('print')));
      expect(sanitized, isNot(contains('https://')));
      expect(sanitized, contains('这是一段文本'));
      expect(sanitized, contains('斜体'));
    });
  });
}
