import 'package:flutter_test/flutter_test.dart';
import 'package:virtual/services/online_character_service.dart';

void main() {
  group('OnlineCharacter 解析与规范契约', () {
    test('标准 snake_case 完整角色卡解析（CCv2/CCv3 + 平台扩展）', () {
      final json = <String, dynamic>{
        'id': 'char-snake-1',
        'name': '艾莉亚',
        'nickname': '影之刃',
        'description': '帝国顶尖潜行者',
        'personality': '冷峻、寡言、重诺',
        'scenario': '在风雪交加的废弃修道院中避难',
        'first_mes': '……你跟了我三条街，有什么目的？',
        'mes_example': '<START>\n{{user}}: 你受伤了？\n{{char}}: 无妨，擦伤而已。',
        'system_prompt': '保持简短冷酷的口吻',
        'post_history_instructions': '不要主动透露任务细节',
        'creator_notes': '战斗时注意保留潜行细节',
        'creator': 'TavernMaster',
        'character_version': '2.1',
        'source': 'Chub.ai',
        'avatar_url': 'https://example.com/avatar.png',
        'tags': ['战斗', '暗杀', '冷酷'],
        'alternate_greetings': [
          '（匕首抵在你的咽喉）别出声。',
          '你醒了？火堆旁有热汤。',
        ],
        'group_only_greetings': ['各位，计划有变。'],
        'extensions': {'fav_food': '烤肉'},
        'creator_notes_multilingual': {'en': 'Keep it cool'},
        'character_book': {
          'name': '王国地理志',
          'entries': [
            {'keys': ['帝国'], 'content': '北方大国'},
          ],
        },
        'author_user_id': 'user-uuid-123',
        'author_nickname': '创作者阿强',
        'author_avatar': 'https://example.com/author.jpg',
        'updated_at': '2026-11-30T10:00:00Z',
        'popularity': 128,
        'published': true,
      };

      final char = OnlineCharacter.fromJson(json);

      expect(char.id, 'char-snake-1');
      expect(char.name, '艾莉亚');
      expect(char.nickname, '影之刃');
      expect(char.description, '帝国顶尖潜行者');
      expect(char.personality, '冷峻、寡言、重诺');
      expect(char.scenario, '在风雪交加的废弃修道院中避难');
      expect(char.firstMessage, '……你跟了我三条街，有什么目的？');
      expect(char.greeting, '……你跟了我三条街，有什么目的？');
      expect(char.avatarUrl, 'https://example.com/avatar.png');
      expect(char.tags, ['战斗', '暗杀', '冷酷']);
      expect(char.alternateGreetings, hasLength(2));
      expect(char.alternateGreetings[0], '（匕首抵在你的咽喉）别出声。');
      expect(char.groupOnlyGreetings, ['各位，计划有变。']);
      expect(char.systemPrompt, '保持简短冷酷的口吻');
      expect(char.postHistoryInstructions, '不要主动透露任务细节');
      expect(char.creatorNotes, '战斗时注意保留潜行细节');
      expect(char.creator, 'TavernMaster');
      expect(char.characterVersion, '2.1');
      expect(char.source, 'Chub.ai');
      expect(char.extensions['fav_food'], '烤肉');
      expect(char.creatorNotesMultilingual['en'], 'Keep it cool');
      expect(char.characterBook?['name'], '王国地理志');
      expect(char.authorUserId, 'user-uuid-123');
      expect(char.authorNickname, '创作者阿强');
      expect(char.authorAvatar, 'https://example.com/author.jpg');
      expect(char.updatedAt, '2026-11-30T10:00:00Z');
      expect(char.popularity, 128);
      expect(char.published, isTrue);
      expect(char.isFullCard, isTrue);

      // 验证 exampleMessages 从 mes_example 自动解析
      expect(char.exampleMessages, hasLength(1));
      expect(char.exampleMessages.first.userMessage, '你受伤了？');
      expect(char.exampleMessages.first.assistantMessage, '无妨，擦伤而已。');

      // 验证转本地 Character
      final local = char.toCharacter();
      expect(local.id, 'char-snake-1');
      expect(local.name, '艾莉亚');
      expect(local.firstMessage, '……你跟了我三条街，有什么目的？');
      expect(local.alternateGreetings, hasLength(2));
      expect(local.extensions['sourceId'], 'char-snake-1');
      expect(local.extensions['fav_food'], '烤肉');
    });

    test('向后兼容 camelCase 字段解析', () {
      final json = <String, dynamic>{
        'id': 'char-camel-1',
        'name': 'Camelia',
        'description': 'A camel case character',
        'persona': 'Friendly and warm',
        'firstMessage': 'Hello there traveler!',
        'avatarUrl': 'https://example.com/cam.png',
        'alternateGreetings': ['Hi again!'],
        'characterVersion': '1.0',
        'authorUserId': 'u-456',
        'authorNickname': 'Dev',
      };

      final char = OnlineCharacter.fromJson(json);

      expect(char.id, 'char-camel-1');
      expect(char.name, 'Camelia');
      expect(char.persona, 'Friendly and warm');
      expect(char.firstMessage, 'Hello there traveler!');
      expect(char.avatarUrl, 'https://example.com/cam.png');
      expect(char.alternateGreetings, ['Hi again!']);
      expect(char.characterVersion, '1.0');
      expect(char.authorUserId, 'u-456');
      expect(char.authorNickname, 'Dev');
    });

    test('toJson 序列化产生完整双向字段', () {
      final char = OnlineCharacter(
        id: 'char-roundtrip',
        name: 'Roundtripper',
        description: 'Test description',
        personality: 'Logical',
        firstMessage: 'Roundtrip starts here',
        alternateGreetings: const ['Alt 1'],
        tags: const ['test'],
        popularity: 10,
      );

      final json = char.toJson();

      // 验证权威 snake_case
      expect(json['id'], 'char-roundtrip');
      expect(json['first_mes'], 'Roundtrip starts here');
      expect(json['personality'], 'Logical');
      expect(json['alternate_greetings'], ['Alt 1']);
      expect(json['popularity'], 10);

      // 验证 camelCase 镜像
      expect(json['firstMessage'], 'Roundtrip starts here');
      expect(json['greeting'], 'Roundtrip starts here');
      expect(json['persona'], 'Logical');
      expect(json['alternateGreetings'], ['Alt 1']);

      // 验证再从 toJson 解析全等
      final restored = OnlineCharacter.fromJson(json);
      expect(restored.id, char.id);
      expect(restored.firstMessage, char.firstMessage);
      expect(restored.personality, char.personality);
      expect(restored.alternateGreetings, char.alternateGreetings);
    });
  });
}
