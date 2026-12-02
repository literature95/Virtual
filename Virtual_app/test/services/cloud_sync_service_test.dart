import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:virtual/data/app_database.dart';
import 'package:virtual/models/chat_message.dart';
import 'package:virtual/models/conversation.dart';
import 'package:virtual/models/lorebook.dart';
import 'package:virtual/services/cloud_sync_service.dart';

class _MockHttpClientAdapter implements HttpClientAdapter {
  final Map<String, dynamic> Function(RequestOptions options) handler;

  _MockHttpClientAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final result = handler(options);
    final status = result['status'] as int? ?? 200;
    final data = result['data'];
    final bodyStr = data is String ? data : jsonEncode(data);
    return ResponseBody.fromString(
      bodyStr,
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late Dio dio;
  late CloudSyncService syncService;
  final recordedRequests = <RequestOptions>[];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = await AppDatabase.init();
    recordedRequests.clear();

    dio = Dio();
    dio.httpClientAdapter = _MockHttpClientAdapter((options) {
      recordedRequests.add(options);
      final path = options.path;

      if (options.method == 'GET' && path.endsWith('/api/conversations')) {
        return {
          'status': 200,
          'data': {
            'code': 0,
            'data': [
              {
                'id': 'cloud-conv-1',
                'characterId': 'char-1',
                'title': 'Cloud Conversation',
                'isPinned': true,
                'createdAt': '2026-12-02T10:00:00.000Z',
                'updatedAt': '2026-12-02T12:00:00.000Z',
                'settings': <String, dynamic>{},
              }
            ],
          },
        };
      }

      if (options.method == 'GET' && path.contains('/messages')) {
        return {
          'status': 200,
          'data': {
            'code': 0,
            'data': [
              {
                'id': 'cloud-msg-1',
                'conversationId': 'cloud-conv-1',
                'role': 'assistant',
                'content': 'Hello from Cloud',
                'createdAt': '2026-12-02T10:05:00.000Z',
              }
            ],
          },
        };
      }

      if (options.method == 'GET' && path.endsWith('/api/lorebooks')) {
        return {
          'status': 200,
          'data': {
            'code': 0,
            'data': [
              {
                'id': 'cloud-lore-1',
                'name': 'Cloud Lorebook',
                'description': 'Lorebook from cloud',
                'entries': <dynamic>[],
                'createdAt': '2026-12-02T10:00:00.000Z',
                'updatedAt': '2026-12-02T12:00:00.000Z',
              }
            ],
          },
        };
      }

      return {'status': 200, 'data': {'code': 0, 'message': 'ok'}};
    });

    syncService = CloudSyncService.forTest(dio: dio);
  });

  test('syncConversations: pulls cloud conv into db and pushes local conv to cloud', () async {
    // 本地已有会话
    final localConv = Conversation(
      id: 'local-conv-1',
      title: 'Local Conversation',
      characterId: 'char-2',
      settings: ChatSettings(),
      createdAt: DateTime.parse('2026-12-02T08:00:00.000Z'),
      updatedAt: DateTime.parse('2026-12-02T08:00:00.000Z'),
    );
    await db.saveConversation(localConv);

    await syncService.syncConversations('https://test.com', 'test-token', db);

    // 检查云端会话是否写入本地
    final allConvs = db.getConversations();
    expect(allConvs.any((c) => c.id == 'cloud-conv-1'), isTrue);

    // 检查本地会话是否推送到了云端
    final postConvs = recordedRequests.where(
      (r) => r.method == 'POST' && r.path.endsWith('/api/conversations'),
    );
    expect(postConvs.isNotEmpty, isTrue);
  });

  test('syncConversationMessages: pulls cloud messages and pushes local messages', () async {
    // 本地已有该会话及一条本地消息
    await db.saveMessage(
      'cloud-conv-1',
      ChatMessage(
        id: 'local-msg-1',
        conversationId: 'cloud-conv-1',
        role: MessageRole.user,
        content: 'Local message',
        isGenerating: false,
        createdAt: DateTime.parse('2026-12-02T10:02:00.000Z'),
      ),
    );

    await syncService.syncConversationMessages('https://test.com', 'test-token', 'cloud-conv-1', db);

    final msgs = db.getMessages('cloud-conv-1');
    expect(msgs.any((m) => m.id == 'cloud-msg-1'), isTrue);
    expect(msgs.any((m) => m.id == 'local-msg-1'), isTrue);

    // 检查 local-msg-1 是否推送到云端
    final postMsgs = recordedRequests.where(
      (r) => r.method == 'POST' && r.path.contains('/api/conversations/cloud-conv-1/messages'),
    );
    expect(postMsgs.isNotEmpty, isTrue);
  });

  test('syncLorebooks: pulls cloud lorebook and pushes local lorebook', () async {
    final localBook = Lorebook(
      id: 'local-lore-1',
      name: 'Local Lorebook',
      description: 'Local desc',
      entries: const [],
      enabled: true,
      order: 0,
      createdAt: DateTime.parse('2026-12-02T08:00:00.000Z'),
      updatedAt: DateTime.parse('2026-12-02T08:00:00.000Z'),
    );
    await db.saveLorebook(localBook);

    await syncService.syncLorebooks('https://test.com', 'test-token', db);

    final allBooks = db.getLorebooks();
    expect(allBooks.any((b) => b.id == 'cloud-lore-1'), isTrue);

    final postLore = recordedRequests.where(
      (r) => r.method == 'POST' && r.path.endsWith('/api/lorebooks'),
    );
    expect(postLore.isNotEmpty, isTrue);
  });

  test('syncAll: runs complete sync and records lastSyncTime', () async {
    final success = await syncService.syncAll(
      backendUrl: 'https://test.com',
      token: 'jwt-token',
      db: db,
    );

    expect(success, isTrue);
    expect(syncService.lastSyncTime, isNotNull);
    expect(syncService.isSyncing, isFalse);
    expect(syncService.lastError, isNull);
  });

  test('granular push & delete methods execute without throwing', () async {
    final conv = Conversation(
      id: 'test-c',
      title: 'T',
      characterId: 'char-1',
      settings: ChatSettings(),
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    expect(await syncService.pushConversation('https://test.com', 'tk', conv), isTrue);
    expect(await syncService.deleteConversation('https://test.com', 'tk', 'test-c'), isTrue);

    final msg = ChatMessage(
      id: 'm1',
      conversationId: 'test-c',
      role: MessageRole.user,
      content: 'hi',
      isGenerating: false,
      createdAt: DateTime.now(),
    );
    expect(await syncService.pushMessage('https://test.com', 'tk', 'test-c', msg), isTrue);

    final book = Lorebook(
      id: 'b1',
      name: 'B',
      description: 'D',
      entries: const [],
      enabled: true,
      order: 0,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    expect(await syncService.pushLorebook('https://test.com', 'tk', book), isTrue);
    expect(await syncService.deleteLorebook('https://test.com', 'tk', 'b1'), isTrue);
  });
}
