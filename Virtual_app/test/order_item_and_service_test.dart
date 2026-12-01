import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:virtual/models/order_item.dart';
import 'package:virtual/services/order_api_service.dart';

class _TestHttpAdapter implements HttpClientAdapter {
  _TestHttpAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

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

  group('OrderApiService Lifecycle Tests', () {
    const backend = 'http://127.0.0.1:8080';
    const token = 'mock-test-jwt-token';

    Map<String, dynamic> makeOrderJson(String id, String status) {
      return {
        'id': id,
        'title': '定制专属角色',
        'description': '设定要求细致',
        'budget': 200,
        'status': status,
        'isR18': false,
        'createdAt': '2026-11-30T10:00:00.000Z',
        'updatedAt': '2026-11-30T10:00:00.000Z',
        'buyer': {'id': 'buyer-1', 'name': '委托人'},
        if (status != 'pending')
          'creator': {'id': 'creator-1', 'name': '接单创作者'},
      };
    }

    test('acceptOrder calls PATCH with action=accept and updates order status to processing', () async {
      RequestOptions? capturedOptions;
      final dio = Dio()
        ..httpClientAdapter = _TestHttpAdapter((options) async {
          capturedOptions = options;
          final responsePayload = {
            'order': makeOrderJson('ord-501', 'processing'),
            'myCoinBalance': 800,
            'myCoinFrozen': 0,
          };
          return ResponseBody.fromString(
            jsonEncode(responsePayload),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });

      final service = OrderApiService(dio);
      final res = await service.acceptOrder(backend, 'ord-501', token: token);

      expect(capturedOptions, isNotNull);
      expect(capturedOptions!.method, 'PATCH');
      expect(capturedOptions!.path, '$backend/api/orders/ord-501');
      expect(capturedOptions!.headers['Authorization'], 'Bearer $token');
      expect(capturedOptions!.data, {'action': 'accept'});

      expect(res.order.id, 'ord-501');
      expect(res.order.status, 'processing');
      expect(res.order.isProcessing, isTrue);
      expect(res.order.creator?.name, '接单创作者');
      expect(res.myCoinBalance, 800);
    });

    test('deliverOrder calls PATCH with action=deliver and updates order status to delivered', () async {
      RequestOptions? capturedOptions;
      final dio = Dio()
        ..httpClientAdapter = _TestHttpAdapter((options) async {
          capturedOptions = options;
          final responsePayload = {
            'order': makeOrderJson('ord-502', 'delivered'),
            'myCoinBalance': 800,
            'myCoinFrozen': 0,
          };
          return ResponseBody.fromString(
            jsonEncode(responsePayload),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });

      final service = OrderApiService(dio);
      final res = await service.deliverOrder(backend, 'ord-502', token: token);

      expect(capturedOptions, isNotNull);
      expect(capturedOptions!.method, 'PATCH');
      expect(capturedOptions!.data, {'action': 'deliver'});

      expect(res.order.id, 'ord-502');
      expect(res.order.status, 'delivered');
      expect(res.order.isDelivered, isTrue);
    });

    test('completeOrder and reviseOrder send respective actions', () async {
      String? lastAction;
      final dio = Dio()
        ..httpClientAdapter = _TestHttpAdapter((options) async {
          lastAction = (options.data as Map)['action'] as String;
          final targetStatus = lastAction == 'complete' ? 'completed' : 'processing';
          return ResponseBody.fromString(
            jsonEncode({
              'order': makeOrderJson('ord-503', targetStatus),
              'myCoinBalance': 1000,
              'myCoinFrozen': 0,
            }),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });

      final service = OrderApiService(dio);
      final completeRes = await service.completeOrder(backend, 'ord-503', token: token);
      expect(lastAction, 'complete');
      expect(completeRes.order.isCompleted, isTrue);

      final reviseRes = await service.reviseOrder(backend, 'ord-503', token: token);
      expect(lastAction, 'revise');
      expect(reviseRes.order.isProcessing, isTrue);
    });
  });
}
