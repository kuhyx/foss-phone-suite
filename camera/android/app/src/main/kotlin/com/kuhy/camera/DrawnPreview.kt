package com.kuhy.camera

import android.graphics.Color
import android.graphics.Paint
import io.flutter.plugin.common.MethodCall
import io.flutter.view.TextureRegistry

private const val WIDTH = 1080

/** Stands in for the camera's picture: a round circle and readable text, so a stretched or turned one shows. */
internal class DrawnPreview(textures: TextureRegistry) {
    private val texture = textures.createSurfaceProducer()
    val id get() = texture.id()

    /** Draws what the `bind` [call] asks for and returns the event that tells Dart its shape. */
    fun draw(call: MethodCall): Map<String, Any> {
        val front = call.argument<String>("facing") == "front"
        val aspect = if (call.argument<String>("mode") == "video") "sixteenNine" else call.argument<String>("aspect")
        val height = if (aspect == "sixteenNine") WIDTH * 16 / 9 else WIDTH * 4 / 3
        texture.setSize(WIDTH, height)
        val canvas = texture.surface.lockHardwareCanvas()
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            strokeWidth = 8f
            textSize = 80f
            textAlign = Paint.Align.CENTER
        }
        canvas.drawColor(if (front) Color.rgb(120, 60, 110) else Color.rgb(40, 90, 120))
        canvas.drawText(if (front) "Drawn front camera" else "Drawn rear camera", WIDTH / 2f, height / 2f, paint)
        paint.style = Paint.Style.STROKE
        canvas.drawCircle(WIDTH / 2f, height / 2f, WIDTH * 0.45f, paint)
        texture.surface.unlockCanvasAndPost(canvas)
        texture.scheduleFrame()
        return mapOf(
            "type" to "preview",
            "width" to WIDTH,
            "height" to height,
            "cropWidth" to WIDTH,
            "cropHeight" to if (aspect == "square") WIDTH else height,
            "rotation" to 0,
            "displayRotation" to 0,
            "surfaceRotates" to false,
            "front" to front,
        )
    }
}
