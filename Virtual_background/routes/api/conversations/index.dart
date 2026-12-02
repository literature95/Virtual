import 'package:dart_frog/dart_frog.dart';
import 'package:virtual_background/auth_service.dart';
import 'package:virtual_background/sync_service.dart';

/// GET  /api/conversations — 获取当前用户的会话列表
/// POST /api/conversations — 创建或批量同步会话
Future<Response> onRequest(RequestContext context) async {
  switch (context.request.method) {
    case HttpMethod.get:
      return _onGet(context);
    case HttpMethod.post:
      return _onPost(context);
    case HttpMethod.put:
    case HttpMethod.delete:
    case HttpMethod.patch:
    case HttpMethod.head:
    case HttpMethod.options:
      return Response(statusCode: 405, body: 'Method Not Allowed');
  }
}

Future<Response> _onGet(RequestContext context) async {
  final userId = AuthService.userIdFromHeaders(context.request.headers);
  if (userId == null) {
    return Response.json(statusCode: 401, body: {'error': '未登录或登录已过期'});
  }

  try {
    final list = await SyncService.instance.listConversations(userId);
    return Response.json(body: {'items': list});
  } catch (e) {
    return Response.json(statusCode: 500, body: {'error': e.toString()});
  }
}

Future<Response> _onPost(RequestContext context) async {
  final userId = AuthService.userIdFromHeaders(context.request.headers);
  if (userId == null) {
    return Response.json(statusCode: 401, body: {'error': '未登录或登录已过期'});
  }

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
    } else if (body['conversations'] is List) {
      for (final e in body['conversations'] as List) {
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
    final count = await SyncService.instance.upsertConversations(userId, items);
    return Response.json(body: {'ok': true, 'count': count});
  } catch (e) {
    return Response.json(statusCode: 500, body: {'error': e.toString()});
  }
}
