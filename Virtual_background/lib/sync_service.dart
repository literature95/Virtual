import 'dart:convert';
import 'package:postgres/postgres.dart';
import 'database/db.dart';

/// 用户数据云端化同步服务（会话、消息、世界书）
class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  // ---------------------------------------------------------------------------
  // 会话 (Conversations)
  // ---------------------------------------------------------------------------

  static Map<String, dynamic> conversationToRowValues(
    String userId,
    Map<String, dynamic> json,
  ) {
    final id = json['id']?.toString() ?? '';
    final characterId = json['characterId']?.toString() ?? '';
    final title = json['title']?.toString() ?? '';
    final isPinned = json['isPinned'] == true;
    final unreadCount = (json['unreadCount'] as num?)?.toInt() ?? 0;
    final lastMessage = json['lastMessagePreview']?.toString() ?? json['last_message']?.toString();
    
    DateTime? createdAt;
    if (json['createdAt'] != null) {
      createdAt = DateTime.tryParse(json['createdAt'].toString());
    }
    createdAt ??= DateTime.now();

    DateTime? updatedAt;
    if (json['updatedAt'] != null) {
      updatedAt = DateTime.tryParse(json['updatedAt'].toString());
    }
    updatedAt ??= DateTime.now();

    // 剩余字段存入 data JSONB
    final data = Map<String, dynamic>.from(json);
    data.remove('id');
    data.remove('characterId');
    data.remove('title');
    data.remove('isPinned');
    data.remove('unreadCount');
    data.remove('lastMessagePreview');
    data.remove('last_message');
    data.remove('createdAt');
    data.remove('updatedAt');

    return {
      'id': id,
      'user_id': userId,
      'character_id': characterId,
      'title': title,
      'is_pinned': isPinned,
      'unread_count': unreadCount,
      'last_message': lastMessage,
      'data': data,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  static Map<String, dynamic> rowToConversation(Map<String, dynamic> row) {
    final rawData = row['data'];
    Map<String, dynamic> extra = {};
    if (rawData is Map) {
      extra = Map<String, dynamic>.from(rawData);
    } else if (rawData is String && rawData.isNotEmpty) {
      try {
        extra = Map<String, dynamic>.from(jsonDecode(rawData) as Map);
      } catch (_) {}
    }

    final createdAt = row['created_at'] is DateTime
        ? (row['created_at'] as DateTime).toUtc().toIso8601String()
        : row['created_at']?.toString() ?? '';
    final updatedAt = row['updated_at'] is DateTime
        ? (row['updated_at'] as DateTime).toUtc().toIso8601String()
        : row['updated_at']?.toString() ?? '';

    final result = <String, dynamic>{
      ...extra,
      'id': row['id']?.toString() ?? '',
      'characterId': row['character_id']?.toString() ?? '',
      'title': row['title']?.toString() ?? '',
      'isPinned': row['is_pinned'] == true,
      'unreadCount': (row['unread_count'] as num?)?.toInt() ?? 0,
      'lastMessagePreview': row['last_message']?.toString(),
      'createdAt': createdAt,
      'updatedAt': updatedAt,
    };

    return result;
  }

  Future<List<Map<String, dynamic>>> listConversations(String userId) async {
    final conn = await AppDatabase.instance.connection;
    if (conn == null) return [];

    final rows = await conn.execute(
      Sql.named('''
        SELECT id, character_id, title, is_pinned, unread_count, last_message, data, created_at, updated_at
        FROM conversations
        WHERE user_id = @user_id
        ORDER BY updated_at DESC
      '''),
      parameters: {'user_id': userId},
    );

    return rows.map((r) => rowToConversation(r.toColumnMap())).toList();
  }

  Future<int> upsertConversations(
    String userId,
    List<Map<String, dynamic>> items,
  ) async {
    final conn = await AppDatabase.instance.connection;
    if (conn == null || items.isEmpty) return 0;

    var count = 0;
    for (final item in items) {
      final row = conversationToRowValues(userId, item);
      if (row['id'].toString().isEmpty) continue;

      await conn.execute(
        Sql.named('''
          INSERT INTO conversations (
            id, user_id, character_id, title, is_pinned, unread_count, last_message, data, created_at, updated_at
          ) VALUES (
            @id, @user_id, @character_id, @title, @is_pinned, @unread_count, @last_message, @data, @created_at, @updated_at
          )
          ON CONFLICT (id, user_id) DO UPDATE SET
            character_id = EXCLUDED.character_id,
            title = EXCLUDED.title,
            is_pinned = EXCLUDED.is_pinned,
            unread_count = EXCLUDED.unread_count,
            last_message = EXCLUDED.last_message,
            data = EXCLUDED.data,
            updated_at = EXCLUDED.updated_at
        '''),
        parameters: {
          'id': row['id'],
          'user_id': row['user_id'],
          'character_id': row['character_id'],
          'title': row['title'],
          'is_pinned': row['is_pinned'],
          'unread_count': row['unread_count'],
          'last_message': row['last_message'],
          'data': jsonEncode(row['data']),
          'created_at': row['created_at'],
          'updated_at': row['updated_at'],
        },
      );
      count++;
    }
    return count;
  }

  Future<bool> deleteConversation(String userId, String conversationId) async {
    final conn = await AppDatabase.instance.connection;
    if (conn == null) return false;

    final result = await conn.execute(
      Sql.named('''
        DELETE FROM conversations
        WHERE id = @id AND user_id = @user_id
      '''),
      parameters: {'id': conversationId, 'user_id': userId},
    );
    return result.affectedRows > 0;
  }

  // ---------------------------------------------------------------------------
  // 消息 (Messages)
  // ---------------------------------------------------------------------------

  static Map<String, dynamic> messageToRowValues(
    String userId,
    String conversationId,
    Map<String, dynamic> json,
  ) {
    final id = json['id']?.toString() ?? '';
    final role = json['role']?.toString() ?? 'user';
    final content = json['content']?.toString() ?? '';
    final reasoning = json['reasoning']?.toString();

    DateTime? createdAt;
    if (json['createdAt'] != null) {
      createdAt = DateTime.tryParse(json['createdAt'].toString());
    }
    createdAt ??= DateTime.now();

    final data = Map<String, dynamic>.from(json);
    data.remove('id');
    data.remove('conversationId');
    data.remove('role');
    data.remove('content');
    data.remove('reasoning');
    data.remove('createdAt');

    return {
      'id': id,
      'conversation_id': conversationId,
      'user_id': userId,
      'role': role,
      'content': content,
      'reasoning': reasoning,
      'data': data,
      'created_at': createdAt,
    };
  }

  static Map<String, dynamic> rowToMessage(Map<String, dynamic> row) {
    final rawData = row['data'];
    Map<String, dynamic> extra = {};
    if (rawData is Map) {
      extra = Map<String, dynamic>.from(rawData);
    } else if (rawData is String && rawData.isNotEmpty) {
      try {
        extra = Map<String, dynamic>.from(jsonDecode(rawData) as Map);
      } catch (_) {}
    }

    final createdAt = row['created_at'] is DateTime
        ? (row['created_at'] as DateTime).toUtc().toIso8601String()
        : row['created_at']?.toString() ?? '';

    return {
      ...extra,
      'id': row['id']?.toString() ?? '',
      'conversationId': row['conversation_id']?.toString() ?? '',
      'role': row['role']?.toString() ?? 'user',
      'content': row['content']?.toString() ?? '',
      'reasoning': row['reasoning']?.toString(),
      'createdAt': createdAt,
    };
  }

  Future<List<Map<String, dynamic>>> listMessages(
    String userId,
    String conversationId, {
    int limit = 50,
    DateTime? before,
    DateTime? since,
  }) async {
    final conn = await AppDatabase.instance.connection;
    if (conn == null) return [];

    final effectiveLimit = limit.clamp(1, 200);

    final conditions = ['conversation_id = @conversation_id', 'user_id = @user_id'];
    final params = <String, dynamic>{
      'conversation_id': conversationId,
      'user_id': userId,
      'limit': effectiveLimit,
    };

    if (before != null) {
      conditions.add('created_at < @before');
      params['before'] = before;
    }
    if (since != null) {
      conditions.add('created_at > @since');
      params['since'] = since;
    }

    final sql = '''
      SELECT id, conversation_id, role, content, reasoning, data, created_at
      FROM messages
      WHERE ${conditions.join(' AND ')}
      ORDER BY created_at ASC
      LIMIT @limit
    ''';

    final rows = await conn.execute(Sql.named(sql), parameters: params);
    return rows.map((r) => rowToMessage(r.toColumnMap())).toList();
  }

  Future<int> upsertMessages(
    String userId,
    String conversationId,
    List<Map<String, dynamic>> items,
  ) async {
    final conn = await AppDatabase.instance.connection;
    if (conn == null || items.isEmpty) return 0;

    var count = 0;
    String? latestContent;
    DateTime? latestTime;

    for (final item in items) {
      final row = messageToRowValues(userId, conversationId, item);
      if (row['id'].toString().isEmpty) continue;

      await conn.execute(
        Sql.named('''
          INSERT INTO messages (
            id, conversation_id, user_id, role, content, reasoning, data, created_at
          ) VALUES (
            @id, @conversation_id, @user_id, @role, @content, @reasoning, @data, @created_at
          )
          ON CONFLICT (id, user_id) DO UPDATE SET
            content = EXCLUDED.content,
            reasoning = EXCLUDED.reasoning,
            data = EXCLUDED.data
        '''),
        parameters: {
          'id': row['id'],
          'conversation_id': row['conversation_id'],
          'user_id': row['user_id'],
          'role': row['role'],
          'content': row['content'],
          'reasoning': row['reasoning'],
          'data': jsonEncode(row['data']),
          'created_at': row['created_at'],
        },
      );
      count++;

      final rowTime = row['created_at'] as DateTime;
      if (latestTime == null || rowTime.isAfter(latestTime)) {
        latestTime = rowTime;
        latestContent = row['content']?.toString();
      }
    }

    // 更新对应会话的 updated_at 与 last_message
    if (latestTime != null) {
      await conn.execute(
        Sql.named('''
          UPDATE conversations
          SET updated_at = @updated_at,
              last_message = COALESCE(@last_message, last_message)
          WHERE id = @id AND user_id = @user_id AND updated_at <= @updated_at
        '''),
        parameters: {
          'id': conversationId,
          'user_id': userId,
          'updated_at': latestTime,
          'last_message': latestContent,
        },
      );
    }

    return count;
  }

  // ---------------------------------------------------------------------------
  // 世界书 (User Lorebooks)
  // ---------------------------------------------------------------------------

  static Map<String, dynamic> lorebookToRowValues(
    String userId,
    Map<String, dynamic> json,
  ) {
    final id = json['id']?.toString() ?? '';
    final name = json['name']?.toString() ?? '';
    final description = json['description']?.toString() ?? '';
    final entries = json['entries'] is List ? json['entries'] as List : <dynamic>[];

    DateTime? createdAt;
    if (json['createdAt'] != null) {
      createdAt = DateTime.tryParse(json['createdAt'].toString());
    }
    createdAt ??= DateTime.now();

    DateTime? updatedAt;
    if (json['updatedAt'] != null) {
      updatedAt = DateTime.tryParse(json['updatedAt'].toString());
    }
    updatedAt ??= DateTime.now();

    final data = Map<String, dynamic>.from(json);
    data.remove('id');
    data.remove('name');
    data.remove('description');
    data.remove('entries');
    data.remove('createdAt');
    data.remove('updatedAt');

    return {
      'id': id,
      'user_id': userId,
      'name': name,
      'description': description,
      'entries': entries,
      'data': data,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  static Map<String, dynamic> rowToLorebook(Map<String, dynamic> row) {
    final rawData = row['data'];
    Map<String, dynamic> extra = {};
    if (rawData is Map) {
      extra = Map<String, dynamic>.from(rawData);
    } else if (rawData is String && rawData.isNotEmpty) {
      try {
        extra = Map<String, dynamic>.from(jsonDecode(rawData) as Map);
      } catch (_) {}
    }

    dynamic entries = row['entries'];
    if (entries is String) {
      try {
        entries = jsonDecode(entries);
      } catch (_) {
        entries = <dynamic>[];
      }
    }
    if (entries is! List) entries = <dynamic>[];

    final createdAt = row['created_at'] is DateTime
        ? (row['created_at'] as DateTime).toUtc().toIso8601String()
        : row['created_at']?.toString() ?? '';
    final updatedAt = row['updated_at'] is DateTime
        ? (row['updated_at'] as DateTime).toUtc().toIso8601String()
        : row['updated_at']?.toString() ?? '';

    return {
      ...extra,
      'id': row['id']?.toString() ?? '',
      'name': row['name']?.toString() ?? '',
      'description': row['description']?.toString() ?? '',
      'entries': entries,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
    };
  }

  Future<List<Map<String, dynamic>>> listLorebooks(String userId) async {
    final conn = await AppDatabase.instance.connection;
    if (conn == null) return [];

    final rows = await conn.execute(
      Sql.named('''
        SELECT id, name, description, entries, data, created_at, updated_at
        FROM user_lorebooks
        WHERE user_id = @user_id
        ORDER BY updated_at DESC
      '''),
      parameters: {'user_id': userId},
    );

    return rows.map((r) => rowToLorebook(r.toColumnMap())).toList();
  }

  Future<int> upsertLorebooks(
    String userId,
    List<Map<String, dynamic>> items,
  ) async {
    final conn = await AppDatabase.instance.connection;
    if (conn == null || items.isEmpty) return 0;

    var count = 0;
    for (final item in items) {
      final row = lorebookToRowValues(userId, item);
      if (row['id'].toString().isEmpty) continue;

      await conn.execute(
        Sql.named('''
          INSERT INTO user_lorebooks (
            id, user_id, name, description, entries, data, created_at, updated_at
          ) VALUES (
            @id, @user_id, @name, @description, @entries, @data, @created_at, @updated_at
          )
          ON CONFLICT (id, user_id) DO UPDATE SET
            name = EXCLUDED.name,
            description = EXCLUDED.description,
            entries = EXCLUDED.entries,
            data = EXCLUDED.data,
            updated_at = EXCLUDED.updated_at
        '''),
        parameters: {
          'id': row['id'],
          'user_id': row['user_id'],
          'name': row['name'],
          'description': row['description'],
          'entries': jsonEncode(row['entries']),
          'data': jsonEncode(row['data']),
          'created_at': row['created_at'],
          'updated_at': row['updated_at'],
        },
      );
      count++;
    }
    return count;
  }

  Future<bool> deleteLorebook(String userId, String lorebookId) async {
    final conn = await AppDatabase.instance.connection;
    if (conn == null) return false;

    final result = await conn.execute(
      Sql.named('''
        DELETE FROM user_lorebooks
        WHERE id = @id AND user_id = @user_id
      '''),
      parameters: {'id': lorebookId, 'user_id': userId},
    );
    return result.affectedRows > 0;
  }
}
