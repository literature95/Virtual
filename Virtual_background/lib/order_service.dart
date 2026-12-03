import 'package:postgres/postgres.dart';

import 'database/db.dart';
import 'order_mapper.dart';
import 'order_rules.dart';

/// 订单业务错误：携带 HTTP 状态码与对外文案，路由层原样转成响应。
///
/// 之所以用异常而不是返回 null：写操作在事务回调里中途失败时需要直接跳出并
/// 触发回滚（`runTx` 在回调抛错时回滚），返回值做不到这一点。
class OrderError implements Exception {
  OrderError(this.statusCode, this.message, {this.code, this.extra});

  final int statusCode;
  final String message;

  /// 机器可读的错误码，便于客户端分支处理（如 INSUFFICIENT_BALANCE）
  final String? code;

  /// 附带数据（如当前余额），随响应一并下发
  final Map<String, dynamic>? extra;

  @override
  String toString() => 'OrderError($statusCode, $message)';
}

/// 订单存取：每个写操作都是一个事务，资金与订单状态要么同时生效、要么同时回滚。
///
/// 并发安全不靠「先查后改」：所有关键写入都是带条件的 UPDATE（`WHERE 状态 = 期望值`
/// / `WHERE 余额 >= 金额`），以受影响行数为准；事务开头的读取只为生成友好错误。
class OrderService {
  OrderService._();
  static final OrderService instance = OrderService._();

  static const defaultLimit = 20;
  static const maxLimit = 100;

  /// 列表 / 详情 / 写操作回读共用的查询：联买家与创作者的展示信息
  static const _select = '''
SELECT o.id, o.buyer_id, o.creator_id, o.title, o.description, o.budget,
       o.target_model, o.is_r18, o.status, o.created_at, o.updated_at,
       b.nickname AS buyer_name, b.avatar_url AS buyer_avatar,
       c.nickname AS creator_name, c.avatar_url AS creator_avatar
  FROM orders o
  JOIN users b ON b.id = o.buyer_id
  LEFT JOIN users c ON c.id = o.creator_id
''';

  Future<Pool<void>> _open() async {
    final db = AppDatabase.instance;
    if (!db.isAvailable) await db.init();
    final conn = await db.connection;
    if (!db.isAvailable || conn == null) {
      throw OrderError(503, '数据库不可用');
    }
    return conn;
  }

  /// 按订单号读一行（带联表列）；不存在抛 404
  Future<Map<String, dynamic>> _row(Session session, String orderId) async {
    final rows = await session.execute(
      Sql.named('$_select WHERE o.id = @id'),
      parameters: {'id': orderId},
    );
    if (rows.isEmpty) throw OrderError(404, '订单不存在');
    return rows.first.toColumnMap();
  }

  /// 读某个用户的金币余额行
  Future<Map<String, dynamic>> _walletRow(
    Session session,
    String userId,
  ) async {
    final rows = await session.execute(
      Sql.named(
        'SELECT coin_balance, coin_frozen FROM users WHERE id = @u::uuid',
      ),
      parameters: {'u': userId},
    );
    if (rows.isEmpty) throw OrderError(404, '用户不存在');
    return rows.first.toColumnMap();
  }

  /// 写操作的统一返回：订单 + **调用者**的最新余额，客户端不必再请求一次
  Map<String, dynamic> _result(
    Map<String, dynamic> order,
    Map<String, dynamic> wallet,
  ) => {
    'order': orderJsonFromRow(order),
    'myCoinBalance': wallet['coin_balance'],
    'myCoinFrozen': wallet['coin_frozen'],
  };

  // ── 发委托（增）──────────────────────────────────────────

