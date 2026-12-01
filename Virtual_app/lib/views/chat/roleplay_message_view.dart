import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/design_tokens.dart';

/// 视觉小说 / 沉浸式跑团消息排版渲染组件
///
/// 针对角色扮演与互动小说场景，提供富有表现力的视觉层次：
/// 1. ［角色名］/ ［情境背景］：提取为独立角色身份胶囊徽章（Speaker Badge）
/// 2. “台词对白” / 「台词对白」：翡翠绿加粗强调，角色声音跃然纸上
/// 3. {动作神态} / *动作肢体*：暖琥珀金与微斜体，清晰呈现动作细节
/// 4. （心理独白） / (内心活动)：薰衣草浅紫，细腻表达内心波澜
/// 5. 环境叙事与正文：高可读性行高与字体对比度
/// 6. 代码块：优雅的暗色独立面板与一键复制
class RoleplayMessageView extends StatelessWidget {
  final String content;
  final bool isUser;
  final String? characterName;
  final Color? textColor;
  final double fontSize;
  final bool isBubbleStyle;

  const RoleplayMessageView({
    super.key,
    required this.content,
    this.isUser = false,
    this.characterName,
    this.textColor,
    this.fontSize = 15.0,
    this.isBubbleStyle = true,
  });

  @override
  Widget build(BuildContext context) {
    if (content.trim().isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final defaultColor = textColor ??
        (isBubbleStyle && isUser
            ? theme.colorScheme.onPrimary
            : theme.colorScheme.onSurface);

    // 解析分块：代码块、角色徽章、图文段落
    final blocks = _parseBlocks(content);

    return Column(
      crossAxisAlignment:
          isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < blocks.length; i++) ...[
          if (i > 0) SizedBox(height: blocks[i].type == _BlockType.badge ? 10 : 8),
          _buildBlock(context, blocks[i], isDark, defaultColor),
        ],
      ],
    );
  }

  Widget _buildBlock(
    BuildContext context,
    _Block block,
    bool isDark,
    Color defaultColor,
  ) {
    switch (block.type) {
      case _BlockType.badge:
        return _SpeakerBadge(
          name: block.rawText,
          characterName: characterName,
          isDark: isDark,
        );

      case _BlockType.code:
        return _CodeBlock(code: block.rawText, isDark: isDark);

      case _BlockType.paragraph:
        final spans = _parseRoleplaySpans(block.rawText, isDark, defaultColor);
        return SelectableText.rich(
          TextSpan(children: spans),
          style: TextStyle(
            fontSize: fontSize,
            height: 1.65,
            color: defaultColor,
          ),
        );
    }
  }

  /// 将纯文本解析为逻辑块（角色胶囊、代码块、段落）
  List<_Block> _parseBlocks(String text) {
    final blocks = <_Block>[];
    final lines = text.split('\n');
    final paragraphBuffer = StringBuffer();
    bool insideCode = false;
    final codeBuffer = StringBuffer();

    void flushParagraph() {
      final p = paragraphBuffer.toString().trim();
      if (p.isNotEmpty) {
        blocks.add(_Block(_BlockType.paragraph, p));
      }
      paragraphBuffer.clear();
    }

    final badgeRegex = RegExp(r'^\s*([［\[【])([^］\]】]+)([］\]】])\s*$');

    for (final rawLine in lines) {
      final line = rawLine.trimRight();

      // 代码块判定
      if (line.trim().startsWith('```')) {
        if (insideCode) {
          blocks.add(_Block(_BlockType.code, codeBuffer.toString().trimRight()));
          codeBuffer.clear();
          insideCode = false;
        } else {
          flushParagraph();
          insideCode = true;
          final firstLine = line.trim();
          if (firstLine.length > 3) {
            codeBuffer.writeln(firstLine);
          }
        }
        continue;
      }

      if (insideCode) {
        codeBuffer.writeln(rawLine);
        continue;
      }

      // 空行：段落分隔
      if (line.trim().isEmpty) {
        flushParagraph();
        continue;
      }

      // 单独一行的角色/情境标识：［角色名］/ [情境] / 【某某】
      final badgeMatch = badgeRegex.firstMatch(line.trim());
      if (badgeMatch != null && badgeMatch.group(2)!.length <= 30) {
        flushParagraph();
        blocks.add(_Block(_BlockType.badge, badgeMatch.group(2)!.trim()));
        continue;
      }

      if (paragraphBuffer.isNotEmpty) {
        paragraphBuffer.writeln();
      }
      paragraphBuffer.write(line);
    }

    if (insideCode && codeBuffer.isNotEmpty) {
      blocks.add(_Block(_BlockType.code, codeBuffer.toString().trimRight()));
    } else {
      flushParagraph();
    }

    return blocks;
  }

  /// 解析段落内的跑团富文本：台词高亮、动作高亮、心理独白高亮
  List<InlineSpan> _parseRoleplaySpans(
    String text,
    bool isDark,
    Color defaultColor,
  ) {
    // 综合 Token 正则：
    // Group 1: 台词对白 “……” / 「……」 / 『……』 / "……"
    // Group 2: 肢体神态 {……} / *……*
    // Group 3: 心理独白 （……） / (……)
    final tokenRegex = RegExp(
      r'(“[^\n”]*”|「[^\n」]*」|『[^\n』]*』|"[^\n"]*")|'
      r'(\{[^\n\}]*\}|\*[^\n\*]+\*)|'
      r'(（[^\n）]*）|\([^\n\)]*\))',
    );

    // 配色方案（对齐跑团小说视觉规范）
    final dialogueColor =
        isDark ? const Color(0xFF34D399) : const Color(0xFF047857); // 翡翠绿加粗
    final actionColor =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309); // 暖琥珀金微斜
    final thoughtColor =
        isDark ? const Color(0xFFC084FC) : const Color(0xFF7E22CE); // 柔和薰衣草紫

    final spans = <InlineSpan>[];
    int lastEnd = 0;

    for (final match in tokenRegex.allMatches(text)) {
      if (match.start > lastEnd) {
        spans.add(TextSpan(
          text: text.substring(lastEnd, match.start),
          style: TextStyle(color: defaultColor),
        ));
      }

      final dialogue = match.group(1);
      final action = match.group(2);
      final thought = match.group(3);

      if (dialogue != null) {
        spans.add(TextSpan(
          text: dialogue,
          style: TextStyle(
            color: dialogueColor,
            fontWeight: FontWeight.w700,
          ),
        ));
      } else if (action != null) {
        spans.add(TextSpan(
          text: action,
          style: TextStyle(
            color: actionColor,
            fontStyle: FontStyle.italic,
            fontWeight: FontWeight.w500,
          ),
        ));
      } else if (thought != null) {
        spans.add(TextSpan(
          text: thought,
          style: TextStyle(
            color: thoughtColor,
            fontStyle: FontStyle.italic,
          ),
        ));
      }

      lastEnd = match.end;
    }

    if (lastEnd < text.length) {
      spans.add(TextSpan(
        text: text.substring(lastEnd),
        style: TextStyle(color: defaultColor),
      ));
    }

    return spans;
  }
}

