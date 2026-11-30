import 'package:flutter_test/flutter_test.dart';
import 'package:virtual/models/order_item.dart';

void main() {
  group('OrderItem Model Tests', () {
    test('parses order json with buyer and creator correctly', () {
      final json = {
        'id': 'ord-101',
        'status': 'processing',
        'title': '定制赛博朋克风战姬',
        'description': '需要高精度立绘与发型设定',
        'budget': 300,
        'targetModel': 'SDXL',
        'isR18': true,
        'createdAt': '2026-11-30T10:00:00.000Z',
        'updatedAt': '2026-11-30T10:30:00.000Z',
        'buyer': {
          'id': 'buyer-1',
          'name': '买家小明',
          'avatarUrl': 'https://example.com/buyer.png',
        },
        'creator': {
          'id': 'creator-1',
          'name': '画师阿诺',
          'avatarUrl': 'https://example.com/creator.png',
        },
      };

      final order = OrderItem.fromJson(json);

      expect(order.id, 'ord-101');
      expect(order.status, 'processing');
      expect(order.title, '定制赛博朋克风战姬');
      expect(order.description, '需要高精度立绘与发型设定');
      expect(order.budget, 300);
      expect(order.targetModel, 'SDXL');
      expect(order.isR18, isTrue);
      expect(order.buyer.id, 'buyer-1');
      expect(order.buyer.name, '买家小明');
      expect(order.creator?.id, 'creator-1');
      expect(order.creator?.name, '画师阿诺');

      expect(order.isProcessing, isTrue);
      expect(order.isPending, isFalse);
      expect(order.isDelivered, isFalse);
      expect(order.isCompleted, isFalse);
      expect(order.isCancelled, isFalse);
      expect(order.statusLabel, '进行中');
    });

    test('parses pending order without creator', () {
      final json = {
        'id': 'ord-102',
        'status': 'pending',
        'title': '简易文本角色卡',
        'description': '需要丰富世界观背景',
        'budget': 100,
        'targetModel': null,
        'isR18': false,
        'createdAt': '2026-11-30T10:00:00.000Z',
        'updatedAt': '2026-11-30T10:00:00.000Z',
        'buyer': {
          'id': 'buyer-2',
          'name': '买家小红',
        },
        'creator': null,
      };

      final order = OrderItem.fromJson(json);

      expect(order.id, 'ord-102');
      expect(order.isPending, isTrue);
      expect(order.creator, isNull);
      expect(order.statusLabel, '待接单');
      expect(order.isR18, isFalse);
    });

    test('statusLabel and helper properties match all 5 status definitions', () {
      final base = {
        'id': 'o-1',
        'title': 't',
        'description': 'd',
        'budget': 50,
        'createdAt': '2026-11-30T10:00:00.000Z',
        'updatedAt': '2026-11-30T10:00:00.000Z',
        'buyer': {'id': 'u-1'},
      };

      final p = OrderItem.fromJson({...base, 'status': 'pending'});
      expect(p.isPending, isTrue);
      expect(p.statusLabel, '待接单');

      final pr = OrderItem.fromJson({...base, 'status': 'processing'});
      expect(pr.isProcessing, isTrue);
      expect(pr.statusLabel, '进行中');

      final d = OrderItem.fromJson({...base, 'status': 'delivered'});
      expect(d.isDelivered, isTrue);
      expect(d.statusLabel, '待验收');

      final c = OrderItem.fromJson({...base, 'status': 'completed'});
      expect(c.isCompleted, isTrue);
      expect(c.statusLabel, '已完成');

      final ca = OrderItem.fromJson({...base, 'status': 'cancelled'});
      expect(ca.isCancelled, isTrue);
      expect(ca.statusLabel, '已取消');
    });
  });
}
