import 'dart:ui';
import 'package:flutter/material.dart';
import '../desktop_theme.dart';

/// 桌面右键菜单项配置
class DesktopContextMenuItem {
  final String title;
  final IconData? icon;
  final String? shortcut;
  final bool isDestructive;
  final bool isDivider;
  final VoidCallback? onTap;

  const DesktopContextMenuItem({
    required this.title,
    this.icon,
    this.shortcut,
    this.isDestructive = false,
    this.isDivider = false,
    this.onTap,
  });

  const DesktopContextMenuItem.divider()
      : title = '',
        icon = null,
        shortcut = null,
        isDestructive = false,
        isDivider = true,
        onTap = null;
}

/// 弹出桌面级上下文菜单
Future<void> showDesktopContextMenu({
  required BuildContext context,
  required Offset position,
  required List<DesktopContextMenuItem> items,
  double width = 220,
}) {
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'DesktopContextMenu',
    barrierColor: Colors.transparent,
    transitionDuration: DesktopTokens.durationFast,
    pageBuilder: (ctx, anim, secondaryAnim) {
      final size = MediaQuery.of(ctx).size;
      final isDark = Theme.of(ctx).brightness == Brightness.dark;

      // 防止菜单超出屏幕右侧或下边界
      final left = (position.dx + width > size.width - 16)
          ? size.width - width - 16
          : position.dx;
      final double estimatedHeight = items.length * 36.0 + 16.0;
      final top = (position.dy + estimatedHeight > size.height - 16)
          ? size.height - estimatedHeight - 16
          : position.dy;

      return Stack(
        children: [
          Positioned(
            left: left.clamp(8.0, size.width - width - 8.0),
            top: top.clamp(8.0, size.height - estimatedHeight - 8.0),
            child: Material(
              color: Colors.transparent,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(DesktopTokens.radiusM),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                  child: Container(
                    width: width,
                    padding: const EdgeInsets.symmetric(
                      vertical: DesktopTokens.space6,
                      horizontal: DesktopTokens.space4,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1E222B).withValues(alpha: 0.92)
                          : Colors.white.withValues(alpha: 0.95),
                      borderRadius:
                          BorderRadius.circular(DesktopTokens.radiusM),
                      border: Border.all(
                        color: DesktopTheme.borderColor(ctx),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.12),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: items.map((item) {
                        if (item.isDivider) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: DesktopTokens.space4,
                            ),
                            child: Divider(
                              height: 1,
                              thickness: 1,
                              color: DesktopTheme.borderColor(ctx),
                            ),
                          );
                        }

                        final textColor = item.isDestructive
                            ? DesktopTokens.statusDanger
                            : (isDark ? Colors.white : Colors.black87);

                        return Material(
                          color: Colors.transparent,
                          borderRadius:
                              BorderRadius.circular(DesktopTokens.radiusS),
                          child: InkWell(
                            borderRadius:
                                BorderRadius.circular(DesktopTokens.radiusS),
                            hoverColor: isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.black.withValues(alpha: 0.05),
                            onTap: () {
                              Navigator.of(ctx).pop();
                              item.onTap?.call();
                            },
                            child: Container(
                              height: 32,
                              padding: const EdgeInsets.symmetric(
                                horizontal: DesktopTokens.space8,
                              ),
                              child: Row(
                                children: [
                                  if (item.icon != null) ...[
                                    Icon(
                                      item.icon,
                                      size: 16,
                                      color: textColor.withValues(
                                          alpha: item.isDestructive ? 1.0 : 0.75),
                                    ),
                                    const SizedBox(width: DesktopTokens.space8),
                                  ],
                                  Expanded(
                                    child: Text(
                                      item.title,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                        color: textColor,
                                      ),
                                    ),
                                  ),
                                  if (item.shortcut != null)
                                    Text(
                                      item.shortcut!,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: isDark
                                            ? Colors.white38
                                            : Colors.black38,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
    transitionBuilder: (ctx, anim, secondaryAnim, child) {
      return FadeTransition(
        opacity: CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
        ),
        child: child,
      );
    },
  );
}
