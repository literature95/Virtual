import 'package:flutter_test/flutter_test.dart';
import 'package:virtual/models/chat_message.dart';
import 'package:virtual/models/conversation.dart';
import 'package:virtual/services/chat_export_service.dart';
import 'package:virtual/services/cloud_sync_service.dart';
import 'package:virtual/services/edge_tts_service.dart';

void main() {
  group('Desktop Features & Dual Mode Integration Tests', () {
    test('ChatExportService exports markdown, json and plaintext correctly', () {
      final now = DateTime(2026, 12, 3, 20, 0, 0);
      final conv = Conversation(
        id: 'conv-test-1',
        title: '测试对局',
        characterId: 'char-1',
        createdAt: now,
        updatedAt: now,
        settings: ChatSettings(),
      );

      final List<ChatMessage> msgs = [
        ChatMessage(
          id: 'msg-1',
          conversationId: 'conv-test-1',
          role: MessageRole.user,
          content: '你好，请做个自我介绍',
          createdAt: now,
        ),
        ChatMessage(
          id: 'msg-2',
          conversationId: 'conv-test-1',
          role: MessageRole.assistant,
          content: '你好！我是 Virtual 智能助手。',
          speakerName: '小V',
          reasoning: '用户在打招呼，友好回复并介绍自己',
          createdAt: now.add(const Duration(seconds: 1)),
        ),
      ];

      // 1. Markdown 导出校验
      final md = ChatExportService.exportToMarkdown(
        conversation: conv,
        messages: msgs,
        characterName: '小V',
      );
      expect(md, contains('# 测试对局'));
      expect(md, contains('### **用户**:'));
      expect(md, contains('### **小V**:'));
      expect(md, contains('*思考过程*: 用户在打招呼'));

      // 2. JSON 导出校验
      final jsonStr = ChatExportService.exportToJson(
        conversation: conv,
        messages: msgs,
        characterName: '小V',
      );
      expect(jsonStr, contains('"id": "conv-test-1"'));
      expect(jsonStr, contains('"reasoning": "用户在打招呼，友好回复并介绍自己"'));

      // 3. 纯文本导出校验
      final txt = ChatExportService.exportToPlainText(
        conversation: conv,
        messages: msgs,
        characterName: '小V',
      );
      expect(txt, contains('[用户] 你好，请做个自我介绍'));
      expect(txt, contains('[小V] 你好！我是 Virtual 智能助手。'));
    });

    test('EdgeTtsService voice profiles and SSML rendering', () {
      final edge = EdgeTtsService.instance;
      expect(edge.availableVoices.length, greaterThanOrEqualTo(8));

      final xiaoxiao = edge.findVoice('zh-cn-xiaoxiaoneural');
      expect(xiaoxiao, isNotNull);
      expect(xiaoxiao!.gender, 'Female');

      final ssml = edge.generateSsml(
        text: '欢迎进入 Virtual 桌面端分屏对比竞技场',
        voiceId: xiaoxiao.id,
      );
      expect(ssml, contains('zh-CN-XiaoxiaoNeural'));
      expect(ssml, contains('欢迎进入 Virtual 桌面端分屏对比竞技场'));
    });

    test('CloudSyncService ChangeNotifier state contract', () {
      final sync = CloudSyncService.instance;
      expect(sync.isSyncing, isFalse);
      expect(sync.lastError, isNull);
    });
  });
}