  /// 发委托：校验买家余额并把预算划入托管冻结，与写订单在同一事务内。
  Future<Map<String, dynamic>> create({
    required String buyerId,
    required String title,
    required String description,
    required int budget,
    String? targetModel,
    bool isR18 = false,
  }) async {
    final conn = await _open();
    return conn.runTx((tx) async {
      // 条件更新即校验：余额不足时 0 行受影响；并发发单也不会把同一笔钱冻结两次
      final frozen = await tx.execute(
        Sql.named('''
UPDATE users
   SET coin_balance = coin_balance - @b,
       coin_frozen  = coin_frozen  + @b,
       updated_at   = NOW()
 WHERE id = @u::uuid AND coin_balance >= @b
RETURNING coin_balance, coin_frozen
'''),
        parameters: {'u': buyerId, 'b': budget},
      );
      if (frozen.isEmpty) {
        final current = await _walletRow(tx, buyerId);
        throw OrderError(
          402,
          '虚拟币余额不足，无法发布委托',
          code: 'INSUFFICIENT_BALANCE',
          extra: {'coinBalance': current['coin_balance'], 'required': budget},
        );
      }
      final inserted = await tx.execute(
        Sql.named('''
INSERT INTO orders (buyer_id, title, description, budget, target_model, is_r18)
VALUES (@u::uuid, @t, @d, @b, @m, @r)
RETURNING id
'''),
        parameters: {
          'u': buyerId,
          't': title,
          'd': description,
          'b': budget,
          'm': targetModel,
          'r': isR18,
        },
      );
      final orderId = inserted.first.toColumnMap()['id'].toString();
      return _result(await _row(tx, orderId), frozen.first.toColumnMap());
    });
  }

  // ── 列表 / 详情（查）────────────────────────────────────

  /// 订单列表（按创建时间倒序，分页）。
  ///
  /// - [status]：按状态过滤；
  /// - [mine]：`buyer` / `creator`，配合 [viewerId] 只看当前用户买入或接单的订单；
  /// - [r18]：按内容分级过滤（true=R18，false=SFW，null=全部）；
  /// - [buyerId] / [creatorId]：指定买家 / 创作者。
  Future<Map<String, dynamic>> list({
    String? status,
    bool? r18,
    String? mine,
    String? viewerId,
    String? buyerId,
    String? creatorId,
    int limit = defaultLimit,
    int offset = 0,
  }) async {
    final conn = await _open();
    final where = <String>[];
    final filters = <String, dynamic>{};
    if (status != null) {
      where.add('o.status = @status');
      filters['status'] = status;
    }
    if (r18 != null) {
      where.add('o.is_r18 = @r18');
      filters['r18'] = r18;
    }
    if (mine == 'buyer') {
      where.add('o.buyer_id = @me::uuid');
      filters['me'] = viewerId;
    } else if (mine == 'creator') {
      where.add('o.creator_id = @me::uuid');
      filters['me'] = viewerId;
    }
    if (buyerId != null) {
      where.add('o.buyer_id = @buyer::uuid');
      filters['buyer'] = buyerId;
    }
    if (creatorId != null) {
      where.add('o.creator_id = @creator::uuid');
      filters['creator'] = creatorId;
    }
    final clause = where.isEmpty ? '' : ' WHERE ${where.join(' AND ')}';

    final totalRows = await conn.execute(
      Sql.named('SELECT COUNT(*)::int AS c FROM orders o$clause'),
      parameters: filters,
    );
    final total = totalRows.first.toColumnMap()['c'] as int;

    final items = await conn.execute(
      Sql.named(
        '$_select$clause ORDER BY o.created_at DESC '
        'LIMIT @limit OFFSET @offset',
      ),
      parameters: {...filters, 'limit': limit, 'offset': offset},
    );
    return {
      'items': items.map((r) => orderJsonFromRow(r.toColumnMap())).toList(),
      'total': total,
      'limit': limit,
      'offset': offset,
      'hasMore': offset + items.length < total,
    };
  }

  /// 订单详情；不存在抛 404
  Future<Map<String, dynamic>> getById(String orderId) async =>
      orderJsonFromRow(await _row(await _open(), orderId));

  // ── 状态流转（改：接单 / 交付 / 确认完成 / 取消）───────────

