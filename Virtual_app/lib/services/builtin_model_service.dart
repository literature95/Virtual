import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'local_model_service.dart';

/// 服务器托管的「内置」本地模型（GGUF）描述。
///
/// 模型**不随 APK 打包**（保持安装包 ~55MB）：端点页点击「下载内置模型」后
/// 由 [BuiltInModelService] 从官网联网下载到应用私有目录，之后离线可用。
/// [sizeBytes] 与 [sha256] 用于断点续传、完整性校验与「已就绪」判定。
class BuiltInModel {
  /// 稳定标识，用于将来多模型选择/配置区分
  final String id;

  /// 展示名
  final String displayName;

  /// 一句话说明（参数量、量化档位、体积）
  final String description;

  /// 落地到设备后的文件名（也是服务器上的文件名）
  final String fileName;

  /// 精确字节数
  final int sizeBytes;

  /// 全量 SHA-256（十六进制小写），下载完成后校验
  final String sha256;

  /// 下载地址（官网静态目录）
  final String url;

  /// 上游模型页（致谢/溯源用）
  final String sourceUrl;

  /// 上游许可（再分发合规用）
  final String license;

  const BuiltInModel({
    required this.id,
    required this.displayName,
    required this.description,
    required this.fileName,
    required this.sizeBytes,
    required this.sha256,
    required this.url,
    required this.sourceUrl,
    required this.license,
  });

  /// 约等于多少 GB（按 1024 进制，展示用）
  double get sizeGb => sizeBytes / (1024 * 1024 * 1024);
}

/// 官网静态模型目录（nginx 直接服务，支持 Range 断点续传）。
const String kBuiltInModelBaseUrl = 'https://virtual.literature95.com/models';

/// 内置模型清单（1.0.31+32 起：MiniCPM5-2B heretic，Apache-2.0）。
///
/// 选用理由（2026-11-27 实测，见 modeltest/）：2.5B 中英双语，ChatML 模板带
/// 思考块且与 App 的思维链分流标记兼容；在 App「精简」提示词管线下角色扮演
/// 贴卡、可用。Q6_K 相比 Q4_K_M 质量更稳，代价是约 2GB 下载体积。
const List<BuiltInModel> kBuiltInModels = [
  BuiltInModel(
    id: 'minicpm5-2b-heretic-q6_k',
    displayName: 'MiniCPM5-2B heretic (Q6_K)',
    description: '2.5B 中英双语 · 角色扮演向 · 约 1.93 GB',
    fileName: 'MiniCPM5-2B-heretic-Q6_K.gguf',
    sizeBytes: 2070225632,
    sha256:
        '1ff2bc117ee21dc4868f217021864bc603ca99b6bcf0cbd97e38f9e791f7ae4a',
    url: '$kBuiltInModelBaseUrl/MiniCPM5-2B-heretic-Q6_K.gguf',
    sourceUrl: 'https://huggingface.co/mradermacher/MiniCPM5-2B-heretic-GGUF',
    license: 'Apache-2.0',
  ),
];

/// 用户主动取消下载（UI 提示「已取消，可断点续传」而非报错）。
class BuiltInModelCancelled implements Exception {
  const BuiltInModelCancelled();
}

/// 按 fileName 或路径匹配内置模型（用于把「已下载路径」识别回内置模型）
///
/// 不用 `Platform.pathSeparator`：这里要同时兼容 Android 绝对路径与
/// Windows 反斜杠路径，且 web 端不能引入 dart:io。
BuiltInModel? builtInModelForPath(String path) {
  if (path.isEmpty) return null;
  final segments = path.split(RegExp(r'[\\/]'));
  final name = segments.isEmpty ? path : segments.last;
  for (final m in kBuiltInModels) {
    if (name == m.fileName) return m;
  }
  return null;
}

/// 按 id 找内置模型
BuiltInModel? builtInModelById(String id) {
  for (final m in kBuiltInModels) {
    if (m.id == id) return m;
  }
  return null;
}

/// 内置模型的下载与安装（官网 → 应用私有 models/ 目录）。
///
/// 全程在 Dart 侧完成（dio 流式下载，内存占用恒定）：
/// `.partial` 断点续传（HTTP Range）→ 大小校验 → SHA-256 校验 → 原子改名。
/// Web 无此能力，统一抛 [LocalModelImportException]。
class BuiltInModelService {
  /// 已安装且大小正确时返回设备上的绝对路径，否则 null（不做哈希校验，秒回）。
  static Future<String?> installedPath(BuiltInModel model) async {
    if (kIsWeb) return null;
    try {
      final dir = await localModelService.modelsDirectory();
      if (dir.isEmpty) return null;
      final f = File(joinModelPath(dir, model.fileName));
      if (!await f.exists()) return null;
      if (await f.length() != model.sizeBytes) return null;
      return f.path;
    } catch (_) {
      return null;
    }
  }

