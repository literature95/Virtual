import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_frog/dart_frog.dart';
import 'package:postgres/postgres.dart';

import 'package:virtual_background/auth_service.dart';
import 'package:virtual_background/avatar_url.dart';
import 'package:virtual_background/character_card_mapper.dart';
import 'package:virtual_background/config.dart';
import 'package:virtual_background/database/db.dart';
import 'package:virtual_background/database/seed.dart';
import 'package:virtual_background/image_thumbnail.dart';

/// GET  /api/characters — 角色卡列表（按身份去重，只回最新版）
/// POST /api/characters — 发布角色卡（multipart：card + avatar，一次打完整包）
///
/// 发布协议见 docs/character-publish-design.md §2：
/// - `card`（form field）：CCv2/v3 完整 spec 包或裸 data 的 JSON 字符串
/// - `avatar`（form file，可选）：立绘，落 public/uploads/，DB 只存相对路径
/// - `character_id` / `character_version`（form field，可选）：覆盖身份/版本
/// - 版本优先级：请求字段 > 卡内 character_version > '1.0'
/// - 同 (id, version) 再发 = 覆盖；换版本号 = 新行
Future<Response> onRequest(RequestContext context) async {
  switch (context.request.method) {
    case HttpMethod.get:
      return _onGet(context);
    case HttpMethod.post:
      return _onPost(context);
    case HttpMethod.put:
    case HttpMethod.delete:
    case HttpMethod.patch:
    case HttpMethod.head:
    case HttpMethod.options:
      return Response(statusCode: 405, body: 'Method Not Allowed');
  }
}

// ---------------------------------------------------------------------------
// GET：列表（DISTINCT ON 按身份去重，只回 updated_at 最新版）
// ---------------------------------------------------------------------------