  /// 按 [OrderRules] 流转订单状态，并在同一事务内完成伴随的资金变动。
  Future<Map<String, dynamic>> transition({
    required String orderId,
    required OrderAction action,
    required String userId,
  }) async {
    final conn = await _open();
    return conn.runTx((tx) async {
      final current = await _row(tx, orderId);
      final buyerId = current['buyer_id'].toString();
      final creatorId = current['creator_id']?.toString();
      final from = current['status'].toString();
      final budget = current['budget'] as int;

      if (!OrderRules.canActor(
        action,
        userId: userId,
        buyerId: buyerId,
        creatorId: creatorId,
      )) {
        throw OrderError(403, _forbiddenMessage(action, userId == buyerId));
      }
      final to = OrderRules.transition(from, action);
      if (to == null) {
        throw OrderError(
          409,
          '订单当前为「${OrderStatus.labels[from] ?? from}」，不能执行该操作',
          code: 'INVALID_TRANSITION',
          extra: {'status': from},
        );
      }

      // 条件更新是并发下的唯一裁判：状态被别人抢先改变时 0 行受影响。
      final setClause = action == OrderAction.accept
          ? 'status = @to, creator_id = @actor::uuid'
          : 'status = @to';
      final actorClause = switch (action) {
        OrderAction.accept => 'buyer_id <> @actor::uuid',
        OrderAction.deliver => 'creator_id = @actor::uuid',
        OrderAction.complete ||
        OrderAction.cancel ||
        OrderAction.revise => 'buyer_id = @actor::uuid',
      };
      final changed = await tx.execute(
        Sql.named('''
UPDATE orders SET $setClause, updated_at = NOW()
 WHERE id = @id AND status = @from AND $actorClause
'''),
        parameters: {
          'to': to,
          'from': from,
          'id': orderId,
          'actor': userId,
        },
      );
      if (changed.affectedRows == 0) {
        throw OrderError(
          409,
          '操作冲突：订单状态已被他人更新，请刷新后重试',
          code: 'CONCURRENT_UPDATE',
          extra: {'status': from},
        );
      }

      final movement = OrderRules.movementFor(from, action, budget);
      if (movement.buyerFrozen != 0) {
        await tx.execute(
          _freezeSql,
          parameters: {
            'd': movement.buyerFrozen,
            'u': buyerId,
          },
        );
      }
      if (movement.buyerBalance != 0) {
        await tx.execute(
          _balanceSql,
          parameters: {
            'd': movement.buyerBalance,
            'u': buyerId,
          },
        );
      }
      if (movement.creatorIncome != 0) {
        await tx.execute(
          _balanceSql,
          parameters: {
            'd': movement.creatorIncome,
            'u': creatorId,
          },
        );
      }
      return _result(await _row(tx, orderId), await _walletRow(tx, userId));
    });
  }

  // Sql.named 是工厂构造（内部做参数替换），不能是 const
  static final Sql _freezeSql = Sql.named(
    'UPDATE users SET coin_frozen = coin_frozen + @d, updated_at = NOW() '
    'WHERE id = @u::uuid',
  );
  static final Sql _balanceSql = Sql.named(
    'UPDATE users SET coin_balance = coin_balance + @d, updated_at = NOW() '
    'WHERE id = @u::uuid',
  );

  // ── 改需求（改：标题 / 描述 / 目标模型 / 预算）────────────

