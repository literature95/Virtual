import 'package:test/test.dart';
import 'package:virtual_background/order_mapper.dart';

/// 订单行 → JSON 的映射回归：接单前后两种形状都要稳定，
/// 列表、详情与写操作回读共用它，改坏会同时影响所有订单接口。
void main() {
  final created = DateTime.utc(2026, 11, 28, 7, 30, 0);

  Map<String, dynamic> row({
    Object? creatorId,
    String? creatorName,
    bool isR18 = false,
  }) => {
    'id': 'VD20261128-000001',
    'buyer_id': '6d5e67da-37d4-4ad8-bb97-4d0695ddbac9',
    'creator_id': creatorId,
    'title': '写一首关于深夜便利店的歌',
    'description': '两分钟，温暖一点',
    'budget': 300,
    'target_model': 'suno-v5',
    'is_r18': isR18,
    'status': 'pending',
    'created_at': created,
    'updated_at': created,
    'buyer_name': 'Alice',
    'buyer_avatar': null,
    'creator_name': creatorName,
    'creator_avatar': null,
  };

  test('接单前：creator 为 null，其余字段完整', () {
    final json = orderJsonFromRow(row());
    expect(json['id'], 'VD20261128-000001');
    expect(json['status'], 'pending');
    expect(json['title'], '写一首关于深夜便利店的歌');
    expect(json['description'], '两分钟，温暖一点');
    expect(json['budget'], 300);
    expect(json['targetModel'], 'suno-v5');
    expect(json['isR18'], isFalse);
    expect(json['createdAt'], created.toIso8601String());
    expect(json['updatedAt'], created.toIso8601String());
    expect(json['buyer'], {
      'id': '6d5e67da-37d4-4ad8-bb97-4d0695ddbac9',
      'name': 'Alice',
      'avatarUrl': null,
    });
    expect(json['creator'], isNull);
  });

  test('接单后：creator 带创作者展示信息', () {
    final json = orderJsonFromRow(
      row(
        creatorId: '0b1c2d3e-0000-4000-8000-000000000001',
        creatorName: 'Bob',
      ),
    );
    expect(json['creator'], {
      'id': '0b1c2d3e-0000-4000-8000-000000000001',
      'name': 'Bob',
      'avatarUrl': null,
    });
  });

  test('R18 订单的分级字段透传', () {
    final json = orderJsonFromRow(row(isR18: true));
    expect(json['isR18'], isTrue);
  });

  test('字段名全部是 camelCase，不泄露数据库列名', () {
    final keys = orderJsonFromRow(row()).keys.toList();
    expect(keys, [
      'id',
      'status',
      'title',
      'description',
      'budget',
      'targetModel',
      'isR18',
      'createdAt',
      'updatedAt',
      'buyer',
      'creator',
    ]);
  });
}
