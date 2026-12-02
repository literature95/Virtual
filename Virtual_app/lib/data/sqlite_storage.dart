import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../models/chat_message.dart';

/// 客户端本地 SQLite 存储引擎（解决超长会话性能悬崖）
///
/// 特性：
/// 1. 结构化表设计，消息表建 `(conversation_id, created_at)` 索引，支持海量消息秒级读写；
/// 2. 具备从旧版 `SharedPreferences` 的全自动无缝迁移机制（幂等，单事务批量写入）；
/// 3. 支持平台感知与优雅回退：在不支持 sqflite 原生插件的单测环境或 Web 环境下，安全降级。
class AppSqliteStorage {
  Database? _db;

  bool get isOpen => _db != null && _db!.isOpen;
  Database? get db => _db;

  /// 初始化 SQLite 数据库
  /// 返回是否成功初始化（若平台不支持或抛异常则返回 false，由调用方回退）
  Future<bool> init({DatabaseFactory? factoryOverride, String? customPath}) async {
    if (kIsWeb || (Platform.environment.containsKey('FLUTTER_TEST') && customPath == null && factoryOverride == null)) {
      return false;
    }

    if (!kIsWeb && (Platform.isWindows || Platform.isLinux)) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    try {
      final String dbPath;
      if (customPath != null) {
        dbPath = customPath;
      } else {
        final databasesPath = await getDatabasesPath();
        dbPath = '$databasesPath/virtual_app_v1.db';
      }

      _db = await openDatabase(
        dbPath,
        version: 1,
        onCreate: (Database db, int version) async {
          // 角色表
          await db.execute('''
            CREATE TABLE characters (
              id TEXT PRIMARY KEY,
              name TEXT,
              updated_at INTEGER,
              data TEXT NOT NULL
            );
          ''');

          // 会话表
          await db.execute('''
            CREATE TABLE conversations (
              id TEXT PRIMARY KEY,
              title TEXT,
              is_pinned INTEGER DEFAULT 0,
              last_message_at INTEGER,
              updated_at INTEGER,
              data TEXT NOT NULL
            );
          ''');

          // 消息表（带会话与时间复合索引）
          await db.execute('''
            CREATE TABLE messages (
              id TEXT PRIMARY KEY,
              conversation_id TEXT NOT NULL,
              role TEXT,
              content TEXT,
              is_hidden INTEGER DEFAULT 0,
              created_at INTEGER NOT NULL,
              data TEXT NOT NULL
            );
          ''');
          await db.execute('''
            CREATE INDEX idx_messages_conv_created 
            ON messages (conversation_id, created_at);
          ''');

          // 世界书表
          await db.execute('''
            CREATE TABLE lorebooks (
              id TEXT PRIMARY KEY,
              name TEXT,
              updated_at INTEGER,
              data TEXT NOT NULL
            );
          ''');

          // 通用键值表（配置、主题、预设、书架等）
          await db.execute('''
            CREATE TABLE kv_store (
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
            );
          ''');
        },
      );
      return isOpen;
    } catch (e) {
      debugPrint('SQLite 初始化跳过/失败 (正常回退到 SharedPreferences): $e');
      _db = null;
      return false;
    }
  }