  /// 修改委托内容：仅买家、仅待接单。
  ///
  /// [patch] 只包含请求里**显式出现**的键：title / description / targetModel /
  /// budget。改预算按差额处理 —— 调高需再冻结差额（校验可用余额），调低退回差额。
  Future<Map<String, dynamic>> update({
    required String orderId,
    required String userId,
    required Map<String, Object?> patch,
  }) async {
    final conn = await _open();
    return conn.runTx((tx) async {
      final current = await _row(tx, orderId);
      final buyerId = current['buyer_id'].toString();
      if (userId != buyerId) {
        throw OrderError(403, '只有买家可以修改委托');
      }
      final status = current['status'].toString();
      if (status != OrderStatus.pending) {
        throw OrderError(
          409,
          '只有待接单的委托可以修改',
          code: 'INVALID_TRANSITION',
          extra: {'status': status},
        );
      }

      final newBudget = patch['budget'] as int?;
      final delta = newBudget == null
          ? 0
          : newBudget - (current['budget'] as int);
      if (delta > 0) {
        final frozen = await tx.execute(
          Sql.named('''
UPDATE users
   SET coin_balance = coin_balance - @d,
       coin_frozen  = coin_frozen  + @d,
       updated_at   = NOW()
 WHERE id = @u::uuid AND coin_balance >= @d
RETURNING coin_balance
'''),
          parameters: {'d': delta, 'u': buyerId},
        );
        if (frozen.isEmpty) {
          final wallet = await _walletRow(tx, buyerId);
          throw OrderError(
            402,
            '虚拟币余额不足，无法上调预算',
            code: 'INSUFFICIENT_BALANCE',
            extra: {'coinBalance': wallet['coin_balance'], 'required': delta},
          );
        }
      } else if (delta < 0) {
        // delta 为负：冻结减少、可用增加
        await tx.execute(_freezeSql, parameters: {'d': delta, 'u': buyerId});
        await tx.execute(_balanceSql, parameters: {'d': -delta, 'u': buyerId});
      }

      final sets = <String>[];
      final params = <String, dynamic>{'id': orderId, 'pending': status};
      for (final key in patch.keys) {
        switch (key) {
          case 'title':
            sets.add('title = @title');
            params['title'] = patch[key];
          case 'description':
            sets.add('description = @description');
            params['description'] = patch[key];
          case 'targetModel':
            sets.add('target_model = @targetModel');
            params['targetModel'] = patch[key];
          case 'isR18':
            sets.add('is_r18 = @isR18');
            params['isR18'] = patch[key];
          case 'budget':
            sets.add('budget = @budget');
            params['budget'] = patch[key];
        }
      }
      final changed = await tx.execute(
        Sql.named('''
UPDATE orders SET ${sets.join(', ')}, updated_at = NOW()
 WHERE id = @id AND status = @pending
'''),
        parameters: params,
      );
      if (changed.affectedRows == 0) {
        throw OrderError(
          409,
          '操作冲突：订单状态已被更新，请刷新后重试',
          code: 'CONCURRENT_UPDATE',
          extra: {'status': status},
        );
      }
      return _result(await _row(tx, orderId), await _walletRow(tx, userId));
    });
  }

  // ── 删除（删）────────────────────────────────────────────

  /// 删除委托：仅买家；待接单的订单删除前先把托管款退回（否则会被永久冻结），
  /// 已取消的订单款已退回，可直接删；其余状态抛 409。
  Future<Map<String, dynamic>> delete({
    required String orderId,
    required String userId,
  }) async {
    final conn = await _open();
    return conn.runTx((tx) async {
      final current = await _row(tx, orderId);
      final buyerId = current['buyer_id'].toString();
      final status = current['status'].toString();
      if (userId != buyerId) {
        throw OrderError(403, '只有买家可以删除委托');
      }
      if (status != OrderStatus.pending && status != OrderStatus.cancelled) {
        throw OrderError(
          409,
          '只有待接单或已取消的委托可以删除',
          code: 'INVALID_TRANSITION',
          extra: {'status': status},
        );
      }
      if (status == OrderStatus.pending) {
        await tx.execute(
          _freezeSql,
          parameters: {
            'd': -(current['budget'] as int),
            'u': buyerId,
          },
        );
        await tx.execute(
          _balanceSql,
          parameters: {
            'd': current['budget'] as int,
            'u': buyerId,
          },
        );
      }
      final deleted = await tx.execute(
        Sql.named('DELETE FROM orders WHERE id = @id AND status = @status'),
        parameters: {'id': orderId, 'status': status},
      );
      if (deleted.affectedRows == 0) {
        throw OrderError(
          409,
          '操作冲突：订单状态已被更新，请刷新后重试',
          code: 'CONCURRENT_UPDATE',
          extra: {'status': status},
        );
      }
      final wallet = await _walletRow(tx, userId);
      return {
        'deleted': true,
        'id': orderId,
        'myCoinBalance': wallet['coin_balance'],
        'myCoinFrozen': wallet['coin_frozen'],
      };
    });
  }

  static String _forbiddenMessage(OrderAction action, bool isBuyer) =>
      switch (action) {
        OrderAction.accept => isBuyer ? '不能接自己发布的委托' : '无权接单',
        OrderAction.deliver => '只有接单的创作者可以交付',
        OrderAction.complete => '只有买家可以确认完成',
        OrderAction.cancel => '只有买家可以取消委托',
        OrderAction.revise => '只有买家可以要求修改',
      };
}
