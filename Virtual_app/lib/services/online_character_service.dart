import 'dart:convert';

import 'package:dio/dio.dart';

import '../models/character.dart';

/// 在线角色卡（来自 Virtual_background /api/characters）
///
/// 列表接口返回精简字段，详情接口返回完整角色卡。两种形态共用同一套解析，
/// 缺失字段自然为空，因此列表可以直接用于卡片墙展示，详情可以用于一键导入。
class OnlineCharacter {
  final String id;
  final String name;
  final String description;
  final String? avatarUrl;
  final List<String> tags;
  final String? greeting;
  final String? persona;
  final String? firstMessage;

  // --- 完整角色卡字段（CCv3 对齐，仅详情接口下发）---
  final String? nickname;
  final String? personality;
  final String? scenario;
  final String? systemPrompt;
  final String? postHistoryInstructions;
  final String? creatorNotes;
  final String? creator;
  final String? characterVersion;
  final String? source;
  final List<String> alternateGreetings;
  final List<String> groupOnlyGreetings;
  final List<CharacterExampleMessage> exampleMessages;
  final Map<String, dynamic> extensions;
  final Map<String, String> creatorNotesMultilingual;

  /// 世界书（详情接口下发的 `characterBook` 或 `character_book`；列表精简条目为 null）。
  /// 「加入角色库」导入时据此落库为独立 Lorebook，避免角色全在世界书的卡丢失内容。
  final Map<String, dynamic>? characterBook;

  // --- 社区与元数据扩展字段 ---
  final String? authorUserId;
  final String? authorNickname;
  final String? authorAvatar;
  final String? updatedAt;
  final int popularity;
  final bool published;
  final String? thoughtPattern;
  final String? mesExample;

  const OnlineCharacter({
    required this.id,
    required this.name,
    required this.description,
    this.avatarUrl,
    this.tags = const [],
    this.greeting,
    this.persona,
    this.firstMessage,
    this.nickname,
    this.personality,
    this.scenario,
    this.systemPrompt,
    this.postHistoryInstructions,
    this.creatorNotes,
    this.creator,
    this.characterVersion,
    this.source,
    this.alternateGreetings = const [],
    this.groupOnlyGreetings = const [],
    this.exampleMessages = const [],
    this.extensions = const {},
    this.creatorNotesMultilingual = const {},
    this.characterBook,
    this.authorUserId,
    this.authorNickname,
    this.authorAvatar,
    this.updatedAt,
    this.popularity = 0,
    this.published = true,
    this.thoughtPattern,
    this.mesExample,
  });

  factory OnlineCharacter.fromJson(Map<String, dynamic> json) {
    List<String> stringList(Object? raw) =>
        (raw as List<dynamic>? ?? []).map((e) => e.toString()).toList();

    final id = json['id']?.toString() ?? '';
    final name = json['name']?.toString() ?? '未命名';
    final nickname = json['nickname']?.toString();
    final description = json['description']?.toString() ?? '';
    final personality = json['personality']?.toString();
    final persona = json['persona']?.toString();
    final scenario = json['scenario']?.toString();

    // 首条问候语优先级：snake_case 标准字段 > camelCase / 历史字段
    final firstMsg = json['first_mes']?.toString() ??
        json['first_message']?.toString() ??
        json['firstMessage']?.toString() ??
        json['greeting']?.toString();

    final avatar =
        json['avatar_url']?.toString() ?? json['avatarUrl']?.toString();
    final tags = stringList(json['tags']);
    final altGreetings = stringList(
      json['alternate_greetings'] ?? json['alternateGreetings'],
    );
    final groupGreetings = stringList(
      json['group_only_greetings'] ?? json['groupOnlyGreetings'],
    );

    final rawExamples = json['example_messages'] ?? json['exampleMessages'];
    final mesExampleStr =
        json['mes_example']?.toString() ?? json['mesExample']?.toString();
    List<CharacterExampleMessage> exampleMsgs = [];
    if (rawExamples is List && rawExamples.isNotEmpty) {
      exampleMsgs = rawExamples
          .map((e) => CharacterExampleMessage.fromJson(
              e is Map<String, dynamic> ? e : Map<String, dynamic>.from(e as Map)))
          .toList();
    } else if (mesExampleStr != null && mesExampleStr.isNotEmpty) {
      exampleMsgs = Character.parseMesExample(mesExampleStr, charName: name);
    }

    final extMap = json['extensions'] is Map
        ? Map<String, dynamic>.from(json['extensions'] as Map)
        : <String, dynamic>{};

    final rawMultilingual =
        json['creator_notes_multilingual'] ?? json['creatorNotesMultilingual'];
    final notesMultilingual = rawMultilingual is Map
        ? rawMultilingual.map((k, v) => MapEntry(k.toString(), v.toString()))
        : <String, String>{};

    final rawBook = json['character_book'] ?? json['characterBook'];
    final book =
        rawBook is Map ? Map<String, dynamic>.from(rawBook) : null;

    final popularityVal = json['popularity'] is num
        ? (json['popularity'] as num).toInt()
        : int.tryParse(json['popularity']?.toString() ?? '0') ?? 0;

    return OnlineCharacter(
      id: id,
      name: name,
      nickname: nickname,
      description: description,
      avatarUrl: avatar,
      tags: tags,
      greeting: firstMsg,
      persona: persona,
      firstMessage: firstMsg,
      personality: personality,
      scenario: scenario,
      systemPrompt: json['system_prompt']?.toString() ??
          json['systemPrompt']?.toString(),
      postHistoryInstructions: json['post_history_instructions']?.toString() ??
          json['postHistoryInstructions']?.toString(),
      creatorNotes: json['creator_notes']?.toString() ??
          json['creatorNotes']?.toString(),
      creator: json['creator']?.toString(),
      characterVersion: json['character_version']?.toString() ??
          json['characterVersion']?.toString(),
      source: json['source']?.toString(),
      alternateGreetings: altGreetings,
      groupOnlyGreetings: groupGreetings,
      exampleMessages: exampleMsgs,
      extensions: extMap,
      creatorNotesMultilingual: notesMultilingual,
      characterBook: book,
      authorUserId: json['author_user_id']?.toString() ??
          json['authorUserId']?.toString(),
      authorNickname: json['author_nickname']?.toString() ??
          json['authorNickname']?.toString(),
      authorAvatar: json['author_avatar']?.toString() ??
          json['authorAvatar']?.toString(),
      updatedAt:
          json['updated_at']?.toString() ?? json['updatedAt']?.toString(),
      popularity: popularityVal,
      published: json['published'] == null ? true : (json['published'] == true),
      thoughtPattern: json['thought_pattern']?.toString() ??
          json['thoughtPattern']?.toString(),
      mesExample: mesExampleStr,
    );
  }

