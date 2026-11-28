/// 委托订单：状态机 + 资金流转规则（纯函数，不依赖数据库）
///
/// 订单是平台交易的核心对象。「谁能把订单从状态 A 改到状态 B、钱怎么动」的判断
/// 全部收敛在这里：路由层只做鉴权、取参和 HTTP 语义，`OrderService` 只负责开事务
/// 落库。规则要变只改这一处，并由 `test/order_rules_test.dart` 钉死。
library;

/// 订单状态（与 `orders.status` 上的 CHECK 约束保持一致）
abstract class OrderStatus {
  /// 待接单：买家已付款，预算处于托管冻结
  static const pending = 'pending';

  /// 进行中：创作者已接单
  static const processing = 'processing';

  /// 已交付：创作者已交付，等待买家确认
  static const delivered = 'delivered';

  /// 已完成：买家确认，冻结款划给创作者
  static const completed = 'completed';

  /// 已取消：冻结款已退回买家
  static const cancelled = 'cancelled';

  static const all = [pending, processing, delivered, completed, cancelled];

  /// 对外文案（错误提示里用）
  static const labels = {
    pending: '待接单',
    processing: '进行中',
    delivered: '已交付',
    completed: '已完成',
    cancelled: '已取消',
  };
}

/// 状态流转动作，由 PATCH 请求的目标 `status` 推导，
/// 见 [OrderRules.actionForTargetStatus]。
enum OrderAction {
  /// 接单：待接单 → 进行中（任意已登录用户，但不能是买家本人）
  accept,

  /// 交付：进行中 → 已交付（接单的创作者）
  deliver,

  /// 确认完成：已交付 → 已完成（买家）
  complete,

  /// 取消：待接单 → 已取消（买家）
  cancel,

  /// 要求修改：已交付 → 进行中（买家；冻结款不动，同一创作者继续做）
  revise,
}

/// 一次流转或一次改预算引起的金币变动（正数增加、负数减少，单位：金币）
///
/// [buyerBalance] / [buyerFrozen]：买家可用余额 / 托管冻结的增量；
/// [creatorIncome]：划入创作者可用余额的金额。平台抽成暂不建模。
class CoinMovement {
  const CoinMovement({
    this.buyerBalance = 0,
    this.buyerFrozen = 0,
    this.creatorIncome = 0,
  });

  final int buyerBalance;
  final int buyerFrozen;
  final int creatorIncome;

  bool get isEmpty =>
      buyerBalance == 0 && buyerFrozen == 0 && creatorIncome == 0;

  @override
  String toString() =>
      'CoinMovement(balance: $buyerBalance, frozen: $buyerFrozen, '
      'creator: $creatorIncome)';
}

class OrderRules {
  OrderRules._();

  /// 单笔预算上限（整数金币；防止误填与溢出）
  static const int maxBudget = 10000000;

  static const int maxTitleLength = 60;
  static const int maxDescriptionLength = 5000;
  static const int maxTargetModelLength = 60;

  /// 状态流转表：当前状态 → {动作 → 目标状态}。
  ///
  /// 刻意不允许的流转：
  /// - `pending → completed / delivered`：没人接单就不可能交付；
  /// - `processing / delivered → cancelled`：已接单后不能由买家单方取消（争议流程另行设计）；
  /// - 任何终态（completed / cancelled）都不能再流转。
  static const Map<String, Map<OrderAction, String>> transitions = {
    OrderStatus.pending: {
      OrderAction.accept: OrderStatus.processing,
      OrderAction.cancel: OrderStatus.cancelled,
    },
    OrderStatus.processing: {OrderAction.deliver: OrderStatus.delivered},
    OrderStatus.delivered: {
      OrderAction.complete: OrderStatus.completed,
      OrderAction.revise: OrderStatus.processing,
    },
  };

  /// 目标 `status` 对应的动作；不是合法的目标状态（含 pending 与未知值）返回 null
  static OrderAction? actionForTargetStatus(String? target) => switch (target) {
    OrderStatus.processing => OrderAction.accept,
    OrderStatus.delivered => OrderAction.deliver,
    OrderStatus.completed => OrderAction.complete,
    OrderStatus.cancelled => OrderAction.cancel,
    _ => null,
  };

  /// 允许的流转返回目标状态；不允许返回 null（路由层转 409）
  static String? transition(String from, OrderAction action) =>
      transitions[from]?[action];

  /// 动作的执行者校验：
  /// - accept：任意已登录用户，但不能是买家本人（此时 creator_id 尚为空）；
  /// - deliver：该订单的创作者；
  /// - complete / cancel / revise：买家。
  static bool canActor(
    OrderAction action, {
    required String userId,
    required String buyerId,
    String? creatorId,
  }) => switch (action) {
    OrderAction.accept => userId != buyerId,
    OrderAction.deliver => creatorId != null && userId == creatorId,
    OrderAction.complete ||
    OrderAction.cancel ||
    OrderAction.revise => userId == buyerId,
  };

  /// 流转伴随的资金变动：
  /// - 取消（待接单 → 已取消）：冻结款退回买家可用余额；
  /// - 确认完成（已交付 → 已完成）：冻结款划给创作者；
  /// - 要求修改（已交付 → 进行中）：**不动钱**（冻结继续保持，同一创作者重做）；
  /// - 其余流转不动钱（发委托 / 改预算的冻结见 [movementForBudgetChange]）。
  static CoinMovement movementFor(String from, OrderAction action, int budget) {
    if (from == OrderStatus.pending && action == OrderAction.cancel) {
      return CoinMovement(buyerFrozen: -budget, buyerBalance: budget);
    }
    if (from == OrderStatus.delivered && action == OrderAction.complete) {
      return CoinMovement(buyerFrozen: -budget, creatorIncome: budget);
    }
    return const CoinMovement();
  }

  /// 发委托、以及待接单时改预算的托管变动：
  /// 差额 [delta] 从买家可用余额划入冻结；delta 为负表示退回。
  /// delta > 0 时必须校验可用余额 ≥ delta（发委托即 delta = 预算本身）。
  static CoinMovement movementForBudgetChange(int delta) =>
      CoinMovement(buyerBalance: -delta, buyerFrozen: delta);

  /// 解析并校验预算：接受整数、无小数部分的数值、整数字符串（"300"）。
  /// 非法（缺省、非整数、≤ 0、超过 [maxBudget]）返回 null。
  static int? parseBudget(dynamic raw) {
    final int? value = switch (raw) {
      null => null,
      int() => raw,
      num() => raw == raw.truncateToDouble() ? raw.toInt() : null,
      String() => int.tryParse(raw.trim()),
      _ => null,
    };
    if (value == null || value <= 0 || value > maxBudget) return null;
    return value;
  }
}
