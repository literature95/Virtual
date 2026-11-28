import 'package:dart_frog/dart_frog.dart';

import 'package:virtual_background/auth_service.dart';
import 'package:virtual_background/order_http.dart';
import 'package:virtual_background/order_rules.dart';
import 'package:virtual_background/order_service.dart';
import 'package:virtual_background/path_param.dart';

/// GET    /api/orders/:id — 订单详情
/// PATCH  /api/orders/:id — 需登录，请求体二选一：
///        ① 流转状态 {"status": "processing"|"delivered"|"completed"|"cancelled"}
///           processing = 接单（任意已登录用户，但不能是买家本人）
///           delivered  = 交付（接单的创作者）
///           completed  = 确认完成 / 验收通过（买家；冻结款划给创作者）
///           cancelled  = 取消（买家；仅待接单，冻结款退回）
///        ② 显式动作 {"action": "accept"|"deliver"|"complete"|"cancel"|"revise"}
///           revise = 要求修改（买家；已交付 → 进行中，冻结款不动，同一创作者重做）
///        ③ 修改需求 {"title"?, "description"?, "targetModel"?, "isR18"?, "budget"?}
///           仅买家、仅待接单；预算调高需补冻结（可用余额不足返回 402），调低退回差额。
/// DELETE /api/orders/:id — 需登录，仅买家；待接单的订单删除前退回托管款，
///        已取消的订单款已退回、可直接删，其余状态返回 409。
///
/// 写操作的响应统一为 {order, myCoinBalance, myCoinFrozen}（my = 调用者自己的余额），
/// 删除为 {deleted, id, myCoinBalance, myCoinFrozen}。
Future<Response> onRequest(RequestContext context, String id) async {
  final orderId = decodePathParam(id);
  switch (context.request.method) {
    case HttpMethod.get:
      try {
        return Response.json(
          body: await OrderService.instance.getById(orderId),
        );
      } on OrderError catch (e) {
        return orderErrorResponse(e);
      }
    case HttpMethod.patch || HttpMethod.put:
      return _onUpdate(context, orderId);
    case HttpMethod.delete:
      return _onDelete(context, orderId);
    case HttpMethod.head || HttpMethod.options || HttpMethod.post:
      return Response(statusCode: 405, body: 'Method Not Allowed');
  }
}

const _contentKeys = ['title', 'description', 'targetModel', 'isR18', 'budget'];

Future<Response> _onUpdate(RequestContext context, String orderId) async {
  final userId = AuthService.userIdFromHeaders(context.request.headers);
  if (userId == null) {
    return Response.json(statusCode: 401, body: {'error': '请先登录'});
  }

  final Object? body;
  try {
    body = await context.request.json();
  } catch (_) {
    return Response(statusCode: 400, body: 'Bad Request: expected JSON');
  }
  if (body is! Map) return Response(statusCode: 400, body: 'Bad Request');

  final present = _contentKeys.where(body.containsKey).toList();
  final wantsTransition = body.containsKey('status');
  final wantsAction = body.containsKey('action');
  if ((wantsTransition || wantsAction) && present.isNotEmpty) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'status / action 不能与需求字段同时修改，请分两次请求'},
    );
  }
  if (wantsTransition && wantsAction) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'status 与 action 只能二选一'},
    );
  }

  try {
    if (wantsAction) {
      return await _transitionByAction(body, orderId, userId);
    }
    if (wantsTransition) {
      return await _transition(body, orderId, userId);
    }
    if (present.isEmpty) {
      return Response.json(statusCode: 400, body: {'error': '没有可更新的字段'});
    }
    final patch = <String, Object?>{};
    for (final key in present) {
      final value = body[key];
      switch (key) {
        case 'title':
          final title = value?.toString().trim() ?? '';
          if (title.isEmpty) {
            return Response.json(statusCode: 400, body: {'error': '标题不能为空'});
          }
          if (title.length > OrderRules.maxTitleLength) {
            return Response.json(
              statusCode: 400,
              body: {'error': '标题不超过 ${OrderRules.maxTitleLength} 个字'},
            );
          }
          patch['title'] = title;
        case 'description':
          final description = value?.toString().trim() ?? '';
          if (description.length > OrderRules.maxDescriptionLength) {
            return Response.json(
              statusCode: 400,
              body: {
                'error': '需求描述不超过 ${OrderRules.maxDescriptionLength} 个字',
              },
            );
          }
          patch['description'] = description;
        case 'targetModel':
          // 显式传 null / 空串 = 清空目标模型
          var targetModel = value?.toString().trim();
          if (targetModel != null && targetModel.isEmpty) targetModel = null;
          if (targetModel != null &&
              targetModel.length > OrderRules.maxTargetModelLength) {
            return Response.json(
              statusCode: 400,
              body: {
                'error': '目标模型名称不超过 ${OrderRules.maxTargetModelLength} 个字符',
              },
            );
          }
          patch['targetModel'] = targetModel;
        case 'isR18':
          if (value is! bool) {
            return Response.json(
              statusCode: 400,
              body: {'error': 'isR18 只能是 true / false'},
            );
          }
          patch['isR18'] = value;
        case 'budget':
          final budget = OrderRules.parseBudget(value);
          if (budget == null) {
            return Response.json(
              statusCode: 400,
              body: {
                'error': '预算需为 1 ~ ${OrderRules.maxBudget} 的整数虚拟币',
              },
            );
          }
          patch['budget'] = budget;
      }
    }
    return Response.json(
      body: await OrderService.instance.update(
        orderId: orderId,
        userId: userId,
        patch: patch,
      ),
    );
  } on OrderError catch (e) {
    return orderErrorResponse(e);
  } catch (e) {
    return Response.json(statusCode: 500, body: {'error': e.toString()});
  }
}

