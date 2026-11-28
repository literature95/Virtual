import 'package:test/test.dart';
import 'package:virtual_background/order_rules.dart';

/// 订单状态机与资金流转规则的回归测试（纯函数，不需要数据库）。
///
/// 这些规则直接决定钱怎么动，任何一条被改坏都可能造成「钱凭空消失 / 重复到账」，
/// 所以把每条合法与非法的路径都钉死。
void main() {
  const buyer = 'buyer-id';
  const creator = 'creator-id';

  group('OrderRules.transition 状态流转', () {
    test('四个动作各自到达目标状态', () {
      expect(
        OrderRules.transition(OrderStatus.pending, OrderAction.accept),
        OrderStatus.processing,
      );
      expect(
        OrderRules.transition(OrderStatus.processing, OrderAction.deliver),
        OrderStatus.delivered,
      );
      expect(
        OrderRules.transition(OrderStatus.delivered, OrderAction.complete),
        OrderStatus.completed,
      );
      expect(
        OrderRules.transition(OrderStatus.pending, OrderAction.cancel),
        OrderStatus.cancelled,
      );
      expect(
        OrderRules.transition(OrderStatus.delivered, OrderAction.revise),
        OrderStatus.processing,
      );
    });

    test('跳步流转不允许', () {
      expect(
        OrderRules.transition(OrderStatus.pending, OrderAction.deliver),
        isNull,
      );
      expect(
        OrderRules.transition(OrderStatus.pending, OrderAction.complete),
        isNull,
      );
      expect(
        OrderRules.transition(OrderStatus.processing, OrderAction.complete),
        isNull,
      );
    });

    test('已接单后买家不能单方取消', () {
      expect(
        OrderRules.transition(OrderStatus.processing, OrderAction.cancel),
        isNull,
      );
      expect(
        OrderRules.transition(OrderStatus.delivered, OrderAction.cancel),
        isNull,
      );
    });

    test('终态不能再流转', () {
      for (final action in OrderAction.values) {
        expect(
          OrderRules.transition(OrderStatus.completed, action),
          isNull,
          reason: 'completed 不应允许 $action',
        );
        expect(
          OrderRules.transition(OrderStatus.cancelled, action),
          isNull,
          reason: 'cancelled 不应允许 $action',
        );
      }
    });

    test('流转表里只出现合法状态（与数据库 CHECK 约束一致）', () {
      expect(OrderRules.transitions.keys, everyElement(isIn(OrderStatus.all)));
      for (final map in OrderRules.transitions.values) {
        expect(map.values, everyElement(isIn(OrderStatus.all)));
      }
    });
  });

  group('OrderRules.actionForTargetStatus', () {
    test('四个目标状态映射到对应动作', () {
      expect(
        OrderRules.actionForTargetStatus(OrderStatus.processing),
        OrderAction.accept,
      );
      expect(
        OrderRules.actionForTargetStatus(OrderStatus.delivered),
        OrderAction.deliver,
      );
      expect(
        OrderRules.actionForTargetStatus(OrderStatus.completed),
        OrderAction.complete,
      );
      expect(
        OrderRules.actionForTargetStatus(OrderStatus.cancelled),
        OrderAction.cancel,
      );
    });

    test('pending / 未知值 / null 不是流转目标', () {
      expect(OrderRules.actionForTargetStatus(OrderStatus.pending), isNull);
      expect(OrderRules.actionForTargetStatus('unknown'), isNull);
      expect(OrderRules.actionForTargetStatus(null), isNull);
    });
  });

  group('OrderRules.canActor 执行者校验', () {
    test('接单：买家本人不行，其他登录用户可以', () {
      expect(
        OrderRules.canActor(OrderAction.accept, userId: buyer, buyerId: buyer),
        isFalse,
      );
      expect(
        OrderRules.canActor(
          OrderAction.accept,
          userId: creator,
          buyerId: buyer,
        ),
        isTrue,
      );
    });

    test('交付：只有接单的创作者', () {
      expect(
        OrderRules.canActor(
          OrderAction.deliver,
          userId: creator,
          buyerId: buyer,
          creatorId: creator,
        ),
        isTrue,
      );
      expect(
        OrderRules.canActor(
          OrderAction.deliver,
          userId: buyer,
          buyerId: buyer,
          creatorId: creator,
        ),
        isFalse,
      );
      // 还没人接单时任何人都不能交付
      expect(
        OrderRules.canActor(
          OrderAction.deliver,
          userId: creator,
          buyerId: buyer,
          creatorId: null,
        ),
        isFalse,
      );
    });

    test('确认完成 / 取消 / 要求修改：只有买家', () {
      for (final action in [
        OrderAction.complete,
        OrderAction.cancel,
        OrderAction.revise,
      ]) {
        expect(
          OrderRules.canActor(
            action,
            userId: buyer,
            buyerId: buyer,
            creatorId: creator,
          ),
          isTrue,
          reason: '$action 买家应可执行',
        );
        expect(
          OrderRules.canActor(
            action,
            userId: creator,
            buyerId: buyer,
            creatorId: creator,
          ),
          isFalse,
          reason: '$action 创作者不应可执行',
        );
      }
    });
  });

  group('OrderRules.movementFor 流转时的资金变动', () {
    test('取消：冻结款退回买家可用余额', () {
      final m = OrderRules.movementFor(
        OrderStatus.pending,
        OrderAction.cancel,
        300,
      );
      expect(m.buyerFrozen, -300);
      expect(m.buyerBalance, 300);
      expect(m.creatorIncome, 0);
    });

    test('确认完成：冻结款划给创作者，买家可用余额不变', () {
      final m = OrderRules.movementFor(
        OrderStatus.delivered,
        OrderAction.complete,
        300,
      );
      expect(m.buyerFrozen, -300);
      expect(m.buyerBalance, 0);
      expect(m.creatorIncome, 300);
    });

    test('接单 / 交付 / 要求修改不动钱', () {
      expect(
        OrderRules.movementFor(
          OrderStatus.pending,
          OrderAction.accept,
          300,
        ).isEmpty,
        isTrue,
      );
      expect(
        OrderRules.movementFor(
          OrderStatus.processing,
          OrderAction.deliver,
          300,
        ).isEmpty,
        isTrue,
      );
      expect(
        OrderRules.movementFor(
          OrderStatus.delivered,
          OrderAction.revise,
          300,
        ).isEmpty,
        isTrue,
      );
    });

    test('不该出现的组合一律不动钱（宁可漏记，不可错记）', () {
      final bogus = [
        (OrderStatus.pending, OrderAction.deliver),
        (OrderStatus.pending, OrderAction.complete),
        (OrderStatus.processing, OrderAction.cancel),
        (OrderStatus.completed, OrderAction.complete),
        (OrderStatus.cancelled, OrderAction.cancel),
      ];
      for (final (from, action) in bogus) {
        expect(
          OrderRules.movementFor(from, action, 300).isEmpty,
          isTrue,
          reason: '$from + $action',
        );
      }
    });
  });

  group('OrderRules.movementForBudgetChange 发委托 / 改预算的托管', () {
    test('正差额：可用余额减、冻结加同样的金额', () {
      final m = OrderRules.movementForBudgetChange(300);
      expect(m.buyerBalance, -300);
      expect(m.buyerFrozen, 300);
      expect(m.creatorIncome, 0);
    });

    test('负差额（调低预算）：冻结减、可用余额加', () {
      final m = OrderRules.movementForBudgetChange(-120);
      expect(m.buyerBalance, 120);
      expect(m.buyerFrozen, -120);
    });

    test('可用余额与冻结的变动永远互为相反数（钱只在两个口袋间挪）', () {
      for (final delta in [1, 50, 300, -120, -1]) {
        final m = OrderRules.movementForBudgetChange(delta);
        expect(m.buyerBalance, -m.buyerFrozen);
      }
    });
  });

  group('OrderRules.parseBudget', () {
    test('接受整数、无小数部分的数值、整数字符串', () {
      expect(OrderRules.parseBudget(300), 300);
      expect(OrderRules.parseBudget(300.0), 300);
      expect(OrderRules.parseBudget('300'), 300);
      expect(OrderRules.parseBudget(' 300 '), 300);
      expect(
        OrderRules.parseBudget(OrderRules.maxBudget),
        OrderRules.maxBudget,
      );
      expect(OrderRules.parseBudget(1), 1);
    });

    test('缺省、非整数、非正、超上限、非数值一律拒绝', () {
      final bad = <Object?>[
        null,
        0,
        -5,
        300.5,
        'abc',
        '',
        '0',
        '-1',
        '300.5',
        OrderRules.maxBudget + 1,
        true,
        [1],
        {'a': 1},
      ];
      for (final value in bad) {
        expect(OrderRules.parseBudget(value), isNull, reason: '$value');
      }
    });
  });
}
