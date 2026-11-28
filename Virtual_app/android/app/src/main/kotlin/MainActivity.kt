package app.bitbear.virtual

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : AudioServiceActivity() {
    // AudioServiceActivity 已处理音频后台播放与 Flutter 启动逻辑。
    //
    // 应用内更新通道（virtual/app_update）：APK 的下载/SHA-256 校验全部在
    // Dart 侧完成（lib/services/apk_update_installer.dart），这里只负责调起
    // 系统安装器：
    // - 未授予「安装未知应用」时，先跳系统授权页并缓存待装路径，
    //   onResume 返回且已授权后自动继续安装（invokeMethod("installResumed")）；
    // - FileProvider authorities：app.bitbear.virtual.update
    //   （res/xml/update_file_paths.xml 声明 cache 目录）。
    private var pendingApkPath: String? = null
    private var updateChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        updateChannel =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "virtual/app_update")
                .also { channel ->
                    channel.setMethodCallHandler { call, result ->
                        when (call.method) {
                            "installApk" -> {
                                val path = call.argument<String>("path")
                                if (path.isNullOrEmpty()) {
                                    result.error("args", "path is required", null)
                                } else if (!canInstallApk()) {
                                    pendingApkPath = path
                                    openInstallPermissionSettings()
                                    result.success("needPermission")
                                } else {
                                    runCatching { installApk(path) }
                                        .onSuccess { result.success("launched") }
                                        .onFailure { result.error("install", it.message, null) }
                                }
                            }
                            else -> result.notImplemented()
                        }
                    }
                }
    }

    override fun onResume() {
        super.onResume()
        // 用户从「安装未知应用」授权页返回：已授权且有待装包 → 自动继续
        val path = pendingApkPath ?: return
        if (canInstallApk()) {
            pendingApkPath = null
            runCatching { installApk(path) }
                .onSuccess { updateChannel?.invokeMethod("installResumed", null) }
        }
    }

    private fun canInstallApk(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            packageManager.canRequestPackageInstalls()

    private fun openInstallPermissionSettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startActivity(
                Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:$packageName")
                )
            )
        }
    }

    private fun installApk(path: String) {
        val uri = FileProvider.getUriForFile(
            this,
            "$packageName.update",
            File(path)
        )
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }
}
