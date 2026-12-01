import 'dart:convert';

import 'package:virtual_background/mes_example_parser.dart';

/// 种子角色卡 → API 输出 / 数据库行的双向映射
///
/// 单一事实来源（single source of truth）：
/// - 种子数据与标准规范统一使用 **CCv3 snake_case**（与 Character Card 规范一致，
///   便于直接导入 App 而无需二次改名）
/// - 对外 API 统一输出 **snake_case 权威字段**，同时提供 **camelCase 镜像别名**，
///   保证既有客户端零改动向后兼容，所有标准字段均具备确定空默认值，绝无缺漏。
class CharacterCardMapper {
  const CharacterCardMapper._();

  /// API 输出的角色卡详情字段
  /// 
  /// 遵循 CCv2/CCv3 标准规范，以标准 lowercase snake_case 为权威字段，
  /// 同时提供 camelCase 镜像别名确保向后兼容。
  /// 所有字段 100% 具备确定键名，空字段给予规范默认值（""、[]、{} 或 null），绝不缺漏。
  static Map<String, dynamic> toApiJson(
    Map<String, dynamic> c, {
    String? avatarUrl,
  }) {
    final id = c['id']?.toString() ?? '';
    final name = c['name']?.toString() ?? '';
    final nickname = c['nickname']?.toString() ?? '';
    final description = c['description']?.toString() ?? '';
    final personality =
        c['personality']?.toString() ?? c['persona']?.toString() ?? '';
    final scenario = c['scenario']?.toString() ?? '';
    final firstMes = c['first_mes']?.toString() ??
        c['first_message']?.toString() ??
        c['firstMessage']?.toString() ??
        c['greeting']?.toString() ??
        '';
    final exampleMessages = decodeJson<List<dynamic>>(
      c['example_messages'] ?? c['exampleMessages'],
      const <dynamic>[],
    );
    final mesExample = c['mes_example']?.toString() ??
        (exampleMessages.isNotEmpty
            ? examplePairsToMesExample(exampleMessages)
            : '');
    final systemPrompt = c['system_prompt']?.toString() ??
        c['systemPrompt']?.toString() ??
        '';
    final postHistoryInstructions = c['post_history_instructions']?.toString() ??
        c['postHistoryInstructions']?.toString() ??
        '';
    final creatorNotes = c['creator_notes']?.toString() ??
        c['creatorNotes']?.toString() ??
        '';
    final creator = c['creator']?.toString() ?? '';
    final characterVersion = c['character_version']?.toString() ??
        c['characterVersion']?.toString() ??
        '1.0';
    final source = c['source']?.toString() ?? '';
    final avatar =
        avatarUrl ?? c['avatar_url']?.toString() ?? c['avatarUrl']?.toString();
    final avatarThumb = avatar != null && avatar.isNotEmpty
        ? (avatar.endsWith('.webp')
            ? (avatar.endsWith('.thumb.webp')
                ? avatar
                : avatar.replaceAll(RegExp(r'\.webp$'), '.thumb.webp'))
            : avatar.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '.thumb.webp'))
        : avatar;
    final tags = decodeJson<List<String>>(c['tags'], const <String>[]);
    final alternateGreetings = decodeJson<List<String>>(
      c['alternate_greetings'] ?? c['alternateGreetings'],
      const <String>[],
    );
    final groupOnlyGreetings = decodeJson<List<String>>(
      c['group_only_greetings'] ?? c['groupOnlyGreetings'],
      const <String>[],
    );
    final extensions = decodeJson<Map<String, dynamic>>(
      c['extensions'],
      const <String, dynamic>{},
    );
    final creatorNotesMultilingual = decodeJson<Map<String, dynamic>>(
      c['creator_notes_multilingual'] ?? c['creatorNotesMultilingual'],
      const <String, dynamic>{},
    );
    final rawCard = decodeJson<Map<String, dynamic>>(c['raw_card'], const {});
    final thoughtPattern = c['thought_pattern']?.toString() ??
        c['thoughtPattern']?.toString() ??
        rawCard['thought_pattern']?.toString() ??
        rawCard['thoughtPattern']?.toString() ??
        '';
    final characterBook = decodeJson<Map<String, dynamic>?>(
      c['character_book'] ?? c['characterBook'],
      null,
    );
    final authorUserId =
        c['author_user_id']?.toString() ?? c['authorUserId']?.toString();
    final authorNickname =
        c['author_nickname']?.toString() ?? c['authorNickname']?.toString();
    final authorAvatar =
        c['author_avatar']?.toString() ?? c['authorAvatar']?.toString();
    final published = c['published'] == null ? true : (c['published'] == true);
    final updatedAt = c['updated_at']?.toString() ?? c['updatedAt']?.toString();
    final popularity =
        c['popularity'] is num ? (c['popularity'] as num).toInt() : 0;

