import 'dart:convert';
import 'package:flutter/services.dart';

import '../models/chat_message.dart';
import '../models/conversation.dart';

/// 聊天记录多格式导出服务（支持 Markdown、JSON、纯文本与剪贴板复制）
class ChatExportService {
  ChatExportService._();

  /// 导出为结构化 Markdown
  static String exportToMarkdown({
    required Conversation conversation,
    required List<ChatMessage> messages,
    String? characterName,
  }) {
    final buffer = StringBuffer();
    final name = characterName ?? conversation.title;

    buffer.writeln('# ${conversation.title}');
    buffer.writeln();
    buffer.writeln('> 角色: $name');
    buffer.writeln('> 消息总数: ${messages.length}');
    buffer.writeln('> 导出时间: ${DateTime.now().toLocal().toString().split('.').first}');
    buffer.writeln('> 导出自: Virtual Desktop');
    buffer.writeln();
    buffer.writeln('---');
    buffer.writeln();

    for (final msg in messages) {
      if (msg.isHidden) continue;

      final roleLabel = msg.role == MessageRole.user
          ? '用户'
          : (msg.speakerName ?? name);

      buffer.writeln('### **$roleLabel**:');

      if (msg.reasoning != null && msg.reasoning!.trim().isNotEmpty) {
        buffer.writeln('> *思考过程*: ${msg.reasoning!.trim()}');
        buffer.writeln();
      }

      buffer.writeln(msg.content.trim());
      buffer.writeln();
    }

    return buffer.toString();
  }

  /// 导出为标准 JSON 格式（便于二次解析或跨软件导入）
  static String exportToJson({
    required Conversation conversation,
    required List<ChatMessage> messages,
    String? characterName,
  }) {
    final data = {
      'id': conversation.id,
      'title': conversation.title,
      'characterId': conversation.characterId,
      'characterName': characterName,
      'createdAt': conversation.createdAt.toIso8601String(),
      'updatedAt': conversation.updatedAt.toIso8601String(),
      'messages': messages
          .where((m) => !m.isHidden)
          .map((m) => {
                'id': m.id,
                'role': m.role.name,
                'speakerName': m.speakerName,
                'content': m.content,
                if (m.reasoning != null && m.reasoning!.isNotEmpty)
                  'reasoning': m.reasoning,
                'createdAt': m.createdAt.toIso8601String(),
              })
          .toList(),
    };

    return const JsonEncoder.withIndent('  ').convert(data);
  }

  /// 导出为简洁纯文本
  static String exportToPlainText({
    required Conversation conversation,
    required List<ChatMessage> messages,
    String? characterName,
  }) {
    final buffer = StringBuffer();
    final name = characterName ?? conversation.title;

    for (final msg in messages) {
      if (msg.isHidden) continue;
      final roleLabel = msg.role == MessageRole.user
          ? '用户'
          : (msg.speakerName ?? name);
      buffer.writeln('[$roleLabel] ${msg.content.trim()}');
    }

    return buffer.toString();
  }

  /// 快捷复制到剪贴板
  static Future<void> copyToClipboard(String content) async {
    await Clipboard.setData(ClipboardData(text: content));
  }
}
