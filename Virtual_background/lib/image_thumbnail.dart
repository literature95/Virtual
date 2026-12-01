import 'dart:io';

/// 图片缩略图与 WebP 压缩工具
class ImageThumbnail {
  /// 为指定图片路径生成 .thumb.webp (宽 400px) 与 .webp (宽 1200px)。
  /// 容错设计：如果环境无 cwebp 或图片破损，静默忽略，不阻断主业务流程。
  static Future<void> generateWebPThumbnails(String filePath) async {
    try {
      final file = File(filePath);
      if (!file.existsSync()) return;

      final lastDot = filePath.lastIndexOf('.');
      if (lastDot == -1) return;
      final base = filePath.substring(0, lastDot);
      final thumbPath = '$base.thumb.webp';
      final webpPath = '$base.webp';

      // 1. 生成卡片缩略图 (max width 400)
      await Process.run('cwebp', [
        '-q', '80',
        '-resize', '400', '0',
        filePath,
        '-o', thumbPath,
      ]);

      // 2. 生成高清优化图 (max width 1200)
      await Process.run('cwebp', [
        '-q', '85',
        '-resize', '1200', '0',
        filePath,
        '-o', webpPath,
      ]);

      // 3. 兼容别名 <file>.thumb.webp
      final altThumb = File('$filePath.thumb.webp');
      if (!altThumb.existsSync() && File(thumbPath).existsSync()) {
        try {
          Link(altThumb.path).createSync(File(thumbPath).uri.pathSegments.last);
        } catch (_) {
          try {
            File(thumbPath).copySync(altThumb.path);
          } catch (_) {}
        }
      }
    } catch (_) {
      // 容错：生成缩略图失败不影响原图保存
    }
  }
}
