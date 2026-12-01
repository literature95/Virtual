import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:postgres/postgres.dart';

import 'package:virtual_background/auth_service.dart';
import 'package:virtual_background/avatar_url.dart';
import 'package:virtual_background/character_card_mapper.dart';
import 'package:virtual_background/database/db.dart';
import 'package:virtual_background/database/seed.dart';
import 'package:virtual_background/image_thumbnail.dart';
import 'package:virtual_background/path_param.dart';

/// 立绘大小上限（防滥用）
const _maxAvatarBytes = 10 * 1024 * 1024;

/// content-type → 扩展名白名单
const _avatarExtByMime = {
  'image/jpeg': '.jpg',
  'image/png': '.png',
  'image/webp': '.webp',
  'image/gif': '.gif',
};

/// GET /api/characters/[id] — 角色卡详情（完整字段）
/// PUT /api/characters/[id] — 编辑角色卡（仅发布者本人，支持发布新版本与覆盖更新）
/// DELETE /api/characters/[id] — 删除角色卡（仅发布者本人）
Future<Response> onRequest(RequestContext context, String id) async {
  final characterId = decodePathParam(id);

  // DELETE：删除角色卡（仅发布者本人，见 _onDelete）
  if (context.request.method == HttpMethod.delete) {
    return _onDelete(context, characterId);
  }
  // PUT / PATCH：编辑角色卡（仅发布者本人，支持发布新版本与覆盖更新，见 _onUpdate）
  if (context.request.method == HttpMethod.put ||
      context.request.method == HttpMethod.patch) {
    return _onUpdate(context, characterId);
  }
  if (context.request.method != HttpMethod.get) {
    return Response(statusCode: 405, body: 'Method Not Allowed');
  }

  final db = AppDatabase.instance;
  if (!db.isAvailable) await db.init();

  Map<String, dynamic>? result;
  // jsonb 列在 postgres 驱动下可能返回 Map 或 String，统一用 dynamic 接住，
  // 交由 CharacterCardMapper.decodeJson 归一化。
  dynamic characterBookRaw;
  String? authorUserId;
  String? authorNickname;
  String? authorAvatar;

  if (db.isAvailable) {
    try {
      final conn = await db.connection;
      // execute 直接接收 SQL 字符串 + parameters（与既有路由写法保持一致）
      final rows = await conn!.execute(
        // postgres 3.5：@命名参数必须经 Sql.named 解析（同 index.dart / seed.dart）。
        // LEFT JOIN users：带出发布者昵称/头像（author_user_id 为 NULL 时三者为 null）
        Sql.named('''
SELECT c.id, c.name, c.nickname, c.description, c.personality, c.scenario,
       c.avatar_url, c.tags, c.greeting, c.first_message, c.persona,
       c.example_messages, c.system_prompt, c.post_history_instructions,
       c.creator_notes, c.creator, c.character_version, c.source,
       c.alternate_greetings, c.group_only_greetings, c.extensions,
       c.creator_notes_multilingual, c.character_book,
       c.updated_at, c.popularity, c.published,
       u.id AS author_user_id, u.nickname AS author_nickname,
       u.avatar_url AS author_avatar
  FROM characters c LEFT JOIN users u ON u.id = c.author_user_id
  WHERE c.id = @id
  ORDER BY c.updated_at DESC
  LIMIT 1'''),
        parameters: {'id': characterId},
      );
      if (rows.isNotEmpty) {
        final r = rows.first.toColumnMap();
        // 原样保留驱动返回值：jsonb 列可能已是 Map，直接 toString() 会得到
        // Dart 风格字符串（键无引号），后续 jsonDecode 必然失败 → 世界书变空。
        characterBookRaw = r['character_book'];
        authorUserId = r['author_user_id']?.toString();
        authorNickname = r['author_nickname']?.toString();
        authorAvatar = r['author_avatar']?.toString();
        result = {
          'id': r['id'],
          'name': r['name'],
          'nickname': r['nickname'],
          'description': r['description'],
          'personality': r['personality'],
          'scenario': r['scenario'],
          'avatar_url': r['avatar_url'],
          'tags': CharacterCardMapper.decodeJson<List<String>>(
            r['tags'],
            const [],
          ),
          'greeting': r['greeting'],
          'first_mes': r['first_message'] ?? r['greeting'],
          'first_message': r['first_message'],
          'persona': r['persona'],
          'example_messages': CharacterCardMapper.decodeJson<List<dynamic>>(
            r['example_messages'],
            const [],
          ),
          'system_prompt': r['system_prompt'],
          'post_history_instructions': r['post_history_instructions'],
          'creator_notes': r['creator_notes'],
          'creator': r['creator'],
          'character_version': r['character_version'],
          'source': r['source'],
          'alternate_greetings': CharacterCardMapper.decodeJson<List<String>>(
            r['alternate_greetings'],
            const [],
          ),
          'group_only_greetings': CharacterCardMapper.decodeJson<List<String>>(
            r['group_only_greetings'],
            const [],
          ),
          'extensions': CharacterCardMapper.decodeJson<Map<String, dynamic>>(
            r['extensions'],
            const {},
          ),
          'creator_notes_multilingual':
              CharacterCardMapper.decodeJson<Map<String, dynamic>>(
                r['creator_notes_multilingual'],
                const {},
              ),
          'character_book': characterBookRaw,
          'author_user_id': authorUserId,
          'author_nickname': authorNickname,
          'author_avatar': authorAvatar,
          'updated_at': r['updated_at']?.toIso8601String(),
          'popularity': (r['popularity'] as num?)?.toInt() ?? 0,
          'published': r['published'] == null ? true : (r['published'] == true),
        };
      }
    } catch (e) {
      // 回退到内存种子数据
    }
  }

  result ??= SeedData.characters.firstWhere(
    (c) => c['id'] == characterId,
    orElse: () => <String, dynamic>{},
  );

  if (result.isEmpty || result['id'] == null) {
    return Response(statusCode: 404, body: 'Character not found');
  }

  final avatar = (result['avatar_url'] ?? result['avatarUrl'])?.toString();
  final resolvedAvatar = avatar == null || avatar.isEmpty
      ? null
      : resolveAvatarUrl(avatar, context.request.uri);

  final rawAuthorAvatar = authorAvatar ??
      (result['author_avatar'] ?? result['authorAvatar'])?.toString();
  final resolvedAuthorAvatar =
      rawAuthorAvatar == null || rawAuthorAvatar.isEmpty
          ? null
          : resolveAvatarUrl(rawAuthorAvatar, context.request.uri);

  // characterBook：DB 行原样下发（种子降级路径走 map 内的键）
  final book = characterBookRaw != null
      ? CharacterCardMapper.decodeJson<Map<String, dynamic>?>(
          characterBookRaw,
          null,
        )
      : CharacterCardMapper.decodeJson<Map<String, dynamic>?>(
          result['character_book'] ?? result['characterBook'],
          null,
        );

  final body = CharacterCardMapper.toApiJson(
    {
      ...result,
      if (authorUserId != null) 'author_user_id': authorUserId,
      if (authorNickname != null) 'author_nickname': authorNickname,
      if (resolvedAuthorAvatar != null)
        'author_avatar': resolvedAuthorAvatar,
      'character_book': book,
    },
    avatarUrl: resolvedAvatar,
  );

  return Response.json(body: body);
}