Future<Response> _onGet(RequestContext context) async {
  final db = AppDatabase.instance;
  if (!db.isAvailable) await db.init();

  // ?mine=1：只看「我的角色卡」（登录后带 Authorization；旧数据未记作者不会出现）
  final uri = context.request.uri;
  final onlyMine = uri.queryParameters['mine'] == '1';
  final authorFilter = uri.queryParameters['author'];
  final limitParam = uri.queryParameters['limit'];
  final offsetParam = uri.queryParameters['offset'];
  final hasPagination = limitParam != null || offsetParam != null;
  final limit = int.tryParse(limitParam ?? '') ?? 20;
  final offset = int.tryParse(offsetParam ?? '') ?? 0;

  if (hasPagination && (limit <= 0 || offset < 0)) {
    return Response.json(
      statusCode: 400,
      body: {'error': 'limit 须为正整数，offset 须为非负整数'},
    );
  }

  final me = onlyMine
      ? AuthService.userIdFromHeaders(context.request.headers)
      : null;
  if (onlyMine && me == null) {
    if (hasPagination) {
      return Response.json(body: {
        'items': <Map<String, dynamic>>[],
        'total': 0,
        'limit': limit,
        'offset': offset,
        'hasMore': false,
      });
    }
    return Response.json(body: <Map<String, dynamic>>[]);
  }

  List<Map<String, dynamic>> chars;
  var total = 0;

  if (db.isAvailable) {
    try {
      final conn = await db.connection;
      if (onlyMine) {
        if (hasPagination) {
          final countRes = await conn!.execute(
            Sql.named('SELECT COUNT(DISTINCT id) FROM characters WHERE author_user_id = @me::uuid'),
            parameters: {'me': me},
          );
          total = (countRes.first[0] as num?)?.toInt() ?? 0;
        }
        final rows = await conn!.execute(
          Sql.named(
            'SELECT * FROM ('
            '  SELECT DISTINCT ON (id) id, name, description, avatar_url, tags, '
            '  greeting, first_message, persona, personality, creator, character_version, updated_at, popularity, '
            '  published FROM characters WHERE author_user_id = @me::uuid '
            '  ORDER BY id, updated_at DESC '
            ') sub ORDER BY updated_at DESC NULLS LAST'
            '${hasPagination ? ' LIMIT @limit OFFSET @offset' : ''}',
          ),
          parameters: {
            'me': me,
            if (hasPagination) 'limit': limit,
            if (hasPagination) 'offset': offset,
          },
        );
        chars = rows.map((row) {
          final r = row.toColumnMap();
          return {
            'id': r['id'],
            'name': r['name'],
            'description': r['description'],
            'avatar_url': r['avatar_url'],
            'tags': CharacterCardMapper.decodeJson<List<String>>(
              r['tags'],
              const [],
            ),
            'greeting': r['greeting'],
            'first_mes': r['first_message'] ?? r['greeting'],
            'first_message': r['first_message'],
            'persona': r['persona'],
            'personality': r['personality'] ?? r['persona'],
            'creator': r['creator'],
            'character_version': r['character_version'],
            'updated_at': r['updated_at']?.toIso8601String(),
            'popularity': (r['popularity'] as num?)?.toInt() ?? 0,
            'published': r['published'] == true,
          };
        }).toList();
        if (!hasPagination) total = chars.length;
      } else if (authorFilter != null && authorFilter.isNotEmpty) {
        if (hasPagination) {
          final countRes = await conn!.execute(
            Sql.named(
              'SELECT COUNT(DISTINCT id) FROM characters WHERE author_user_id = @a::uuid AND COALESCE(published, TRUE)',
            ),
            parameters: {'a': authorFilter},
          );
          total = (countRes.first[0] as num?)?.toInt() ?? 0;
        }
        final rows = await conn!.execute(
          Sql.named(
            'SELECT * FROM ('
            '  SELECT DISTINCT ON (id) id, name, description, avatar_url, tags, '
            '  greeting, first_message, persona, personality, creator, character_version, updated_at, popularity '
            '  FROM characters WHERE author_user_id = @a::uuid '
            '  AND COALESCE(published, TRUE) '
            '  ORDER BY id, updated_at DESC '
            ') sub ORDER BY updated_at DESC NULLS LAST'
            '${hasPagination ? ' LIMIT @limit OFFSET @offset' : ''}',
          ),
          parameters: {
            'a': authorFilter,
            if (hasPagination) 'limit': limit,
            if (hasPagination) 'offset': offset,
          },
        );
        chars = rows.map((row) {
          final r = row.toColumnMap();
          return {
            'id': r['id'],
            'name': r['name'],
            'description': r['description'],
            'avatar_url': r['avatar_url'],
            'tags': CharacterCardMapper.decodeJson<List<String>>(
              r['tags'],
              const [],
            ),
            'greeting': r['greeting'],
            'first_mes': r['first_message'] ?? r['greeting'],
            'first_message': r['first_message'],
            'persona': r['persona'],
            'personality': r['personality'] ?? r['persona'],
            'creator': r['creator'],
            'character_version': r['character_version'],
            'updated_at': r['updated_at']?.toIso8601String(),
            'popularity': (r['popularity'] as num?)?.toInt() ?? 0,
          };
        }).toList();
        if (!hasPagination) total = chars.length;
      } else {
        if (hasPagination) {
          final countRes = await conn!.execute(
            'SELECT COUNT(DISTINCT id) FROM characters WHERE COALESCE(published, TRUE)',
          );
          total = (countRes.first[0] as num?)?.toInt() ?? 0;
        }
        final rows = await conn!.execute(
          Sql.named(
            'SELECT * FROM ('
            '  SELECT DISTINCT ON (id) id, name, description, avatar_url, tags, '
            '  greeting, first_message, persona, personality, creator, character_version, updated_at, popularity '
            '  FROM characters WHERE COALESCE(published, TRUE) '
            '  ORDER BY id, updated_at DESC '
            ') sub ORDER BY updated_at DESC NULLS LAST'
            '${hasPagination ? ' LIMIT @limit OFFSET @offset' : ''}',
          ),
          parameters: {
            if (hasPagination) 'limit': limit,
            if (hasPagination) 'offset': offset,
          },
        );
        chars = rows.map((row) {
          final r = row.toColumnMap();
          return {
            'id': r['id'],
            'name': r['name'],
            'description': r['description'],
            'avatar_url': r['avatar_url'],
            'tags': CharacterCardMapper.decodeJson<List<String>>(
              r['tags'],
              const [],
            ),
            'greeting': r['greeting'],
            'first_mes': r['first_message'] ?? r['greeting'],
            'first_message': r['first_message'],
            'persona': r['persona'],
            'personality': r['personality'] ?? r['persona'],
            'creator': r['creator'],
            'character_version': r['character_version'],
            'updated_at': r['updated_at']?.toIso8601String(),
            'popularity': (r['popularity'] as num?)?.toInt() ?? 0,
          };
        }).toList();
        if (!hasPagination) total = chars.length;
      }
    } catch (e) {
      total = SeedData.characters.length;
      chars = hasPagination
          ? SeedData.characters.skip(offset).take(limit).toList()
          : SeedData.characters;
    }
  } else {
    total = SeedData.characters.length;
    chars = hasPagination
        ? SeedData.characters.skip(offset).take(limit).toList()
        : SeedData.characters;
  }

  final summary = chars.map((c) {
    final raw = (c['avatar_url'] ?? c['avatarUrl'])?.toString();
    final json = CharacterCardMapper.toSummaryJson(
      c,
      avatarUrl: raw == null || raw.isEmpty ? null : resolveAvatarUrl(raw, uri),
    );
    // mine=1 额外带发布状态（前端据此分「已发布 / 未发布」）
    return onlyMine ? {...json, 'published': c['published'] == true} : json;
  }).toList();

  if (hasPagination) {
    return Response.json(body: {
      'items': summary,
      'total': total,
      'limit': limit,
      'offset': offset,
      'hasMore': offset + summary.length < total,
    });
  }

  return Response.json(body: summary);
}

