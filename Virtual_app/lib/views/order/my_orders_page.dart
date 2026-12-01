import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../models/order_item.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/order_api_service.dart';
import '../../theme/tavo_brand.dart';
import '../../utils/toast_util.dart';

/// 我的委托列表页（买家视角的全部订单、按状态 Tab 筛选、快速操作与验收）
class MyOrdersPage extends StatefulWidget {
  const MyOrdersPage({super.key});

  @override
  State<MyOrdersPage> createState() => _MyOrdersPageState();
}

class _MyOrdersPageState extends State<MyOrdersPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _apiService = OrderApiService();

  String _roleMode = 'buyer'; // 'buyer' | 'creator' | 'hall'
  List<OrderItem> _orders = [];
  bool _loading = true;
  String? _error;
  String? _actionBusyId;

  // Tabs: 全部, 待接单, 进行中, 待验收, 已完成, 已取消
  static const _tabs = [
    (label: '全部', status: null),
    (label: '待接单', status: 'pending'),
    (label: '进行中', status: 'processing'),
    (label: '待验收', status: 'delivered'),
    (label: '已完成', status: 'completed'),
    (label: '已取消', status: 'cancelled'),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabs.length, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) setState(() {});
    });
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn || auth.token == null) {
      setState(() {
        _loading = false;
        _error = '请先登录';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final backend = context.read<SettingsProvider>().backendBaseUrl;
      final res = await _apiService.getOrders(
        backend,
        token: auth.token,
        mine: _roleMode == 'hall' ? '' : _roleMode,
        status: _roleMode == 'hall' ? 'pending' : null,
        limit: 100,
      );

      if (mounted) {
        setState(() {
          _orders = res.items;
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

  List<OrderItem> _filterOrders(String? status) {
    if (status == null) return _orders;
    return _orders.where((o) => o.status == status).toList();
  }

  Future<void> _cancelOrder(OrderItem order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('取消委托'),
        content: Text(
          '确定要取消这笔委托吗？\n托管的 ${order.budget} 虚拟币将全额原路退还至您的可用余额。',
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

    setState(() => _actionBusyId = order.id);
    try {
      final backend = context.read<SettingsProvider>().backendBaseUrl;
      final auth = context.read<AuthProvider>();
      final res = await _apiService.cancelOrder(
        backend,
        order.id,
        token: auth.token!,
      );
      auth.updateBalance(res.myCoinBalance, res.myCoinFrozen);
      _load();
      if (mounted) ToastUtil.success(context, '委托已取消，资金已退还');
    } on OrderException catch (e) {
      if (mounted) ToastUtil.error(context, e.message);
    } catch (_) {
      if (mounted) ToastUtil.error(context, '操作失败，请重试');
    } finally {
      if (mounted) setState(() => _actionBusyId = null);
    }
  }

  Future<void> _completeOrder(OrderItem order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认验收通过'),
        content: Text(
          '验收通过后，托管的 ${order.budget} 虚拟币将全额结算给创作者，订单完成。\n\n请确认您对交付成品满意。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('暂不验收'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
            child: const Text('确认通过'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _actionBusyId = order.id);
    try {
      final backend = context.read<SettingsProvider>().backendBaseUrl;
      final auth = context.read<AuthProvider>();
      final res = await _apiService.completeOrder(
        backend,
        order.id,
        token: auth.token!,
      );
      auth.updateBalance(res.myCoinBalance, res.myCoinFrozen);
      _load();
      if (mounted) ToastUtil.success(context, '验收完成！款项已结算给创作者');
    } on OrderException catch (e) {
      if (mounted) ToastUtil.error(context, e.message);
    } catch (_) {
      if (mounted) ToastUtil.error(context, '操作失败，请重试');
    } finally {
      if (mounted) setState(() => _actionBusyId = null);
    }
  }

  Future<void> _reviseOrder(OrderItem order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('要求创作者修改'),
        content: const Text(
          '要求修改后，委托将退回「进行中」状态，托管资金保持冻结，创作者将根据您的意见调整交付。',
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

    setState(() => _actionBusyId = order.id);
    try {
      final backend = context.read<SettingsProvider>().backendBaseUrl;
      final auth = context.read<AuthProvider>();
      final res = await _apiService.reviseOrder(
        backend,
        order.id,
        token: auth.token!,
      );
      auth.updateBalance(res.myCoinBalance, res.myCoinFrozen);
      _load();
      if (mounted) ToastUtil.info(context, '已通知创作者重新修改调整');
    } on OrderException catch (e) {
      if (mounted) ToastUtil.error(context, e.message);
    } catch (_) {
      if (mounted) ToastUtil.error(context, '操作失败，请重试');
    } finally {
      if (mounted) setState(() => _actionBusyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      appBar: AppBar(
        title: PopupMenuButton<String>(
          initialValue: _roleMode,
          tooltip: '切换委托视图',
          onSelected: (m) {
            if (_roleMode != m) {
              setState(() => _roleMode = m);
              _load();
            }
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _roleMode == 'buyer'
                    ? '我发起的委托'
                    : _roleMode == 'creator'
                        ? '我承接的委托'
                        : '委托广场 (待接单)',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.arrow_drop_down, size: 20),
            ],
          ),
          itemBuilder: (ctx) => const [
            PopupMenuItem(value: 'buyer', child: Text('我发起的委托')),
            PopupMenuItem(value: 'creator', child: Text('我承接的委托')),
            PopupMenuItem(value: 'hall', child: Text('委托广场 (可接单)')),
          ],
        ),
        centerTitle: true,
        leading: BackButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/profile');
            }
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline, size: 22),
            tooltip: '发布委托',
            onPressed: () async {
              final created = await context.push<bool>('/orders/create');
              if (created == true) _load();
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          indicatorColor: TavoColors.violet,
          labelColor: scheme.onSurface,
          unselectedLabelColor: scheme.onSurfaceVariant,
          tabs: _tabs.map((t) => Tab(text: t.label)).toList(),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final created = await context.push<bool>('/orders/create');
          if (created == true) _load();
        },
        backgroundColor: TavoColors.violet,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text(
          '发布新委托',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      body: !auth.isLoggedIn
          ? _buildGuestPrompt(scheme)
          : TabBarView(
              controller: _tabController,
              children: _tabs.map((t) {
                final list = _filterOrders(t.status);
                return _buildOrderListView(scheme, list, t.label);
              }).toList(),
            ),
    );
  }

  Widget _buildGuestPrompt(ColorScheme scheme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline, size: 48, color: TavoColors.violet),
            const SizedBox(height: 14),
            Text(
              '登录后查看我的委托',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '管理您发布的角色定制需求与资金托管结算',
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () => context.push('/login'),
              style: FilledButton.styleFrom(
                backgroundColor: TavoColors.violet,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
              ),
              child: const Text('立即登录'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOrderListView(
    ColorScheme scheme,
    List<OrderItem> list,
    String tabLabel,
  ) {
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
              Icon(Icons.error_outline, size: 40, color: scheme.error),
              const SizedBox(height: 10),
              Text('加载失败：$_error', style: TextStyle(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 14),
              OutlinedButton(onPressed: _load, child: const Text('重试')),
            ],
          ),
        ),
      );
    }

    if (list.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(32),
          children: [
            const SizedBox(height: 60),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.assignment_outlined,
                    size: 52,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '暂无$tabLabel委托',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '发布您的定制需求，让创作者在 Web 创作者广场为您接单创作',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.tonalIcon(
                    onPressed: () async {
                      final created =
                          await context.push<bool>('/orders/create');
                      if (created == true) _load();
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('发布委托'),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final order = list[index];
          return _buildOrderCard(scheme, order);
        },
      ),
    );
  }

  Widget _buildOrderCard(ColorScheme scheme, OrderItem o) {
    final isBusy = _actionBusyId == o.id;

    return InkWell(
      onTap: () async {
        await context.push('/orders/${o.id}');
        _load();
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: o.isDelivered
                ? TavoColors.violet.withValues(alpha: 0.5)
                : scheme.outlineVariant,
          ),
          boxShadow: o.isDelivered
              ? [
                  BoxShadow(
                    color: TavoColors.violet.withValues(alpha: 0.15),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 顶栏：状态徽标 + 分级 + 预算
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: o.statusColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: o.statusColor.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(o.statusIcon, size: 13, color: o.statusColor),
                      const SizedBox(width: 4),
                      Text(
                        o.statusLabel,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: o.statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
                if (o.isR18) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: TavoColors.coral.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: const Text(
                      'R18',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: TavoColors.coral,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.toll_outlined,
                        size: 15, color: TavoColors.amber),
                    const SizedBox(width: 3),
                    Text(
                      '${o.budget} 币',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: TavoColors.amber,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),

            // 标题
            Text(
              o.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 5),

            // 描述
            Text(
              o.description.isNotEmpty ? o.description : '（买家未填写详细描述）',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),

            // 底部辅助标签与创作者信息
            Row(
              children: [
                if (o.targetModel != null && o.targetModel!.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      o.targetModel!,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    o.creator != null
                        ? '创作者：${o.creator!.name ?? "已接单"}'
                        : '等待接单中...',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: o.creator != null
                          ? scheme.onSurface
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Text(
                  _timeFormat(o.createdAt),
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),

            // 操作栏（快捷按钮）
            if (o.isPending || o.isDelivered || (_roleMode == 'creator' && o.isProcessing)) ...[
              const SizedBox(height: 12),
              Divider(
                height: 1,
                color: scheme.outlineVariant.withValues(alpha: 0.5),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (o.isPending) ...[
                    if (_roleMode == 'buyer')
                      OutlinedButton(
                        onPressed: isBusy ? null : () => _cancelOrder(o),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: TavoColors.coral,
                          side: const BorderSide(color: TavoColors.coral),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 6),
                          visualDensity: VisualDensity.compact,
                        ),
                        child: isBusy
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('取消委托'),
                      )
                    else
                      FilledButton.icon(
                        onPressed: () async {
                          await context.push('/orders/${o.id}');
                          _load();
                        },
                        icon: const Icon(Icons.handshake_outlined, size: 14),
                        label: Text('接单 (${o.budget}币)'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF6366F1),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 6),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                  ],
                  if (_roleMode == 'creator' && o.isProcessing) ...[
                    OutlinedButton.icon(
                      onPressed: () => context.push('/character/new'),
                      icon: const Icon(Icons.edit_note, size: 14),
                      label: const Text('去创作'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF6366F1),
                        side: const BorderSide(color: Color(0xFF6366F1)),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: () async {
                        await context.push('/orders/${o.id}');
                        _load();
                      },
                      icon: const Icon(Icons.send_rounded, size: 14),
                      label: const Text('去交付'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF10B981),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ],
                  if (o.isDelivered) ...[
                    if (_roleMode == 'buyer') ...[
                      OutlinedButton(
                        onPressed: isBusy ? null : () => _reviseOrder(o),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: TavoColors.amber,
                          side: const BorderSide(color: TavoColors.amber),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 6),
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const Text('要求修改'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: isBusy ? null : () => _completeOrder(o),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 6),
                          visualDensity: VisualDensity.compact,
                        ),
                        child: isBusy
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('验收通过'),
                      ),
                    ] else ...[
                      const Text(
                        '已交付，待买家验收',
                        style: TextStyle(fontSize: 12, color: TavoColors.violet),
                      ),
                    ],
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _timeFormat(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    if (diff.inHours < 24) return '${diff.inHours}小时前';
    if (diff.inDays < 30) return '${diff.inDays}天前';
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }
}
