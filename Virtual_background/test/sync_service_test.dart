import 'package:test/test.dart';
import 'package:virtual_background/sync_service.dart';

void main() {
  group('SyncService mapper & parser tests', () {
    test('conversation mapping preserves all fields for Conversation.fromJson', () {
      final input = {
        'id': 'conv_123',
        'characterId': 'char_456',
        'title': 'Test Chat',
        'isPinned': true,
        'unreadCount': 2,
        'lastMessagePreview': 'Hello there',
        'createdAt': '2026-12-01T12:00:00.000Z',
        'updatedAt': '2026-12-01T12:05:00.000Z',
        'temperature': 0.85,
        'characterIds': ['char_456', 'char_789'],
      };

      final row = SyncService.conversationToRowValues('user_uuid', input);
      expect(row['id'], equals('conv_123'));
      expect(row['user_id'], equals('user_uuid'));
      expect(row['character_id'], equals('char_456'));
      expect(row['title'], equals('Test Chat'));
      expect(row['is_pinned'], isTrue);
      expect(row['unread_count'], equals(2));
      expect(row['last_message'], equals('Hello there'));
      expect(row['data'], isA<Map<String, dynamic>>());

      final restored = SyncService.rowToConversation({
        'id': row['id'],
        'character_id': row['character_id'],
        'title': row['title'],
        'is_pinned': row['is_pinned'],
        'unread_count': row['unread_count'],
        'last_message': row['last_message'],
        'data': row['data'],
        'created_at': DateTime.parse('2026-12-01T12:00:00.000Z'),
        'updated_at': DateTime.parse('2026-12-01T12:05:00.000Z'),
      });

      expect(restored['id'], equals('conv_123'));
      expect(restored['characterId'], equals('char_456'));
      expect(restored['title'], equals('Test Chat'));
      expect(restored['isPinned'], isTrue);
      expect(restored['unreadCount'], equals(2));
      expect(restored['lastMessagePreview'], equals('Hello there'));
      expect(restored['temperature'], equals(0.85));
      expect(restored['characterIds'], equals(['char_456', 'char_789']));
    });

    test('message mapping preserves all fields for ChatMessage.fromJson', () {
      final input = {
        'id': 'msg_001',
        'conversationId': 'conv_123',
        'role': 'assistant',
        'content': 'Response text',
        'reasoning': 'Thinking process...',
        'speakerName': 'Luna',
        'attachments': [
          {'id': 'att_1', 'type': 'image', 'path': '/path/to/img.png'}
        ],
        'createdAt': '2026-12-01T12:02:00.000Z',
      };

      final row = SyncService.messageToRowValues('user_uuid', 'conv_123', input);
      expect(row['id'], equals('msg_001'));
      expect(row['conversation_id'], equals('conv_123'));
      expect(row['user_id'], equals('user_uuid'));
      expect(row['role'], equals('assistant'));
      expect(row['content'], equals('Response text'));
      expect(row['reasoning'], equals('Thinking process...'));

      final restored = SyncService.rowToMessage({
        'id': row['id'],
        'conversation_id': row['conversation_id'],
        'role': row['role'],
        'content': row['content'],
        'reasoning': row['reasoning'],
        'data': row['data'],
        'created_at': DateTime.parse('2026-12-01T12:02:00.000Z'),
      });

      expect(restored['id'], equals('msg_001'));
      expect(restored['conversationId'], equals('conv_123'));
      expect(restored['role'], equals('assistant'));
      expect(restored['content'], equals('Response text'));
      expect(restored['reasoning'], equals('Thinking process...'));
      expect(restored['speakerName'], equals('Luna'));
      expect(restored['attachments'], hasLength(1));
    });

    test('lorebook mapping preserves entries and settings', () {
      final input = {
        'id': 'lore_001',
        'name': 'Fantasy World Lore',
        'description': 'Main universe background',
        'entries': [
          {'id': 'e1', 'keys': ['magic', 'spell'], 'content': 'Magic rules'}
        ],
        'scanDepth': 5,
        'tokenBudget': 1000,
        'createdAt': '2026-12-01T10:00:00.000Z',
        'updatedAt': '2026-12-01T10:00:00.000Z',
      };

      final row = SyncService.lorebookToRowValues('user_uuid', input);
      expect(row['id'], equals('lore_001'));
      expect(row['user_id'], equals('user_uuid'));
      expect(row['name'], equals('Fantasy World Lore'));
      expect(row['description'], equals('Main universe background'));
      expect(row['entries'], isA<List<dynamic>>());

      final restored = SyncService.rowToLorebook({
        'id': row['id'],
        'name': row['name'],
        'description': row['description'],
        'entries': row['entries'],
        'data': row['data'],
        'created_at': DateTime.parse('2026-12-01T10:00:00.000Z'),
        'updated_at': DateTime.parse('2026-12-01T10:00:00.000Z'),
      });

      expect(restored['id'], equals('lore_001'));
      expect(restored['name'], equals('Fantasy World Lore'));
      expect(restored['scanDepth'], equals(5));
      expect(restored['tokenBudget'], equals(1000));
      expect(restored['entries'], hasLength(1));
    });
  });
}
