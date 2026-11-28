import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// 应用内更新：APK 下载 + SHA-256 校验 + 调起系统安装器。
///
/// 安装走原生通道 `virtual/app_update`（MainActivity.kt）：
/// - 未授予「安装未知应用」时原生侧自动跳系统授权页，授权返回（onResume）
///   后自动继续安装，并回调 [onInstallResumed]；
/// - FileProvider authorities：`app.bitbear.virtual.update`
///   （res/xml/update_file_paths.xml 声明 cache 路径）。
class ApkUpdateInstaller {
  ApkUpdateInstaller._();

  static const MethodChannel _channel = MethodChannel('virtual/app_update');

  /// 授权页返回并自动恢复安装时触发（主 isolate 回调）。
  static void Function()? onInstallResumed;

  static bool _handlerBound = false;

  /// 绑定原生回调。幂等；发起应用内更新前调用。
  static void ensureChannelHandler() {
    if (_handlerBound) return;
    _handlerBound = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'installResumed') onInstallResumed?.call();
    });
  }

  /// 下载更新包到应用缓存目录（`.part` 落盘 → SHA-256 校验 → 原子改名）。
  ///
  /// [expectedSha256] 非空时强校验，不匹配则删除文件并抛出。
  /// 返回最终 APK 绝对路径。
  static Future<String> downloadApk({
    required String url,
    String? expectedSha256,
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final dir = await getTemporaryDirectory();
    final sep = Platform.pathSeparator;
    final finalPath = '${dir.path}${sep}virtual-update.apk';
    final partPath = '$finalPath.part';

    // 清理上次残留（正常流程改名后不会存在 .part）
    final stale = File(partPath);
    if (stale.existsSync()) stale.deleteSync();

    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      // receiveTimeout 只约束两次数据包之间的间隔，不限制总时长
      receiveTimeout: const Duration(seconds: 30),
    ));
    try {
      await dio.download(
        url,
        partPath,
        cancelToken: cancelToken,
        deleteOnError: false,
        onReceiveProgress: onProgress,
      );
    } on DioException {
      final f = File(partPath);
      if (f.existsSync()) f.deleteSync();
      rethrow;
    }

    final file = File(partPath);
    if (!file.existsSync() || file.lengthSync() == 0) {
      throw StateError('下载内容为空');
    }

    if (expectedSha256 != null && expectedSha256.trim().isNotEmpty) {
      final actual = await _sha256OfFile(partPath);
      if (actual != expectedSha256.trim().toLowerCase()) {
        file.deleteSync();
        throw StateError('安装包 SHA-256 校验不匹配');
      }
    }

    file.renameSync(finalPath);
    return finalPath;
  }

  /// 调起系统安装器。返回 'launched' 或 'needPermission'
  /// （后者已自动跳授权页，授权返回后原生侧自动继续）。
  /// 失败时抛出。
  static Future<String> install(String apkPath) async {
    ensureChannelHandler();
    final r = await _channel.invokeMethod<String>(
      'installApk',
      {'path': apkPath},
    );
    return r ?? 'launched';
  }

  static Future<String> _sha256OfFile(String path) async {
    final output = _DigestSink();
    final input = sha256.startChunkedConversion(output);
    await for (final chunk in File(path).openRead()) {
      input.add(chunk);
    }
    input.close();
    return output.digest.toString();
  }
}

/// 汇总 chunked digest 的 Sink（crypto 包增量哈希模式）。
class _DigestSink implements Sink<Digest> {
  Digest? _digest;

  @override
  void add(Digest data) => _digest = data;

  @override
  void close() {}

  Digest get digest => _digest!;
}
