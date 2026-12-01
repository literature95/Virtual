import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/order_item.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/order_api_service.dart';
import '../../theme/tavo_brand.dart';
import '../../utils/toast_util.dart';
import '../common/cached_app_image.dart';

/// 委托详情页（买家视角：进度追踪、验收通过、要求修改、取消退款）
class OrderDetailPage extends StatefulWidget {
  final String orderId;

  const OrderDetailPage({super.key, required this.orderId});

  @override
  State<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends State<OrderDetailPage> {
  final _apiService = OrderApiService();
  OrderItem? _order;
  bool _loading = true;
  String? _error;
  bool _actionBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final backend = context.read<SettingsProvider>().backendBaseUrl;
      final token = context.read<AuthProvider>().token;
      final o = await _apiService.getOrder(backend, widget.orderId, token: token);
      if (mounted) {
        setState(() {
          _order = o;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _cancelOrder() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('取消委托'),
        content: Text(
          '确定要取消这笔委托吗？\n取消后托管的 ${_order?.budget ?? 0} 虚拟币将全额原路退回您的可用余额。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('我再想想'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: TavoColors.coral),
            child: const Text('确认取消并退款'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _actionBusy = true);
    try {
      final backend = context.read<SettingsProvider>().backendBaseUrl;
      final auth = context.read<AuthProvider>();
      final res = await _apiService.cancelOrder(
        backend,
        widget.orderId,
        token: auth.token!,
      );
      auth.updateBalance(res.myCoinBalance, res.myCoinFrozen);
      setState(() => _order = res.order);
      if (mounted) {
        ToastUtil.success(context, '委托已取消，资金已退还');
      }
    } on OrderException catch (e) {
      if (mounted) ToastUtil.error(context, e.message);
    } catch (_) {
      if (mounted) ToastUtil.error(context, '操作失败，请重试');
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  Future<void> _completeOrder() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认验收通过'),
        content: Text(
          '验收通过后，托管的 ${_order?.budget ?? 0} 虚拟币将正式结算给创作者，订单将正式标记为完成。\n\n请确保您已收到满意的成品。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('暂不验收'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
            child: const Text('确认通过并结算'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _actionBusy = true);
    try {
      final backend = context.read<SettingsProvider>().backendBaseUrl;
      final auth = context.read<AuthProvider>();
      final res = await _apiService.completeOrder(
        backend,
        widget.orderId,
        token: auth.token!,
      );
      auth.updateBalance(res.myCoinBalance, res.myCoinFrozen);
      setState(() => _order = res.order);
      if (mounted) {
        ToastUtil.success(context, '验收完成！款项已结算给创作者');
      }
    } on OrderException catch (e) {
      if (mounted) ToastUtil.error(context, e.message);
    } catch (_) {
      if (mounted) ToastUtil.error(context, '操作失败，请重试');
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  Future<void> _reviseOrder() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('要求创作者修改'),
        content: const Text(
          '要求修改后，订单将退回「进行中」状态，托管资金保持冻结，创作者将根据您的沟通意见重新调整交付。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: TavoColors.amber),
            child: const Text('要求修改'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _actionBusy = true);
    try {
      final backend = context.read<SettingsProvider>().backendBaseUrl;
      final auth = context.read<AuthProvider>();
      final res = await _apiService.reviseOrder(
        backend,
        widget.orderId,
        token: auth.token!,
      );
      auth.updateBalance(res.myCoinBalance, res.myCoinFrozen);
      setState(() => _order = res.order);
      if (mounted) {
        ToastUtil.info(context, '已通知创作者重新修改调整');
      }
    } on OrderException catch (e) {
      if (mounted) ToastUtil.error(context, e.message);
    } catch (_) {
      if (mounted) ToastUtil.error(context, '操作失败，请重试');
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  Future<void> _acceptOrder() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('接取委托'),
        content: Text(
          '接取后您将成为本委托的承接创作者。\n'
          '委托预算：${_order?.budget ?? 0} 虚拟币（已由平台托管）\n\n'
          '请按照买家需求认真创作，并在完成后交付。确认接单？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('再考虑下'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF6366F1)),
            child: const Text('确认接单'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _actionBusy = true);
    try {
      final backend = context.read<SettingsProvider>().backendBaseUrl;
      final auth = context.read<AuthProvider>();
      if (!auth.isLoggedIn || auth.token == null) {
        ToastUtil.info(context, '请先登录后再接单');
        return;
      }
      final res = await _apiService.acceptOrder(
        backend,
        widget.orderId,
        token: auth.token!,
      );
      auth.updateBalance(res.myCoinBalance, res.myCoinFrozen);
      setState(() => _order = res.order);
      if (mounted) {
        ToastUtil.success(context, '接单成功！请开始创作角色');
      }
    } on OrderException catch (e) {
      if (mounted) ToastUtil.error(context, e.message);
    } catch (_) {
      if (mounted) ToastUtil.error(context, '操作失败，请重试');
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  Future<void> _deliverOrder() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('交付委托成果'),
        content: const Text(
          '交付后订单将进入「待验收」状态，等待买家进行验收。\n'
          '买家验收通过后，托管资金将自动结算至您的钱包账户。\n\n'
          '确认现在交付成果？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('继续完善'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
            ),
            child: const Text('确认交付'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _actionBusy = true);
    try {
      final backend = context.read<SettingsProvider>().backendBaseUrl;
      final auth = context.read<AuthProvider>();
      final res = await _apiService.deliverOrder(
        backend,
        widget.orderId,
        token: auth.token!,
      );
      auth.updateBalance(res.myCoinBalance, res.myCoinFrozen);
      setState(() => _order = res.order);
      if (mounted) {
        ToastUtil.success(context, '成果交付成功！已通知买家验收');
      }
    } on OrderException catch (e) {
      if (mounted) ToastUtil.error(context, e.message);
    } catch (_) {
      if (mounted) ToastUtil.error(context, '操作失败，请重试');
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('委托详情'),
        centerTitle: true,
        leading: BackButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/orders');
            }
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, size: 20),
            tooltip: '刷新',
            onPressed: _loading || _actionBusy ? null : _load,
          ),
        ],
      ),
      body: _buildBody(scheme),
      bottomNavigationBar: _buildBottomBar(scheme),
    );
  }

  Widget _buildBody(ColorScheme scheme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 48, color: scheme.error),
              const SizedBox(height: 12),
              Text(
                '加载失败：$_error',
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: _load,
                child: const Text('重试'),
              ),
            ],
          ),
        ),
      );
    }

    final o = _order!;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          // ── 流程进度条 / 取消警示 ──
          _buildProgressTracker(scheme, o),
          const SizedBox(height: 16),

          // ── 委托基本信息卡 ──
          _buildMainInfoCard(scheme, o),
          const SizedBox(height: 14),

          // ── 需求描述详情 ──
          _buildDescriptionCard(scheme, o),
          const SizedBox(height: 14),

          // ── 关联人员（买家 & 创作者）──
          _buildPartiesCard(scheme, o),
          const SizedBox(height: 14),

          // ── 资金与时间流水 ──
          _buildAuditCard(scheme, o),
        ],
      ),
    );
  }

  Widget _buildProgressTracker(ColorScheme scheme, OrderItem o) {
    if (o.isCancelled) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          children: [
            const Icon(Icons.cancel, color: Color(0xFF94A3B8), size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '委托已取消',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '该委托已被取消，托管资金已全额退还至您的可用余额。',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final steps = [
      ('待接单', o.isPending || o.isProcessing || o.isDelivered || o.isCompleted),
      ('制作中', o.isProcessing || o.isDelivered || o.isCompleted),
      ('待验收', o.isDelivered || o.isCompleted),
      ('已完成', o.isCompleted),
    ];

    int activeIndex = 0;
    if (o.isCompleted) {
      activeIndex = 3;
    } else if (o.isDelivered) {
      activeIndex = 2;
    } else if (o.isProcessing) {
      activeIndex = 1;
    } else {
      activeIndex = 0;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(o.statusIcon, size: 18, color: o.statusColor),
              const SizedBox(width: 6),
              Text(
                '当前进度：${o.statusLabel}',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: o.statusColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: List.generate(steps.length * 2 - 1, (i) {
              if (i.isOdd) {
                final lineIndex = i ~/ 2;
                final passed = lineIndex < activeIndex;
                return Expanded(
                  child: Container(
                    height: 2,
                    color: passed
                        ? TavoColors.violet
                        : scheme.outlineVariant.withValues(alpha: 0.5),
                  ),
                );
              }
              final stepIndex = i ~/ 2;
              final isReached = stepIndex <= activeIndex;
              final isCurrent = stepIndex == activeIndex;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isReached
                          ? TavoColors.violet
                          : scheme.surfaceContainerHigh,
                      border: Border.all(
                        color: isCurrent
                            ? scheme.onSurface
                            : (isReached
                                ? TavoColors.violet
                                : scheme.outlineVariant),
                        width: isCurrent ? 2 : 1,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: isReached && !isCurrent
                        ? const Icon(Icons.check, size: 14, color: Colors.white)
                        : Text(
                            '${stepIndex + 1}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: isReached
                                  ? Colors.white
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    steps[stepIndex].$1,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight:
                          isCurrent ? FontWeight.bold : FontWeight.normal,
                      color: isCurrent
                          ? scheme.onSurface
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildMainInfoCard(ColorScheme scheme, OrderItem o) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  o.title,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (o.isR18)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: TavoColors.coral.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: TavoColors.coral),
                  ),
                  child: const Text(
                    'R18',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: TavoColors.coral,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: TavoColors.amber.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: TavoColors.amber.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.toll_outlined,
                        size: 15, color: TavoColors.amber),
                    const SizedBox(width: 4),
                    Text(
                      '托管预算：${o.budget} 币',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: TavoColors.amber,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (o.targetModel != null && o.targetModel!.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.view_in_ar_outlined,
                          size: 14, color: scheme.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Text(
                        o.targetModel!,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDescriptionCard(ColorScheme scheme, OrderItem o) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.subject, size: 16, color: scheme.primary),
              const SizedBox(width: 6),
              Text(
                '需求详细描述',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SelectableText(
            o.description.isNotEmpty ? o.description : '（买家未填写详细描述）',
            style: TextStyle(
              fontSize: 13.5,
              height: 1.55,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPartiesCard(ColorScheme scheme, OrderItem o) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.people_outline, size: 16, color: scheme.primary),
              const SizedBox(width: 6),
              Text(
                '订单关联方',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // 创作者信息
          Row(
            children: [
              _buildAvatar(
                scheme,
                o.creator?.avatarUrl,
                o.creator?.name ?? '创',
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      o.creator != null
                          ? (o.creator!.name ?? '创作者')
                          : '等待接单中...',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      o.creator != null
                          ? '接单创作者 · Web端创作交付中'
                          : '已在 Web 端创作者广场公开展示，等待接单',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAuditCard(ColorScheme scheme, OrderItem o) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        children: [
          _buildAuditRow(scheme, '订单编号', o.id),
          Divider(height: 16, color: scheme.outlineVariant.withValues(alpha: 0.5)),
          _buildAuditRow(
            scheme,
            '创建时间',
            '${o.createdAt.year}-${_twoDigits(o.createdAt.month)}-${_twoDigits(o.createdAt.day)} ${_twoDigits(o.createdAt.hour)}:${_twoDigits(o.createdAt.minute)}',
          ),
          Divider(height: 16, color: scheme.outlineVariant.withValues(alpha: 0.5)),
          _buildAuditRow(
            scheme,
            '资金托管状态',
            o.isCompleted
                ? '已验收，全额结算给创作者'
                : (o.isCancelled ? '已退回买家可用余额' : '平台资金池安全托管中'),
            highlight: o.isCompleted || o.isCancelled,
          ),
        ],
      ),
    );
  }

  Widget _buildAuditRow(
    ColorScheme scheme,
    String label,
    String value, {
    bool highlight = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 12,
            fontWeight: highlight ? FontWeight.bold : FontWeight.normal,
            color: highlight ? TavoColors.amber : scheme.onSurface,
          ),
        ),
      ],
    );
  }

  Widget? _buildBottomBar(ColorScheme scheme) {
    if (_order == null || _loading) return null;
    final o = _order!;
    final auth = context.watch<AuthProvider>();
    final currentUserId = auth.user?.id;
    final isBuyer = currentUserId != null && currentUserId == o.buyer.id;
    final isCreator = currentUserId != null && currentUserId == o.creator?.id;

    // 1. 待接单阶段
    if (o.isPending) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainer,
          border: Border(top: BorderSide(color: scheme.outlineVariant)),
        ),
        child: SafeArea(
          child: Row(
            children: [
              if (isBuyer)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _actionBusy ? null : _cancelOrder,
                    icon: const Icon(Icons.cancel_outlined, size: 18),
                    label: _actionBusy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('取消委托并全额退款'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: TavoColors.coral,
                      side: const BorderSide(color: TavoColors.coral),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                )
              else
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _actionBusy ? null : _acceptOrder,
                    icon: const Icon(Icons.handshake_outlined, size: 18),
                    label: _actionBusy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text('接取委托 (${o.budget} 虚拟币)'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF6366F1),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    // 2. 进行中阶段（创作者创作与交付）
    if (o.isProcessing) {
      if (isCreator) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          child: SafeArea(
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      context.push('/character/new');
                    },
                    icon: const Icon(Icons.edit_note, size: 18),
                    label: const Text('去创作角色'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF6366F1),
                      side: const BorderSide(color: Color(0xFF6366F1)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _actionBusy ? null : _deliverOrder,
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: _actionBusy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('完成交付'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      } else if (isBuyer) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          child: const SafeArea(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.brush, size: 16, color: Color(0xFF6366F1)),
                SizedBox(width: 8),
                Text(
                  '创作者正在根据您的需求用心创作中，请耐心等待',
                  style: TextStyle(fontSize: 13),
                ),
              ],
            ),
          ),
        );
      }
    }

    // 3. 待验收阶段
    if (o.isDelivered) {
      if (isBuyer) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          child: SafeArea(
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _actionBusy ? null : _reviseOrder,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: TavoColors.amber,
                      side: const BorderSide(color: TavoColors.amber),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: const Text('要求修改'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: _actionBusy ? null : _completeOrder,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: const Text('确认验收并通过'),
                  ),
                ),
              ],
            ),
          ),
        );
      } else if (isCreator) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          child: SafeArea(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.hourglass_top, size: 16, color: TavoColors.amber),
                const SizedBox(width: 8),
                Text(
                  '您已完成交付，等待买家验收并结算 ${o.budget} 虚拟币',
                  style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        );
      }
    }

    // 4. 已完成
    if (o.isCompleted) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: scheme.surfaceContainer,
          border: Border(top: BorderSide(color: scheme.outlineVariant)),
        ),
        child: const SafeArea(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.check_circle_rounded, size: 16, color: Color(0xFF10B981)),
              SizedBox(width: 8),
              Text(
                '委托已顺利完成交付并结清款项',
                style: TextStyle(fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return null;
  }

  Widget _buildAvatar(ColorScheme scheme, String? url, String fallbackChar) {
    if (url != null && url.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 40,
          height: 40,
          child: CachedAppImage(
            path: url,
            fit: BoxFit.cover,
            fallback: _fallbackAvatar(scheme, fallbackChar),
          ),
        ),
      );
    }
    return _fallbackAvatar(scheme, fallbackChar);
  }

  Widget _fallbackAvatar(ColorScheme scheme, String char) {
    final c = char.trim().isEmpty ? '?' : char.trim().characters.first;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outlineVariant),
      ),
      alignment: Alignment.center,
      child: Text(
        c,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: scheme.onSurface,
        ),
      ),
    );
  }

  String _twoDigits(int n) => n >= 10 ? '$n' : '0$n';
}