// ---------------------------------------------------------------------------
// POST：发布（multipart/form-data）
// ---------------------------------------------------------------------------

/// 立绘大小上限（防滥用）
const _maxAvatarBytes = 10 * 1024 * 1024;

/// content-type → 扩展名白名单
const _avatarExtByMime = {
  'image/jpeg': '.jpg',
  'image/png': '.png',
  'image/webp': '.webp',
  'image/gif': '.gif',
};

Future<Response> _onPost(RequestContext context) async {
  final db = AppDatabase.instance;
  if (!db.isAvailable) await db.init();

  // 1) 可选鉴权：配置 PUBLISH_TOKEN 后要求请求头匹配（本地默认开放）
  final token = AppConfig.publishToken;
  if (token.isNotEmpty && context.request.headers['x-api-token'] != token) {
    return Response(statusCode: 401, body: 'Unauthorized');
  }

  // 2) PG 不可用：内存种子无法持久化上传，明确拒绝
  if (!db.isAvailable) {
    return Response(
      statusCode: 503,
      body: 'Service Unavailable: PostgreSQL is required for publishing',
    );
  }

  // 3) multipart 解析
  final FormData form;
  try {
    form = await context.request.formData();
  } catch (_) {
    return Response(
      statusCode: 400,
      body: 'Bad Request: expected multipart/form-data',
    );
  }

  // 4) card 字段 → data
  final cardRaw = form.fields['card'];
  if (cardRaw == null || cardRaw.isEmpty) {
    return Response(statusCode: 400, body: 'Bad Request: missing "card" field');
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(cardRaw);
  } catch (_) {
    return Response(
      statusCode: 400,
      body: 'Bad Request: "card" is not valid JSON',
    );
  }
  final data = CharacterCardMapper.normalizeCardJson(decoded);
  if (data == null || (data['name']?.toString().isEmpty ?? true)) {
    return Response(
      statusCode: 400,
      body: 'Bad Request: card must contain a non-empty "name"',
    );
  }

  // 5) 立绘落盘（先写盘后入库；写盘失败不入库）
  String? avatarUrl;
  final avatarFile = form.files['avatar'];
  if (avatarFile != null) {
    final ext = _avatarExtByMime[avatarFile.contentType.mimeType];
    if (ext == null) {
      return Response(
        statusCode: 415,
        body: 'Unsupported Media Type: avatar must be jpeg/png/webp/gif',
      );
    }
    final bytes = await avatarFile.readAsBytes();
    if (bytes.length > _maxAvatarBytes) {
      return Response(
        statusCode: 413,
        body: 'Payload Too Large: avatar > 10MB',
      );
    }

    final idForFile =
        CharacterCardMapper.cardToRow(
              data,
              characterId: form.fields['character_id'],
            )['id']
            as String;
    // 版本决策与 cardToRow 保持一致：field > 卡内 > '1.0'（避免空版本生成
    // `char-cricket-.jpg` 这类缺段文件名）
    final versionForFile =
        (form.fields['character_version']?.isNotEmpty ?? false)
        ? form.fields['character_version']!
        : ((data['character_version']?.toString().isNotEmpty ?? false)
              ? data['character_version'].toString()
              : '1.0');
    final filename =
        'char-${CharacterCardMapper.sanitizeIdForFile(idForFile)}-'
        '${CharacterCardMapper.sanitizeFilename(versionForFile)}$ext';

    try {
      final dir = Directory('public/uploads');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      File('public/uploads/$filename').writeAsBytesSync(bytes, flush: true);
      unawaited(
        ImageThumbnail.generateWebPThumbnails('public/uploads/$filename'),
      );
    } catch (e) {
      return Response(
        statusCode: 500,
        body: 'Internal Error: failed to save avatar',
      );
    }
    avatarUrl = '/uploads/$filename';
  } else {
    // 未上传文件时回退到卡内 avatar 外链：原样透传（服务端不抓取，防 SSRF）。
    // 卡内没有或为 "none" 占位值则存 NULL，App 侧走占位图。
    avatarUrl = CharacterCardMapper.normalizeAvatar(data['avatar']);
  }

  // 6) 投影 + upsert
  final row = CharacterCardMapper.cardToRow(
    data,
    characterId: form.fields['character_id'],
    characterVersion: form.fields['character_version'],
    avatarUrl: avatarUrl,
  );
  final id = row['id'] as String;
  final version = row['character_version'] as String;

  // 发布状态：App 旧客户端不带该字段 → 默认发布（true）；网页端显式传 0/1 支持草稿
  final pubField = form.fields['published']?.trim();
  final wantPublished = pubField == null ||
      pubField.isEmpty ||
      pubField == '1' ||
      pubField.toLowerCase() == 'true';

  final conn = (await db.connection)!;
  try {
    // 权限校验：若卡片已存在且设置了原作者，非原作者禁止覆盖或发布新版本
    final authorCheck = await conn.execute(
      Sql.named(
        'SELECT author_user_id FROM characters WHERE id = @id LIMIT 1',
      ),
      parameters: {'id': id},
    );
    final me = AuthService.userIdFromHeaders(context.request.headers);
    if (authorCheck.isNotEmpty) {
      final existingAuthor =
          authorCheck.first.toColumnMap()['author_user_id']?.toString();
      if (existingAuthor != null &&
          existingAuthor.isNotEmpty &&
          existingAuthor != me) {
        return Response.json(
          statusCode: 403,
          body: {'error': '只有角色卡的原作者可编辑该角色卡'},
        );
      }
    }

    // 存在性判定决定 action（避免依赖 xmax 等驱动相关的 RETURNING 技巧）。
    // 注意：postgres 3.5 驱动必须用 Sql.named 解析 @命名参数，
    // 直接传 String + parameters 会抛 "Maps are only supported by Sql.named"。
    final existing = await conn.execute(
      Sql.named(
        'SELECT 1 FROM characters WHERE id = @id AND character_version = @v',
      ),
      parameters: {'id': id, 'v': version},
    );
    final existed = existing.isNotEmpty;

    // characterUpsertSql 的命名参数与 cardToRow 行键一一对应，行 map 直接绑定
    await conn.execute(
      Sql.named(CharacterCardMapper.characterUpsertSql),
      parameters: row,
    );

    // 发布者回填与发布状态（带登录态才写，避免无主脏数据）：
    // - 新卡：记 author_user_id 并落 published
    // - 更新：仅在显式携带 published 字段时改发布状态（App 老版本不带字段则不动）
    if (me != null) {
      if (!existed) {
        await conn.execute(
          Sql.named(
            'UPDATE characters SET author_user_id = @me::uuid, published = @pub '
            'WHERE id = @id AND character_version = @v',
          ),
          parameters: {'me': me, 'pub': wantPublished, 'id': id, 'v': version},
        );
      } else if (pubField != null) {
        await conn.execute(
          Sql.named(
            'UPDATE characters SET published = @pub '
            'WHERE id = @id AND character_version = @v',
          ),
          parameters: {'pub': wantPublished, 'id': id, 'v': version},
        );
      }
    }

    return Response.json(
      statusCode: existed ? 200 : 201,
      body: {
        'id': id,
        'characterVersion': version,
        'avatarUrl': avatarUrl == null
            ? null
            : resolveAvatarUrl(avatarUrl, context.request.uri),
        'action': existed ? 'updated' : 'created',
      },
    );
  } catch (e) {
    return Response(statusCode: 500, body: 'Internal Error: $e');
  }
}
