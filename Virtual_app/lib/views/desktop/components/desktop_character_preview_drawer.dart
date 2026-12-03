import 'package:flutter/material.dart';
import '../desktop_theme.dart';

/// 桌面广场角色即时侧滑预览抽屉
class DesktopCharacterPreviewDrawer extends StatelessWidget {
  final String name;
  final String summary;
  final String? avatarUrl;
  final String? greeting;
  final List<String> tags;
  final String? creator;
  final VoidCallback onStartChat;
  final VoidCallback? onAddToLibrary;
  final VoidCallback onClose;

  const DesktopCharacterPreviewDrawer({
    super.key,
    required this.name,
    required this.summary,
    this.avatarUrl,
    this.greeting,
    this.tags = const [],
    this.creator,
    required this.onStartChat,
    this.onAddToLibrary,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: 380,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF161922) : const Color(0xFFF8FAFC),
        border: Border(
          left: BorderSide(
            color: DesktopTheme.borderColor(context),
            width: 1,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.08),
            blurRadius: 24,
            offset: const Offset(-4, 0),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 顶栏：标题与关闭按钮
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(
              horizontal: DesktopTokens.space16,
            ),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: DesktopTheme.borderColor(context),
                  width: 1,
                ),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.person_search_rounded,
                  size: 18,
                  color: DesktopTokens.accentElectricPurple,
                ),
                const SizedBox(width: DesktopTokens.space8),
                Text(
                  '角色详情预览',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  splashRadius: 18,
                  tooltip: '关闭预览 (Esc)',
                  onPressed: onClose,
                ),
              ],
            ),
          ),

          // 中间详情滚动区域
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(DesktopTokens.space20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 立绘或头像封面
                  Center(
                    child: Container(
                      width: 140,
                      height: 180,
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1E222B)
                            : const Color(0xFFE2E8F0),
                        borderRadius:
                            BorderRadius.circular(DesktopTokens.radiusCard),
                        border: Border.all(
                          color: DesktopTheme.borderColor(context),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black
                                .withValues(alpha: isDark ? 0.35 : 0.08),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: avatarUrl != null && avatarUrl!.isNotEmpty
                          ? Image.network(
                              avatarUrl!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => _buildAvatarPlaceholder(),
                            )
                          : _buildAvatarPlaceholder(),
                    ),
                  ),
                  const SizedBox(height: DesktopTokens.space16),

                  // 角色名称与作者
                  Center(
                    child: Column(
                      children: [
                        Text(
                          name,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        if (creator != null && creator!.isNotEmpty) ...[
                          const SizedBox(height: DesktopTokens.space4),
                          Text(
                            '创作者: $creator',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.white54 : Colors.black54,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: DesktopTokens.space12),

                  // 标签列表
                  if (tags.isNotEmpty)
                    Wrap(
                      spacing: DesktopTokens.space6,
                      runSpacing: DesktopTokens.space6,
                      children: tags.map((t) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: DesktopTokens.space8,
                            vertical: DesktopTokens.space2,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF232836)
                                : const Color(0xFFEDF2F7),
                            borderRadius:
                                BorderRadius.circular(DesktopTokens.radiusPill),
                            border: Border.all(
                              color: DesktopTheme.borderColor(context),
                            ),
                          ),
                          child: Text(
                            '#$t',
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark
                                  ? DesktopTokens.accentCyan
                                  : DesktopTokens.accentElectricPurple,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  const SizedBox(height: DesktopTokens.space16),

                  // 角色人设背景介绍
                  _buildSectionTitle('人设简介', isDark),
                  const SizedBox(height: DesktopTokens.space6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(DesktopTokens.space12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1E222B)
                          : const Color(0xFFFFFFFF),
                      borderRadius:
                          BorderRadius.circular(DesktopTokens.radiusM),
                      border: Border.all(
                        color: DesktopTheme.borderColor(context),
                      ),
                    ),
                    child: Text(
                      summary.isNotEmpty ? summary : '暂无详细介绍',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ),
                  const SizedBox(height: DesktopTokens.space16),

                  // 开场白
                  if (greeting != null && greeting!.isNotEmpty) ...[
                    _buildSectionTitle('开场问候语', isDark),
                    const SizedBox(height: DesktopTokens.space6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(DesktopTokens.space12),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1E222B)
                            : const Color(0xFFFFFFFF),
                        borderRadius:
                            BorderRadius.circular(DesktopTokens.radiusM),
                        border: Border.all(
                          color: DesktopTheme.borderColor(context),
                        ),
                      ),
                      child: Text(
                        greeting!,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontStyle: FontStyle.italic,
                          height: 1.5,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // 底栏操作区：立即对话 & 加入角色库
          Container(
            padding: const EdgeInsets.all(DesktopTokens.space16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF12141A) : const Color(0xFFF1F5F9),
              border: Border(
                top: BorderSide(
                  color: DesktopTheme.borderColor(context),
                  width: 1,
                ),
              ),
            ),
            child: Row(
              children: [
                if (onAddToLibrary != null) ...[
                  OutlinedButton.icon(
                    onPressed: onAddToLibrary,
                    icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                    label: const Text('收藏入库'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: DesktopTokens.space12,
                        vertical: DesktopTokens.space12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(DesktopTokens.radiusM),
                      ),
                    ),
                  ),
                  const SizedBox(width: DesktopTokens.space10),
                ],
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: onStartChat,
                    icon: const Icon(Icons.chat_bubble_rounded, size: 16),
                    label: const Text('立即对话'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: DesktopTokens.accentElectricPurple,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        vertical: DesktopTokens.space12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(DesktopTokens.radiusM),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title, bool isDark) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: isDark ? Colors.white38 : Colors.black38,
        letterSpacing: 0.5,
      ),
    );
  }

  Widget _buildAvatarPlaceholder() {
    return Center(
      child: Icon(
        Icons.face_3_rounded,
        size: 56,
        color: Colors.white.withValues(alpha: 0.25),
      ),
    );
  }
}