  /// 下载并安装内置模型，返回设备上的绝对路径。
  ///
  /// - 幂等：已存在且大小一致时直接返回路径；
  /// - 断点续传：`.partial` 存在时从其长度继续（HTTP Range）；
  /// - 校验：下载完成后核对总字节数与 SHA-256，不符即删除并报错；
  /// - [onProgress] 0–1（按 [BuiltInModel.sizeBytes] 计算）；
  /// - [onStage]：'downloading' / 'verifying'（校验约需数秒）；
  /// - 取消（[isCancelled] 或 [cancelToken]）：保留 `.partial`，下次续传。
  static Future<String> download(
    BuiltInModel model, {
    void Function(double progress)? onProgress,
    void Function(String stage)? onStage,
    bool Function()? isCancelled,
    CancelToken? cancelToken,
  }) async {
    if (kIsWeb) {
      throw const LocalModelImportException('当前平台（Web）不支持本地模型下载');
    }
    final dir = await localModelService.modelsDirectory();
    if (dir.isEmpty) {
      throw const LocalModelImportException('当前平台不支持本地模型目录');
    }
    final targetPath = joinModelPath(dir, model.fileName);
    final target = File(targetPath);
    if (await target.exists() && await target.length() == model.sizeBytes) {
      onProgress?.call(1.0);
      return targetPath;
    }

    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      // 长下载不设 receiveTimeout：移动网络慢速是常态，由取消按钮兜底
    ));
    final partial = File('$targetPath.partial');
    var start = 0;
    if (await partial.exists()) {
      start = await partial.length();
      if (start >= model.sizeBytes) {
        await partial.delete();
        start = 0;
      }
    }

    onStage?.call('downloading');
    RandomAccessFile? raf;
    try {
      final response = await dio.get<ResponseBody>(
        model.url,
        options: Options(
          responseType: ResponseType.stream,
          headers: start > 0
              ? {HttpHeaders.rangeHeader: 'bytes=$start-'}
              : null,
        ),
        cancelToken: cancelToken,
      );
      final status = response.statusCode ?? 0;
      var append = false;
      if (start > 0 && status == 206) {
        append = true; // 服务器支持续传，接着写
      } else if (start > 0) {
        // 服务器不支持 Range 或缓存重置：丢弃断点重来
        start = 0;
      }
      raf = await partial.open(mode: append ? FileMode.append : FileMode.write);

      final stream = response.data?.stream;
      if (stream == null) {
        throw const LocalModelImportException('服务器未返回下载数据流');
      }
      var received = 0;
      var lastReport = -1.0;
      await for (final chunk in stream) {
        if (isCancelled?.call() ?? false) {
          throw const BuiltInModelCancelled();
        }
        await raf.writeFrom(chunk);
        received += chunk.length;
        if (onProgress != null && model.sizeBytes > 0) {
          final done = start + received;
          final progress = math.min(1.0, done / model.sizeBytes);
          if (progress - lastReport >= 0.01) {
            lastReport = progress;
            onProgress(progress);
          }
        }
      }
      await raf.flush();
      await raf.close();
      raf = null;

      final total = await partial.length();
      if (total != model.sizeBytes) {
        await partial.delete();
        throw LocalModelImportException(
          '下载不完整：期望 ${model.sizeBytes} 字节，实际 $total 字节，'
          '请检查网络后重试',
        );
      }

      onProgress?.call(1.0);
      onStage?.call('verifying');
      final actual = await _sha256OfFile(partial);
      if (actual != model.sha256) {
        await partial.delete();
        throw const LocalModelImportException(
          '模型完整性校验失败（SHA-256 不符），残留文件已删除，请重试',
        );
      }

      if (await target.exists()) await target.delete();
      await partial.rename(targetPath);
      return targetPath;
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        throw const BuiltInModelCancelled();
      }
      throw LocalModelImportException(
        '下载中断：${e.message ?? e.type.name}。已保留断点，'
        '再次点击「下载内置模型」可从 ${start > 0 ? '断点' : '头'}继续',
      );
    } on FileSystemException catch (e) {
      final code = e.osError?.errorCode;
      if (code == 28 || code == 112) {
        final gb = model.sizeGb.toStringAsFixed(1);
        throw LocalModelImportException(
          '存储空间不足，无法下载模型（需要约 $gb GB），请清理空间后重试',
        );
      }
      throw LocalModelImportException('写入模型失败：${e.osError?.message ?? e.message}');
    } catch (e) {
      if (e is LocalModelImportException) rethrow;
      throw LocalModelImportException('下载内置模型失败：$e');
    } finally {
      // 取消/异常路径：保留 .partial 供断点续传，只确保句柄关闭
      final h = raf;
      if (h != null) {
        try {
          await h.close();
        } catch (_) {}
      }
    }
  }

  /// 流式计算文件 SHA-256（分块送入，避免整文件读入内存）。
  static Future<String> _sha256OfFile(File file) async {
    final output = _DigestSink();
    final sink = sha256.startChunkedConversion(output);
    await for (final chunk in file.openRead()) {
      sink.add(chunk);
    }
    sink.close();
    return output.hex;
  }
}

/// [Digest] 转小写十六进制的收集器。
class _DigestSink implements Sink<Digest> {
  String hex = '';

  @override
  void add(Digest data) {
    hex = data.toString();
  }

  @override
  void close() {}
}