  /// 从 SharedPreferences 迁移数据到 SQLite（单次事务，保证原子性）
  Future<void> migrateFromPrefs(SharedPreferences prefs) async {
    if (!isOpen) return;
    final database = _db!;

    // 检查迁移标记
    final migrated = prefs.getBool('sqlite_migrated_v1') ?? false;
    if (migrated) return;

    try {
      await database.transaction((txn) async {
        final batch = txn.batch();

        // 1. 迁移角色
        final rawChars = prefs.getString('db_characters');
        if (rawChars != null) {
          try {
            final list = List<Map<String, dynamic>>.from(jsonDecode(rawChars));
            for (final m in list) {
              final id = m['id']?.toString() ?? '';
              final name = m['name']?.toString() ?? '';
              final updated = DateTime.tryParse(m['updatedAt']?.toString() ?? '')
                      ?.millisecondsSinceEpoch ??
                  DateTime.now().millisecondsSinceEpoch;
              batch.insert(
                'characters',
                {'id': id, 'name': name, 'updated_at': updated, 'data': jsonEncode(m)},
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            }
          } catch (_) {}
        }

        // 2. 迁移会话
        final rawConvs = prefs.getString('db_conversations');
        if (rawConvs != null) {
          try {
            final list = List<Map<String, dynamic>>.from(jsonDecode(rawConvs));
            for (final m in list) {
              final id = m['id']?.toString() ?? '';
              final title = m['title']?.toString() ?? '';
              final isPinned = (m['isPinned'] == true) ? 1 : 0;
              final updated = DateTime.tryParse(m['updatedAt']?.toString() ?? '')
                      ?.millisecondsSinceEpoch ??
                  0;
              final lastMsg = DateTime.tryParse(m['lastMessageAt']?.toString() ?? '')
                      ?.millisecondsSinceEpoch ??
                  updated;
              batch.insert(
                'conversations',
                {
                  'id': id,
                  'title': title,
                  'is_pinned': isPinned,
                  'last_message_at': lastMsg,
                  'updated_at': updated,
                  'data': jsonEncode(m),
                },
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            }
          } catch (_) {}
        }

        // 3. 迁移消息（包括单条 key `db_msg_<convId>_<msgId>`）
        final allKeys = prefs.getKeys();
        for (final key in allKeys) {
          if (key.startsWith('db_msg_')) {
            final rawMsg = prefs.getString(key);
            if (rawMsg == null) continue;
            try {
              final m = jsonDecode(rawMsg);
              if (m is Map<String, dynamic>) {
                final id = m['id']?.toString() ?? '';
                final convId = m['conversationId']?.toString() ?? '';
                final role = m['role']?.toString() ?? 'user';
                final content = m['content']?.toString() ?? '';
                final isHidden = (m['isHidden'] == true) ? 1 : 0;
                final createdAt = DateTime.tryParse(m['createdAt']?.toString() ?? '')
                        ?.millisecondsSinceEpoch ??
                    DateTime.now().millisecondsSinceEpoch;
                batch.insert(
                  'messages',
                  {
                    'id': id,
                    'conversation_id': convId,
                    'role': role,
                    'content': content,
                    'is_hidden': isHidden,
                    'created_at': createdAt,
                    'data': jsonEncode(m),
                  },
                  conflictAlgorithm: ConflictAlgorithm.replace,
                );
              }
            } catch (_) {}
          }
        }

        // 4. 迁移世界书
        final rawLorebooks = prefs.getString('db_lorebooks');
        if (rawLorebooks != null) {
          try {
            final list = List<Map<String, dynamic>>.from(jsonDecode(rawLorebooks));
            for (final m in list) {
              final id = m['id']?.toString() ?? '';
              final name = m['name']?.toString() ?? '';
              final updated = DateTime.tryParse(m['updatedAt']?.toString() ?? '')
                      ?.millisecondsSinceEpoch ??
                  DateTime.now().millisecondsSinceEpoch;
              batch.insert(
                'lorebooks',
                {'id': id, 'name': name, 'updated_at': updated, 'data': jsonEncode(m)},
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            }
          } catch (_) {}
        }

        // 5. 迁移 KV 数据（书架等）
        for (final k in [
          'db_character_shelf',
          'db_endpoints',
          'db_presets',
          'db_regex',
          'db_themes',
          'db_personas',
          'db_plugins'
        ]) {
          final val = prefs.getString(k);
          if (val != null) {
            batch.insert(
              'kv_store',
              {'key': k, 'value': val},
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }

        await batch.commit(noResult: true);
      });

      // 标记迁移完成
      await prefs.setBool('sqlite_migrated_v1', true);
      debugPrint('已成功将 SharedPreferences 数据迁移至 SQLite');
    } catch (e) {
      debugPrint('SharedPreferences 迁移 SQLite 异常: $e');
    }
  }

  // ========== 消息 CRUD ==========
  Future<List<ChatMessage>> getMessages(String conversationId) async {
    if (!isOpen) return [];
    try {
      final rows = await _db!.query(
        'messages',
        where: 'conversation_id = ?',
        whereArgs: [conversationId],
        orderBy: 'created_at ASC',
      );
      final list = <ChatMessage>[];
      for (final r in rows) {
        final data = r['data'] as String?;
        if (data != null) {
          try {
            list.add(ChatMessage.fromJson(jsonDecode(data)));
          } catch (_) {}
        }
      }
      return list;
    } catch (e) {
      debugPrint('SQLite getMessages 失败: $e');
      return [];
    }
  }

  Future<void> saveMessage(String conversationId, ChatMessage msg) async {
    if (!isOpen) return;
    try {
      await _db!.insert(
        'messages',
        {
          'id': msg.id,
          'conversation_id': conversationId,
          'role': msg.role.name,
          'content': msg.content,
          'is_hidden': msg.isHidden ? 1 : 0,
          'created_at': msg.createdAt.millisecondsSinceEpoch,
          'data': jsonEncode(msg.toJson()),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (e) {
      debugPrint('SQLite saveMessage 失败: $e');
    }
  }

  Future<void> deleteMessage(String conversationId, String messageId) async {
    if (!isOpen) return;
    try {
      await _db!.delete(
        'messages',
        where: 'id = ? AND conversation_id = ?',
        whereArgs: [messageId, conversationId],
      );
    } catch (e) {
      debugPrint('SQLite deleteMessage 失败: $e');
    }
  }

  Future<void> clearMessages(String conversationId) async {
    if (!isOpen) return;
    try {
      await _db!.delete(
        'messages',
        where: 'conversation_id = ?',
        whereArgs: [conversationId],
      );
    } catch (e) {
      debugPrint('SQLite clearMessages 失败: $e');
    }
  }

  Future<void> close() async {
    if (isOpen) {
      await _db!.close();
      _db = null;
    }
  }
}
