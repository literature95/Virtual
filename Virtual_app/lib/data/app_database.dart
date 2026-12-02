import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'dart:convert';

import '../models/character.dart';
import '../models/chat_message.dart';
import '../models/conversation.dart';
import '../models/endpoint.dart';
import '../models/lorebook.dart';
import '../models/preset.dart';
import '../models/regex_rule.dart';
import '../models/chat_theme.dart';
import '../models/persona.dart';
import '../models/plugin.dart';
import 'sqlite_storage.dart';
import '../services/cloud_sync_service.dart';

/// 本地数据库（支持 SQLite 高性能引擎 + SharedPreferences 平滑降级）
/// 确保超长会话（数千条消息）在移动端秒级读写且具备断网韧性
class AppDatabase extends ChangeNotifier {
  static AppDatabase? _instance;
  final SharedPreferences _prefs;
  final _uuid = const Uuid();
  final AppSqliteStorage? _sqlite;

  AppDatabase._(this._prefs, [this._sqlite]);

  /// 底层 SQLite 存储引擎（当前平台支持并初始化成功时非空）
  AppSqliteStorage? get sqlite => _sqlite;

  static Future<AppDatabase> init({AppSqliteStorage? sqliteStorage}) async {
    if (_instance != null) return _instance!;
    final prefs = await SharedPreferences.getInstance();
    
    AppSqliteStorage? sqlite = sqliteStorage;
    if (sqlite == null) {
      try {
        final storage = AppSqliteStorage();
        final success = await storage.init();
        if (success) {
          sqlite = storage;
          await storage.migrateFromPrefs(prefs);
        }
      } catch (e) {
        debugPrint('SQLite 引擎暂不可用，保持 SharedPreferences 运行: $e');
      }
    }

    final db = AppDatabase._(prefs, sqlite);
    db._migrateLegacyMessages();
    _instance = db;
    return _instance!;
  }

  /// 是否已完成初始化
  static bool get isInitialized => _instance != null;

  /// 已初始化实例的同步访问入口（角色卡导入等场景需要直接落世界书）
  static AppDatabase get instance {
    final i = _instance;
    if (i == null) {
      throw StateError('AppDatabase 尚未初始化，请先调用 AppDatabase.init()');
    }
    return i;
  }

  // ---------- 存储键 ----------
  static const _kCharacters = 'db_characters';
  static const _kConversations = 'db_conversations';
  /// 旧版整表 key（`db_messages_<convId>`），仅迁移时读取，新数据不再写入
  static const _kMessagesLegacy = 'db_messages_';
  /// 新版单条 key：`db_msg_<convId>_<msgId>`，避免每条消息 O(n) 全表重写
  static const _kMessagesOne = 'db_msg_';
  static const _kEndpoints = 'db_endpoints';
  static const _kLorebooks = 'db_lorebooks';
  static const _kPresets = 'db_presets';
  static const _kRegexRules = 'db_regex';
  static const _kThemes = 'db_themes';
  static const _kPersonas = 'db_personas';
  static const _kPlugins = 'db_plugins';
  /// 角色书架：{characterId: 加入时间 ISO}（有序，最新加入在前）
  static const _kCharacterShelf = 'db_character_shelf';

  // ---------- 通用读写 ----------
  List<Map<String, dynamic>> _readList(String key) {
    final raw = _prefs.getString(key);
    if (raw == null) return [];
    try {
      return List<Map<String, dynamic>>.from(jsonDecode(raw));
    } catch (_) {
      return [];
    }
  }

  void _writeList(String key, List<Map<String, dynamic>> list) {
    _prefs.setString(key, jsonEncode(list));
  }

  String newUuid() => _uuid.v4();

