import 'package:dio/dio.dart';

import '../models/order_item.dart';

class OrderException implements Exception {
  final String message;
  final int? statusCode;
  final String? code;
  final Map<String, dynamic>? extra;

  OrderException(
    this.message, {
    this.statusCode,
    this.code,
    this.extra,
  });

  @override
  String toString() => message;
}

/// 委托订单 API 客户端：封装 Virtual_background /api/orders/* 与 /api/wallet
class OrderApiService {
  OrderApiService([Dio? dio])
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 15),
            ));

  final Dio _dio;

  Options? _auth(String? token) =>
      token != null ? Options(headers: {'Authorization': 'Bearer $token'}) : null;

  OrderException _wrap(DioException e) {
    final status = e.response?.statusCode;
    final data = e.response?.data;
    if (data is Map) {
      final msg = data['error']?.toString();
      final code = data['code']?.toString();
      return OrderException(
        msg ?? '请求失败',
        statusCode: status,
        code: code,
        extra: data.cast<String, dynamic>(),
      );
    }
    if (status == 401) {
      return OrderException('请先登录', statusCode: 401);
    }
    return OrderException('无法连接后端服务，请检查网络与后端地址', statusCode: status);
  }

  /// 获取委托订单列表
  /// [status]: 状态过滤（pending / processing / delivered / completed / cancelled）
  /// [mine]: 'buyer'（我发起的）或 'creator'（我接单的）
  Future<({List<OrderItem> items, int total, bool hasMore})> getOrders(
    String backend, {
    String? token,
    String? status,
    String mine = 'buyer',
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final q = <String, dynamic>{
        'limit': limit,
        'offset': offset,
        if (mine.isNotEmpty) 'mine': mine,
        if (status != null && status.isNotEmpty) 'status': status,
      };
      final r = await _dio.get(
        '$backend/api/orders',
        queryParameters: q,
        options: _auth(token),
      );
      final data = (r.data as Map).cast<String, dynamic>();
      final rawList = data['items'] as List? ?? [];
      final items = rawList
          .map((e) => OrderItem.fromJson((e as Map).cast<String, dynamic>()))
          .toList();
      final total = (data['total'] is num) ? (data['total'] as num).toInt() : items.length;
      final hasMore = data['hasMore'] == true;
      return (items: items, total: total, hasMore: hasMore);
    } on DioException catch (e) {
      throw _wrap(e);
    }
  }

  /// 获取单个委托详情
  Future<OrderItem> getOrder(
    String backend,
    String orderId, {
    String? token,
  }) async {
    try {
      final r = await _dio.get(
        '$backend/api/orders/$orderId',
        options: _auth(token),
      );
      final data = (r.data as Map).cast<String, dynamic>();
      return OrderItem.fromJson(data);
    } on DioException catch (e) {
      throw _wrap(e);
    }
  }

  /// 买家发布委托
  /// 成功时后端返回最新订单及买家扣减/冻结后的余额：{order, myCoinBalance, myCoinFrozen}
  Future<({OrderItem order, int myCoinBalance, int myCoinFrozen})> createOrder(
    String backend, {
    required String token,
    required String title,
    required String description,
    required int budget,
    String? targetModel,
    bool isR18 = false,
  }) async {
    try {
      final body = <String, dynamic>{
        'title': title,
        'description': description,
        'budget': budget,
        if (targetModel != null && targetModel.trim().isNotEmpty)
          'targetModel': targetModel.trim(),
        'isR18': isR18,
      };
      final r = await _dio.post(
        '$backend/api/orders',
        data: body,
        options: _auth(token),
      );
      final data = (r.data as Map).cast<String, dynamic>();
      final orderMap = (data['order'] as Map).cast<String, dynamic>();
      return (
        order: OrderItem.fromJson(orderMap),
        myCoinBalance: (data['myCoinBalance'] is num)
            ? (data['myCoinBalance'] as num).toInt()
            : 0,
        myCoinFrozen: (data['myCoinFrozen'] is num)
            ? (data['myCoinFrozen'] as num).toInt()
            : 0,
      );
    } on DioException catch (e) {
      throw _wrap(e);
    }
  }

  /// 买家操作：取消待接单委托（资金退回可用余额）
  Future<({OrderItem order, int myCoinBalance, int myCoinFrozen})> cancelOrder(
    String backend,
    String orderId, {
    required String token,
  }) =>
      _performAction(backend, orderId, token: token, action: 'cancel');

  /// 创作者操作：接取委托（状态变为 processing，当前登录用户成为承接创作者）
  Future<({OrderItem order, int myCoinBalance, int myCoinFrozen})> acceptOrder(
    String backend,
    String orderId, {
    required String token,
  }) =>
      _performAction(backend, orderId, token: token, action: 'accept');

  /// 创作者操作：交付成果（状态变为 delivered，等待买家验收）
  Future<({OrderItem order, int myCoinBalance, int myCoinFrozen})> deliverOrder(
    String backend,
    String orderId, {
    required String token,
  }) =>
      _performAction(backend, orderId, token: token, action: 'deliver');

  /// 买家操作：确认验收通过（托管资金划转给创作者，状态变为 completed）
  Future<({OrderItem order, int myCoinBalance, int myCoinFrozen})> completeOrder(
    String backend,
    String orderId, {
    required String token,
  }) =>
      _performAction(backend, orderId, token: token, action: 'complete');

  /// 买家操作：要求修改（状态由 delivered 回退为 processing，冻结款不动）
  Future<({OrderItem order, int myCoinBalance, int myCoinFrozen})> reviseOrder(
    String backend,
    String orderId, {
    required String token,
  }) =>
      _performAction(backend, orderId, token: token, action: 'revise');

  Future<({OrderItem order, int myCoinBalance, int myCoinFrozen})> _performAction(
    String backend,
    String orderId, {
    required String token,
    required String action,
  }) async {
    try {
      final r = await _dio.patch(
        '$backend/api/orders/$orderId',
        data: {'action': action},
        options: _auth(token),
      );
      final data = (r.data as Map).cast<String, dynamic>();
      final orderMap = (data['order'] as Map).cast<String, dynamic>();
      return (
        order: OrderItem.fromJson(orderMap),
        myCoinBalance: (data['myCoinBalance'] is num)
            ? (data['myCoinBalance'] as num).toInt()
            : 0,
        myCoinFrozen: (data['myCoinFrozen'] is num)
            ? (data['myCoinFrozen'] as num).toInt()
            : 0,
      );
    } on DioException catch (e) {
      throw _wrap(e);
    }
  }

  /// 查询钱包余额（可用与冻结）
  Future<({int coinBalance, int coinFrozen})> getWallet(
    String backend, {
    required String token,
  }) async {
    try {
      final r = await _dio.get(
        '$backend/api/wallet',
        options: _auth(token),
      );
      final data = (r.data as Map).cast<String, dynamic>();
      return (
        coinBalance: (data['coinBalance'] is num)
            ? (data['coinBalance'] as num).toInt()
            : 0,
        coinFrozen: (data['coinFrozen'] is num)
            ? (data['coinFrozen'] as num).toInt()
            : 0,
      );
    } on DioException catch (e) {
      throw _wrap(e);
    }
  }
}
