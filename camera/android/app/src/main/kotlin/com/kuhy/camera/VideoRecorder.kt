package com.kuhy.camera

import android.annotation.SuppressLint
import android.media.MediaActionSound
import android.net.Uri
import androidx.camera.video.FileOutputOptions
import androidx.camera.video.MediaStoreOutputOptions
import androidx.camera.video.Recorder
import androidx.camera.video.Recording
import androidx.camera.video.VideoCapture
import androidx.camera.video.VideoRecordEvent
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodChannel

/** Records one video at a time and reports its progress. */
class VideoRecorder(
    private val activity: MainActivity,
    private val media: MediaFiles,
    private val location: LocationSource,
    private val sound: MediaActionSound,
    private val send: (Map<String, Any?>) -> Unit,
) {
    /** The bound use case; null while taking photos. */
    var useCase: VideoCapture<Recorder>? = null

    private val main = ContextCompat.getMainExecutor(activity)
    private var recording: Recording? = null
    val active get() = recording != null

    @SuppressLint("MissingPermission")
    fun start(
        name: String,
        review: Boolean,
        audio: Boolean,
        result: MethodChannel.Result,
    ) {
        val use = useCase ?: return result.error("camera", "Not ready", null)
        val file = if (review) media.reviewFile(name) else null
        var pending = if (file != null) {
            use.output.prepareRecording(activity, FileOutputOptions.Builder(file).build())
        } else {
            val options = MediaStoreOutputOptions
                .Builder(activity.contentResolver, media.collection(true))
                .setContentValues(media.values(name, true))
                .setLocation(location.current)
            use.output.prepareRecording(activity, options.build())
        }
        if (audio) pending = pending.withAudioEnabled()
        sound.play(MediaActionSound.START_VIDEO_RECORDING)
        // A last Status event can follow Pause, so only Resume ends a pause.
        var paused = false
        recording = pending.start(main) { event ->
            when (event) {
                is VideoRecordEvent.Finalize -> {
                    recording = null
                    sound.play(MediaActionSound.STOP_VIDEO_RECORDING)
                    val empty = event.error == VideoRecordEvent.Finalize.ERROR_NO_VALID_DATA
                    val uri = file?.let { Uri.fromFile(it) } ?: event.outputResults.outputUri
                    val problem = when (event.error) {
                        VideoRecordEvent.Finalize.ERROR_NONE -> null
                        VideoRecordEvent.Finalize.ERROR_INSUFFICIENT_STORAGE -> "storageFull"
                        VideoRecordEvent.Finalize.ERROR_SOURCE_INACTIVE -> "interrupted"
                        else -> "failed"
                    }
                    send(
                        mapOf(
                            "type" to "recorded",
                            "item" to
                                if (empty || uri == Uri.EMPTY) null else media.item(uri, name, true),
                            "problem" to problem,
                        ),
                    )
                }
                else -> {
                    if (event is VideoRecordEvent.Pause) paused = true
                    if (event is VideoRecordEvent.Resume) paused = false
                    send(
                        mapOf(
                            "type" to "recording",
                            "millis" to event.recordingStats.recordedDurationNanos / 1_000_000,
                            "paused" to paused,
                        ),
                    )
                }
            }
        }
        result.success(null)
    }

    fun pause() {
        recording?.pause()
    }

    fun resume() {
        recording?.resume()
    }

    fun stop() {
        recording?.stop()
    }
}