  /// 序列化为规范 JSON（兼具标准 snake_case 权威字段与 camelCase 镜像）
  Map<String, dynamic> toJson() => {
        // 权威 snake_case 标准字段
        'id': id,
        'name': name,
        'nickname': nickname ?? '',
        'description': description,
        'personality': personality ?? '',
        'scenario': scenario ?? '',
        'first_mes': firstMessage ?? greeting ?? '',
        'mes_example': mesExample ?? '',
        'system_prompt': systemPrompt ?? '',
        'post_history_instructions': postHistoryInstructions ?? '',
        'creator_notes': creatorNotes ?? '',
        'creator': creator ?? '',
        'character_version': characterVersion ?? '1.0',
        'tags': tags,
        'alternate_greetings': alternateGreetings,
        'group_only_greetings': groupOnlyGreetings,
        'avatar_url': avatarUrl,
        'source': source ?? '',
        'example_messages': exampleMessages.map((e) => e.toJson()).toList(),
        'extensions': extensions,
        'creator_notes_multilingual': creatorNotesMultilingual,
        'character_book': characterBook,
        'author_user_id': authorUserId,
        'author_nickname': authorNickname,
        'author_avatar': authorAvatar,
        'thought_pattern': thoughtPattern ?? '',
        'published': published,
        'updated_at': updatedAt,
        'popularity': popularity,

        // 兼容 camelCase 镜像
        'thoughtPattern': thoughtPattern ?? '',
        'avatarUrl': avatarUrl,
        'greeting': firstMessage ?? greeting ?? '',
        'firstMessage': firstMessage ?? greeting ?? '',
        'persona': personality ?? '',
        'systemPrompt': systemPrompt ?? '',
        'postHistoryInstructions': postHistoryInstructions ?? '',
        'creatorNotes': creatorNotes ?? '',
        'characterVersion': characterVersion ?? '1.0',
        'alternateGreetings': alternateGreetings,
        'groupOnlyGreetings': groupOnlyGreetings,
        'exampleMessages': exampleMessages.map((e) => e.toJson()).toList(),
        'creatorNotesMultilingual': creatorNotesMultilingual,
        'characterBook': characterBook,
        'authorUserId': authorUserId,
        'authorNickname': authorNickname,
        'authorAvatar': authorAvatar,
        'updatedAt': updatedAt,
      };

  /// 是否为完整角色卡（含结构化人设），而非列表精简条目
  bool get isFullCard =>
      exampleMessages.isNotEmpty || personality != null || scenario != null;

  /// 导入到本地时写入 [Character.extensions] 的内容
  ///
  /// 除卡片自带扩展外，额外写入 `sourceId`（= 后端角色 ID）。本地 id 是
  /// `createCharacter` 内部现生成的 uuid，后端 ID 若不留存就无从查重，
  /// 同一个在线角色会被反复导入成多个副本。
  Map<String, dynamic> get importExtensions => <String, dynamic>{
        ...extensions,
        if (id.isNotEmpty) 'sourceId': id,
      };

