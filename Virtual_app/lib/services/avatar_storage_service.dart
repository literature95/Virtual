import 'dart:convert' show base64Decode, base64Encode;
import 'dart:io' show Directory, File;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb, visibleForTesting;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../utils/image_data.dart';

/// 角色立绘与头像持久化本地存储服务
///
/// 解决以下关键痛点：
/// 1. 角色卡加入角色库后，头像仍是后端网络 URL，离线/断网时无立绘（README #308）；
/// 2. PNG 角色卡导入时，将整张多兆卡图编码为 data URL 塞进 SharedPreferences，
///    导致存储暴涨与卡顿；
/// 3. 本地新建/编辑角色无法持久化本地自定义立绘。
///
/// 方案：
/// - 原生平台：持久化保存到 `<ApplicationDocumentsDirectory>/avatars/`；
/// - Web 端：受限于浏览器沙盒，安全回退为网络 URL 或 data URL；
/// - 单测环境：允许注入 `directoryProvider`，无需依赖底层 platform channel。
class AvatarStorageService {
  static AvatarStorageService _instance = AvatarStorageService();
  static AvatarStorageService get instance => _instance;
  @visibleForTesting
  static set instance(AvatarStorageService custom) => _instance = custom;

  final Future<Directory> Function()? _customDirProvider;
  final Dio _dio;
  final Uuid _uuid = const Uuid();

  AvatarStorageService({
    Future<Directory> Function()? directoryProvider,
    Dio? dio,
  })  : _customDirProvider = directoryProvider,
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 20),
              ),
            );

  /// 获取持久化头像目录（非 Web 环境）
  Future<Directory?> getAvatarDirectory() async {
    if (kIsWeb) return null;
    final Directory baseDir;
    final provider = _customDirProvider;
    if (provider != null) {
      baseDir = await provider();
    } else {
      baseDir = await getApplicationDocumentsDirectory();
    }
    final dir = Directory('${baseDir.path}/avatars');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 安全清洗 ID 作为文件名
  String _sanitizeTargetId(String? targetId) {
    if (targetId == null || targetId.trim().isEmpty) {
      return _uuid.v4();
    }
    final cleaned = targetId.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    return cleaned.isEmpty ? _uuid.v4() : cleaned;
  }

  /// 将原始图片字节写入本地独立持久化目录
  /// 返回本地绝对文件路径（Web 端返回 data URL）
  Future<String?> saveAvatarBytes(
    Uint8List bytes, {
    String? targetId,
    String extension = 'png',
  }) async {
    if (bytes.isEmpty) return null;

    final ext = extension.replaceAll('.', '').toLowerCase();
    if (kIsWeb) {
      final mime = ext == 'png'
          ? 'image/png'
          : ext == 'webp'
              ? 'image/webp'
              : 'image/jpeg';
      return 'data:$mime;base64,${base64Encode(bytes)}';
    }

    try {
      final dir = await getAvatarDirectory();
      if (dir == null) return null;

      final safeId = _sanitizeTargetId(targetId);
      final filename = 'char_$safeId.$ext';
      final file = File('${dir.path}/$filename');

      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (e) {
      debugPrint('保存头像字节失败: $e');
      return null;
    }
  }

  /// 将 base64 data URL 解码并持久化落盘
  /// 返回本地绝对文件路径
  Future<String?> saveAvatarFromDataUrl(
    String dataUrl, {
    String? targetId,
  }) async {
    final parsed = parseDataUrl(dataUrl);
    if (parsed == null) return null;

    try {
      final mime = parsed.$1.toLowerCase();
      final ext = mime.contains('png')
          ? 'png'
          : mime.contains('webp')
              ? 'webp'
              : 'jpg';
      final bytes = base64Decode(parsed.$2);
      return await saveAvatarBytes(bytes, targetId: targetId, extension: ext);
    } catch (e) {
      debugPrint('解析/保存 dataUrl 头像失败: $e');
      return null;
    }
  }

  /// 下载远程网络立绘并持久化保存到本地
  /// 返回本地绝对文件路径；下载或网络失败时返回 null
  Future<String?> downloadAndSaveAvatar(
    String url, {
    String? targetId,
    Dio? dioOverride,
  }) async {
    if (kIsWeb || !url.startsWith('http')) return null;

    try {
      final dio = dioOverride ?? _dio;
      final uri = Uri.tryParse(url);
      var ext = 'png';
      if (uri != null) {
        final last = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '';
        if (last.contains('.')) {
          final candidate = last.split('.').last.toLowerCase();
          if (['png', 'jpg', 'jpeg', 'webp', 'gif'].contains(candidate)) {
            ext = candidate;
          }
        }
      }

      final response = await dio.get<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          followRedirects: true,
        ),
      );

      final data = response.data;
      if (data == null || data.isEmpty) return null;

      return await saveAvatarBytes(
        Uint8List.fromList(data),
        targetId: targetId,
        extension: ext,
      );
    } catch (e) {
      debugPrint('下载立绘失败 ($url): $e');
      return null;
    }
  }

  /// 确保头像/立绘尽量持久化为本地绝对路径
  /// - 若为 null 或空，返回 null；
  /// - 若在 Web 端，原样返回；
  /// - 若已经是本地已存在文件，原样返回；
  /// - 若为 data URL，自动解码落盘；
  /// - 若为 http(s) 网络图片，尝试下载落盘；若下载失败则优雅降级返回原 URL；
  Future<String?> ensureLocalAvatar(
    String? pathOrUrl, {
    String? targetId,
    Dio? dioOverride,
  }) async {
    if (pathOrUrl == null || pathOrUrl.trim().isEmpty) return null;
    final trimmed = pathOrUrl.trim();

    if (kIsWeb) return trimmed;

    // 1) data URL 转本地文件
    if (trimmed.startsWith('data:')) {
      final saved = await saveAvatarFromDataUrl(trimmed, targetId: targetId);
      return saved ?? trimmed;
    }

    // 2) 已经是现有本地文件
    try {
      if (File(trimmed).existsSync()) {
        return trimmed;
      }
    } catch (_) {}

    // 3) 网络 URL 下载并持久化
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final saved = await downloadAndSaveAvatar(
        trimmed,
        targetId: targetId,
        dioOverride: dioOverride,
      );
      return saved ?? trimmed; // 下载成功返回本地路径，离线/失败回落原 URL
    }

    return trimmed;
  }
}
