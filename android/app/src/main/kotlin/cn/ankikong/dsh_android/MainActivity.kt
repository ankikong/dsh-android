package cn.ankikong.dsh_android

import android.Manifest
import android.app.Activity
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.Locale

class MainActivity : FlutterActivity() {
    private val channelName = "dsh/notifications"
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var notificationChannel: MethodChannel? = null
    private var pendingOpenSession: String? = null
    private var pendingSavePath: String? = null
    private var pendingSaveResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pendingOpenSession = intent?.getStringExtra(DshNotifications.EXTRA_SESSION_ID)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        DshNotifications.prepareChannels(this)
        val notifications =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        notificationChannel = notifications
        notifications.setMethodCallHandler { call, result ->
            when (call.method) {
                "areNotificationsEnabled" -> result.success(areNotificationsEnabled())
                "requestPermission" -> requestNotificationPermission(result)
                "openNotificationSettings" -> openNotificationSettings(result)
                "startKeepAlive" -> {
                    val intent = Intent(this, KeepAliveService::class.java)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startForegroundService(intent)
                    } else {
                        startService(intent)
                    }
                    result.success(true)
                }
                "stopKeepAlive" -> {
                    stopService(Intent(this, KeepAliveService::class.java))
                    result.success(true)
                }
                "notify" -> {
                    val id = call.argument<Int>("id") ?: 1
                    val title = call.argument<String>("title") ?: "DSH 远程"
                    val body = call.argument<String>("body") ?: ""
                    val sessionId = call.argument<String>("sessionId")
                    DshNotifications.alert(this, id, title, body, sessionId)
                    result.success(true)
                }
                "takePendingOpenSession" -> {
                    val sessionId = pendingOpenSession
                    pendingOpenSession = null
                    result.success(sessionId)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FILES_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openFile" -> openFile(call.argument("path"), result)
                    "saveFile" ->
                        saveFile(call.argument("path"), call.argument("name"), result)
                    "canInstallPackages" -> result.success(canRequestPackageInstalls())
                    "openInstallSettings" -> openInstallSettings(result)
                    else -> result.notImplemented()
                }
            }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val sessionId =
            intent.getStringExtra(DshNotifications.EXTRA_SESSION_ID)
                ?.takeIf { it.isNotEmpty() }
                ?: return
        // 预热/后台点通知时 Dart 侧通常已经注册好 handler，直接送过去；
        // 若引擎刚重建，则留给 resumed 时 Dart 调 takePendingOpenSession 取。
        pendingOpenSession = sessionId
        notificationChannel?.invokeMethod(
            "openSession",
            sessionId,
            object : MethodChannel.Result {
                override fun success(result: Any?) {
                    if (pendingOpenSession == sessionId) pendingOpenSession = null
                }

                override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {}

                override fun notImplemented() {}
            },
        )
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        notificationChannel = null
        pendingSavePath = null
        pendingSaveResult = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /// 把缓存/下载目录里的文件通过 FileProvider 交给系统选择器，让其他应用打开。
    private fun openFile(path: String?, result: MethodChannel.Result) {
        if (path.isNullOrEmpty()) {
            result.error("bad-path", "缺少临时文件路径", null)
            return
        }
        val root = File(cacheDir, "open").canonicalFile
        val file = File(path).canonicalFile
        if (!file.path.startsWith(root.path + File.separator) || !file.isFile) {
            result.error("not-found", "临时文件不存在，请重新下载", null)
            return
        }
        val isPackage = file.extension.lowercase(Locale.ROOT) == "apk"
        if (isPackage && !canRequestPackageInstalls()) {
            result.error("install-permission", "请先允许本应用安装未知应用", null)
            return
        }
        val mime = mimeTypeFor(file)
        try {
            val uri = FileProvider.getUriForFile(this, "${packageName}.fileprovider", file)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, mime)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            // APK 直接交给系统安装器；其他文件仍用选择器，避免多一层无用选择。
            if (isPackage) {
                startActivity(intent)
            } else {
                startActivity(Intent.createChooser(intent, "用其他应用打开"))
            }
            result.success(null)
        } catch (e: ActivityNotFoundException) {
            result.error("no-app", "没有能打开这个文件的应用", null)
        } catch (e: IllegalArgumentException) {
            result.error("bad-path", "无法把这个临时文件交给其他应用", null)
        } catch (e: SecurityException) {
            result.error("denied", "系统拒绝了文件访问权限", null)
        }
    }

    /// 打开系统「另存为」界面，把缓存文件复制到用户选的目录/文件名。
    ///
    /// 走 Storage Access Framework，不需要存储权限；返回 true 表示已保存，
    /// false 表示用户取消。
    private fun saveFile(path: String?, name: String?, result: MethodChannel.Result) {
        if (path.isNullOrEmpty()) {
            result.error("bad-path", "缺少临时文件路径", null)
            return
        }
        val root = File(cacheDir, "open").canonicalFile
        val file = File(path).canonicalFile
        if (!file.path.startsWith(root.path + File.separator) || !file.isFile) {
            result.error("not-found", "临时文件不存在，请重新下载", null)
            return
        }
        if (pendingSaveResult != null) {
            result.error("busy", "上一次保存还没结束", null)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mimeTypeFor(file)
            putExtra(Intent.EXTRA_TITLE, safeFileName(name, file.name))
        }
        pendingSavePath = file.path
        pendingSaveResult = result
        try {
            startActivityForResult(intent, SAVE_FILE_REQUEST)
        } catch (e: ActivityNotFoundException) {
            pendingSavePath = null
            pendingSaveResult = null
            result.error("no-save", "没有可用的文件保存界面", null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SAVE_FILE_REQUEST) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingSaveResult
        val source = pendingSavePath
        pendingSaveResult = null
        pendingSavePath = null
        if (result == null) return
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || source == null) {
            result.success(false)
            return
        }
        // 几十 MB 的文件不能压在主线程；拷完再回主线程回复 Dart。
        Thread {
            try {
                contentResolver.openOutputStream(uri)?.use { output ->
                    File(source).inputStream().use { input -> input.copyTo(output) }
                } ?: throw IOException("无法打开目标文件")
                runOnUiThread { result.success(true) }
            } catch (e: SecurityException) {
                runOnUiThread {
                    result.error("denied", "系统拒绝了文件访问权限", null)
                }
            } catch (e: IOException) {
                runOnUiThread {
                    result.error("save-failed", "写入所选位置失败", null)
                }
            } catch (e: Exception) {
                runOnUiThread {
                    result.error("save-failed", "保存文件失败", null)
                }
            }
        }.start()
    }

    private fun mimeTypeFor(file: File): String {
        val extension = file.extension.lowercase(Locale.ROOT)
        if (extension == "apk") return "application/vnd.android.package-archive"
        return MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension)
            ?: "application/octet-stream"
    }

    /// 系统「另存为」的默认文件名：只留最后一段，去掉控制字符。
    private fun safeFileName(name: String?, fallback: String): String {
        val base = (name?.takeIf { it.isNotBlank() } ?: fallback)
            .substringAfterLast('/')
            .substringAfterLast('\\')
            .trim()
            .replace(Regex("[\\x00-\\x1f]"), "_")
        return if (base.isEmpty() || base == "." || base == "..") "download" else base
    }

    /// Android 8+ 的「安装未知应用」是每个应用单独的应用操作，不是一次性授权。
    private fun canRequestPackageInstalls(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packageManager.canRequestPackageInstalls()

    /// 打开本应用的「安装未知应用」设置页，返回后由用户再点一次打开。
    private fun openInstallSettings(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            result.success(false)
            return
        }
        try {
            startActivity(
                Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:$packageName"),
                ),
            )
            result.success(true)
        } catch (e: ActivityNotFoundException) {
            result.error("no-settings", "没有找到安装未知应用的设置页", null)
        }
    }

    private fun areNotificationsEnabled(): Boolean {
        val manager = getSystemService(NotificationManager::class.java)
        if (manager != null && !manager.areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            return checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        }
        return true
    }

    /// 系统级通知开关（或 Android 13 权限）被关掉时，App 自己弹不了权限框，只能送到系统页。
    private fun openNotificationSettings(result: MethodChannel.Result) {
        try {
            startActivity(
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
            )
            result.success(true)
        } catch (e: ActivityNotFoundException) {
            result.error("no-settings", "没有找到系统通知设置页", null)
        }
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (areNotificationsEnabled()) {
            result.success(true)
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            // 低版本没有运行时权限，被关掉只能是系统设置里禁用，App 无法代弹。
            result.success(false)
            return
        }
        if (pendingPermissionResult != null) {
            result.success(false)
            return
        }
        pendingPermissionResult = result
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), PERMISSION_REQUEST)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != PERMISSION_REQUEST) return
        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        pendingPermissionResult?.success(granted)
        pendingPermissionResult = null
    }

    companion object {
        private const val FILES_CHANNEL = "dsh/files"
        private const val PERMISSION_REQUEST = 4102
        private const val SAVE_FILE_REQUEST = 4103
    }
}
