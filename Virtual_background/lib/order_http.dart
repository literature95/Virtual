import 'package:dart_frog/dart_frog.dart';

import 'order_service.dart';

final RegExp _uuidPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// 是否为合法 UUID（查询参数里的 buyerId / creatorId 先在路由层校验，
/// 避免把畸形字符串带进 `::uuid` 转换打成 500）
bool isUuid(String value) => _uuidPattern.hasMatch(value);

/// 业务错误 → HTTP 响应：{error, code?, ...extra}
Response orderErrorResponse(OrderError e) => Response.json(
  statusCode: e.statusCode,
  body: {
    'error': e.message,
    if (e.code != null) 'code': e.code,
    ...?e.extra,
  },
);
