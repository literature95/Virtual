/// 委托订单：数据库行 → 对外 JSON 的**唯一**映射入口。
///
/// 列表、详情、以及每次写操作后的回读共用同一种订单形状，避免各路由各写一份
/// 造成字段漂移（同 `lib/community_mapper.dart` 的教训）。
///
/// 约定：SQL 必须产出下列列（见 `OrderService` 里的 `_select`）：
/// id, buyer_id, creator_id, title, description, budget, target_model, is_r18,
/// status, created_at, updated_at, buyer_name, buyer_avatar, creator_name,
/// creator_avatar。
Map<String, dynamic> orderJsonFromRow(Map<String, dynamic> r) {
  final creatorId = r['creator_id']?.toString();
  return {
    'id': r['id'].toString(),
    'status': r['status'],
    'title': r['title'],
    'description': r['description'],
    'budget': r['budget'],
    'targetModel': r['target_model'],
    'isR18': r['is_r18'] == true,
    'createdAt': (r['created_at'] as DateTime).toIso8601String(),
    'updatedAt': (r['updated_at'] as DateTime).toIso8601String(),
    'buyer': {
      'id': r['buyer_id'].toString(),
      'name': r['buyer_name'],
      'avatarUrl': r['buyer_avatar'],
    },
    // 接单前 creator_id 为空 → 下发 null，而不是一个空壳对象
    'creator': (creatorId == null || creatorId.isEmpty)
        ? null
        : {
            'id': creatorId,
            'name': r['creator_name'],
            'avatarUrl': r['creator_avatar'],
          },
  };
}
