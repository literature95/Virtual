import 'package:dio/dio.dart';

/// 邮箱账号认证 API（Virtual_background /api/auth/*）
///
/// 服务端错误统一以 `{"error": "..."}` 返回，本服务解析后抛
/// [AuthException]（message 可直接展示给用户）。
class AuthUser {
  final String id;
  final String email;
  final String? nickname;
  final String? avatarUrl;
  final String? bio;
  final int coinBalance;
  final int coinFrozen;
  final String? createdAt;

  const AuthUser({
    required this.id,
    required this.email,
    this.nickname,
    this.avatarUrl,
    this.bio,
    this.coinBalance = 100,
    this.coinFrozen = 0,
    this.createdAt,
  });

  factory AuthUser.fromJson(Map<String, dynamic> j) => AuthUser(
        id: j['id'].toString(),
        email: j['email']?.toString() ?? '',
        nickname: j['nickname']?.toString(),
        avatarUrl: j['avatarUrl']?.toString(),
        bio: j['bio']?.toString(),
        coinBalance: (j['coinBalance'] is num)
            ? (j['coinBalance'] as num).toInt()
            : 100,
        coinFrozen: (j['coinFrozen'] is num)
            ? (j['coinFrozen'] as num).toInt()
            : 0,
        createdAt: j['createdAt']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'nickname': nickname,
        'avatarUrl': avatarUrl,
        'bio': bio,
        'coinBalance': coinBalance,
        'coinFrozen': coinFrozen,
        'createdAt': createdAt,
      };

  AuthUser copyWith({
    String? id,
    String? email,
    String? nickname,
    String? avatarUrl,
    String? bio,
    int? coinBalance,
    int? coinFrozen,
    String? createdAt,
  }) =>
      AuthUser(
        id: id ?? this.id,
        email: email ?? this.email,
        nickname: nickname ?? this.nickname,
        avatarUrl: avatarUrl ?? this.avatarUrl,
        bio: bio ?? this.bio,
        coinBalance: coinBalance ?? this.coinBalance,
        coinFrozen: coinFrozen ?? this.coinFrozen,
        createdAt: createdAt ?? this.createdAt,
      );
}

class AuthException implements Exception {
  final String message;
  AuthException(this.message);
  @override
  String toString() => message;
}

class AuthApiService {
  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 15),
  ));

  /// 服务端错误 → AuthException；网络错误 → 连接提示
  AuthException _wrap(DioException e) {
    final data = e.response?.data;
    if (data is Map && data['error'] != null) {
      return AuthException(data['error'].toString());
    }
    return AuthException('无法连接后端，请检查网络与后端地址');
  }

  /// 发送邮箱验证码。SMTP 未配置的降级模式返回 devCode（App 可提示）。
  /// [purpose] 区分场景：register（默认）/ reset（忘记密码）
  Future<String?> sendCode(String backend, String email,
      {String purpose = 'register'}) async {
    try {
      final r = await _dio.post('$backend/api/auth/send-code', data: {
        'email': email,
        'purpose': purpose,
      });
      return r.data is Map ? r.data['devCode']?.toString() : null;
    } on DioException catch (e) {
      throw _wrap(e);
    }
  }

  Future<({AuthUser user, String token})> register(
    String backend, {
    required String email,
    required String code,
    required String password,
    String? nickname,
  }) async {
    try {
      final r = await _dio.post('$backend/api/auth/register', data: {
        'email': email,
        'code': code,
        'password': password,
        if (nickname != null && nickname.isNotEmpty) 'nickname': nickname,
      });
      return _session(r);
    } on DioException catch (e) {
      throw _wrap(e);
    }
  }

  Future<({AuthUser user, String token})> login(
    String backend, {
    required String email,
    required String password,
  }) async {
    try {
      final r = await _dio.post('$backend/api/auth/login', data: {
        'email': email,
        'password': password,
      });
      return _session(r);
    } on DioException catch (e) {
      throw _wrap(e);
    }
  }

  /// token 失效返回 null
  Future<AuthUser?> me(String backend, String token) async {
    try {
      final r = await _dio.get('$backend/api/auth/me',
          options: Options(headers: {'Authorization': 'Bearer $token'}));
      return AuthUser.fromJson((r.data['user'] as Map).cast<String, dynamic>());
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) return null;
      throw _wrap(e);
    }
  }

  /// 更新个人资料（昵称 / 简介 / 头像）。只提交非 null 字段。
  /// 返回更新后的用户。
  Future<AuthUser> updateProfile(
    String backend,
    String token, {
    String? nickname,
    String? bio,
    String? avatarUrl,
  }) async {
    try {
      final r = await _dio.patch(
        '$backend/api/users/me',
        data: {
          if (nickname != null) 'nickname': nickname,
          if (bio != null) 'bio': bio,
          if (avatarUrl != null) 'avatarUrl': avatarUrl,
        },
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      return AuthUser.fromJson(
          (r.data['user'] as Map).cast<String, dynamic>());
    } on DioException catch (e) {
      throw _wrap(e);
    }
  }

  /// 修改密码（已登录，需旧密码）
  Future<void> changePassword(
    String backend,
    String token, {
    required String oldPassword,
    required String newPassword,
  }) async {
    try {
      await _dio.post(
        '$backend/api/auth/change-password',
        data: {'oldPassword': oldPassword, 'newPassword': newPassword},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on DioException catch (e) {
      throw _wrap(e);
    }
  }

  /// 重置密码（未登录，邮箱验证码）
  Future<void> resetPassword(
    String backend, {
    required String email,
    required String code,
    required String newPassword,
  }) async {
    try {
      await _dio.post('$backend/api/auth/reset-password', data: {
        'email': email,
        'code': code,
        'newPassword': newPassword,
      });
    } on DioException catch (e) {
      throw _wrap(e);
    }
  }

  ({AuthUser user, String token}) _session(Response r) {
    final data = (r.data as Map).cast<String, dynamic>();
    return (
      user: AuthUser.fromJson((data['user'] as Map).cast<String, dynamic>()),
      token: data['token'].toString(),
    );
  }
}