  // ========== 角色 ==========
  List<Character> getCharacters() {
    return _readList(_kCharacters).map((m) => Character.fromJson(m)).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  Character? getCharacter(String uuid) {
    try {
      return getCharacters().firstWhere((c) => c.id == uuid);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCharacter(Character character) async {
    final list = _readList(_kCharacters);
    final index = list.indexWhere((m) => m['id'] == character.id);
    if (index >= 0) {
      list[index] = character.toJson();
    } else {
      list.add(character.toJson());
    }
    _writeList(_kCharacters, list);
    notifyListeners();
  }

  Future<void> deleteCharacter(String uuid) async {
    final list = _readList(_kCharacters);
    list.removeWhere((m) => m['id'] == uuid);
    _writeList(_kCharacters, list);
    notifyListeners();
  }

  // ========== 对话 ==========
  List<Conversation> getConversations() {
    return _readList(_kConversations)
        .map((m) => Conversation.fromJson(m))
        .toList()
      ..sort((a, b) {
        if (a.isPinned != b.isPinned) return b.isPinned ? 1 : -1;
        return (b.lastMessageAt ?? b.updatedAt)
            .compareTo(a.lastMessageAt ?? a.updatedAt);
      });
  }

  Conversation? getConversation(String uuid) {
    try {
      return getConversations().firstWhere((c) => c.id == uuid);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveConversation(Conversation conv) async {
    final list = _readList(_kConversations);
    final index = list.indexWhere((m) => m['id'] == conv.id);
    if (index >= 0) {
      list[index] = conv.toJson();
    } else {
      list.add(conv.toJson());
    }
    _writeList(_kConversations, list);
    notifyListeners();
  }

  Future<void> deleteConversation(String uuid) async {
    final list = _readList(_kConversations);
    list.removeWhere((m) => m['id'] == uuid);
    _writeList(_kConversations, list);
    // 清消息：新版单条 key + 旧版整表 key（幂等）+ 缓存
    final msgPrefix = '$_kMessagesOne${uuid}_';
    final msgKeys =
        _prefs.getKeys().where((k) => k.startsWith(msgPrefix)).toList();
    for (final key in msgKeys) {
      _prefs.remove(key);
    }
    _prefs.remove('$_kMessagesLegacy$uuid');
    _msgCache.remove(uuid);
    notifyListeners();
  }

  // ========== 消息 ==========
  /// 消息内存缓存：convId → 消息列表（按时间升序）。
  /// 缓存是读写的一致视图，单条 key 只是持久化格式——
  /// 这样 saveMessage 只写一条 key（O(1)），不再整表重写。
  final Map<String, List<ChatMessage>> _msgCache = {};

  /// 旧版整表 key 一次性迁移到单条 key（幂等）：迁移后删除旧 key
  void _migrateLegacyMessages() {
    final legacyKeys = _prefs.getKeys().where((k) => k.startsWith(_kMessagesLegacy)).toList();
    for (final key in legacyKeys) {
      final convId = key.substring(_kMessagesLegacy.length);
      if (convId.isEmpty) continue;
      _migrateLegacyConversation(convId);
    }
  }

  /// 单个对话的旧数据迁移（幂等，坏数据直接丢弃旧 key）
  void _migrateLegacyConversation(String conversationId) {
    final legacyKey = '$_kMessagesLegacy$conversationId';
    final raw = _prefs.getString(legacyKey);
    if (raw == null) return;
    List<Map<String, dynamic>> list;
    try {
      list = List<Map<String, dynamic>>.from(jsonDecode(raw));
    } catch (_) {
      _prefs.remove(legacyKey);
      return;
    }
    for (final m in list) {
      final id = m['id']?.toString();
      if (id == null || id.isEmpty) continue;
      _prefs.setString(_msgKey(conversationId, id), jsonEncode(m));
    }
    _prefs.remove(legacyKey);
  }

  String _msgKey(String conversationId, String messageId) =>
      '$_kMessagesOne${conversationId}_$messageId';

  /// 从单条 key 装载一个对话的全部消息进缓存（无数据时缓存空列表）
  void _loadMessagesIntoCache(String conversationId) {
    final prefix = '$_kMessagesOne${conversationId}_';
    final keys =
        _prefs.getKeys().where((k) => k.startsWith(prefix)).toList();
    final messages = <ChatMessage>[];
    for (final key in keys) {
      try {
        final m = jsonDecode(_prefs.getString(key) ?? '');
        if (m is Map<String, dynamic>) {
          messages.add(ChatMessage.fromJson(m));
        }
      } catch (_) {
        // 坏数据跳过
      }
    }
    messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    _msgCache[conversationId] = messages;
  }

  List<ChatMessage> getMessages(String conversationId) {
    if (!_msgCache.containsKey(conversationId)) {
      // 先做该对话的懒迁移（兼容旧版本写入的数据），再装载缓存
      _migrateLegacyConversation(conversationId);
      _loadMessagesIntoCache(conversationId);
    }
    return List<ChatMessage>.from(_msgCache[conversationId]!);
  }

  Future<void> saveMessage(String conversationId, ChatMessage msg) async {
    final cached =
        _msgCache.putIfAbsent(conversationId, () => <ChatMessage>[]);
    final index = cached.indexWhere((m) => m.id == msg.id);
    if (index >= 0) {
      cached[index] = msg;
    } else {
      cached.add(msg);
      cached.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    }
    if (_sqlite?.isOpen == true) {
      await _sqlite!.saveMessage(conversationId, msg);
    }
    _prefs.setString(_msgKey(conversationId, msg.id), jsonEncode(msg.toJson()));
    notifyListeners();
  }

  Future<void> deleteMessage(String conversationId, String messageId) async {
    _msgCache[conversationId]?.removeWhere((m) => m.id == messageId);
    if (_sqlite?.isOpen == true) {
      await _sqlite!.deleteMessage(conversationId, messageId);
    }
    _prefs.remove(_msgKey(conversationId, messageId));
    notifyListeners();
  }

  /// 清空指定对话的所有消息（含旧版整表 key，幂等）
  Future<void> clearMessages(String conversationId) async {
    _msgCache[conversationId] = [];
    if (_sqlite?.isOpen == true) {
      await _sqlite!.clearMessages(conversationId);
    }
    final prefix = '$_kMessagesOne${conversationId}_';
    final keys = _prefs.getKeys().where((k) => k.startsWith(prefix)).toList();
    for (final key in keys) {
      _prefs.remove(key);
    }
    _prefs.remove('$_kMessagesLegacy$conversationId');
    notifyListeners();
  }

  // ========== 端点 ==========
  List<LlmEndpoint> getLlmEndpoints() {
    return _readList(_kEndpoints)
        .map((m) => LlmEndpoint.fromJson(m))
        .toList()
      ..sort((a, b) {
        if (a.isDefault != b.isDefault) return b.isDefault ? 1 : -1;
        return b.updatedAt.compareTo(a.updatedAt);
      });
  }

  LlmEndpoint? getDefaultLlmEndpoint() {
    final endpoints = getLlmEndpoints();
    try {
      return endpoints.firstWhere((e) => e.isDefault);
    } catch (_) {
      return endpoints.isNotEmpty ? endpoints.first : null;
    }
  }

  Future<void> saveEndpoint(LlmEndpoint endpoint) async {
    final list = _readList(_kEndpoints);
    if (endpoint.isDefault) {
      for (int i = 0; i < list.length; i++) {
        if (list[i]['id'] != endpoint.id) {
          list[i]['isDefault'] = false;
        }
      }
    }
    final index = list.indexWhere((m) => m['id'] == endpoint.id);
    if (index >= 0) {
      list[index] = endpoint.toJson();
    } else {
      list.add(endpoint.toJson());
    }
    _writeList(_kEndpoints, list);
    notifyListeners();
  }

  Future<void> deleteEndpoint(String uuid) async {
    final list = _readList(_kEndpoints);
    list.removeWhere((m) => m['id'] == uuid);
    _writeList(_kEndpoints, list);
    notifyListeners();
  }

  // ========== Lorebook ==========
  List<Lorebook> getLorebooks() {
    return _readList(_kLorebooks).map((m) => Lorebook.fromJson(m)).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  Future<void> saveLorebook(Lorebook lorebook) async {
    final list = _readList(_kLorebooks);
    final index = list.indexWhere((m) => m['id'] == lorebook.id);
    if (index >= 0) {
      list[index] = lorebook.toJson();
    } else {
      list.add(lorebook.toJson());
    }
    _writeList(_kLorebooks, list);
    notifyListeners();
    _syncPushLorebook(lorebook);
  }

  Future<void> deleteLorebook(String id) async {
    final list = _readList(_kLorebooks);
    list.removeWhere((m) => m['id'] == id);
    _writeList(_kLorebooks, list);
    notifyListeners();
    _syncDeleteLorebook(id);
  }

  void _syncPushLorebook(Lorebook lorebook) {
    final rawAuth = _prefs.getString('auth_session');
    if (rawAuth == null) return;
    try {
      final token = (jsonDecode(rawAuth) as Map<String, dynamic>)['token']?.toString();
      final backend = _prefs.getString('backend_base_url') ?? 'https://virtual.literature95.com';
      if (token != null && token.isNotEmpty) {
        CloudSyncService.instance.pushLorebook(backend, token, lorebook);
      }
    } catch (_) {}
  }

  void _syncDeleteLorebook(String id) {
    final rawAuth = _prefs.getString('auth_session');
    if (rawAuth == null) return;
    try {
      final token = (jsonDecode(rawAuth) as Map<String, dynamic>)['token']?.toString();
      final backend = _prefs.getString('backend_base_url') ?? 'https://virtual.literature95.com';
      if (token != null && token.isNotEmpty) {
        CloudSyncService.instance.deleteLorebook(backend, token, id);
      }
    } catch (_) {}
  }

  // ========== 预设 ==========
  List<Preset> getPresets() {
    return _readList(_kPresets).map((m) => Preset.fromJson(m)).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  Preset? getActivePreset() {
    try {
      return getPresets().firstWhere((p) => p.isActive);
    } catch (_) {
      return null;
    }
  }

  Future<void> savePreset(Preset preset) async {
    final list = _readList(_kPresets);
    if (preset.isActive) {
      for (int i = 0; i < list.length; i++) {
        if (list[i]['id'] != preset.id) {
          list[i]['isActive'] = false;
        }
      }
    }
    final index = list.indexWhere((m) => m['id'] == preset.id);
    if (index >= 0) {
      list[index] = preset.toJson();
    } else {
      list.add(preset.toJson());
    }
    _writeList(_kPresets, list);
    notifyListeners();
  }

  Future<void> deletePreset(String id) async {
    final list = _readList(_kPresets);
    list.removeWhere((m) => m['id'] == id);
    _writeList(_kPresets, list);
    notifyListeners();
  }

  // ========== 正则规则 ==========
  List<RegexRule> getRegexRules() {
    return _readList(_kRegexRules).map((m) => RegexRule.fromJson(m)).toList()
      ..sort((a, b) => a.order.compareTo(b.order));
  }

  Future<void> saveRegexRule(RegexRule rule) async {
    final list = _readList(_kRegexRules);
    final index = list.indexWhere((m) => m['id'] == rule.id);
    if (index >= 0) {
      list[index] = rule.toJson();
    } else {
      list.add(rule.toJson());
    }
    _writeList(_kRegexRules, list);
    notifyListeners();
  }

  Future<void> deleteRegexRule(String id) async {
    final list = _readList(_kRegexRules);
    list.removeWhere((m) => m['id'] == id);
    _writeList(_kRegexRules, list);
    notifyListeners();
  }

  // ========== 主题 ==========
  List<ChatTheme> getThemes() {
    return _readList(_kThemes).map((m) => ChatTheme.fromJson(m)).toList()
      ..sort((a, b) {
        if (a.isActive != b.isActive) return b.isActive ? 1 : -1;
        return b.name.compareTo(a.name);
      });
  }

  ChatTheme? getActiveTheme() {
    try {
      return getThemes().firstWhere((t) => t.isActive);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveTheme(ChatTheme theme) async {
    final list = _readList(_kThemes);
    if (theme.isActive) {
      for (int i = 0; i < list.length; i++) {
        if (list[i]['id'] != theme.id) {
          list[i]['isActive'] = false;
        }
      }
    }
    final index = list.indexWhere((m) => m['id'] == theme.id);
    if (index >= 0) {
      list[index] = theme.toJson();
    } else {
      list.add(theme.toJson());
    }
    _writeList(_kThemes, list);
    notifyListeners();
  }

  Future<void> deleteTheme(String id) async {
    final list = _readList(_kThemes);
    list.removeWhere((m) => m['id'] == id);
    _writeList(_kThemes, list);
    notifyListeners();
  }

  // ========== Persona ==========
  List<Persona> getPersonas() {
    return _readList(_kPersonas).map((m) => Persona.fromJson(m)).toList()
      ..sort((a, b) {
        if (a.isActive != b.isActive) return b.isActive ? 1 : -1;
        return b.updatedAt.compareTo(a.updatedAt);
      });
  }

  Persona? getActivePersona() {
    try {
      return getPersonas().firstWhere((p) => p.isActive);
    } catch (_) {
      return null;
    }
  }

  Future<void> savePersona(Persona persona) async {
    final list = _readList(_kPersonas);
    if (persona.isActive) {
      for (int i = 0; i < list.length; i++) {
        if (list[i]['id'] != persona.id) {
          list[i]['isActive'] = false;
        }
      }
    }
    final index = list.indexWhere((m) => m['id'] == persona.id);
    if (index >= 0) {
      list[index] = persona.toJson();
    } else {
      list.add(persona.toJson());
    }
    _writeList(_kPersonas, list);
    notifyListeners();
  }

  Future<void> deletePersona(String id) async {
    final list = _readList(_kPersonas);
    list.removeWhere((m) => m['id'] == id);
    _writeList(_kPersonas, list);
    notifyListeners();
  }

  // ========== 插件 ==========
  List<InstalledPlugin> getPlugins() {
    return _readList(_kPlugins)
        .map((m) => InstalledPlugin.fromJson(m))
        .toList()
      ..sort((a, b) {
        if (a.enabled != b.enabled) return a.enabled ? -1 : 1;
        return a.name.compareTo(b.name);
      });
  }

  Future<void> savePlugin(InstalledPlugin plugin) async {
    final list = _readList(_kPlugins);
    final index = list.indexWhere((m) => m['id'] == plugin.id);
    if (index >= 0) {
      list[index] = plugin.toJson();
    } else {
      list.add(plugin.toJson());
    }
    _writeList(_kPlugins, list);
    notifyListeners();
  }

  Future<void> deletePlugin(String id) async {
    final list = _readList(_kPlugins);
    list.removeWhere((m) => m['id'] == id);
    _writeList(_kPlugins, list);
    notifyListeners();
  }

  // ========== 角色书架 ==========
  /// 书架上已加入的角色 ID（按加入时间倒序，最新在前）。
  /// 角色卡不会自动入架 —— 只有用户在详情页点「加入书架」才会写入。
  List<String> getCharacterShelf() {
    final raw = _prefs.getString(_kCharacterShelf);
    if (raw == null) return [];
    try {
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final entries = map.entries.toList()
        ..sort((a, b) {
          final ta = DateTime.tryParse(a.value.toString());
          final tb = DateTime.tryParse(b.value.toString());
          if (ta == null || tb == null) return 0;
          return tb.compareTo(ta); // 最新加入在前
        });
      return entries.map((e) => e.key).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> addToCharacterShelf(String characterId) async {
    final map = _readShelfMap();
    map[characterId] = DateTime.now().toIso8601String();
    _writeShelfMap(map);
    notifyListeners();
  }

  Future<void> removeFromCharacterShelf(String characterId) async {
    final map = _readShelfMap();
    map.remove(characterId);
    _writeShelfMap(map);
    notifyListeners();
  }

  /// 清空整个角色库（测试 harness 与「清空库」入口共用）
  Future<void> clearCharacterShelf() async {
    await _prefs.remove(_kCharacterShelf);
    notifyListeners();
  }

  Map<String, dynamic> _readShelfMap() {
    final raw = _prefs.getString(_kCharacterShelf);
    if (raw == null) return {};
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  void _writeShelfMap(Map<String, dynamic> map) {
    _prefs.setString(_kCharacterShelf, jsonEncode(map));
  }
}
