package com.kuhy.clock

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.VibratorManager
import java.io.IOException

/** The sound and buzz of something ringing, on the alarm volume and growing louder at first. */
class Noise(private val context: Context) {
    private val main = Handler(Looper.getMainLooper())
    private val vibrator = context.getSystemService(VibratorManager::class.java).defaultVibrator
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ALARM)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()
    private var player: MediaPlayer? = null
    private var startedAt = 0L
    private var isTimer = false

    private val louder = object : Runnable {
        override fun run() {
            val volume = loudness(SystemClock.uptimeMillis() - startedAt, isTimer)
            player?.setVolume(volume, volume)
            if (volume < 1f) main.postDelayed(this, STEP_MS)
        }
    }

    fun start(ring: Ring) {
        stop()
        isTimer = ring.isTimer
        if (ring.sound != Alarm.SILENT) play(ring.sound)
        if (ring.vibrate) {
            // The VibrationAttributes variant only exists from Android 13 on.
            @Suppress("DEPRECATION")
            vibrator.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 500, 700), 0), attributes)
        }
    }

    fun stop() {
        main.removeCallbacks(louder)
        player?.release()
        player = null
        vibrator.cancel()
    }

    private fun play(sound: String?) {
        // The chosen file may be gone, or locked away until the phone is unlocked after a restart.
        val choices = listOfNotNull(
            sound?.let(Uri::parse),
            RingtoneManager.getActualDefaultRingtoneUri(context, RingtoneManager.TYPE_ALARM),
            Uri.parse("android.resource://${context.packageName}/${R.raw.beeps}"),
        )
        player = choices.firstNotNullOfOrNull(::open) ?: return
        val inCall = context.getSystemService(AudioManager::class.java).mode != AudioManager.MODE_NORMAL
        if (inCall) {
            player?.setVolume(QUIET, QUIET)
        } else {
            startedAt = SystemClock.uptimeMillis()
            louder.run()
        }
    }

    private fun open(uri: Uri): MediaPlayer? {
        val made = MediaPlayer()
        return try {
            made.apply {
                setAudioAttributes(attributes)
                setDataSource(context, uri)
                isLooping = true
                prepare()
                start()
            }
        } catch (_: IOException) {
            null.also { made.release() }
        } catch (_: SecurityException) {
            null.also { made.release() }
        }
    }

    private companion object {
        const val STEP_MS = 500L
        const val QUIET = 0.1f
    }
}
