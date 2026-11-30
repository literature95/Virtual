import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/order_api_service.dart';
import '../../theme/tavo_brand.dart';
import '../../utils/toast_util.dart';

/// 发布委托页面（买家预算托管全闭环）
class CreateOrderPage extends StatefulWidget {
  const CreateOrderPage({super.key});

  @override
  State<CreateOrderPage> createState() => _CreateOrderPageState();
}

class _CreateOrderPageState extends State<CreateOrderPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final _targetModelController = TextEditingController();
  final _budgetController = TextEditingController(text: '100');

  final _apiService = OrderApiService();
  bool _isR18 = false;
  bool _submitting = false;

  static const List<int> _presetBudgets = [50, 100, 200, 500, 1000];

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _targetModelController.dispose();
    _budgetController.dispose();
    super.dispose();
  }

  int get _parsedBudget => int.tryParse(_budgetController.text.trim()) ?? 0;

  Future<void> _submit() async {
    final auth = context.read<AuthProvider>();
    if (!auth.isLoggedIn || auth.token == null) {
      ToastUtil.warning(context, '请先登录后再发布委托');
      context.push('/login');
      return;
    }

    if (!_formKey.currentState!.validate()) return;

    final budget = _parsedBudget;
    final currentBalance = auth.user?.coinBalance ?? 0;
    if (budget > currentBalance) {
      ToastUtil.error(
        context,
        '可用虚拟币不足（当前：$currentBalance 币，所需：$budget 币）',
      );
      return;
    }

    setState(() => _submitting = true);

    try {
      final backend = context.read<SettingsProvider>().backendBaseUrl;
      final res = await _apiService.createOrder(
        backend,
        token: auth.token!,
        title: _titleController.text.trim(),
        description: _descController.text.trim(),
        budget: budget,
        targetModel: _targetModelController.text.trim(),
        isR18: _isR18,
      );

      // 更新本地余额
      auth.updateBalance(res.myCoinBalance, res.myCoinFrozen);

      if (mounted) {
        ToastUtil.success(context, '委托发布成功！已扣除 $budget 币进入平台托管');
        context.pop(true);
      }
    } on OrderException catch (e) {
      if (mounted) {
        if (e.statusCode == 402) {
          final cur = e.extra?['coinBalance'] ?? currentBalance;
          final req = e.extra?['required'] ?? budget;
          ToastUtil.error(context, '余额不足：当前可用 $cur 币，需 $req 币');
        } else {
          ToastUtil.error(context, e.message);
        }
      }
    } catch (e) {
      if (mounted) {
        ToastUtil.error(context, '发布失败，请检查网络');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final auth = context.watch<AuthProvider>();
    final balance = auth.user?.coinBalance ?? 0;
    final frozen = auth.user?.coinFrozen ?? 0;
    final budget = _parsedBudget;
    final isInsufficient = budget > balance;

    return Scaffold(
      appBar: AppBar(
        title: const Text('发布委托'),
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
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            children: [
              // ── 钱包余额与托管说明卡片 ──
              _buildWalletCard(scheme, balance, frozen),
              const SizedBox(height: 18),

              // ── 委托标题 ──
              _buildSectionTitle(scheme, '委托标题 *', Icons.title_rounded),
              const SizedBox(height: 8),
              TextFormField(
                controller: _titleController,
                maxLength: 100,
                decoration: InputDecoration(
                  hintText: '如：赛博朋克风战姬定制 / 高精度 Live2D 角色',
                  filled: true,
                  fillColor: scheme.surfaceContainerLow,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: scheme.outlineVariant),
                  ),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return '请输入委托标题';
                  if (v.trim().length > 100) return '标题最多 100 字';
                  return null;
                },
              ),
              const SizedBox(height: 12),

              // ── 需求描述 ──
              _buildSectionTitle(scheme, '需求描述 *', Icons.description_outlined),
              const SizedBox(height: 8),
              TextFormField(
                controller: _descController,
                maxLines: 5,
                maxLength: 2000,
                decoration: InputDecoration(
                  hintText:
                      '详细描述外观、性格、发色瞳色、服饰细节、特定格式要求或交付标准...',
                  filled: true,
                  fillColor: scheme.surfaceContainerLow,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: scheme.outlineVariant),
                  ),
                  contentPadding: const EdgeInsets.all(14),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return '请输入需求描述';
                  if (v.trim().length > 2000) return '描述最多 2000 字';
                  return null;
                },
              ),
              const SizedBox(height: 12),

              // ── 目标模型 / 架构 ──
              _buildSectionTitle(scheme, '目标模型 / 框架（选填）', Icons.view_in_ar_outlined),
              const SizedBox(height: 8),
              TextFormField(
                controller: _targetModelController,
                maxLength: 64,
                decoration: InputDecoration(
                  hintText: '如：SDXL / Flux.1 / VRoid / Live2D / 文本角色卡',
                  filled: true,
                  fillColor: scheme.surfaceContainerLow,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: scheme.outlineVariant),
                  ),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
              const SizedBox(height: 12),

              // ── 内容分级（SFW / R18） ──
              _buildSectionTitle(scheme, '内容分级', Icons.verified_user_outlined),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Row(
                  children: [
                    Icon(
                      _isR18 ? Icons.warning_amber_rounded : Icons.lock_outline,
                      color: _isR18 ? TavoColors.coral : scheme.onSurfaceVariant,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isR18 ? 'R18 成人向委托' : 'SFW 全年龄委托',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: _isR18 ? TavoColors.coral : scheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _isR18
                                ? '包含成人向创作内容，创作者端将标注 R18 警示'
                                : '正常全年龄向定制需求',
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _isR18,
                      activeTrackColor: TavoColors.coral.withValues(alpha: 0.5),
                      activeThumbColor: TavoColors.coral,
                      onChanged: (val) => setState(() => _isR18 = val),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // ── 预算设置 ──
              _buildSectionTitle(scheme, '托管预算（虚拟币） *', Icons.monetization_on_outlined),
              const SizedBox(height: 8),
              TextFormField(
                controller: _budgetController,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: '输入预算金额',
                  prefixIcon: const Icon(
                    Icons.toll_outlined,
                    color: TavoColors.amber,
                  ),
                  suffixText: '币',
                  filled: true,
                  fillColor: scheme.surfaceContainerLow,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: isInsufficient ? TavoColors.coral : scheme.outlineVariant,
                    ),
                  ),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  if (n == null || n <= 0) return '预算必须为大于 0 的整数虚拟币';
                  if (n > 100000) return '单次预算不超过 100,000 币';
                  return null;
                },
              ),
              const SizedBox(height: 10),

              // 预算预设快捷选择 Chips
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _presetBudgets.map((amount) {
                  final selected = _parsedBudget == amount;
                  return ChoiceChip(
                    label: Text('$amount 币'),
                    selected: selected,
                    selectedColor: TavoColors.violet.withValues(alpha: 0.25),
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                      color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
                    ),
                    onSelected: (_) {
                      setState(() {
                        _budgetController.text = amount.toString();
                      });
                    },
                  );
                }).toList(),
              ),

              if (isInsufficient) ...[
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: TavoColors.coral.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: TavoColors.coral.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline,
                          size: 16, color: TavoColors.coral),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '当前可用余额不足以支付该预算（缺 ${budget - balance} 币）',
                          style: const TextStyle(
                            fontSize: 12,
                            color: TavoColors.coral,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 28),

              // ── 提交按钮 ──
              SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: _submitting ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: isInsufficient ? null : TavoColors.violet,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.check_circle_outline, size: 18),
                            const SizedBox(width: 8),
                            Text(
                              '确认并全额托管 $budget 币',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWalletCard(ColorScheme scheme, int balance, int frozen) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            TavoColors.violet.withValues(alpha: 0.15),
            scheme.surfaceContainerLow,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.account_balance_wallet_outlined,
                  size: 18, color: TavoColors.violet),
              const SizedBox(width: 6),
              Text(
                '买家资金托管说明',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
              const Spacer(),
              Text(
                '可用 $balance 币  ·  冻结 $frozen 币',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: TavoColors.amber,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '发布委托后，预算将被平台全额托管冻结；只有待创作者交付且您亲自验收满意后，款项才会划转给创作者。在创作者接单前，您可随时取消委托，冻结款全额原路退回可用余额。',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.45,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(ColorScheme scheme, String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 16, color: scheme.primary),
        const SizedBox(width: 6),
        Text(
          title,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
        ),
      ],
    );
  }
}
