package dev.dmapp.download_manager

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLException
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Android'de ayrı süreç olarak yt-dlp kurulamaz; youtubedl-android kütüphanesi Python,
 * yt-dlp ve ffmpeg'i uygulamayla getirir. Bu köprü Dart'taki medya motorunun isteklerini
 * kütüphaneye iletir, çıktı satırlarını `dm/ytdlp/lines` akışıyla gönderir.
 */
class YtDlpBridge(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newCachedThreadPool()
    private val initLock = Any()

    @Volatile
    private var initialized = false

    @Volatile
    private var sink: EventChannel.EventSink? = null

    init {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler(this)
        EventChannel(messenger, LINES_CHANNEL).setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    /** İlk çağrıda Python ve ffmpeg arşivlerini açar; birkaç saniye sürebilir. */
    private fun ensureInitialized() {
        if (initialized) return
        synchronized(initLock) {
            if (initialized) return
            YoutubeDL.getInstance().init(context)
            FFmpeg.getInstance().init(context)
            initialized = true
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start", "run" -> {
                val id = call.argument<String>("id")
                val args = call.argument<List<String>>("args").orEmpty()
                val url = call.argument<String>("url")
                if (url == null || !(url.startsWith("http://", ignoreCase = true) || url.startsWith("https://", ignoreCase = true))) {
                    result.error("bad_args", "yalnızca http/https url kabul edilir", null)
                    return
                }
                background(result) { execute(id, args, url, streaming = call.method == "start") }
            }
            "stop" -> {
                val id = call.argument<String>("id")
                result.success(id != null && YoutubeDL.getInstance().destroyProcessById(id))
            }
            "version" -> background(result) {
                ensureInitialized()
                YoutubeDL.getInstance().versionName(context)
                    ?: YoutubeDL.getInstance().version(context)
            }
            "update" -> background(result) {
                ensureInitialized()
                val status = YoutubeDL.getInstance()
                    .updateYoutubeDL(context, YoutubeDL.UpdateChannel.STABLE)
                prefs().edit().putLong(KEY_LAST_UPDATE, System.currentTimeMillis()).apply()
                status == YoutubeDL.UpdateStatus.DONE
            }
            "lastUpdate" -> result.success(prefs().getLong(KEY_LAST_UPDATE, 0L))
            else -> result.notImplemented()
        }
    }

    private fun execute(id: String?, args: List<String>, url: String, streaming: Boolean): Map<String, Any?> {
        try {
            ensureInitialized()
        } catch (e: Throwable) {
            return mapOf(
                "exitCode" to EXIT_NOT_STARTED,
                "stdout" to "",
                "stderr" to "yt-dlp başlatılamadı: ${e.message}",
            )
        }
        val request = YoutubeDLRequest(url).addCommands(args)
        return try {
            val response = if (streaming && id != null) {
                YoutubeDL.getInstance().execute(request, id, false) { _, _, line ->
                    mainHandler.post { sink?.success(mapOf("id" to id, "line" to line)) }
                }
            } else {
                YoutubeDL.getInstance().execute(request, id, false, null)
            }
            mapOf("exitCode" to response.exitCode, "stdout" to response.out, "stderr" to response.err)
        } catch (e: YoutubeDL.CanceledException) {
            mapOf("exitCode" to EXIT_STOPPED, "stdout" to "", "stderr" to "")
        } catch (e: YoutubeDLException) {
            // Kütüphane sıfırdan farklı çıkışta stderr'i hata mesajı olarak verir.
            mapOf("exitCode" to 1, "stdout" to "", "stderr" to (e.message ?: ""))
        } catch (e: InterruptedException) {
            mapOf("exitCode" to EXIT_STOPPED, "stdout" to "", "stderr" to "")
        } catch (e: Throwable) {
            mapOf("exitCode" to 1, "stdout" to "", "stderr" to "yt-dlp hatası: ${e.message ?: e.javaClass.name}")
        }
    }

    private fun <T> background(result: MethodChannel.Result, work: () -> T) {
        executor.execute {
            try {
                val value = work()
                mainHandler.post { result.success(value) }
            } catch (e: Throwable) {
                // Kütüphane hatası (Error dahil) uygulamayı çökertmesin; Dart tarafı açık hata gösterir.
                mainHandler.post { result.error("ytdlp", e.message ?: e.javaClass.name, null) }
            }
        }
    }

    private fun prefs() = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    companion object {
        const val CHANNEL = "dm/ytdlp"
        const val LINES_CHANNEL = "dm/ytdlp/lines"
        private const val PREFS = "dm_ytdlp"
        private const val KEY_LAST_UPDATE = "lastUpdate"
        private const val EXIT_STOPPED = -2
        private const val EXIT_NOT_STARTED = 127
    }
}
