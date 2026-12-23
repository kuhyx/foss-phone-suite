package com.kuhy.camera

import androidx.camera.core.Preview
import androidx.camera.core.SurfaceRequest
import androidx.core.content.ContextCompat
import io.flutter.view.TextureRegistry

/** Shows the camera picture in a Flutter texture and reports its shape. */
class PreviewTexture(
    private val activity: MainActivity,
    textures: TextureRegistry,
    private val send: (Map<String, Any?>) -> Unit,
) {
    private val texture = textures.createSurfaceProducer()
    private val main = ContextCompat.getMainExecutor(activity)
    val id get() = texture.id()

    fun attach(preview: Preview, front: Boolean) =
        preview.setSurfaceProvider(main) { show(it, front) }

    fun release() = texture.release()

    private fun show(request: SurfaceRequest, front: Boolean) {
        val size = request.resolution
        texture.setSize(size.width, size.height)
        texture.setCallback(object : TextureRegistry.SurfaceProducer.Callback {
            override fun onSurfaceCleanup() {
                request.invalidate()
            }
        })
        request.setTransformationInfoListener(main) {
            send(
                mapOf(
                    "type" to "preview",
                    "width" to size.width,
                    "height" to size.height,
                    "cropWidth" to it.cropRect.width(),
                    "cropHeight" to it.cropRect.height(),
                    "rotation" to it.rotationDegrees,
                    "displayRotation" to activity.displayRotation() * 90,
                    "surfaceRotates" to texture.handlesCropAndRotation(),
                    "front" to front,
                ),
            )
        }
        request.provideSurface(texture.surface, main) {}
    }
}