/// DELETE /api/characters/{id} — 删除角色卡（仅发布者本人；删除该 id 全部版本）
Future<Response> _onDelete(RequestContext context, String characterId) async {
  final userId = AuthService.userIdFromHeaders(context.request.headers);
  if (userId == null) {
    return Response.json(statusCode: 401, body: {'error': '请先登录后再管理角色卡'});
  }

  final db = AppDatabase.instance;
  if (!db.isAvailable) await db.init();
  if (!db.isAvailable) {
    return Response.json(statusCode: 503, body: {'error': '数据库不可用'});
  }

  final conn = (await db.connection)!;
  final rows = await conn.execute(
    Sql.named(
      'SELECT author_user_id FROM characters WHERE id = @id LIMIT 1',
    ),
    parameters: {'id': characterId},
  );
  if (rows.isEmpty) {
    return Response.json(statusCode: 404, body: {'error': '角色卡不存在'});
  }
  final owner = rows.first.toColumnMap()['author_user_id']?.toString();
  if (owner == null || owner.isEmpty) {
    return Response.json(
      statusCode: 403,
      body: {'error': '该卡未关联发布者，暂不支持在网页端管理'},
    );
  }
  if (owner != userId) {
    return Response.json(statusCode: 403, body: {'error': '只能管理自己发布的角色卡'});
  }

  final deleted = await conn.execute(
    Sql.named('DELETE FROM characters WHERE id = @id'),
    parameters: {'id': characterId},
  );
  return Response.json(
    body: {'deleted': characterId, 'rows': deleted.affectedRows},
  );
}

