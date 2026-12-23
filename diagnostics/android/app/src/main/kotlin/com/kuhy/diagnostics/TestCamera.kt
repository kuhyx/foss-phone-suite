package com.kuhy.diagnostics

import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.io.File

/** One camera as a Flutter texture, and photos from it into the cache folder. */
class TestCamera(private val activity: FlutterActivity, private val textures: TextureRegistry) {
    private val main = ContextCompat.getMainExecutor(activity)
    private var provider: ProcessCameraProvider? = null
    private var texture: TextureRegistry.SurfaceProducer? = null
    private var capture: ImageCapture? = null

    fun open(front: Boolean, result: MethodChannel.Result) {
        val future = ProcessCameraProvider.getInstance(activity)
        future.addListener({
            runCatching { bind(future.get(), front, result) }
                .onFailure { result.error("camera", it.message, null) }
        }, main)
    }

    private fun bind(ready: ProcessCameraProvider, front: Boolean, result: MethodChannel.Result) {
        val selector = if (front) CameraSelector.DEFAULT_FRONT_CAMERA else CameraSelector.DEFAULT_BACK_CAMERA
        if (!ready.hasCamera(selector)) throw Absent()
        close()
        provider = ready
        val target = textures.createSurfaceProducer().also { texture = it }
        val preview = Preview.Builder().build()
        var answered = false
        preview.setSurfaceProvider(main) { request ->
            val size = request.resolution
            target.setSize(size.width, size.height)
            request.setTransformationInfoListener(main) {
                if (answered) return@setTransformationInfoListener
                answered = true
                val upright = target.handlesCropAndRotation()
                val flipped = upright && it.rotationDegrees % 180 != 0
                result.success(
                    mapOf(
                        "texture" to target.id(),
                        "width" to if (flipped) size.height else size.width,
                        "height" to if (flipped) size.width else size.height,
                        "turns" to if (upright) 0 else it.rotationDegrees / 90,
                        "mirror" to (front && !upright),
                    ),
                )
            }
            request.provideSurface(target.surface, main) {}
        }
        val photo = ImageCapture.Builder().build().also { capture = it }
        ready.bindToLifecycle(activity, selector, preview, photo)
    }

    fun take(result: MethodChannel.Result) {
        val file = File.createTempFile("photo", ".jpg", activity.cacheDir)
        val options = ImageCapture.OutputFileOptions.Builder(file).build()
        val callback = object : ImageCapture.OnImageSavedCallback {
            override fun onImageSaved(output: ImageCapture.OutputFileResults) = result.success(file.path)

            override fun onError(error: ImageCaptureException) {
                file.delete()
                result.error("capture", error.message, null)
            }
        }
        capture!!.takePicture(options, main, callback)
    }

    fun close() {
        provider?.unbindAll()
        texture?.release()
        texture = null
        capture = null
    }
}
