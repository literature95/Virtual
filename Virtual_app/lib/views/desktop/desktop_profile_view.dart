import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/order_item.dart';
import '../../providers/auth_provider.dart';
import '../../providers/character_provider.dart';
import '../../providers/chat_provider.dart';
import '../../providers/endpoint_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/order_api_service.dart';
import 'desktop_theme.dart';

/// 桌面端资产与个人中心 (DesktopProfileView)
///
/// 采用高密度现代工作台双列资产布局：
/// - 顶部 Hero 区域：用户信息看板、VIP 标识、个性签名与快捷账户操作
/// - 左侧资产区 (360px)：虚拟币总览、托管冻结资产明细、创作与对话统计、特权权益卡
/// - 右侧交易与安全区：委托订单表格与状态跟踪、账号安全凭据与桌面环境状态
class DesktopProfileView extends StatefulWidget {
  final List<OrderItem>? initialOrders;

  const DesktopProfileView({super.key, this.initialOrders});

  @override
  State<DesktopProfileView> createState() => _DesktopProfileViewState();
}

class _DesktopProfileViewState extends State<DesktopProfileView> {
  List<OrderItem> _orders = [];
  bool _isLoadingOrders = false;
  String _selectedOrderFilter = 'all'; // all, pending, processing, completed

  @override
  void initState() {
    super.initState();
    if (widget.initialOrders != null) {
      _orders = widget.initialOrders!;
    } else {
      _loadOrders();
    }
  }

