package vn.classroom.study_chat_app

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val UPDATER_CHANNEL = "vn.classroom.study_chat_app/updater"
        private const val ROOM_LINK_CHANNEL = "vn.classroom.study_chat_app/room_link"
    }

    private var roomLinkChannel: MethodChannel? = null
    private var pendingRoomLink: String? = null

    private fun roomLink(intent: Intent?): String? = intent?.data
        ?.takeIf {
            (it.scheme == "studychat" && it.host == "group") ||
                (it.scheme == "classroomchat" && it.host == "student")
        }
        ?.toString()

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        roomLink(intent)?.let {
            pendingRoomLink = it
            roomLinkChannel?.invokeMethod("inviteAvailable", null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingRoomLink = roomLink(intent)
        roomLinkChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ROOM_LINK_CHANNEL).also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method == "takeInvite") {
                    result.success(pendingRoomLink)
                    pendingRoomLink = null
                } else {
                    result.notImplemented()
                }
            }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java)
            manager?.createNotificationChannel(
                NotificationChannel("study_chat_activity", "Tin nhắn và nhắc hẹn", NotificationManager.IMPORTANCE_HIGH),
            )
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATER_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAppVersion" -> {
                        try {
                            val info = packageManager.getPackageInfo(packageName, 0)
                            val versionCodeLong = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                info.longVersionCode
                            } else {
                                @Suppress("DEPRECATION")
                                info.versionCode.toLong()
                            }
                            result.success(
                                mapOf(
                                    "versionName" to (info.versionName ?: "0.0.0"),
                                    "versionCode" to versionCodeLong,
                                ),
                            )
                        } catch (e: Exception) {
                            result.error("VERSION_ERROR", e.message, null)
                        }
                    }

                    "getUpdateCacheDir" -> {
                        try {
                            val dir = File(cacheDir, "updates").apply { mkdirs() }
                            result.success(dir.absolutePath)
                        } catch (e: Exception) {
                            result.error("CACHE_DIR_ERROR", e.message, null)
                        }
                    }

                    "installApk" -> {
                        val filePath = call.argument<String>("filePath")
                        if (filePath.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "Missing filePath", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val updatesDir = File(cacheDir, "updates").canonicalFile
                            val apkFile = File(filePath).canonicalFile
                            val updatesPrefix = updatesDir.path + File.separator
                            if (!apkFile.path.startsWith(updatesPrefix) || !apkFile.isFile) {
                                result.error("INVALID_FILE", "APK file not found in updates cache", null)
                                return@setMethodCallHandler
                            }
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                                !packageManager.canRequestPackageInstalls()
                            ) {
                                val permIntent = Intent(
                                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName"),
                                ).apply {
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                startActivity(permIntent)
                                result.success("needs_permission")
                                return@setMethodCallHandler
                            }

                            val uri = FileProvider.getUriForFile(
                                this,
                                "$packageName.fileprovider",
                                apkFile,
                            )
                            val installIntent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, "application/vnd.android.package-archive")
                                addFlags(
                                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                        Intent.FLAG_ACTIVITY_NEW_TASK,
                                )
                            }
                            startActivity(installIntent)
                            result.success("started")
                        } catch (e: Exception) {
                            result.error("INSTALL_ERROR", e.message, null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
