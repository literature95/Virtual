import 'dart:convert' show base64Encode, utf8;
import 'dart:io' show Directory, File;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:virtual/services/avatar_storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late AvatarStorageService service;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('avatar_storage_test_');
    service = AvatarStorageService(
      directoryProvider: () async => tempDir,
    );
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('saveAvatarBytes 成功写入本地目录且文件名经过清洗', () async {
    final bytes = Uint8List.fromList(utf8.encode('fake-png-content'));
    final path = await service.saveAvatarBytes(
      bytes,
      targetId: '希露妲:test/card?v=1',
      extension: 'png',
    );

    expect(path, isNotNull);
    final file = File(path!);
    expect(await file.exists(), isTrue);
    expect(file.path.contains('char_希露妲_test_card_v=1.png'), isTrue);
    final readBytes = await file.readAsBytes();
    expect(readBytes, equals(bytes));
  });

  test('saveAvatarFromDataUrl 能正确解码 base64 并落盘', () async {
    final originalBytes = Uint8List.fromList([1, 2, 3, 4, 5, 6]);
    final b64 = base64Encode(originalBytes);
    final dataUrl = 'data:image/png;base64,$b64';

    final path = await service.saveAvatarFromDataUrl(dataUrl, targetId: 'custom-1');
    expect(path, isNotNull);

    final file = File(path!);
    expect(await file.exists(), isTrue);
    expect(await file.readAsBytes(), equals(originalBytes));
  });

  test('ensureLocalAvatar: 空值返回 null，已有本地文件保持不变', () async {
    expect(await service.ensureLocalAvatar(null), isNull);
    expect(await service.ensureLocalAvatar('   '), isNull);

    final testFile = File('${tempDir.path}/existing.jpg');
    await testFile.writeAsString('hello');
    final res = await service.ensureLocalAvatar(testFile.path);
    expect(res, equals(testFile.path));
  });

  test('ensureLocalAvatar: 传入 data URL 自动落盘为本地文件', () async {
    final b64 = base64Encode(utf8.encode('image-bytes'));
    final dataUrl = 'data:image/webp;base64,$b64';

    final localPath = await service.ensureLocalAvatar(dataUrl, targetId: 'webp_char');
    expect(localPath, isNotNull);
    expect(localPath!.startsWith('data:'), isFalse);
    expect(await File(localPath).exists(), isTrue);
  });

  test('ensureLocalAvatar: 模拟网络下载成功并落盘', () async {
    // 使用带 mock 拦截器的 Dio
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.uri.toString() == 'https://example.com/avatars/char1.png') {
            return handler.resolve(
              Response(
                requestOptions: options,
                data: [10, 20, 30, 40],
                statusCode: 200,
              ),
            );
          }
          return handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
            ),
          );
        },
      ),
    );

    final mockService = AvatarStorageService(
      directoryProvider: () async => tempDir,
      dio: dio,
    );

    final localPath = await mockService.ensureLocalAvatar(
      'https://example.com/avatars/char1.png',
      targetId: 'char1',
    );
    expect(localPath, isNotNull);
    expect(localPath!.startsWith('http'), isFalse);
    expect(await File(localPath).exists(), isTrue);
    expect(await File(localPath).readAsBytes(), equals([10, 20, 30, 40]));

    // 网络失败时降级返回原始 URL，不阻断流程
    final fallback = await mockService.ensureLocalAvatar(
      'https://example.com/avatars/nonexistent.png',
      targetId: 'fail_char',
    );
    expect(fallback, equals('https://example.com/avatars/nonexistent.png'));
  });
}