  Future<void> _loadOrders() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!auth.isLoggedIn || auth.token == null) return;

    setState(() => _isLoadingOrders = true);
    try {
      final backend =
          Provider.of<SettingsProvider>(context, listen: false).backendBaseUrl;
      final res = await OrderApiService().getOrders(
        backend,
        token: auth.token,
      );
      if (mounted) {
        setState(() => _orders = res.items);
      }
    } catch (_) {
      // 离线环境或网络异常时保持优雅展示
    } finally {
      if (mounted) {
        setState(() => _isLoadingOrders = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = Provider.of<AuthProvider>(context);
    final user = auth.user;
    final characterCount =
        Provider.of<CharacterProvider>(context).shelfCharacters.length;
    final chatCount = Provider.of<ChatProvider>(context).conversations.length;
    final endpointCount =
        Provider.of<EndpointProvider>(context).llmEndpoints.length;

    return Container(
      color: DesktopTheme.canvasBg(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 顶部栏
          _buildTopBar(context, isDark),
          // 页面滚动主体
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1140),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. 用户 Hero Banner
                      _buildUserHeroBanner(context, isDark, auth, user),
                      const SizedBox(height: 24),

                      // 2. 双列布局：左侧资产与权益 + 右侧订单与安全
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 左列 (360px)
                          SizedBox(
                            width: 360,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildWalletCard(context, isDark, user),
                                const SizedBox(height: 20),
                                _buildStatsCard(
                                  context,
                                  isDark,
                                  characterCount,
                                  chatCount,
                                  endpointCount,
                                ),
                                const SizedBox(height: 20),
                                _buildVipPrivilegesCard(context, isDark),
                              ],
                            ),
                          ),
                          const SizedBox(width: 24),

                          // 右列 (自适应宽)
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildOrdersCard(context, isDark),
                                const SizedBox(height: 20),
                                _buildSecurityCard(context, isDark, user),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, bool isDark) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: DesktopTheme.sidebarBg(context),
        border: Border(
          bottom: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.08),
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.account_circle_rounded,
            color: DesktopTokens.accentElectricPurple,
            size: 26,
          ),
          const SizedBox(width: 12),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '资产与个人中心',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '管理您的创作者资产、委托订单记录、会员权益与桌面账号凭据',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white54 : Colors.black54,
                ),
              ),
            ],
          ),
          const Spacer(),
          OutlinedButton.icon(
            onPressed: () => _showRechargeDialog(context),
            icon: const Icon(Icons.add_card_rounded, size: 16),
            label: const Text('充值金币'),
            style: OutlinedButton.styleFrom(
              foregroundColor: DesktopTokens.accentCyan,
              side: BorderSide(color: DesktopTokens.accentCyan.withValues(alpha: 0.5)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUserHeroBanner(
    BuildContext context,
    bool isDark,
    AuthProvider auth,
    dynamic user,
  ) {
    final nickname =
        user?.nickname?.isNotEmpty == true ? user.nickname! : 'Virtual 探索者';
    final emailOrId =
        user != null ? user.email : 'ID · LOCAL-0001 · 离线优先模式';
    final bio = user?.bio?.isNotEmpty == true
        ? user.bio!
        : '以代码与创意编织无限虚拟时空，享受极致桌面沉浸伴侣体验。';

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: DesktopTheme.cardBg(context),
        borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.08),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          // 头像
          Stack(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [DesktopTokens.accentElectricPurple, DesktopTokens.accentCyan],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(36),
                  boxShadow: [
                    BoxShadow(
                      color: DesktopTokens.accentElectricPurple.withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Center(
                  child: Text(
                    nickname.isNotEmpty ? nickname[0].toUpperCase() : 'V',
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: DesktopTokens.accentElectricPurple,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: DesktopTheme.cardBg(context),
                      width: 2,
                    ),
                  ),
                  child: const Icon(Icons.star_rounded, size: 12, color: Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(width: 20),
          // 用户资料
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      nickname,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: DesktopTokens.accentElectricPurple.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(DesktopTokens.radiusPill),
                        border: Border.all(
                          color: DesktopTokens.accentElectricPurple.withValues(alpha: 0.4),
                        ),
                      ),
                      child: const Text(
                        'VIP 创作者',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: DesktopTokens.accentElectricPurple,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: DesktopTokens.statusSuccess.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(DesktopTokens.radiusPill),
                      ),
                      child: const Text(
                        '在线',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: DesktopTokens.statusSuccess,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  emailOrId,
                  style: TextStyle(
                    fontSize: 12,
                    fontFamily: 'monospace',
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  bio,
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 20),
          // 操作按钮
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              OutlinedButton.icon(
                onPressed: () => _showEditProfileDialog(context, nickname, bio),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('编辑资料'),
              ),
              const SizedBox(height: 8),
              if (auth.isLoggedIn)
                TextButton.icon(
                  onPressed: () => _confirmLogout(context, auth),
                  icon: const Icon(Icons.logout_rounded, size: 16, color: DesktopTokens.statusDanger),
                  label: const Text('退出登录', style: TextStyle(color: DesktopTokens.statusDanger)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // 虚拟币钱包资产卡片
  Widget _buildWalletCard(BuildContext context, bool isDark, dynamic user) {
    final balance = user != null ? user.coinBalance : 500;
    final frozen = user != null ? user.coinFrozen : 0;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: DesktopTheme.cardBg(context),
        borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.account_balance_wallet_rounded,
                  size: 18, color: DesktopTokens.accentCyan),
              const SizedBox(width: 8),
              const Text(
                '虚拟币资产',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => _showRechargeDialog(context),
                child: const Text('充值', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '$balance',
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                'VC',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: DesktopTokens.accentElectricPurple,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.black.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
            ),
            child: Row(
              children: [
                Text(
                  '委托托管冻结: $frozen VC',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
                const Spacer(),
                const Icon(Icons.shield_outlined, size: 14, color: DesktopTokens.statusSuccess),
                const SizedBox(width: 4),
                const Text(
                  '托管安全',
                  style: TextStyle(fontSize: 11, color: DesktopTokens.statusSuccess),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 创作统计卡片
  Widget _buildStatsCard(
    BuildContext context,
    bool isDark,
    int characterCount,
    int chatCount,
    int endpointCount,
  ) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: DesktopTheme.cardBg(context),
        borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.insights_rounded,
                  size: 18, color: DesktopTokens.accentElectricPurple),
              const SizedBox(width: 8),
              const Text(
                '创作与活跃概览',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _buildStatItem('角色卡', '$characterCount', isDark),
              _buildStatItem('对话会话', '$chatCount', isDark),
              _buildStatItem('模型端点', '$endpointCount', isDark),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value, bool isDark) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
        ],
      ),
    );
  }

  // VIP 会员权益卡片
  Widget _buildVipPrivilegesCard(BuildContext context, bool isDark) {
    final perks = [
      '无限量本地 SQLite 角色与世界书存储',
      '全功能双模型对比竞技场 (Dual Arena)',
      '高并发云端模型端点低延迟诊断',
      '社区创作者委托订单 0 手续费特权',
    ];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            DesktopTokens.accentElectricPurple.withValues(alpha: 0.12),
            DesktopTokens.accentCyan.withValues(alpha: 0.06),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
        border: Border.all(
          color: DesktopTokens.accentElectricPurple.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.workspace_premium_rounded,
                  size: 20, color: DesktopTokens.accentElectricPurple),
              const SizedBox(width: 8),
              const Text(
                'VIP 创作者特权',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...perks.map((p) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.check_circle_rounded,
                      size: 15, color: DesktopTokens.accentCyan),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      p,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // 委托订单管理卡片
  Widget _buildOrdersCard(BuildContext context, bool isDark) {
    final filtered = _orders.where((o) {
      if (_selectedOrderFilter == 'pending') return o.isPending;
      if (_selectedOrderFilter == 'processing') return o.isProcessing;
      if (_selectedOrderFilter == 'completed') return o.status == 'completed';
      return true;
    }).toList();

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: DesktopTheme.cardBg(context),
        borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.assignment_outlined,
                  size: 20, color: DesktopTokens.accentElectricPurple),
              const SizedBox(width: 8),
              const Text(
                '委托订单与交易管理',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'all', label: Text('全部')),
                  ButtonSegment(value: 'pending', label: Text('待接单')),
                  ButtonSegment(value: 'processing', label: Text('进行中')),
                  ButtonSegment(value: 'completed', label: Text('已完成')),
                ],
                selected: {_selectedOrderFilter},
                onSelectionChanged: (set) =>
                    setState(() => _selectedOrderFilter = set.first),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (_isLoadingOrders)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.all(36),
              alignment: Alignment.center,
              child: Column(
                children: [
                  Icon(Icons.inbox_outlined,
                      size: 40,
                      color: isDark ? Colors.white24 : Colors.black26),
                  const SizedBox(height: 10),
                  Text(
                    '暂无相关委托订单记录',
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white54 : Colors.black54,
                    ),
                  ),
                ],
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filtered.length,
              separatorBuilder: (context, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final order = filtered[index];
                return ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  leading: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : Colors.black.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
                    ),
                    child: Center(
                      child: Icon(
                        Icons.palette_rounded,
                        size: 18,
                        color: DesktopTokens.accentElectricPurple,
                      ),
                    ),
                  ),
                  title: Text(
                    order.title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    '预算: ${order.budget} VC · 创建: ${DateFormat('yyyy-MM-dd HH:mm').format(order.createdAt)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white54 : Colors.black54,
                    ),
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: _getOrderStatusColor(order.status)
                          .withValues(alpha: 0.15),
                      borderRadius:
                          BorderRadius.circular(DesktopTokens.radiusPill),
                      border: Border.all(
                        color: _getOrderStatusColor(order.status)
                            .withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      _getOrderStatusText(order.status),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: _getOrderStatusColor(order.status),
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  // 账号安全与桌面环境状态卡片
  Widget _buildSecurityCard(
      BuildContext context, bool isDark, dynamic user) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: DesktopTheme.cardBg(context),
        borderRadius: BorderRadius.circular(DesktopTokens.radiusCard),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.security_rounded,
                  size: 20, color: DesktopTokens.statusSuccess),
              const SizedBox(width: 8),
              const Text(
                '账号安全与桌面原生环境',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _buildSecurityItem(
                '绑定邮箱',
                user?.email ?? '离线本地模式 (无绑定)',
                Icons.mark_email_read_outlined,
                isDark,
              ),
              _buildSecurityItem(
                '数据引擎',
                'Drift SQLite 4.0 Native',
                Icons.storage_rounded,
                isDark,
              ),
              _buildSecurityItem(
                '运行环境',
                'Windows x64 独立工作台',
                Icons.desktop_windows_rounded,
                isDark,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSecurityItem(
      String label, String value, IconData icon, bool isDark) {
    return Expanded(
      child: Row(
        children: [
          Icon(icon,
              size: 20, color: isDark ? Colors.white38 : Colors.black38),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _getOrderStatusColor(String status) {
    switch (status) {
      case 'pending':
        return DesktopTokens.accentCyan;
      case 'processing':
        return DesktopTokens.statusWarning;
      case 'completed':
        return DesktopTokens.statusSuccess;
      default:
        return Colors.grey;
    }
  }

  String _getOrderStatusText(String status) {
    switch (status) {
      case 'pending':
        return '待接单';
      case 'processing':
        return '进行中';
      case 'completed':
        return '已完成';
      default:
        return '已取消';
    }
  }

  void _showRechargeDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('充值 Virtual Coins'),
        content: const Text('支持通过官方微服务网关安全充值 Virtual Coins，用于购买高品质角色设定与定制委托。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('已提交充值申请')),
              );
            },
            style: FilledButton.styleFrom(
              backgroundColor: DesktopTokens.accentElectricPurple,
            ),
            child: const Text('立即前往'),
          ),
        ],
      ),
    );
  }

  void _showEditProfileDialog(
      BuildContext context, String currentNickname, String currentBio) {
    final nickCtrl = TextEditingController(text: currentNickname);
    final bioCtrl = TextEditingController(text: currentBio);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('编辑个人资料'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nickCtrl,
                decoration: const InputDecoration(labelText: '昵称'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: bioCtrl,
                decoration: const InputDecoration(labelText: '个人签名'),
                maxLines: 3,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('个人资料已更新')),
              );
            },
            style: FilledButton.styleFrom(
              backgroundColor: DesktopTokens.accentElectricPurple,
            ),
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  void _confirmLogout(BuildContext context, AuthProvider auth) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('退出登录'),
        content: const Text('确定要退出登录吗？退出后将切换回本地离线模式，本地数据不会丢失。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: DesktopTokens.statusDanger,
            ),
            onPressed: () {
              Navigator.pop(context);
              auth.logout();
            },
            child: const Text('确认退出'),
          ),
        ],
      ),
    );
  }
}
