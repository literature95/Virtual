import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'desktop_theme.dart';

/// 桌面端次级页面统一托管容器
///
/// 为原本从手机端跳转进来的二级工具页（如预设、正则、插件、以及深链接详情）提供：
/// 1. 标准桌面顶栏（返回按钮 + 面包屑导航 + 大标题 + 动作插槽）
/// 2. 居中限宽或自适应大屏的专业 Cyber Dark 背景舞台
/// 3. 全局 Esc 快捷返回键支持
class DesktopSecondaryPageHost extends StatelessWidget {
  final String title;
  final String? breadcrumb;
  final VoidCallback? onBack;
  final List<Widget>? actions;
  final Widget child;
  final double maxWidth;

  const DesktopSecondaryPageHost({
    super.key,
    required this.title,
    this.breadcrumb,
    this.onBack,
    this.actions,
    required this.child,
    this.maxWidth = 1200,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          _handleBack(context);
        },
      },
      child: Focus(
        autofocus: true,
        child: Container(
          color: DesktopTheme.canvasBg(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 桌面级顶栏导航条
              Container(
                height: 56,
                padding: const EdgeInsets.symmetric(
                  horizontal: DesktopTokens.space20,
                ),
                decoration: BoxDecoration(
                  color: DesktopTheme.activityBarBg(context),
                  border: Border(
                    bottom: BorderSide(
                      color: DesktopTheme.borderColor(context),
                      width: 1,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    // 返回按钮
                    Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(DesktopTokens.radiusS),
                      child: InkWell(
                        borderRadius:
                            BorderRadius.circular(DesktopTokens.radiusS),
                        onTap: () => _handleBack(context),
                        hoverColor: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.black.withValues(alpha: 0.05),
                        child: Container(
                          padding: const EdgeInsets.all(DesktopTokens.space6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.arrow_back_rounded,
                                size: 18,
                                color: isDark ? Colors.white70 : Colors.black87,
                              ),
                              const SizedBox(width: DesktopTokens.space4),
                              Text(
                                '返回',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: isDark ? Colors.white70 : Colors.black87,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: DesktopTokens.space12),

                    // 分割竖线
                    Container(
                      width: 1,
                      height: 18,
                      color: DesktopTheme.borderColor(context),
                    ),
                    const SizedBox(width: DesktopTokens.space12),

                    // 面包屑与标题
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (breadcrumb != null)
                            Text(
                              breadcrumb!,
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark ? Colors.white38 : Colors.black38,
                              ),
                            ),
                          Text(
                            title,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // 右侧自定义动作组
                    if (actions != null) ...actions!,
                  ],
                ),
              ),

              // 主内容舞台
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxWidth),
                    child: Padding(
                      padding: const EdgeInsets.all(DesktopTokens.space16),
                      child: child,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _handleBack(BuildContext context) {
    if (onBack != null) {
      onBack!();
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }
}
