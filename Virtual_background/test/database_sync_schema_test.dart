import 'package:test/test.dart';
import 'package:virtual_background/database/db.dart';

void main() {
  group('Database Sync Schema Contract', () {
    test('conversations table schema matches requirements', () {
      final sql = AppDatabase.conversationsTableSql.toLowerCase();
      expect(sql, contains('create table if not exists conversations'));
      expect(sql, contains('id text not null'));
      expect(sql, contains('user_id uuid not null references users(id)'));
      expect(sql, contains('character_id text not null'));
      expect(sql, contains('title text not null default \'\''));
      expect(sql, contains('is_pinned boolean not null default false'));
      expect(sql, contains('unread_count int not null default 0'));
      expect(sql, contains('last_message text'));
      expect(sql, contains('data jsonb default \'{}\''));
      expect(sql, contains('primary key (id, user_id)'));
    });

    test('messages table schema matches requirements', () {
      final sql = AppDatabase.messagesTableSql.toLowerCase();
      expect(sql, contains('create table if not exists messages'));
      expect(sql, contains('id text not null'));
      expect(sql, contains('conversation_id text not null'));
      expect(sql, contains('user_id uuid not null references users(id)'));
      expect(sql, contains('role text not null'));
      expect(sql, contains('content text not null'));
      expect(sql, contains('data jsonb default \'{}\''));
      expect(sql, contains('primary key (id, user_id)'));
    });

    test('user_lorebooks table schema matches requirements', () {
      final sql = AppDatabase.userLorebooksTableSql.toLowerCase();
      expect(sql, contains('create table if not exists user_lorebooks'));
      expect(sql, contains('id text not null'));
      expect(sql, contains('user_id uuid not null references users(id)'));
      expect(sql, contains('name text not null'));
      expect(sql, contains('description text not null default \'\''));
      expect(sql, contains('entries jsonb not null default \'[]\''));
      expect(sql, contains('data jsonb default \'{}\''));
      expect(sql, contains('primary key (id, user_id)'));
    });

    test('sync indexes are defined on proper fields', () {
      final indexes = AppDatabase.syncIndexesSql.map((e) => e.toLowerCase()).toList();
      expect(
        indexes.any((idx) => idx.contains('idx_conversations_user on conversations (user_id, updated_at desc)')),
        isTrue,
      );
      expect(
        indexes.any((idx) => idx.contains('idx_messages_conv on messages (conversation_id, created_at asc)')),
        isTrue,
      );
      expect(
        indexes.any((idx) => idx.contains('idx_messages_user on messages (user_id)')),
        isTrue,
      );
      expect(
        indexes.any((idx) => idx.contains('idx_lorebooks_user on user_lorebooks (user_id, updated_at desc)')),
        isTrue,
      );
    });
  });
}
