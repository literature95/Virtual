import 'package:flutter/material.dart';

import '../theme/tavo_brand.dart';

/// 委托关联方信息（买家 / 创作者）
class OrderParty {
  final String id;
  final String? name;
  final String? avatarUrl;

  const OrderParty({
    required this.id,
    this.name,
    this.avatarUrl,
  });

  factory OrderParty.fromJson(Map<String, dynamic> j) => OrderParty(
        id: j['id'].toString(),
        name: j['name']?.toString(),
        avatarUrl: j['avatarUrl']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        if (name != null) 'name': name,
        if (avatarUrl != null) 'avatarUrl': avatarUrl,
      };
}

/// 委托订单（买家委托 / 创作者接单）
/// 与后端 Virtual_background/lib/order_mapper.dart 保持绝对数据一致
class OrderItem {
  final String id;
  final String status;
  final String title;
  final String description;
  final int budget;
  final String? targetModel;
  final bool isR18;
  final DateTime createdAt;
  final DateTime updatedAt;
  final OrderParty buyer;
  final OrderParty? creator;

  const OrderItem({
    required this.id,
    required this.status,
    required this.title,
    required this.description,
    required this.budget,
    this.targetModel,
    this.isR18 = false,
    required this.createdAt,
    required this.updatedAt,
    required this.buyer,
    this.creator,
  });

  bool get isPending => status == 'pending';
  bool get isProcessing => status == 'processing';
  bool get isDelivered => status == 'delivered';
  bool get isCompleted => status == 'completed';
  bool get isCancelled => status == 'cancelled';

  String get statusLabel {
    switch (status) {
      case 'pending':
        return '待接单';
      case 'processing':
        return '进行中';
      case 'delivered':
        return '待验收';
      case 'completed':
        return '已完成';
      case 'cancelled':
        return '已取消';
      default:
        return status;
    }
  }

  Color get statusColor {
    switch (status) {
      case 'pending':
        return TavoColors.amber;
      case 'processing':
        return const Color(0xFF38BDF8); // Sky blue
      case 'delivered':
        return TavoColors.violet;
      case 'completed':
        return const Color(0xFF10B981); // Emerald
      case 'cancelled':
        return const Color(0xFF94A3B8); // Slate grey
      default:
        return const Color(0xFF94A3B8);
    }
  }

  IconData get statusIcon {
    switch (status) {
      case 'pending':
        return Icons.hourglass_top_rounded;
      case 'processing':
        return Icons.palette_outlined;
      case 'delivered':
        return Icons.inventory_2_outlined;
      case 'completed':
        return Icons.check_circle_outline_rounded;
      case 'cancelled':
        return Icons.cancel_outlined;
      default:
        return Icons.info_outline;
    }
  }

  factory OrderItem.fromJson(Map<String, dynamic> j) {
    return OrderItem(
      id: j['id'].toString(),
      status: j['status']?.toString() ?? 'pending',
      title: j['title']?.toString() ?? '',
      description: j['description']?.toString() ?? '',
      budget: (j['budget'] is num) ? (j['budget'] as num).toInt() : 0,
      targetModel: j['targetModel']?.toString(),
      isR18: j['isR18'] == true,
      createdAt: DateTime.tryParse(j['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(j['updatedAt']?.toString() ?? '') ??
          DateTime.now(),
      buyer: OrderParty.fromJson((j['buyer'] as Map).cast<String, dynamic>()),
      creator: j['creator'] is Map
          ? OrderParty.fromJson((j['creator'] as Map).cast<String, dynamic>())
          : null,
    );
  }
}