enum _BlockType { badge, paragraph, code }

class _Block {
  final _BlockType type;
  final String rawText;
  const _Block(this.type, this.rawText);
}

/// 角色/情境标识胶囊（Speaker Badge）
class _SpeakerBadge extends StatelessWidget {
  final String name;
  final String? characterName;
  final bool isDark;

  const _SpeakerBadge({
    required this.name,
    this.characterName,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final isScene = name.contains('情境') ||
        name.contains('背景') ||
        name.contains('故事') ||
        name.contains('旁白') ||
        name.contains('开场') ||
        name.contains('系统');

    final isMainChar = characterName != null &&
        (name.contains(characterName!) ||
            characterName!.contains(name) ||
            name.contains('小叶'));

    final isUser = name.contains('表哥') ||
        name.contains('你') ||
        name.contains('User') ||
        name.contains('我') ||
        name.contains('玩家');

    Color bg;
    Color border;
    Color text;
    IconData icon;

    if (isScene) {
      bg = isDark
          ? const Color(0xFF4F46E5).withValues(alpha: 0.18)
          : const Color(0xFFEEF2FF);
      border = const Color(0xFF6366F1).withValues(alpha: 0.4);
      text = isDark ? const Color(0xFFA5B4FC) : const Color(0xFF4338CA);
      icon = Icons.auto_stories_rounded;
    } else if (isMainChar) {
      bg = isDark
          ? AppColors.violet.withValues(alpha: 0.22)
          : const Color(0xFFF3E8FF);
      border = AppColors.violet.withValues(alpha: 0.45);
      text = isDark ? const Color(0xFFD8B4FE) : const Color(0xFF7E22CE);
      icon = Icons.face_3_rounded;
    } else if (isUser) {
      bg = isDark
          ? const Color(0xFF0284C7).withValues(alpha: 0.2)
          : const Color(0xFFE0F2FE);
      border = const Color(0xFF0284C7).withValues(alpha: 0.4);
      text = isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1);
      icon = Icons.person_rounded;
    } else {
      // 剧情第三方 NPC（张强、陈正、小风等）
      bg = isDark
          ? const Color(0xFFD97706).withValues(alpha: 0.18)
          : const Color(0xFFFEF3C7);
      border = const Color(0xFFD97706).withValues(alpha: 0.4);
      text = isDark ? const Color(0xFFFDE68A) : const Color(0xFFB45309);
      icon = Icons.record_voice_over_rounded;
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: text),
          const SizedBox(width: 5),
          Text(
            name,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: text,
            ),
          ),
        ],
      ),
    );
  }
}

/// 独立代码块组件（含一键复制）
class _CodeBlock extends StatelessWidget {
  final String code;
  final bool isDark;

  const _CodeBlock({required this.code, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E2E) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.08),
        ),
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 40, 14),
            child: SelectableText(
              code,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                height: 1.5,
                color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B),
              ),
            ),
          ),
          Positioned(
            top: 6,
            right: 6,
            child: IconButton(
              icon: const Icon(Icons.copy_rounded, size: 16),
              tooltip: '复制代码',
              visualDensity: VisualDensity.compact,
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('已复制代码'),
                    duration: Duration(seconds: 1),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
