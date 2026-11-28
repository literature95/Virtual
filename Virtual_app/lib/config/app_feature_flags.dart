/// 全局功能开关。
///
/// 本地模型（GGUF + nobodywho）部署能力：1.0.31+32 起提供「内置模型」在线
/// 下载（MiniCPM5-2B heretic，Q6_K，约 1.93GB，Apache-2.0，官网托管、
/// 断点续传），部署型端点一键下载；同时保留用户自行导入 GGUF 的能力
/// （见 `services/local_model_service.dart` 与
/// `services/builtin_model_service.dart`）。模型不随 APK 打包。
class AppFeatureFlags {
  const AppFeatureFlags._();

  /// 是否启用「部署」型端点（本地模型推理）。
  static const bool localDeployEnabled = true;
}
