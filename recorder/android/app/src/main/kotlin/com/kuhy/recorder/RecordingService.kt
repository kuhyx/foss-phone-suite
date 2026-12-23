package com.kuhy.recorder

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.media.MediaRecorder
import android.os.Environment
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import java.io.File
import java.io.IOException
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Records in the foreground, so the microphone stays on with the screen off or another app open. */
class RecordingService : Service() {
    private val main = Handler(Looper.getMainLooper())
    private var recorder: MediaRecorder? = null
    private var temp: File? = null
    private var before = 0L
    private var since = 0L
    private var phase = IDLE

    private val tick = object : Runnable {
        override fun run() {
            send()
            if (phase == RECORDING) main.postDelayed(this, TICK_MS)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            START -> if (phase == IDLE) begin(intent.getIntExtra(BIT_RATE, DEFAULT_BIT_RATE))
            PAUSE -> if (phase == RECORDING) pause()
            RESUME -> if (phase == PAUSED) resume()
            STOP -> finish(keep = true)
            DISCARD -> finish(keep = false)
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        // Android is taking the service away: keep what was said so far.
        if (phase != IDLE) finish(keep = true)
        super.onDestroy()
    }

    private fun begin(bitRate: Int) {
        val file = File(filesDir, "recording.m4a")
        try {
            startForeground(NOTIFICATION, notification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
            recorder = MediaRecorder(this).apply {
                setAudioSource(MediaRecorder.AudioSource.MIC)
                setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                setAudioSamplingRate(SAMPLE_RATE)
                setAudioEncodingBitRate(bitRate)
                setOutputFile(file)
                prepare()
                start()
            }
        } catch (e: IOException) {
            fail(e)
            return
        } catch (e: RuntimeException) {
            fail(e)
            return
        }
        temp = file
        before = 0
        since = SystemClock.elapsedRealtime()
        phase = RECORDING
        changed()
    }

    private fun fail(e: Exception) {
        recorder?.release()
        recorder = null
        send(error = e.message ?: "The microphone is not available")
        stopSelf()
    }

    private fun pause() {
        recorder?.pause()
        before = elapsed()
        phase = PAUSED
        changed()
    }

    private fun resume() {
        recorder?.resume()
        since = SystemClock.elapsedRealtime()
        phase = RECORDING
        changed()
    }

    private fun changed() {
        getSystemService(NotificationManager::class.java).notify(NOTIFICATION, notification())
        main.removeCallbacks(tick)
        tick.run()
    }

    private fun finish(keep: Boolean) {
        val file = temp
        val active = recorder
        main.removeCallbacks(tick)
        phase = IDLE
        recorder = null
        temp = null
        if (active != null && file != null) {
            // stop() throws when nothing was recorded yet; there is no file worth keeping then.
            val complete = runCatching { active.stop() }.isSuccess
            active.release()
            try {
                send(saved = if (keep && complete) save(file).path else null)
            } catch (e: IOException) {
                send(error = e.message)
            }
        }
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun save(file: File): File {
        val folder = folder().apply { mkdirs() }
        val name = SimpleDateFormat("yyyy-MM-dd HH.mm.ss", Locale.ROOT).format(Date())
        val target = File(folder, "$name.m4a")
        file.copyTo(target)
        file.delete()
        return target
    }

    private fun elapsed(): Long =
        if (phase == RECORDING) before + SystemClock.elapsedRealtime() - since else before

    private fun send(saved: String? = null, error: String? = null) {
        val level = if (phase == RECORDING) (recorder?.maxAmplitude ?: 0) / MAX_AMPLITUDE else 0.0
        last = mapOf(
            "phase" to phase,
            "elapsedMs" to if (phase == IDLE) 0L else elapsed(),
            "level" to level,
            "saved" to saved,
            "error" to error,
        )
        listener?.invoke(last)
    }

    private fun notification(): Notification {
        val channel = NotificationChannel(CHANNEL, "Recording", NotificationManager.IMPORTANCE_LOW)
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        val running = phase != PAUSED
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle(if (running) "Recording" else "Recording paused")
            .setContentIntent(open)
            .setOngoing(true)
            .setWhen(System.currentTimeMillis() - elapsed())
            .setShowWhen(running)
            .setUsesChronometer(running)
            .addAction(if (running) action("Pause", PAUSE) else action("Resume", RESUME))
            .addAction(action("Stop", STOP))
            .build()
    }

    private fun action(label: String, action: String): Notification.Action {
        val intent = PendingIntent.getService(
            this, action.hashCode(), intent(this, action), PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Action.Builder(null as Icon?, label, intent).build()
    }

    companion object {
        const val START = "start"
        const val PAUSE = "pause"
        const val RESUME = "resume"
        const val STOP = "stop"
        const val DISCARD = "discard"
        const val BIT_RATE = "bitRate"
        const val DEFAULT_BIT_RATE = 128_000
        private const val IDLE = "idle"
        private const val RECORDING = "recording"
        private const val PAUSED = "paused"
        private const val CHANNEL = "recording"
        private const val NOTIFICATION = 1
        private const val SAMPLE_RATE = 44_100
        private const val TICK_MS = 100L
        private const val MAX_AMPLITUDE = 32_767.0

        /** The newest state, for a screen that opens while a recording runs. */
        var last: Map<String, Any?> = mapOf("phase" to IDLE, "elapsedMs" to 0L, "level" to 0.0)
            private set
        var listener: ((Map<String, Any?>) -> Unit)? = null

        fun intent(context: Context, action: String): Intent =
            Intent(context, RecordingService::class.java).setAction(action)

        fun folder(): File =
            File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_RECORDINGS), "Recorder")
    }
}
