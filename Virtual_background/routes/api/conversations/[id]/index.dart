import 'package:dart_frog/dart_frog.dart';
import 'package:virtual_background/auth_service.dart';
import 'package:virtual_background/path_param.dart';
import 'package:virtual_background/sync_service.dart';

/// DELETE /api/conversations/[id] — 删除指定会话及其消息
Future<Response> onRequest(RequestContext context, String id) async {
  if (context.request.method != HttpMethod.delete) {
    return Response(statusCode: 405, body: 'Method Not Allowed');
  }

  final userId = AuthService.userIdFromHeaders(context.request.headers);
  if (userId == null) {
    return Response.json(statusCode: 401, body: {'error': '未登录或登录已过期'});
  }

  final conversationId = decodePathParam(id);
  try {
    final deleted = await SyncService.instance.deleteConversation(userId, conversationId);
    return Response.json(body: {'ok': true, 'deleted': deleted});
  } catch (e) {
    return Response.json(statusCode: 500, body: {'error': e.toString()});
  }
}