/// PUT / PATCH /api/characters/{id} — 编辑角色卡
///
/// 权限约束：仅角色卡的原作者可编辑（对比 author_user_id == userId）。
/// 多版本与覆盖策略：
/// - save_mode: 'new_version'（默认）：生成新版本（例如 1.0 -> 1.1），插入新行，保留旧版本。
/// - save_mode: 'overwrite'：覆盖数据库中当前版本的行（updated_at = NOW()）。
/// - 关键保证：无论新版本还是覆盖，均只作用于后端数据库；已将该角色添加至本地角色库的用户，其客户端本地数据不受任何影响。
Future<Response> _onUpdate(RequestContext context, String characterId) async {
  final userId = AuthService.userIdFromHeaders(context.request.headers);
  if (userId == null) {
    return Response.json(statusCode: 401, body: {'error': '请先登录后再管理角色卡'});
  }

  final db = AppDatabase.instance;
  if (!db.isAvailable) await db.init();
  if (!db.isAvailable) {
    return Response.json(statusCode: 503, body: {'error': '数据库不可用'});
  }

  final conn = (await db.connection)!;
  final rows = await conn.execute(
    Sql.named(
      'SELECT author_user_id, character_version, avatar_url, published '
      'FROM characters WHERE id = @id ORDER BY updated_at DESC LIMIT 1',
    ),
    parameters: {'id': characterId},
  );
  if (rows.isEmpty) {
    return Response.json(statusCode: 404, body: {'error': '角色卡不存在'});
  }
  final existingRow = rows.first.toColumnMap();
  final owner = existingRow['author_user_id']?.toString();
  if (owner == null || owner.isEmpty) {
    return Response.json(
      statusCode: 403,
      body: {'error': '该角色卡未关联发布者，暂不支持在线编辑'},
    );
  }
  if (owner != userId) {
    return Response.json(
      statusCode: 403,
      body: {'error': '只有角色卡的原作者可编辑该角色卡'},
    );
  }

  final contentType = context.request.headers['content-type'] ?? '';
  Map<String, dynamic> cardData;
  String? newAvatarUrl;
  String? saveModeParam;
  String? versionParam;
  bool? publishedParam;

  if (contentType.contains('multipart/form-data')) {
    final FormData form;
    try {
      form = await context.request.formData();
    } catch (_) {
      return Response.json(
        statusCode: 400,
        body: {'error': '请求体格式错误，解析 multipart/form-data 失败'},
      );
    }
    final cardRaw = form.fields['card'];
    if (cardRaw == null || cardRaw.isEmpty) {
      return Response.json(
        statusCode: 400,
        body: {'error': '缺少 card 字段'},
      );
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(cardRaw);
    } catch (_) {
      return Response.json(
        statusCode: 400,
        body: {'error': 'card 不是合法 JSON'},
      );
    }
    final normalized = CharacterCardMapper.normalizeCardJson(decoded);
    if (normalized == null || (normalized['name']?.toString().isEmpty ?? true)) {
      return Response.json(
        statusCode: 400,
        body: {'error': '角色卡必须包含非空 name 字段'},
      );
    }
    cardData = normalized;
    saveModeParam = form.fields['save_mode'] ?? form.fields['saveMode'];
    versionParam = form.fields['character_version'] ?? form.fields['characterVersion'];
    final pubVal = form.fields['published']?.trim();
    if (pubVal != null && pubVal.isNotEmpty) {
      publishedParam = pubVal == '1' || pubVal.toLowerCase() == 'true';
    }

    final avatarFile = form.files['avatar'];
    if (avatarFile != null) {
      final ext = _avatarExtByMime[avatarFile.contentType.mimeType];
      if (ext == null) {
        return Response.json(
          statusCode: 415,
          body: {'error': '头像必须为 jpeg/png/webp/gif 图片'},
        );
      }
      final bytes = await avatarFile.readAsBytes();
      if (bytes.length > _maxAvatarBytes) {
        return Response.json(
          statusCode: 413,
          body: {'error': '头像图片不能超过 10MB'},
        );
      }
      final targetVersion = versionParam?.isNotEmpty == true
          ? versionParam!
          : (cardData['character_version']?.toString().isNotEmpty == true
              ? cardData['character_version'].toString()
              : '1.0');
      final filename =
          'char-${CharacterCardMapper.sanitizeIdForFile(characterId)}-'
          '${CharacterCardMapper.sanitizeFilename(targetVersion)}$ext';
      try {
        final dir = Directory('public/uploads');
        if (!dir.existsSync()) dir.createSync(recursive: true);
        File('public/uploads/$filename').writeAsBytesSync(bytes, flush: true);
        unawaited(
          ImageThumbnail.generateWebPThumbnails('public/uploads/$filename'),
        );
        newAvatarUrl = '/uploads/$filename';
      } catch (e) {
        return Response.json(statusCode: 500, body: {'error': '保存头像失败: $e'});
      }
    }
  } else {
    // JSON 格式
    final String bodyStr;
    try {
      bodyStr = await context.request.body();
    } catch (_) {
      return Response.json(statusCode: 400, body: {'error': '无法读取请求体'});
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(bodyStr);
    } catch (_) {
      return Response.json(statusCode: 400, body: {'error': '请求体不是有效 JSON'});
    }
    if (decoded is! Map) {
      return Response.json(statusCode: 400, body: {'error': '请求体必须是 JSON Object'});
    }
    final map = decoded as Map<String, dynamic>;
    final cardPayload = map['card'] ?? map['data'] ?? map;
    final normalized = CharacterCardMapper.normalizeCardJson(cardPayload);
    if (normalized == null || (normalized['name']?.toString().isEmpty ?? true)) {
      return Response.json(statusCode: 400, body: {'error': '角色卡必须包含非空 name 字段'});
    }
    cardData = normalized;
    saveModeParam = (map['save_mode'] ?? map['saveMode'])?.toString();
    versionParam = (map['character_version'] ?? map['characterVersion'])?.toString();
    if (map.containsKey('published')) {
      publishedParam = map['published'] == true || map['published']?.toString() == '1';
    }
    if (map.containsKey('avatar_url') || map.containsKey('avatarUrl')) {
      newAvatarUrl = (map['avatar_url'] ?? map['avatarUrl'])?.toString();
    }
  }

  // 默认 save_mode 为 'new_version'，用户也可显式选 'overwrite'
  final isOverwrite = saveModeParam?.toLowerCase() == 'overwrite';
  final currentVersion = existingRow['character_version']?.toString() ?? '1.0';

  String targetVersion;
  if (isOverwrite) {
    targetVersion = (versionParam != null && versionParam.isNotEmpty)
        ? versionParam
        : (cardData['character_version']?.toString().isNotEmpty == true
            ? cardData['character_version'].toString()
            : currentVersion);
  } else {
    // 发布新版本模式（默认）：若提供了与当前版本不同的版本号则使用，否则自动自增（1.0 -> 1.1）
    final inputVersion = (versionParam != null && versionParam.isNotEmpty)
        ? versionParam
        : cardData['character_version']?.toString();
    if (inputVersion != null &&
        inputVersion.isNotEmpty &&
        inputVersion != currentVersion) {
      targetVersion = inputVersion;
    } else {
      targetVersion = CharacterCardMapper.nextVersion(currentVersion);
    }
  }

  final finalAvatarUrl = newAvatarUrl ??
      CharacterCardMapper.normalizeAvatar(cardData['avatar']) ??
      existingRow['avatar_url']?.toString();

  final wantPublished = publishedParam ?? (existingRow['published'] == true);

  final row = CharacterCardMapper.cardToRow(
    cardData,
    characterId: characterId,
    characterVersion: targetVersion,
    avatarUrl: finalAvatarUrl,
  );

  try {
    await conn.execute(
      Sql.named(CharacterCardMapper.characterUpsertSql),
      parameters: row,
    );

    await conn.execute(
      Sql.named(
        'UPDATE characters SET author_user_id = @me::uuid, published = @pub, updated_at = NOW() '
        'WHERE id = @id AND character_version = @v',
      ),
      parameters: {
        'me': userId,
        'pub': wantPublished,
        'id': characterId,
        'v': targetVersion,
      },
    );

    return Response.json(
      statusCode: 200,
      body: {
        'id': characterId,
        'characterVersion': targetVersion,
        'action': isOverwrite ? 'updated' : 'created_version',
        'saveMode': isOverwrite ? 'overwrite' : 'new_version',
        'avatarUrl': finalAvatarUrl == null
            ? null
            : resolveAvatarUrl(finalAvatarUrl, context.request.uri),
        'published': wantPublished,
        'message': isOverwrite
            ? '已覆盖更新当前卡片数据（已加入用户本地角色库的卡片不受影响）'
            : '已成功发布新版本 v$targetVersion',
      },
    );
  } catch (e) {
    return Response.json(statusCode: 500, body: {'error': '保存角色卡失败: $e'});
  }
}
