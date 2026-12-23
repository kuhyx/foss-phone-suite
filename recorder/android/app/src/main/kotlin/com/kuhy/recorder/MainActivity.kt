package com.kuhy.recorder

import android.media.MediaMetadataRetriever
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private var playerEvents: EventChannel.EventSink? = null
    private lateinit var player: Player

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        player = Player(this) { playerEvents?.success(it) }
        MethodChannel(messenger, "kuhy_recorder/recorder").setMethodCallHandler(::handle)
        EventChannel(messenger, "kuhy_recorder/events").setStreamHandler(
            handler({ sink ->
                RecordingService.listener = sink::success
                // What was saved or went wrong before this screen opened is old news.
                sink.success(RecordingService.last - "saved" - "error")
            }, { RecordingService.listener = null }),
        )
        EventChannel(messenger, "kuhy_recorder/player").setStreamHandler(
            handler({ playerEvents = it }, { playerEvents = null }),
        )
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        RecordingService.listener = null
        playerEvents = null
        player.close()
        worker.shutdown()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun handler(listen: (EventChannel.EventSink) -> Unit, cancel: () -> Unit) =
        object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) = listen(events)

            override fun onCancel(arguments: Any?) = cancel()
        }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                RecordingService.START -> {
                    player.pause()
                    startForegroundService(
                        RecordingService.intent(this, call.method)
                            .putExtra(RecordingService.BIT_RATE, call.argument<Int>("bitRate")!!),
                    )
                }
                RecordingService.PAUSE, RecordingService.RESUME, RecordingService.STOP, RecordingService.DISCARD ->
                    startService(RecordingService.intent(this, call.method))
                "list" -> {
                    worker.execute {
                        val found = list()
                        main.post { result.success(found) }
                    }
                    return
                }
                "open" -> player.open(call.argument<String>("path")!!)
                "play" -> player.play()
                "pausePlayer" -> player.pause()
                "seek" -> player.seek(call.argument<Int>("positionMs")!!)
                "speed" -> player.setSpeed(call.argument<Double>("speed")!!.toFloat())
                "close" -> player.close()
                else -> return result.notImplemented()
            }
            result.success(null)
        } catch (e: IOException) {
            result.error("io", e.message, null)
        }
    }

    /** Every recording with its length; the folder is the only database. */
    private fun list(): List<Map<String, Any>> =
        RecordingService.folder().listFiles { file -> file.extension == "m4a" }.orEmpty().map {
            mapOf(
                "path" to it.path,
                "durationMs" to duration(it),
                "size" to it.length(),
                "modifiedMs" to it.lastModified(),
            )
        }

    private fun duration(file: File): Long = MediaMetadataRetriever().use { reader ->
        runCatching {
            reader.setDataSource(file.path)
            reader.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLong()
        }.getOrNull() ?: 0L
    }
}
