package com.kuhy.diagnostics

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder

private const val RATE = 48_000
private const val FRAME_BYTES = 4

/** Plays and records 16-bit stereo. Both block, so they need a thread of their own. */
class Sound(context: Context) {
    private val manager = context.getSystemService(AudioManager::class.java)

    var volume: Double
        get() = manager.getStreamVolume(AudioManager.STREAM_MUSIC).toDouble() / max
        set(value) = manager.setStreamVolume(AudioManager.STREAM_MUSIC, Math.round(value * max).toInt(), 0)

    private val max get() = manager.getStreamMaxVolume(AudioManager.STREAM_MUSIC)

    fun play(sound: ByteArray, earpiece: Boolean) {
        val type = if (earpiece) AudioDeviceInfo.TYPE_BUILTIN_EARPIECE else AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
        val device = manager.getDevices(AudioManager.GET_DEVICES_OUTPUTS).firstOrNull { it.type == type }
            ?: throw Absent()
        if (earpiece) {
            manager.mode = AudioManager.MODE_IN_COMMUNICATION
            manager.setCommunicationDevice(device)
        }
        val usage = if (earpiece) AudioAttributes.USAGE_VOICE_COMMUNICATION else AudioAttributes.USAGE_MEDIA
        val track = AudioTrack.Builder()
            .setAudioAttributes(AudioAttributes.Builder().setUsage(usage).build())
            .setAudioFormat(format(AudioFormat.CHANNEL_OUT_STEREO))
            .setBufferSizeInBytes(sound.size)
            .setTransferMode(AudioTrack.MODE_STATIC)
            .build()
        try {
            track.preferredDevice = device
            track.write(sound, 0, sound.size)
            track.play()
            val frames = sound.size / FRAME_BYTES
            val end = System.nanoTime() + (frames * 1000L / RATE + 1000) * 1_000_000
            while (track.playbackHeadPosition < frames && System.nanoTime() < end) Thread.sleep(20)
        } finally {
            track.release()
            if (earpiece) {
                manager.clearCommunicationDevice()
                manager.mode = AudioManager.MODE_NORMAL
            }
        }
    }

    // The Dart side asks for the permission first.
    @SuppressLint("MissingPermission")
    fun record(ms: Int): ByteArray {
        val sound = ByteArray(RATE * ms / 1000 * FRAME_BYTES)
        val recorder = AudioRecord.Builder()
            .setAudioSource(MediaRecorder.AudioSource.CAMCORDER)
            .setAudioFormat(format(AudioFormat.CHANNEL_IN_STEREO))
            .setBufferSizeInBytes(RATE * FRAME_BYTES)
            .build()
        try {
            recorder.startRecording()
            var filled = 0
            while (filled < sound.size) {
                val read = recorder.read(sound, filled, sound.size - filled)
                check(read > 0) { "The microphone stopped: $read" }
                filled += read
            }
        } finally {
            recorder.release()
        }
        return sound
    }

    private fun format(channels: Int) = AudioFormat.Builder()
        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
        .setSampleRate(RATE)
        .setChannelMask(channels)
        .build()
}
