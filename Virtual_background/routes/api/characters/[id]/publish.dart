import 'package:dart_frog/dart_frog.dart';
import 'package:postgres/postgres.dart';

import 'package:virtual_background/auth_service.dart';
import 'package:virtual_background/database/db.dart';
import 'package:virtual_background/path_param.dart';

/// POST /api/characters/{id}/publish — 切换角色卡发布状态（仅发布者本人）
///
/// body: {"published": true|false}
/// 用于「我的角色卡」里把草稿发布到社区（或把已发布卡撤回为草稿）。
/// 不重传卡片内容，避免无谓的 multipart 与 avatar 丢失风险。
Future<Response> onRequest(RequestContext context, String id) async {
  if (context.request.method != HttpMethod.post) {
    return Response(statusCode: 405, body: 'Method Not Allowed');
  }

  final characterId = decodePathParam(id);

  final userId = AuthService.userIdFromHeaders(context.request.headers);
  if (userId == null) {
    return Response.json(statusCode: 401, body: {'error': '请先登录后再管理角色卡'});
  }

  final Object? body;
  try {
    body = await context.request.json();
  } catch (_) {
    return Response(statusCode: 400, body: 'Bad Request: expected JSON');
  }
  final published = body is Map ? body['published'] == true : false;

  final db = AppDatabase.instance;
  if (!db.isAvailable) await db.init();
  if (!db.isAvailable) {
    return Response.json(statusCode: 503, body: {'error': '数据库不可用'});
  }

  final conn = (await db.connection)!;
  final rows = await conn.execute(
    Sql.named(
      'SELECT author_user_id FROM characters WHERE id = @id LIMIT 1',
    ),
    parameters: {'id': characterId},
  );
  if (rows.isEmpty) {
    return Response.json(statusCode: 404, body: {'error': '角色卡不存在'});
  }
  final owner = rows.first.toColumnMap()['author_user_id']?.toString();
  if (owner == null || owner.isEmpty) {
    return Response.json(
      statusCode: 403,
      body: {'error': '该卡未关联发布者，暂不支持在网页端管理'},
    );
  }
  if (owner != userId) {
    return Response.json(statusCode: 403, body: {'error': '只能管理自己发布的角色卡'});
  }

  // 同一 id 的全部版本一起切换（前端展示按 id 去重）
  await conn.execute(
    Sql.named('UPDATE characters SET published = @p WHERE id = @id'),
    parameters: {'p': published, 'id': characterId},
  );
  return Response.json(body: {'id': characterId, 'published': published});
}