    return {
      // 权威 CCv2/CCv3 + 平台标准 snake_case 字段
      'id': id,
      'name': name,
      'nickname': nickname,
      'description': description,
      'personality': personality,
      'scenario': scenario,
      'first_mes': firstMes,
      'mes_example': mesExample,
      'system_prompt': systemPrompt,
      'post_history_instructions': postHistoryInstructions,
      'creator_notes': creatorNotes,
      'creator': creator,
      'character_version': characterVersion,
      'tags': tags,
      'alternate_greetings': alternateGreetings,
      'group_only_greetings': groupOnlyGreetings,
      'avatar_url': avatar,
      'avatar_thumb_url': avatarThumb,
      'source': source,
      'example_messages': exampleMessages,
      'extensions': extensions,
      'creator_notes_multilingual': creatorNotesMultilingual,
      'thought_pattern': thoughtPattern,
      'character_book': characterBook,
      'author_user_id': authorUserId,
      'author_nickname': authorNickname,
      'author_avatar': authorAvatar,
      'published': published,
      'updated_at': updatedAt,
      'popularity': popularity,

      // 兼容历史 camelCase 镜像字段
      'avatarUrl': avatar,
      'avatarThumbUrl': avatarThumb,
      'greeting': firstMes,
      'firstMessage': firstMes,
      'persona': personality,
      'systemPrompt': systemPrompt,
      'postHistoryInstructions': postHistoryInstructions,
      'creatorNotes': creatorNotes,
      'thoughtPattern': thoughtPattern,
      'characterVersion': characterVersion,
      'alternateGreetings': alternateGreetings,
      'groupOnlyGreetings': groupOnlyGreetings,
      'exampleMessages': exampleMessages,
      'creatorNotesMultilingual': creatorNotesMultilingual,
      'characterBook': characterBook,
      'authorUserId': authorUserId,
      'authorNickname': authorNickname,
      'authorAvatar': authorAvatar,
      'updatedAt': updatedAt,
    };
  }

  /// 列表端精简字段：只保留卡片墙需要的内容，包含权威 snake_case 与 camelCase 镜像
  static Map<String, dynamic> toSummaryJson(
    Map<String, dynamic> c, {
    String? avatarUrl,
  }) {
    final avatar =
        avatarUrl ?? c['avatar_url']?.toString() ?? c['avatarUrl']?.toString();
    final avatarThumb = avatar != null && avatar.isNotEmpty
        ? (avatar.endsWith('.webp')
            ? (avatar.endsWith('.thumb.webp')
                ? avatar
                : avatar.replaceAll(RegExp(r'\.webp$'), '.thumb.webp'))
            : avatar.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '.thumb.webp'))
        : avatar;
    final greeting = c['first_mes']?.toString() ??
        c['first_message']?.toString() ??
        c['firstMessage']?.toString() ??
        c['greeting']?.toString() ??
        '';
    final personality =
        c['personality']?.toString() ?? c['persona']?.toString() ?? '';
    final version = c['character_version']?.toString() ??
        c['characterVersion']?.toString() ??
        '1.0';
    final updatedAt = c['updated_at']?.toString() ?? c['updatedAt']?.toString();
    final popularity = c['popularity'] is num
        ? (c['popularity'] as num).toInt()
        : 0;
    final tags = decodeJson<List<String>>(c['tags'], const <String>[]);
    final published = c['published'] == null ? true : (c['published'] == true);

    return {
      // 权威 snake_case 标准字段
      'id': c['id']?.toString() ?? '',
      'name': c['name']?.toString() ?? '',
      'description': c['description']?.toString() ?? '',
      'avatar_url': avatar,
      'avatar_thumb_url': avatarThumb,
      'tags': tags,
      'first_mes': greeting,
      'personality': personality,
      'creator': c['creator']?.toString() ?? '',
      'character_version': version,
      'updated_at': updatedAt,
      'popularity': popularity,
      'published': published,

      // 兼容历史 camelCase 镜像字段
      'avatarUrl': avatar,
      'avatarThumbUrl': avatarThumb,
      'greeting': greeting,
      'firstMessage': greeting,
      'persona': personality,
      'characterVersion': version,
      'updatedAt': updatedAt,
    };
  }

  /// JSON → JSONB 字符串（PostgreSQL 参数绑定用）
  static String jsonb(Object? value) => jsonEncode(value ?? const []);

  /// JSONB / JSON 字符串 → Dart 对象
  ///
  /// postgres 驱动在部分情况下返回 `Map`/`List`，另一些情况返回字符串，
  /// 这里统一兜住，路由层不再各自实现解析。
  static T decodeJson<T>(dynamic raw, T fallback) {
    if (raw == null) return fallback;
    dynamic value = raw;
    if (raw is String) {
      if (raw.isEmpty) return fallback;
      try {
        value = jsonDecode(raw);
      } catch (_) {
        return fallback;
      }
    }
    if (value is T) return value;
    if (T == List<String>) {
      if (value is List) return value.map((e) => e.toString()).toList() as T;
    }
    if (T == Map<String, String>) {
      if (value is Map) {
        return value.map((k, v) => MapEntry(k.toString(), v.toString())) as T;
      }
    }
    return fallback;
  }

  // ------------------------------------------------------------------
  // 角色卡上传/导出（round-trip），见 docs/character-publish-design.md §1/§2
  // ------------------------------------------------------------------

  /// 兼容两种上传形态：完整 spec 包 `{spec, spec_version, data}` 或裸 `data`。
  /// 返回 data map；非法输入返回 null。
  static Map<String, dynamic>? normalizeCardJson(dynamic decoded) {
    if (decoded is! Map) return null;
    final data = decoded['data'];
    if (data is Map) {
      // 完整包：spec 校验宽松（v2/v3 均收）
      return Map<String, dynamic>.from(data);
    }
    // 裸 data：必须至少有 name 才认定为卡
    if (decoded['name'] is String && (decoded['name'] as String).isNotEmpty) {
      return Map<String, dynamic>.from(decoded);
    }
    return null;
  }

  /// 卡内 avatar 字段 → 可入库的头像值。
  ///
  /// 第三方卡片常用 `"none"`（及空串）表示「无立绘」，这类占位值必须落
  /// NULL，否则会被当成相对路径透传给客户端去加载不存在的图片。
  static String? normalizeAvatar(dynamic value) {
    final s = value?.toString().trim() ?? '';
    if (s.isEmpty || s.toLowerCase() == 'none') return null;
    return s;
  }

  /// 角色身份默认值：客户端未传 character_id 时由 name 生成 slug。
  static String slugify(String name) {
    final s = name.trim().toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9_\-\u4e00-\u9fff]+'),
      '-',
    );
    return s.isEmpty ? 'character' : s;
  }

  /// 文件名/路径安全：非 `[a-zA-Z0-9_-]` 一律替换为 `_`。
  static String sanitizeFilename(String part) =>
      part.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');

  /// 角色 id → 文件名片段（用于立绘落盘名）。
  ///
  /// [slugify] **故意保留汉字**（id 可能就是 `希露妲`），而文件名片段要跨平台安全，
  /// 只靠 [sanitizeFilename] 会把任意纯中文 id 都净化成同一个 `___` ——
  /// 于是不同中文名、同版本的卡片会写到同一路径，**后者覆盖前者立绘**。
  /// 因此在净化确实改写了原串时，追加原串的 FNV-1a 短哈希以保唯一。
  ///
  /// 纯 ASCII 且合法的 id（如 `char-001`）净化前后相同，**不加哈希**，
  /// 保持既有文件名与 URL 不变。
  static String sanitizeIdForFile(String id) {
    final safe = sanitizeFilename(id);
    return safe == id ? safe : '${safe}_${fnv1a8(id)}';
  }

  /// FNV-1a（32 位）对 UTF-8 字节取哈希，输出 8 位小写十六进制。
  ///
  /// 选它是因为**免第三方依赖且跨进程/跨版本确定**（`String.hashCode` 不保证稳定），
  /// 用于文件名去重足够。冲突概率 2^-32，失败模式仅是立绘互相覆盖，可接受。
  static String fnv1a8(String s) {
    var hash = 0x811c9dc5;
    for (final b in utf8.encode(s)) {
      hash ^= b;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  /// characters 表 upsert 语句（POST /api/characters 与 tool/import_cards.dart 共用）。
  ///
  /// 命名参数与 [cardToRow] 返回的行键一一对应，行 map 可直接作 parameters。
  /// 同 (id, character_version) 覆盖；avatar_url 用 COALESCE 保留旧值兜底。
  static const String characterUpsertSql = '''
INSERT INTO characters (
                id, character_version, name, nickname, description, personality,
                scenario, first_message, system_prompt, post_history_instructions,
                creator_notes, creator, source, avatar_url, tags,
                alternate_greetings, group_only_greetings, example_messages,
                creator_notes_multilingual, extensions, character_book, thought_pattern, raw_card
            )
            VALUES (
                @id, @character_version, @name, @nickname, @description, @personality,
                @scenario, @first_message, @system_prompt, @post_history_instructions,
                @creator_notes, @creator, @source, @avatar_url, @tags::jsonb,
                @alternate_greetings::jsonb, @group_only_greetings::jsonb,
                @example_messages::jsonb, @creator_notes_multilingual::jsonb,
                @extensions::jsonb, @character_book::jsonb, @thought_pattern, @raw_card::jsonb
            )
            ON CONFLICT (id, character_version) DO UPDATE SET
              name = EXCLUDED.name, nickname = EXCLUDED.nickname,
              description = EXCLUDED.description,
              personality = EXCLUDED.personality, scenario = EXCLUDED.scenario,
              first_message = EXCLUDED.first_message,
              system_prompt = EXCLUDED.system_prompt,
              post_history_instructions = EXCLUDED.post_history_instructions,
              creator_notes = EXCLUDED.creator_notes, creator = EXCLUDED.creator,
              source = EXCLUDED.source,
              avatar_url = COALESCE(EXCLUDED.avatar_url, characters.avatar_url),
              tags = EXCLUDED.tags,
              alternate_greetings = EXCLUDED.alternate_greetings,
              group_only_greetings = EXCLUDED.group_only_greetings,
              example_messages = EXCLUDED.example_messages,
              creator_notes_multilingual = EXCLUDED.creator_notes_multilingual,
              extensions = EXCLUDED.extensions,
              character_book = EXCLUDED.character_book,
              thought_pattern = EXCLUDED.thought_pattern,
              raw_card = EXCLUDED.raw_card,
              updated_at = NOW()''';

  /// CCv2 `data` → DB 行（POST /api/characters 写入用）。
  ///
  /// - `raw_card` 键存 `data` **原样**（round-trip 单一事实来源，禁止任何转换）
  /// - 人设列是投影，服务现有 GET 输出（App OnlineCharacter 消费形态）
  /// - JSONB 列的值已用 `jsonb()` 编码为字符串，可直接参数绑定
  static Map<String, dynamic> cardToRow(
    Map<String, dynamic> data, {
    String? characterId,
    String? characterVersion,
    String? avatarUrl,
  }) {
    final name = data['name']?.toString() ?? '';
    // 版本决策优先级：请求字段 > 卡内 character_version > '1.0'
    final passedVersion = characterVersion?.trim();
    final cardVersion = data['character_version']?.toString().trim() ?? '';
    final version = (passedVersion != null && passedVersion.isNotEmpty)
        ? passedVersion
        : cardVersion.isNotEmpty
        ? cardVersion
        : '1.0';

    final firstMes = data['first_mes']?.toString() ??
        data['first_message']?.toString() ??
        data['firstMessage']?.toString() ??
        data['greeting']?.toString();

    final dynamic exMsgs = data['example_messages'] ?? data['exampleMessages'];
    final dynamic resolvedExamples =
        (exMsgs is List && exMsgs.isNotEmpty)
            ? exMsgs
            : parseMesExample(data['mes_example'], charName: name);

    final rawSource = data['source']?.toString().trim();
    final resolvedSource = (rawSource != null && rawSource.isNotEmpty)
        ? rawSource
        : 'Character Card upload';

    return <String, dynamic>{
      'id': characterId ?? slugify(name),
      'character_version': version,
      'name': name,
      'nickname': data['nickname']?.toString(),
      'description': data['description']?.toString(),
      'personality': data['personality']?.toString() ?? data['persona']?.toString(),
      'scenario': data['scenario']?.toString(),
      'first_message': firstMes,
      'system_prompt': data['system_prompt']?.toString() ??
          data['systemPrompt']?.toString(),
      'post_history_instructions': data['post_history_instructions']?.toString() ??
          data['postHistoryInstructions']?.toString(),
      'creator_notes': data['creator_notes']?.toString() ??
          data['creatorNotes']?.toString(),
      'creator': data['creator']?.toString(),
      'source': resolvedSource,
      'avatar_url': avatarUrl,
      'tags': jsonb(data['tags'] ?? const []),
      'alternate_greetings': jsonb(
        data['alternate_greetings'] ?? data['alternateGreetings'] ?? const [],
      ),
      'group_only_greetings': jsonb(
        data['group_only_greetings'] ?? data['groupOnlyGreetings'] ?? const [],
      ),
      'example_messages': jsonb(resolvedExamples),
      'creator_notes_multilingual': jsonb(
        data['creator_notes_multilingual'] ??
            data['creatorNotesMultilingual'] ??
            const {},
      ),
      'extensions': jsonb(data['extensions'] ?? const {}),
      'character_book': jsonb(
        data['character_book'] ?? data['characterBook'] ?? const {},
      ),
      'thought_pattern': data['thought_pattern']?.toString() ??
          data['thoughtPattern']?.toString(),
      'raw_card': jsonb(data),
    };
  }

  /// 自动计算下一个版本号（例如 1.0 -> 1.1，1.9 -> 1.10，1.0.0 -> 1.0.1）
  static String nextVersion(String currentVersion) {
    final v = currentVersion.trim().replaceFirst(RegExp(r'^[vV]'), '');
    if (v.isEmpty) return '1.1';
    final parts = v.split('.');
    if (parts.length == 1) {
      final num = int.tryParse(parts[0]);
      if (num != null) return '$num.1';
      return '$v.1';
    }
    final lastPart = int.tryParse(parts.last);
    if (lastPart != null) {
      parts[parts.length - 1] = (lastPart + 1).toString();
      return parts.join('.');
    }
    return '$v.1';
  }

  /// DB 行 → CCv2 `data`（导出用）。
  ///
  /// - `raw_card` 非空：**原样吐回**（唯一事实来源；avatar 保留上传时的原值）
  /// - `raw_card` 为 NULL（旧种子）：由人设列重组（语义可读，非无损承诺范围）
  static Map<String, dynamic> rowToExportData(Map<String, dynamic> row) {
    final raw = decodeJson<Map<String, dynamic>>(row['raw_card'], const {});
    if (raw.isNotEmpty) return raw;

    // 列重组路径（种子角色）
    final pairs = decodeJson<List<dynamic>>(row['example_messages'], const []);
    return <String, dynamic>{
      'name': row['name']?.toString() ?? '',
      'description': row['description']?.toString() ?? '',
      'personality': row['personality']?.toString() ?? '',
      'scenario': row['scenario']?.toString() ?? '',
      'first_mes': row['first_message']?.toString() ?? '',
      'mes_example': examplePairsToMesExample(pairs),
      'creator_notes': row['creator_notes']?.toString() ?? '',
      'system_prompt': row['system_prompt']?.toString() ?? '',
      'post_history_instructions':
          row['post_history_instructions']?.toString() ?? '',
      'creator': row['creator']?.toString() ?? '',
      'character_version': row['character_version']?.toString() ?? '1.0',
      'source': row['source']?.toString(),
      'avatar': row['avatar_url']?.toString(),
      'tags': decodeJson<List<dynamic>>(row['tags'], const []),
      'alternate_greetings': decodeJson<List<dynamic>>(
        row['alternate_greetings'],
        const [],
      ),
      'group_only_greetings': decodeJson<List<dynamic>>(
        row['group_only_greetings'],
        const [],
      ),
      'extensions': decodeJson<Map<String, dynamic>>(
        row['extensions'],
        const {},
      ),
      'character_book': decodeJson<Map<String, dynamic>>(
        row['character_book'],
        const {},
      ),
      'creator_notes_multilingual': decodeJson<Map<String, dynamic>>(
        row['creator_notes_multilingual'],
        const {},
      ),
      'thought_pattern': row['thought_pattern']?.toString() ?? '',
    };
  }

  /// 导出端响应体：完整 CCv2 spec 包。
  static Map<String, dynamic> exportEnvelope(Map<String, dynamic> data) => {
    'spec': 'chara_card_v2',
    'spec_version': '2.0',
    'data': data,
  };

  /// 递归排序键后 jsonEncode —— deep-diff 用规范化形态（键序无关比较）。
  static String canonicalJson(Object? value) {
    const encoder = JsonEncoder.withIndent('', _toCanonical);
    return encoder.convert(value);
  }

  static Object? _toCanonical(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((k) => k.toString()).toList()..sort();
      return {
        for (final k in keys) k: _toCanonical(value[k]),
      };
    }
    if (value is List) return value.map(_toCanonical).toList();
    return value;
  }
}
