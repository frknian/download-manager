package dev.dmapp.download_manager

import android.Manifest
import android.app.Activity
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.net.Uri
import android.provider.MediaStore
import android.webkit.CookieManager
import android.webkit.MimeTypeMap
import android.webkit.WebStorage
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/** Dart ile Android arasındaki `dm/platform` kanalı. */
class PlatformBridge(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, CHANNEL).also { it.setMethodCallHandler(this) }
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()

    private var activity: Activity? = null
    private var pendingPermission: MethodChannel.Result? = null
    private var pendingSharedUrl: String? = null
    private var dartReady = false

    fun attachActivity(activity: Activity) {
        this.activity = activity
    }

    fun detachActivity(activity: Activity) {
        if (this.activity === activity) this.activity = null
    }

    fun deliverSharedUrl(url: String) {
        if (dartReady) {
            channel.invokeMethod("sharedUrl", url)
        } else {
            pendingSharedUrl = url
        }
    }

    /** Bildirim düğmesi veya servis zaman aşımı: Dart tarafı indirmeleri güvenle durdurur. */
    fun requestPauseAll() {
        mainHandler.post { channel.invokeMethod("pauseAll", null) }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "takePendingSharedUrl" -> {
                dartReady = true
                result.success(pendingSharedUrl)
                pendingSharedUrl = null
            }
            "requestNotificationPermission" -> requestNotificationPermission(result)
            "updateForeground" -> updateForeground(call, result)
            "stopForeground" -> {
                context.stopService(Intent(context, DownloadForegroundService::class.java))
                result.success(null)
            }
            "publishToDownloads" -> publishToDownloads(call, result)
            "getCookies" -> result.success(
                CookieManager.getInstance().getCookie(call.argument<String>("url")),
            )
            "clearBrowserData" -> clearBrowserData(call, result)
            "shareText" -> shareText(call, result)
            "shareFile" -> openOrShare(call, result, share = true)
            "openFile" -> openOrShare(call, result, share = false)
            "deleteContent" -> deleteContent(call, result)
            "contentExists" -> result.success(contentExists(call.argument<String>("uri")))
            else -> result.notImplemented()
        }
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(true)
            return
        }
        val permission = Manifest.permission.POST_NOTIFICATIONS
        if (context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED) {
            result.success(true)
            return
        }
        val current = activity
        if (current == null || pendingPermission != null) {
            result.success(false)
            return
        }
        pendingPermission = result
        current.requestPermissions(arrayOf(permission), REQUEST_NOTIFICATIONS)
    }

    fun onPermissionResult(requestCode: Int, grantResults: IntArray) {
        if (requestCode != REQUEST_NOTIFICATIONS) return
        pendingPermission?.success(
            grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED,
        )
        pendingPermission = null
    }

    private fun updateForeground(call: MethodCall, result: MethodChannel.Result) {
        val intent = Intent(context, DownloadForegroundService::class.java)
            .putExtra(DownloadForegroundService.EXTRA_TITLE, call.argument<String>("title"))
            .putExtra(DownloadForegroundService.EXTRA_TEXT, call.argument<String>("text"))
            .putExtra(DownloadForegroundService.EXTRA_PERCENT, call.argument<Int>("percent") ?: -1)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
            result.success(true)
        } catch (e: IllegalStateException) {
            // Android 12+: uygulama arka plandayken ilk başlatma reddedilir.
            result.success(false)
        }
    }

    /** Dosyayı MediaStore üzerinden İndirilenler'e kopyalar, başarılıysa kaynağı siler. */
    private fun publishToDownloads(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        val name = call.argument<String>("name")
        if (path == null || name == null) {
            result.error("bad_args", "path ve name gerekli", null)
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.success(null)
            return
        }
        ioExecutor.execute {
            try {
                val uri = copyToMediaStore(File(path), name)
                mainHandler.post { result.success(uri) }
            } catch (e: Exception) {
                mainHandler.post { result.error("publish_failed", e.message, null) }
            }
        }
    }

    private fun copyToMediaStore(source: File, name: String): String {
        val safeName = sanitizeDisplayName(name)
        val resolver = context.contentResolver
        val extension = safeName.substringAfterLast('.', "").lowercase()
        val mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension)
            ?: "application/octet-stream"
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, safeName)
            put(MediaStore.Downloads.MIME_TYPE, mime)
            put(MediaStore.Downloads.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("MediaStore kaydı oluşturulamadı")
        try {
            val output = resolver.openOutputStream(uri)
                ?: throw IllegalStateException("MediaStore dosyası açılamadı")
            output.use { sink -> source.inputStream().use { it.copyTo(sink) } }
            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } catch (e: Exception) {
            // Yarım kopya İndirilenler'de görünmesin; kaynak dosya duruyor.
            resolver.delete(uri, null, null)
            throw e
        }
        source.delete()
        return uri.toString()
    }

    /** Tarayıcının çerezlerini ve/veya site depolamasını siler. */
    private fun clearBrowserData(call: MethodCall, result: MethodChannel.Result) {
        if (call.argument<Boolean>("storage") == true) WebStorage.getInstance().deleteAllData()
        if (call.argument<Boolean>("cookies") != true) {
            result.success(null)
            return
        }
        val cookies = CookieManager.getInstance()
        cookies.removeAllCookies {
            cookies.flush()
            result.success(null)
        }
    }

    private fun shareText(call: MethodCall, result: MethodChannel.Result) {
        val intent = Intent(Intent.ACTION_SEND)
            .setType("text/plain")
            .putExtra(Intent.EXTRA_TEXT, call.argument<String>("text"))
            .putExtra(Intent.EXTRA_SUBJECT, call.argument<String>("subject"))
        startChooser(intent, result)
    }

    /** `uri` (MediaStore) veya uygulama klasöründeki `path` için paylaş/aç. */
    private fun openOrShare(call: MethodCall, result: MethodChannel.Result, share: Boolean) {
        val uri = resolveUri(call.argument<String>("uri"), call.argument<String>("path"))
        if (uri == null) {
            result.error("not_found", "Dosya bulunamadı", null)
            return
        }
        val mime = call.argument<String>("mime")
            ?: context.contentResolver.getType(uri)
            ?: "application/octet-stream"
        val intent = if (share) {
            Intent(Intent.ACTION_SEND).setType(mime).putExtra(Intent.EXTRA_STREAM, uri)
        } else {
            Intent(Intent.ACTION_VIEW).setDataAndType(uri, mime)
        }
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        startChooser(intent, result)
    }

    private fun resolveUri(uri: String?, path: String?): Uri? {
        if (uri != null) {
            val parsed = Uri.parse(uri)
            return if (parsed.scheme.equals("content", ignoreCase = true)) parsed else null
        }
        if (path == null) return null
        val file = File(path).canonicalFile
        if (!file.exists() || !isInsideAllowedDownloads(file)) return null
        return FileProvider.getUriForFile(context, "${context.packageName}.files", file)
    }

    private fun isInsideAllowedDownloads(file: File): Boolean {
        val roots = listOfNotNull(
            context.getExternalFilesDir(null)?.let { File(it, "downloads").canonicalFile },
            File(context.filesDir, "downloads").canonicalFile,
        )
        return roots.any { root ->
            file.path == root.path || file.path.startsWith(root.path + File.separator)
        }
    }

    private fun sanitizeDisplayName(raw: String): String {
        val base = raw.substringAfterLast('/').substringAfterLast('\\')
            .replace(Regex("""[\x00-\x1f\x7f<>:"|?*]"""), "_")
            .trim()
            .trimEnd('.', ' ')
        return if (base.isEmpty() || base == "." || base == "..") "download" else base
    }

    private fun startChooser(intent: Intent, result: MethodChannel.Result) {
        val chooser = Intent.createChooser(intent, null)
        val current = activity
        try {
            if (current != null) {
                current.startActivity(chooser)
            } else {
                context.startActivity(chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }
            result.success(true)
        } catch (e: Exception) {
            result.error("no_app", e.message, null)
        }
    }

    /** Uygulamanın İndirilenler'e eklediği dosyayı siler; kendi kaydı olduğu için izin gerekmez. */
    private fun deleteContent(call: MethodCall, result: MethodChannel.Result) {
        val uri = call.argument<String>("uri")?.let(Uri::parse)
        if (uri == null) {
            result.success(false)
            return
        }
        ioExecutor.execute {
            val deleted = try {
                context.contentResolver.delete(uri, null, null) > 0
            } catch (e: Exception) {
                false
            }
            mainHandler.post { result.success(deleted) }
        }
    }

    private fun contentExists(uri: String?): Boolean {
        if (uri == null) return false
        return try {
            context.contentResolver.openFileDescriptor(Uri.parse(uri), "r")?.use { true } ?: false
        } catch (e: Exception) {
            false
        }
    }

    private companion object {
        const val CHANNEL = "dm/platform"
        const val REQUEST_NOTIFICATIONS = 4101
    }
}
