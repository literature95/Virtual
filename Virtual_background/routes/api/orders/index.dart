import 'package:dart_frog/dart_frog.dart';

import 'package:virtual_background/auth_service.dart';
import 'package:virtual_background/database/db.dart';
import 'package:virtual_background/order_http.dart';
import 'package:virtual_background/order_rules.dart';
import 'package:virtual_background/order_service.dart';

/// GET  /api/orders — 委托订单列表（按创建时间倒序，分页）
///      ?status=pending|processing|delivered|completed|cancelled   按状态过滤
///      ?mine=buyer|creator                 我发布的 / 我接单的订单（需登录）
///      ?buyerId=<uuid>&creatorId=<uuid>    指定买家 / 创作者
///      ?limit=20&offset=0                  分页；返回 {items, total, limit, offset, hasMore}
/// POST /api/orders — 发布委托（需登录）
///      body: {title, description?, budget, targetModel?}
///      校验买家 coin_balance：足够则扣除并等额转入 coin_frozen（托管冻结），
///      不足返回 402。余额校验、冻结、写订单在同一个事务内完成。
Future<Response> onRequest(RequestContext context) async {
  final method = context.request.method;
  if (method == HttpMethod.get) return _onList(context);
  if (method == HttpMethod.post) return _onCreate(context);
  return Response(statusCode: 405, body: 'Method Not Allowed');
}

Future<Response> _onList(RequestContext context) async {
  final q = context.request.uri.queryParameters;

  final status = (q['status'] ?? '').trim().toLowerCase();
  if (status.isNotEmpty && !OrderStatus.all.contains(status)) {
    return Response.json(
      statusCode: 400,
      body: {
        'error': 'status 取值无效',
        'allowed': OrderStatus.all,
      },
    );
  }
  final mine = (q['mine'] ?? '').trim().toLowerCase();
  if (mine.isNotEmpty && mine != 'buyer' && mine != 'creator') {
    return Response.json(
      statusCode: 400,
      body: {'error': 'mine 只能是 buyer 或 creator'},
    );
  }
  // 内容分级筛选：?r18=1 只看 R18，?r18=0 只看 SFW，缺省全部
  final r18Raw = (q['r18'] ?? '').trim();
  final bool? r18;
  if (r18Raw == '1') {
    r18 = true;
  } else if (r18Raw == '0') {
    r18 = false;
  } else if (r18Raw.isEmpty) {
    r18 = null;
  } else {
    return Response.json(statusCode: 400, body: {'error': 'r18 只能是 1 或 0'});
  }
  final me = AuthService.userIdFromHeaders(context.request.headers);
  if (mine.isNotEmpty && me == null) {
    return Response.json(statusCode: 401, body: {'error': '请先登录'});
  }
  final buyerId = (q['buyerId'] ?? '').trim();
  if (buyerId.isNotEmpty && !isUuid(buyerId)) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'buyerId 不是合法的 UUID'},
    );
  }
  final creatorId = (q['creatorId'] ?? '').trim();
  if (creatorId.isNotEmpty && !isUuid(creatorId)) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'creatorId 不是合法的 UUID'},
    );
  }
  final limit = int.tryParse(q['limit'] ?? '') ?? OrderService.defaultLimit;
  final offset = int.tryParse(q['offset'] ?? '') ?? 0;
  if (limit <= 0 || offset < 0) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'limit 须为正整数，offset 须为非负整数'},
    );
  }

  // 与社区列表一致：无数据库（降级模式）时返回空页而不是 503，页面外壳仍可渲染
  final db = AppDatabase.instance;
  if (!db.isAvailable) await db.init();
  if (!db.isAvailable) {
    return Response.json(
      body: {
        'items': <Map<String, dynamic>>[],
        'total': 0,
        'limit': limit,
        'offset': offset,
        'hasMore': false,
      },
    );
  }

  try {
    return Response.json(
      body: await OrderService.instance.list(
        status: status.isEmpty ? null : status,
        r18: r18,
        mine: mine.isEmpty ? null : mine,
        viewerId: me,
        buyerId: buyerId.isEmpty ? null : buyerId,
        creatorId: creatorId.isEmpty ? null : creatorId,
        limit: limit.clamp(1, OrderService.maxLimit),
        offset: offset,
      ),
    );
  } on OrderError catch (e) {
    return orderErrorResponse(e);
  } catch (e) {
    return Response.json(statusCode: 500, body: {'error': e.toString()});
  }
}

Future<Response> _onCreate(RequestContext context) async {
  final userId = AuthService.userIdFromHeaders(context.request.headers);
  if (userId == null) {
    return Response.json(statusCode: 401, body: {'error': '请先登录后再发布委托'});
  }

  final Object? body;
  try {
    body = await context.request.json();
  } catch (_) {
    return Response(statusCode: 400, body: 'Bad Request: expected JSON');
  }
  if (body is! Map) return Response(statusCode: 400, body: 'Bad Request');

  final title = body['title']?.toString().trim() ?? '';
  if (title.isEmpty) {
    return Response.json(statusCode: 400, body: {'error': '标题不能为空'});
  }
  if (title.length > OrderRules.maxTitleLength) {
    return Response.json(
      statusCode: 400,
      body: {'error': '标题不超过 ${OrderRules.maxTitleLength} 个字'},
    );
  }
  final description = body['description']?.toString().trim() ?? '';
  if (description.length > OrderRules.maxDescriptionLength) {
    return Response.json(
      statusCode: 400,
      body: {'error': '需求描述不超过 ${OrderRules.maxDescriptionLength} 个字'},
    );
  }
  var targetModel = body['targetModel']?.toString().trim();
  if (targetModel != null && targetModel.isEmpty) targetModel = null;
  if (targetModel != null &&
      targetModel.length > OrderRules.maxTargetModelLength) {
    return Response.json(
      statusCode: 400,
      body: {'error': '目标模型名称不超过 ${OrderRules.maxTargetModelLength} 个字符'},
    );
  }
  // 内容分级：SFW / R18，缺省 SFW
  final isR18 = body['isR18'] == true;
  // 预算必须是正整数虚拟币（接受 "300" 这类整数字符串）
  final budget = OrderRules.parseBudget(body['budget']);
  if (budget == null) {
    return Response.json(
      statusCode: 400,
      body: {
        'error': '预算需为 1 ~ ${OrderRules.maxBudget} 的整数虚拟币',
      },
    );
  }

  try {
    return Response.json(
      statusCode: 201,
      body: await OrderService.instance.create(
        buyerId: userId,
        title: title,
        description: description,
        budget: budget,
        targetModel: targetModel,
        isR18: isR18,
      ),
    );
  } on OrderError catch (e) {
    return orderErrorResponse(e);
  } catch (e) {
    return Response.json(statusCode: 500, body: {'error': e.toString()});
  }
}
