import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../models/chat_message.dart';
import '../models/conversation.dart';
import '../models/lorebook.dart';

/// 客户端云端同步服务（会话、消息、世界书双向同步）
///
/// 遵循本地优先原则（Local-First）：
/// 1. 用户操作优先落地本地 SQLite / SharedPreferences（保证 60fps 零延迟）；
/// 2. 后台异步与远程服务器数据库双向对齐；
/// 3. 断网、服务不可用或单测环境下静默降级，不阻塞主流程。
class CloudSyncService extends ChangeNotifier {
  static final CloudSyncService instance = CloudSyncService._();

  final Dio _dio;

  bool _isSyncing = false;
  bool get isSyncing => _isSyncing;

  DateTime? _lastSyncTime;
  DateTime? get lastSyncTime => _lastSyncTime;

  String? _lastError;
  String? get lastError => _lastError;

  CloudSyncService._({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 15),
                sendTimeout: const Duration(seconds: 10),
                headers: {
                  'Accept': 'application/json',
                  'Content-Type': 'application/json',
                },
              ),
            );

  /// 允许测试注入 mock Dio
  @visibleForTesting
  factory CloudSyncService.forTest({required Dio dio}) {
    return CloudSyncService._(dio: dio);
  }

  /// 全量双向同步入口
  Future<bool> syncAll({
    required String backendUrl,
    required String token,
    required AppDatabase db,
  }) async {
    final cleanUrl = backendUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleanUrl.isEmpty || token.trim().isEmpty) return false;

    if (_isSyncing) return false;
    _isSyncing = true;
    _lastError = null;
    notifyListeners();

    try {
      await syncConversations(cleanUrl, token, db);
      await syncAllMessages(cleanUrl, token, db);
      await syncLorebooks(cleanUrl, token, db);

      _lastSyncTime = DateTime.now();
      _lastError = null;
      return true;
    } catch (e, stack) {
      _lastError = e.toString();
      debugPrint('CloudSyncService syncAll failed: $e\n$stack');
      return false;
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// 对话双向同步
  Future<void> syncConversations(
    String baseUrl,
    String token,
    AppDatabase db,
  ) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '$baseUrl/api/conversations',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    final rawList = res.data?['data'];
    final cloudConvs = <String, Map<String, dynamic>>{};
    if (rawList is List) {
      for (final item in rawList) {
        if (item is Map<String, dynamic> && item['id'] != null) {
          cloudConvs[item['id'].toString()] = item;
        }
      }
    }

    final localConvs = db.getConversations();
    final localConvMap = {for (final c in localConvs) c.id: c};

    // 1. 云端 -> 本地：本地缺失或云端 updated_at 较新
    for (final entry in cloudConvs.entries) {
      final cloudJson = entry.value;
      final local = localConvMap[entry.key];
      final cloudUpdatedAt = DateTime.tryParse(cloudJson['updatedAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0);

      if (local == null) {
        try {
          final conv = Conversation.fromJson(cloudJson);
          await db.saveConversation(conv);
        } catch (e) {
          debugPrint('Failed to save cloud conv to local: $e');
        }
      } else if (cloudUpdatedAt.isAfter(local.updatedAt)) {
        try {
          final conv = Conversation.fromJson(cloudJson);
          await db.saveConversation(conv);
        } catch (e) {
          debugPrint('Failed to update local conv from cloud: $e');
        }
      }
    }

    // 2. 本地 -> 云端：云端缺失或本地 updated_at 较新
    for (final local in localConvs) {
      final cloudJson = cloudConvs[local.id];
      if (cloudJson == null) {
        await pushConversation(baseUrl, token, local);
      } else {
        final cloudUpdatedAt = DateTime.tryParse(cloudJson['updatedAt']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0);
        if (local.updatedAt.isAfter(cloudUpdatedAt)) {
          await pushConversation(baseUrl, token, local);
        }
      }
    }
  }

  /// 所有会话的消息双向同步
  Future<void> syncAllMessages(
    String baseUrl,
    String token,
    AppDatabase db,
  ) async {
    final conversations = db.getConversations();
    for (final conv in conversations) {
      await syncConversationMessages(baseUrl, token, conv.id, db);
    }
  }

  /// 单个会话的消息双向同步
  Future<void> syncConversationMessages(
    String baseUrl,
    String token,
    String conversationId,
    AppDatabase db,
  ) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '$baseUrl/api/conversations/$conversationId/messages',
        queryParameters: {'limit': 500},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );

      final rawList = res.data?['data'];
      final cloudMsgs = <String, Map<String, dynamic>>{};
      if (rawList is List) {
        for (final item in rawList) {
          if (item is Map<String, dynamic> && item['id'] != null) {
            cloudMsgs[item['id'].toString()] = item;
          }
        }
      }

      final localMsgs = db.getMessages(conversationId);
      final localMsgIds = localMsgs.map((m) => m.id).toSet();

      // 1. 云端缺失消息存入本地
      for (final entry in cloudMsgs.entries) {
        if (!localMsgIds.contains(entry.key)) {
          try {
            final msg = ChatMessage.fromJson(entry.value);
            await db.saveMessage(conversationId, msg);
          } catch (e) {
            debugPrint('Failed to save cloud message to local: $e');
          }
        }
      }

      // 2. 本地新消息推送到云端
      final missingOnCloud = localMsgs.where((m) => !cloudMsgs.containsKey(m.id)).toList();
      if (missingOnCloud.isNotEmpty) {
        await pushMessages(baseUrl, token, conversationId, missingOnCloud);
      }
    } catch (e) {
      debugPrint('Sync messages for $conversationId failed: $e');
    }
  }

  /// 世界书双向同步
  Future<void> syncLorebooks(
    String baseUrl,
    String token,
    AppDatabase db,
  ) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '$baseUrl/api/lorebooks',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    final rawList = res.data?['data'];
    final cloudBooks = <String, Map<String, dynamic>>{};
    if (rawList is List) {
      for (final item in rawList) {
        if (item is Map<String, dynamic> && item['id'] != null) {
          cloudBooks[item['id'].toString()] = item;
        }
      }
    }

    final localBooks = db.getLorebooks();
    final localBookMap = {for (final b in localBooks) b.id: b};

    // 1. 云端 -> 本地
    for (final entry in cloudBooks.entries) {
      final cloudJson = entry.value;
      final local = localBookMap[entry.key];
      final cloudUpdatedAt = DateTime.tryParse(cloudJson['updatedAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0);

      if (local == null) {
        try {
          final book = Lorebook.fromJson(cloudJson);
          await db.saveLorebook(book);
        } catch (e) {
          debugPrint('Failed to save cloud lorebook to local: $e');
        }
      } else if (cloudUpdatedAt.isAfter(local.updatedAt)) {
        try {
          final book = Lorebook.fromJson(cloudJson);
          await db.saveLorebook(book);
        } catch (e) {
          debugPrint('Failed to update local lorebook from cloud: $e');
        }
      }
    }

    // 2. 本地 -> 云端
    for (final local in localBooks) {
      final cloudJson = cloudBooks[local.id];
      if (cloudJson == null) {
        await pushLorebook(baseUrl, token, local);
      } else {
        final cloudUpdatedAt = DateTime.tryParse(cloudJson['updatedAt']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0);
        if (local.updatedAt.isAfter(cloudUpdatedAt)) {
          await pushLorebook(baseUrl, token, local);
        }
      }
    }
  }

  // ===========================================================================
  // 增量实时单推 / 删除（供 Provider 在本地持久化完成后后台触发，不阻断主线程）
  // ===========================================================================

  Future<bool> pushConversation(String baseUrl, String token, Conversation conv) async {
    try {
      await _dio.post<dynamic>(
        '$baseUrl/api/conversations',
        data: conv.toJson(),
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      return true;
    } catch (e) {
      debugPrint('pushConversation error: $e');
      return false;
    }
  }

  Future<bool> deleteConversation(String baseUrl, String token, String convId) async {
    try {
      await _dio.delete<dynamic>(
        '$baseUrl/api/conversations/$convId',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      return true;
    } catch (e) {
      debugPrint('deleteConversation error: $e');
      return false;
    }
  }

  Future<bool> pushMessage(String baseUrl, String token, String convId, ChatMessage message) async {
    return pushMessages(baseUrl, token, convId, [message]);
  }

  Future<bool> pushMessages(String baseUrl, String token, String convId, List<ChatMessage> messages) async {
    if (messages.isEmpty) return true;
    try {
      await _dio.post<dynamic>(
        '$baseUrl/api/conversations/$convId/messages',
        data: {
          'messages': messages.map((m) => m.toJson()).toList(),
        },
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      return true;
    } catch (e) {
      debugPrint('pushMessages error: $e');
      return false;
    }
  }

  Future<bool> pushLorebook(String baseUrl, String token, Lorebook lorebook) async {
    try {
      await _dio.post<dynamic>(
        '$baseUrl/api/lorebooks',
        data: lorebook.toJson(),
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      return true;
    } catch (e) {
      debugPrint('pushLorebook error: $e');
      return false;
    }
  }

  Future<bool> deleteLorebook(String baseUrl, String token, String lorebookId) async {
    try {
      await _dio.delete<dynamic>(
        '$baseUrl/api/lorebooks/$lorebookId',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      return true;
    } catch (e) {
      debugPrint('deleteLorebook error: $e');
      return false;
    }
  }
}