  /// 转为本地 Character（用于一键导入）
  Character toCharacter() => Character(
        id: id,
        name: name,
        nickname: nickname,
        description: description,
        // 后端未单独下发 persona 时，退回 greeting 语义，避免丢失旧数据
        personality: personality,
        scenario: scenario,
        firstMessage: firstMessage ?? greeting,
        avatarPath: avatarUrl,
        creatorNotes: creatorNotes,
        systemPrompt: systemPrompt,
        postHistoryInstructions: postHistoryInstructions,
        thoughtPattern: thoughtPattern,
        tags: tags,
        alternateGreetings: alternateGreetings,
        exampleMessages: exampleMessages,
        groupOnlyGreetings: groupOnlyGreetings,
        creator: creator,
        characterVersion: characterVersion,
        source: source ?? 'Virtual backend',
        extensions: importExtensions,
        creatorNotesMultilingual: creatorNotesMultilingual,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
}

/// 在线角色卡服务：从本地 Virtual_background 后端拉取
class OnlineCharacterService {
  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 4),
    receiveTimeout: const Duration(seconds: 8),
  ));

  /// 拉取在线角色卡列表；[backendBaseUrl] 为空时返回空
  Future<List<OnlineCharacter>> fetchCharacters(
    String backendBaseUrl, {
    int? limit,
    int? offset,
  }) async {
    final base = _normalizeBase(backendBaseUrl);
    if (base.isEmpty) return const [];
    final q = <String, dynamic>{
      if (limit != null) 'limit': limit,
      if (offset != null) 'offset': offset,
    };
    final res = await _dio.get<dynamic>(
      '$base/api/characters',
      queryParameters: q.isNotEmpty ? q : null,
      options: Options(responseType: ResponseType.json),
    );
    final dynamic data = res.data;
    final List<dynamic> list;
    if (data is List) {
      list = data;
    } else if (data is Map && data['items'] is List) {
      list = data['items'] as List;
    } else {
      list = const [];
    }
    return list
        .map((e) => OnlineCharacter.fromJson(
            e is Map<String, dynamic> ? e : jsonDecode(jsonEncode(e))))
        .toList();
  }

  /// 分页拉取在线角色卡列表，返回 items、total 和 hasMore
  Future<({List<OnlineCharacter> items, int total, bool hasMore})> fetchCharactersPaged(
    String backendBaseUrl, {
    int limit = 20,
    int offset = 0,
  }) async {
    final base = _normalizeBase(backendBaseUrl);
    if (base.isEmpty) {
      return (items: const <OnlineCharacter>[], total: 0, hasMore: false);
    }
    final res = await _dio.get<dynamic>(
      '$base/api/characters',
      queryParameters: {'limit': limit, 'offset': offset},
      options: Options(responseType: ResponseType.json),
    );
    final dynamic data = res.data;
    if (data is Map) {
      final itemsRaw = data['items'] as List<dynamic>? ?? const [];
      final total = (data['total'] as num?)?.toInt() ?? itemsRaw.length;
      final hasMore = data['hasMore'] == true;
      final items = itemsRaw
          .map((e) => OnlineCharacter.fromJson(
              e is Map<String, dynamic> ? e : jsonDecode(jsonEncode(e))))
          .toList();
      return (items: items, total: total, hasMore: hasMore);
    } else if (data is List) {
      final items = data
          .map((e) => OnlineCharacter.fromJson(
              e is Map<String, dynamic> ? e : jsonDecode(jsonEncode(e))))
          .toList();
      return (items: items, total: items.length, hasMore: false);
    }
    return (items: const <OnlineCharacter>[], total: 0, hasMore: false);
  }

  /// 拉取单张完整角色卡（`/api/characters/:id`）
  ///
  /// 列表接口为节省带宽只下发卡片墙所需字段；一键导入必须走详情接口，
  /// 否则 exampleMessages / personality 等核心人设会丢失。
  Future<OnlineCharacter> fetchCharacter(
    String backendBaseUrl,
    String id,
  ) async {
    final base = _normalizeBase(backendBaseUrl);
    final res = await _dio.get<Map<String, dynamic>>(
      '$base/api/characters/${Uri.encodeComponent(id)}',
      options: Options(responseType: ResponseType.json),
    );
    return OnlineCharacter.fromJson(res.data ?? const {});
  }

  String _normalizeBase(String backendBaseUrl) {
    final base = backendBaseUrl.trim();
    if (base.isEmpty) return '';
    return base.endsWith('/') ? base.substring(0, base.length - 1) : base;
  }
}
