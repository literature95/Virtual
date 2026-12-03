import 'package:flutter_test/flutter_test.dart';
import 'package:virtual/models/chat_message.dart';
import 'package:virtual/models/conversation.dart';
import 'package:virtual/services/chat_export_service.dart';

void main() {
  group('ChatExportService Tests', () {
    late Conversation testConv;
    late List<ChatMessage> testMessages;

    setUp(() {
      testConv = Conversation(
        id: 'conv_123',
        title: '测试会话',
        characterId: 'char_456',
        settings: ChatSettings(),
        updatedAt: DateTime(2026, 12, 3, 10, 0, 0),
        createdAt: DateTime(2026, 12, 3, 9, 0, 0),
      );

      testMessages = [
        ChatMessage(
          id: 'msg_1',
          conversationId: 'conv_123',
          role: MessageRole.user,
          content: '你好，今天天气怎么样？',
          createdAt: DateTime(2026, 12, 3, 9, 1, 0),
        ),
        ChatMessage(
          id: 'msg_2',
          conversationId: 'conv_123',
          role: MessageRole.assistant,
          speakerName: '虚拟助手',
          content: '今天阳光明媚，适合出去走走！',
          reasoning: '用户询问天气，给出友善回复。',
          createdAt: DateTime(2026, 12, 3, 9, 1, 5),
        ),
      ];
    });

    test('exportToMarkdown generates formatted markdown with metadata', () {
      final md = ChatExportService.exportToMarkdown(
        conversation: testConv,
        messages: testMessages,
        characterName: '虚拟助手',
      );

      expect(md, contains('# 测试会话'));
      expect(md, contains('虚拟助手'));
      expect(md, contains('**用户**:'));
      expect(md, contains('你好，今天天气怎么样？'));
      expect(md, contains('**虚拟助手**:'));
      expect(md, contains('今天阳光明媚，适合出去走走！'));
      expect(md, contains('> *思考过程*: 用户询问天气'));
    });

    test('exportToJson generates valid parseable JSON structure', () {
      final jsonStr = ChatExportService.exportToJson(
        conversation: testConv,
        messages: testMessages,
        characterName: '虚拟助手',
      );

      expect(jsonStr, contains('"title": "测试会话"'));
      expect(jsonStr, contains('"messages": ['));
      expect(jsonStr, contains('"role": "user"'));
      expect(jsonStr, contains('"role": "assistant"'));
    });

    test('exportToPlainText produces clean text with speaker names', () {
      final txt = ChatExportService.exportToPlainText(
        conversation: testConv,
        messages: testMessages,
        characterName: '虚拟助手',
      );

      expect(txt, contains('[用户] 你好，今天天气怎么样？'));
      expect(txt, contains('[虚拟助手] 今天阳光明媚，适合出去走走！'));
    });
  });
}
