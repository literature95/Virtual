package app.bitbear.virtual

import com.ryanheise.audioservice.AudioServiceActivity

class MainActivity : AudioServiceActivity() {
    // AudioServiceActivity 已处理音频后台播放和 Flutter 启动逻辑。
    // 本地模型不随 APK 打包：内置模型的下载/校验/落盘全部在 Dart 侧完成
    //（dio 断点续传 → sha256 校验 → models/ 目录，见
    // lib/services/builtin_model_service.dart），无需原生通道。
}
