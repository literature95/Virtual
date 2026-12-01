import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/order_api_service.dart';
import '../../theme/tavo_brand.dart';
import '../../utils/toast_util.dart';

/// 虚拟币钱包页面
///
/// 展示用户的虚拟币总资产、可用余额、委托托管冻结资金，
/// 并提供充值说明、托管安全保障解释以及发单/接单资金流转入口。
class WalletPage extends StatefulWidget {
  const WalletPage({super.key});

  @override
  State<WalletPage> createState() => _WalletPageState();
}

class _WalletPageState extends State<WalletPage> {
  bool _loading = false;

  Future<void> _refreshWallet() async {
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn || auth.token == null) return;

    setState(() => _loading = true);
    try {
      final backend = context.read<SettingsProvider>().backendBaseUrl;
      final wallet = await OrderApiService().getWallet(
        backend,
        token: auth.token!,
      );
      auth.updateBalance(wallet.coinBalance, wallet.coinFrozen);
    } catch (e) {
      if (mounted) {
        ToastUtil.error(context, '刷新钱包失败：$e');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showRechargeDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.monetization_on_outlined, color: TavoColors.amber),
            SizedBox(width: 8),
            Text('虚拟币充值'),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '在线在线支付与充值渠道正在接入中，敬请期待！',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 12),
            Text('💡 虚拟币获取小贴士：\n'
                '1. 新用户完成注册即可自动获赠 100 虚拟币体验金；\n'
                '2. 您可以前往「委托广场」接取其他用户的角色卡定制需求，创作交付后即可赚取丰厚虚拟币酬劳；\n'
                '3. 发布委托时的托管资金在取消订单时将 100% 全额原路退回可用余额。'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('我知道了'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.push('/orders');
            },
            style: FilledButton.styleFrom(backgroundColor: TavoColors.amber),
            child: const Text('前往接单大厅'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final auth = context.watch<AuthProvider>();
    final isLoggedIn = auth.isLoggedIn;
    final user = auth.user;

    final balance = user?.coinBalance ?? 0;
    final frozen = user?.coinFrozen ?? 0;
    final total = balance + frozen;

    return Scaffold(
      appBar: AppBar(
        title: const Text('我的钱包 · 虚拟币'),
        actions: [
          if (isLoggedIn)
            IconButton(
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded),
              tooltip: '刷新余额',
              onPressed: _loading ? null : _refreshWallet,
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshWallet,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            // ── 1. 资产总览卡片 ──
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFF2E2210),
                    Color(0xFF1E1724),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: TavoColors.amber.withValues(alpha: 0.3)),
                boxShadow: [
                  BoxShadow(
                    color: TavoColors.amber.withValues(alpha: 0.1),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: TavoColors.amber.withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.account_balance_wallet,
                              color: TavoColors.amber,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            '虚拟币总资产',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFE5D5BA),
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: TavoColors.amber.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: TavoColors.amber.withValues(alpha: 0.3),
                          ),
                        ),
                        child: const Text(
                          '平台资金托管保障',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: TavoColors.amber,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    isLoggedIn ? '$total' : '--',
                    style: const TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w900,
                      color: TavoColors.amber,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '可用余额',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFFB0A8BA),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isLoggedIn ? '$balance 币' : '未登录',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 32,
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '委托托管中',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFFB0A8BA),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isLoggedIn ? '$frozen 币' : '未登录',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFFFB300),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // ── 2. 快捷操作按键 ──
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _showRechargeDialog,
                    icon: const Icon(Icons.add_card, size: 18),
                    label: const Text('充值虚拟币'),
                    style: FilledButton.styleFrom(
                      backgroundColor: TavoColors.amber,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      if (!isLoggedIn) {
                        context.push('/login');
                      } else {
                        context.push('/orders/create');
                      }
                    },
                    icon: const Icon(Icons.edit_note, size: 18),
                    label: const Text('发布委托'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: TavoColors.violet,
                      side: const BorderSide(color: TavoColors.violet),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // ── 3. 资金托管保障机制说明 ──
            Text(
              '虚拟币与资金托管机制',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Column(
                children: [
                  _flowStep(
                    scheme: scheme,
                    icon: Icons.shield_outlined,
                    iconColor: const Color(0xFF6366F1),
                    title: '1. 安全托管与预算预扣',
                    desc: '买家发布定制需求时，对应预算从可用余额冻结进平台托管池，资金透明有保障。',
                  ),
                  const Divider(height: 20),
                  _flowStep(
                    scheme: scheme,
                    icon: Icons.brush_outlined,
                    iconColor: TavoColors.violet,
                    title: '2. 创作者接单并定制',
                    desc: '创作者在广场接单后潜心进行角色卡、世界观及立绘创作，进度随时可查。',
                  ),
                  const Divider(height: 20),
                  _flowStep(
                    scheme: scheme,
                    icon: Icons.verified_outlined,
                    iconColor: const Color(0xFF10B981),
                    title: '3. 满意验收正式结算',
                    desc: '成果交付后买家进行验收试聊，满意并确认验收后，托管资金即时划转至创作者账户。',
                  ),
                  const Divider(height: 20),
                  _flowStep(
                    scheme: scheme,
                    icon: Icons.replay_outlined,
                    iconColor: TavoColors.coral,
                    title: '4. 无忧退款保障',
                    desc: '若订单在待接单时主动取消或创作者无法履约，冻结款全额 100% 原路退回可用余额。',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // ── 4. 委托明细入口 ──
            Material(
              color: scheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: scheme.outlineVariant),
              ),
              child: ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: TavoColors.violet.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.assignment_outlined,
                    color: TavoColors.violet,
                    size: 20,
                  ),
                ),
                title: const Text('我的委托与资金明细'),
                subtitle: const Text('查看所有发单、接单、交付记录与资金流向'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  if (!isLoggedIn) {
                    context.push('/login');
                  } else {
                    context.push('/orders');
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _flowStep({
    required ColorScheme scheme,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String desc,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: iconColor, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                desc,
                style: TextStyle(
                  fontSize: 12,
                  color: scheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
