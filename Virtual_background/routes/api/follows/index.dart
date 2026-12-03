import 'package:dart_frog/dart_frog.dart';
import 'package:postgres/postgres.dart';

import 'package:virtual_background/auth_service.dart';
import 'package:virtual_background/database/db.dart';

/// GET /api/follows —— 我的关注列表（见 `[userId].dart` 同文件的 GET 实现）
Future<Response> onRequest(RequestContext context) async {
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: 405, body: 'Method Not Allowed');
  }
  final uri = context.request.uri;
  final limitParam = uri.queryParameters['limit'];
  final offsetParam = uri.queryParameters['offset'];
  final hasPagination = limitParam != null || offsetParam != null;
  final limit = int.tryParse(limitParam ?? '') ?? 20;
  final offset = int.tryParse(offsetParam ?? '') ?? 0;

  if (hasPagination && (limit <= 0 || offset < 0)) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'limit 须为正整数，offset 须为非负整数'},
    );
  }

  final me = AuthService.userIdFromHeaders(context.request.headers);
  if (me == null) {
    if (hasPagination) {
      return Response.json(body: {
        'items': <Map<String, dynamic>>[],
        'total': 0,
        'limit': limit,
        'offset': offset,
        'hasMore': false,
      });
    }
    return Response.json(body: <Map<String, dynamic>>[]);
  }

  final db = AppDatabase.instance;
  if (!db.isAvailable) await db.init();
  if (!db.isAvailable) {
    if (hasPagination) {
      return Response.json(body: {
        'items': <Map<String, dynamic>>[],
        'total': 0,
        'limit': limit,
        'offset': offset,
        'hasMore': false,
      });
    }
    return Response.json(body: <Map<String, dynamic>>[]);
  }
  final conn = (await db.connection)!;

  var total = 0;
  if (hasPagination) {
    final countRes = await conn.execute(
      Sql.named('SELECT COUNT(*)::int FROM follows WHERE follower_id = @me::uuid'),
      parameters: {'me': me},
    );
    total = (countRes.first[0] as num?)?.toInt() ?? 0;
  }

  final rows = await conn.execute(
    Sql.named('''
SELECT u.id, u.nickname, u.avatar_url
FROM follows f JOIN users u ON u.id = f.followee_id
WHERE f.follower_id = @me::uuid
ORDER BY f.created_at DESC
${hasPagination ? 'LIMIT @limit OFFSET @offset' : ''}
'''),
    parameters: {
      'me': me,
      if (hasPagination) 'limit': limit,
      if (hasPagination) 'offset': offset,
    },
  );

  final items = rows.map((r) {
    final m = r.toColumnMap();
    return {
      'id': m['id'].toString(),
      'name': m['nickname'],
      'avatarUrl': m['avatar_url'],
    };
  }).toList();

  if (hasPagination) {
    return Response.json(body: {
      'items': items,
      'total': total,
      'limit': limit,
      'offset': offset,
      'hasMore': offset + items.length < total,
    });
  }

  return Response.json(body: items);
}
