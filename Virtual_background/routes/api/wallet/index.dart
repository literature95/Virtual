import 'package:dart_frog/dart_frog.dart';
import 'package:postgres/postgres.dart';

import 'package:virtual_background/auth_service.dart';
import 'package:virtual_background/database/db.dart';

/// GET  /api/wallet — 当前登录用户的虚拟币钱包（可用 / 托管冻结）
/// POST /api/wallet — 充值（支付通道未接入，固定 501；前端据此提示「接入中」）
///
/// 虚拟币与「虚拟号」同级：注册自动赠送 100（users.coin_balance DEFAULT），
/// 消费（发委托）会把预算从可用划入托管冻结，不够时引导来充值。
Future<Response> onRequest(RequestContext context) async {
  final me = AuthService.userIdFromHeaders(context.request.headers);
  if (me == null) {
    return Response.json(statusCode: 401, body: {'error': '请先登录'});
  }

  final db = AppDatabase.instance;
  if (!db.isAvailable) await db.init();
  if (!db.isAvailable) {
    return Response.json(statusCode: 503, body: {'error': '数据库不可用'});
  }
  final conn = (await db.connection)!;

  if (context.request.method == HttpMethod.get) {
    final rows = await conn.execute(
      Sql.named(
        'SELECT coin_balance, coin_frozen FROM users WHERE id = @i::uuid',
      ),
      parameters: {'i': me},
    );
    if (rows.isEmpty) {
      return Response.json(statusCode: 404, body: {'error': '用户不存在'});
    }
    final u = rows.first.toColumnMap();
    return Response.json(
      body: {
        'coinBalance': u['coin_balance'],
        'coinFrozen': u['coin_frozen'],
      },
    );
  }

  if (context.request.method == HttpMethod.post) {
    // 预留充值入口：真实支付渠道（支付宝 / 微信 / 卡密）接入前不接受充值。
    // 不做「直接加币」的假充值——那会破坏托管账目。
    return Response.json(
      statusCode: 501,
      body: {
        'error': '支付通道接入中，暂时无法充值。新用户注册已自动赠送 100 虚拟币',
        'code': 'RECHARGE_UNAVAILABLE',
      },
    );
  }

  return Response(statusCode: 405, body: 'Method Not Allowed');
}
