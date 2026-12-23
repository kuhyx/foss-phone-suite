package com.kuhy.recorder

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper

/** Plays one recording at a time and reports where it is ten times a second. */
class Player(context: Context, private val report: (Map<String, Any?>) -> Unit) {
    private val main = Handler(Looper.getMainLooper())
    private val audio = context.getSystemService(AudioManager::class.java)
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()
    private val focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
        .setAudioAttributes(attributes)
        .setOnAudioFocusChangeListener { if (it < 0) pause() }
        .build()
    private var player: MediaPlayer? = null
    private var path: String? = null
    private var speed = 1f

    private val tick = object : Runnable {
        override fun run() {
            send()
            if (player?.isPlaying == true) main.postDelayed(this, TICK_MS)
        }
    }

    /** Opens [file] and starts it. Throws IOException when it cannot be read. */
    fun open(file: String) {
        close()
        player = MediaPlayer().apply {
            setAudioAttributes(attributes)
            setDataSource(file)
            prepare()
            setOnCompletionListener {
                it.seekTo(0)
                main.removeCallbacks(tick)
                send()
            }
        }
        path = file
        play()
    }

    fun play() {
        val active = player ?: return
        audio.requestAudioFocus(focus)
        active.start()
        // Setting a speed starts a paused player, so it is only ever set here.
        active.playbackParams = active.playbackParams.setSpeed(speed)
        main.removeCallbacks(tick)
        tick.run()
    }

    fun pause() {
        player?.takeIf { it.isPlaying }?.pause()
        send()
    }

    fun seek(positionMs: Int) {
        player?.seekTo(positionMs.toLong(), MediaPlayer.SEEK_CLOSEST)
        send()
    }

    fun setSpeed(value: Float) {
        speed = value
        if (player?.isPlaying == true) play() else send()
    }

    fun close() {
        main.removeCallbacks(tick)
        player?.release()
        player = null
        path = null
        audio.abandonAudioFocusRequest(focus)
        send()
    }

    private fun send() = report(
        mapOf(
            "path" to path,
            "playing" to (player?.isPlaying == true),
            "positionMs" to (player?.currentPosition ?: 0),
            "durationMs" to (player?.duration ?: 0),
            "speed" to speed.toDouble(),
        ),
    )

    private companion object {
        const val TICK_MS = 100L
    }
}
