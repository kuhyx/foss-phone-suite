package com.kuhy.camera

import android.media.MediaActionSound
import android.net.Uri
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodChannel

/** Takes photos into the gallery, or into a private file awaiting review. */
class PhotoTaker(
    private val activity: MainActivity,
    private val media: MediaFiles,
    private val location: LocationSource,
    private val sound: MediaActionSound,
) {
    /** The bound use case; null while filming. */
    var useCase: ImageCapture? = null

    private val main = ContextCompat.getMainExecutor(activity)

    fun take(name: String, review: Boolean, result: MethodChannel.Result) {
        val use = useCase ?: return result.error("camera", "Not ready", null)
        val file = if (review) media.reviewFile(name) else null
        val options = if (file != null) {
            ImageCapture.OutputFileOptions.Builder(file)
        } else {
            ImageCapture.OutputFileOptions.Builder(
                activity.contentResolver,
                media.collection(false),
                media.values(name, false),
            )
        }
        options.setMetadata(ImageCapture.Metadata().also { it.location = location.current })
        sound.play(MediaActionSound.SHUTTER_CLICK)
        use.takePicture(
            options.build(),
            main,
            object : ImageCapture.OnImageSavedCallback {
                override fun onImageSaved(output: ImageCapture.OutputFileResults) {
                    val uri = file?.let { Uri.fromFile(it) } ?: output.savedUri!!
                    result.success(media.item(uri, name, false))
                }

                override fun onError(error: ImageCaptureException) {
                    result.error("capture", error.message, null)
                }
            },
        )
    }
}
