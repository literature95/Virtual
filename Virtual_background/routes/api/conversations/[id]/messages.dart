import 'package:dart_frog/dart_frog.dart';
import 'package:virtual_background/auth_service.dart';
import 'package:virtual_background/path_param.dart';
import 'package:virtual_background/sync_service.dart';

/// GET  /api/conversations/[id]/messages — 获取指定会话的消息列表（按时间正序）
///      ?limit=50&before=<iso8601>&since=<iso8601>
/// POST /api/conversations/[id]/messages — 增量写入或批量同步消息
Future<Response> onRequest(RequestContext context, String id) async {
  switch (context.request.method) {
    case HttpMethod.get:
      return _onGet(context, id);
    case HttpMethod.post:
      return _onPost(context, id);
    case HttpMethod.put:
    case HttpMethod.delete:
    case HttpMethod.patch:
    case HttpMethod.head:
    case HttpMethod.options:
      return Response(statusCode: 405, body: 'Method Not Allowed');
  }
}

Future<Response> _onGet(RequestContext context, String id) async {
  final userId = AuthService.userIdFromHeaders(context.request.headers);
  if (userId == null) {
    return Response.json(statusCode: 401, body: {'error': '未登录或登录已过期'});
  }

  final conversationId = decodePathParam(id);
  final q = context.request.uri.queryParameters;
  final limit = int.tryParse(q['limit'] ?? '') ?? 50;

  DateTime? before;
  if (q['before'] != null && q['before']!.isNotEmpty) {
    before = DateTime.tryParse(q['before']!);
  }

  DateTime? since;
  if (q['since'] != null && q['since']!.isNotEmpty) {
    since = DateTime.tryParse(q['since']!);
  }

  try {
    final list = await SyncService.instance.listMessages(
      userId,
      conversationId,
      limit: limit,
      before: before,
      since: since,
    );
    return Response.json(body: {'items': list});
  } catch (e) {
    return Response.json(statusCode: 500, body: {'error': e.toString()});
  }
}

Future<Response> _onPost(RequestContext context, String id) async {
  final userId = AuthService.userIdFromHeaders(context.request.headers);
  if (userId == null) {
    return Response.json(statusCode: 401, body: {'error': '未登录或登录已过期'});
  }

  final conversationId = decodePathParam(id);

  final Object? body;
  try {
    body = await context.request.json();
  } catch (_) {
    return Response(statusCode: 400, body: 'Bad Request: expected JSON');
  }

  final List<Map<String, dynamic>> items = [];
  if (body is Map) {
    if (body['items'] is List) {
      for (final e in body['items'] as List) {
        if (e is Map) items.add(Map<String, dynamic>.from(e));
      }
    } else if (body['messages'] is List) {
      for (final e in body['messages'] as List) {
        if (e is Map) items.add(Map<String, dynamic>.from(e));
      }
    } else {
      items.add(Map<String, dynamic>.from(body));
    }
  } else if (body is List) {
    for (final e in body) {
      if (e is Map) items.add(Map<String, dynamic>.from(e));
    }
  } else {
    return Response(statusCode: 400, body: 'Bad Request: invalid payload');
  }

  try {
    final count = await SyncService.instance.upsertMessages(
      userId,
      conversationId,
      items,
    );
    return Response.json(body: {'ok': true, 'count': count});
  } catch (e) {
    return Response.json(statusCode: 500, body: {'error': e.toString()});
  }
}