Future<Response> _transitionByAction(
  Map<dynamic, dynamic> body,
  String orderId,
  String userId,
) async {
  final name = body['action']?.toString().trim().toLowerCase();
  final action = switch (name) {
    'accept' => OrderAction.accept,
    'deliver' => OrderAction.deliver,
    'complete' => OrderAction.complete,
    'cancel' => OrderAction.cancel,
    'revise' => OrderAction.revise,
    _ => null,
  };
  if (action == null) {
    return Response.json(
      statusCode: 400,
      body: {
        'error': 'action 取值无效',
        'allowed': ['accept', 'deliver', 'complete', 'cancel', 'revise'],
      },
    );
  }
  try {
    return Response.json(
      body: await OrderService.instance.transition(
        orderId: orderId,
        action: action,
        userId: userId,
      ),
    );
  } on OrderError catch (e) {
    return orderErrorResponse(e);
  } catch (e) {
    return Response.json(statusCode: 500, body: {'error': e.toString()});
  }
}

Future<Response> _transition(
  Map<dynamic, dynamic> body,
  String orderId,
  String userId,
) async {
  final target = body['status']?.toString().trim().toLowerCase();
  final action = OrderRules.actionForTargetStatus(target);
  if (action == null) {
    return Response.json(
      statusCode: 400,
      body: {
        'error': target == OrderStatus.pending
            ? '订单发布后即为待接单，无需再设置'
            : 'status 取值无效',
        'allowed': [
          OrderStatus.processing,
          OrderStatus.delivered,
          OrderStatus.completed,
          OrderStatus.cancelled,
        ],
      },
    );
  }
  try {
    return Response.json(
      body: await OrderService.instance.transition(
        orderId: orderId,
        action: action,
        userId: userId,
      ),
    );
  } on OrderError catch (e) {
    return orderErrorResponse(e);
  } catch (e) {
    return Response.json(statusCode: 500, body: {'error': e.toString()});
  }
}

Future<Response> _onDelete(RequestContext context, String orderId) async {
  final userId = AuthService.userIdFromHeaders(context.request.headers);
  if (userId == null) {
    return Response.json(statusCode: 401, body: {'error': '请先登录'});
  }
  try {
    return Response.json(
      body: await OrderService.instance.delete(
        orderId: orderId,
        userId: userId,
      ),
    );
  } on OrderError catch (e) {
    return orderErrorResponse(e);
  } catch (e) {
    return Response.json(statusCode: 500, body: {'error': e.toString()});
  }
}
