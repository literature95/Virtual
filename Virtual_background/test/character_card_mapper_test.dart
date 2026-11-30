import 'package:test/test.dart';
import 'package:virtual_background/character_card_mapper.dart';

void main() {
  group('CharacterCardMapper.toApiJson', () {
    test('全字段完整性保证：最小输入下所有标准字段必须存在且有规范默认值', () {
      final json = CharacterCardMapper.toApiJson({
        'id': 'test-char',
        'name': '测试角色',
      });

      // 权威 snake_case 标准字段 100% 存在且有规范默认值
      expect(json['id'], 'test-char');
      expect(json['name'], '测试角色');
      expect(json['nickname'], '');
      expect(json['description'], '');
      expect(json['personality'], '');
      expect(json['scenario'], '');
      expect(json['first_mes'], '');
      expect(json['mes_example'], '');
      expect(json['system_prompt'], '');
      expect(json['post_history_instructions'], '');
      expect(json['creator_notes'], '');
      expect(json['creator'], '');
      expect(json['character_version'], '1.0');
      expect(json['tags'], isEmpty);
      expect(json['alternate_greetings'], isEmpty);
      expect(json['group_only_greetings'], isEmpty);
      expect(json['avatar_url'], isNull);
      expect(json['source'], '');
      expect(json['example_messages'], isEmpty);
      expect(json['extensions'], isEmpty);
      expect(json['creator_notes_multilingual'], isEmpty);
      expect(json['thought_pattern'], '');
      expect(json['character_book'], isNull);
      expect(json['author_user_id'], isNull);
      expect(json['author_nickname'], isNull);
      expect(json['author_avatar'], isNull);
      expect(json['published'], isTrue);
      expect(json['updated_at'], isNull);
      expect(json['popularity'], 0);

      // camelCase 镜像字段保证向后兼容
      expect(json['firstMessage'], json['first_mes']);
      expect(json['greeting'], json['first_mes']);
      expect(json['persona'], json['personality']);
      expect(json['avatarUrl'], json['avatar_url']);
      expect(json['systemPrompt'], json['system_prompt']);
      expect(json['postHistoryInstructions'], json['post_history_instructions']);
      expect(json['creatorNotes'], json['creator_notes']);
      expect(json['thoughtPattern'], json['thought_pattern']);
      expect(json['characterVersion'], json['character_version']);
      expect(json['alternateGreetings'], json['alternate_greetings']);
      expect(json['groupOnlyGreetings'], json['group_only_greetings']);
      expect(json['exampleMessages'], json['example_messages']);
      expect(json['creatorNotesMultilingual'], json['creator_notes_multilingual']);
      expect(json['characterBook'], json['character_book']);
      expect(json['authorUserId'], json['author_user_id']);
      expect(json['authorNickname'], json['author_nickname']);
      expect(json['authorAvatar'], json['author_avatar']);
      expect(json['updatedAt'], json['updated_at']);
    });

    test('字段别名优先级与 mes_example 自动生成验证', () {
      final json = CharacterCardMapper.toApiJson({
        'id': 'hero-1',
        'name': 'Hero',
        'first_mes': 'Primary greeting',
        'first_message': 'Secondary greeting',
        'greeting': 'Legacy greeting',
        'personality': 'Primary personality',
        'persona': 'Legacy persona',
        'example_messages': [
          {'userMessage': 'Hi', 'assistantMessage': 'Hello there!'},
        ],
        'alternate_greetings': ['Alt greeting 1', 'Alt greeting 2'],
        'character_book': {
          'name': 'World Lore',
          'entries': <Map<String, dynamic>>[],
        },
      });

      expect(json['first_mes'], 'Primary greeting');
      expect(json['firstMessage'], 'Primary greeting');
      expect(json['greeting'], 'Primary greeting');
      expect(json['personality'], 'Primary personality');
      expect(json['persona'], 'Primary personality');
      expect(json['alternate_greetings'], hasLength(2));
      expect(json['alternateGreetings'], hasLength(2));
      expect(json['mes_example'], contains('{{user}}: Hi'));
      expect(json['mes_example'], contains('{{char}}: Hello there!'));
      expect(json['character_book']?['name'], 'World Lore');
      expect(json['characterBook']?['name'], 'World Lore');
    });
  });

  group('CharacterCardMapper.toSummaryJson', () {
    test('精简字段输出同时包含权威 snake_case 与 camelCase 镜像', () {
      final summary = CharacterCardMapper.toSummaryJson({
        'id': 'char-s',
        'name': 'Summary Char',
        'first_mes': 'Greeting test',
        'personality': 'Brave',
        'tags': ['tag1'],
        'popularity': 42,
      });

      expect(summary['id'], 'char-s');
      expect(summary['name'], 'Summary Char');
      expect(summary['first_mes'], 'Greeting test');
      expect(summary['firstMessage'], 'Greeting test');
      expect(summary['greeting'], 'Greeting test');
      expect(summary['personality'], 'Brave');
      expect(summary['persona'], 'Brave');
      expect(summary['tags'], ['tag1']);
      expect(summary['popularity'], 42);
      expect(summary['published'], isTrue);
    });
  });

  group('CharacterCardMapper.nextVersion', () {
    test('自动递增主次版本号', () {
      expect(CharacterCardMapper.nextVersion('1.0'), '1.1');
      expect(CharacterCardMapper.nextVersion('1.9'), '1.10');
      expect(CharacterCardMapper.nextVersion('2.1.0'), '2.1.1');
      expect(CharacterCardMapper.nextVersion('v1.2'), '1.3');
      expect(CharacterCardMapper.nextVersion('3'), '3.1');
      expect(CharacterCardMapper.nextVersion(''), '1.1');
    });
  });

  group('CharacterCardMapper.cardToRow', () {
    test('保留 first_message 与结构化 example_messages', () {
      final row = CharacterCardMapper.cardToRow({
        'name': 'MyChar',
        'first_message': 'Hello world',
        'example_messages': [
          {'role': 'user', 'content': 'Hi'},
          {'role': 'char', 'content': 'Hello'},
        ],
        'system_prompt': 'Act as MyChar',
        'character_version': '1.0',
      });

      expect(row['name'], 'MyChar');
      expect(row['first_message'], 'Hello world');
      expect(row['system_prompt'], 'Act as MyChar');
      expect(row['character_version'], '1.0');
      expect(row['example_messages'], contains('Hello'));
    });
  });
}
