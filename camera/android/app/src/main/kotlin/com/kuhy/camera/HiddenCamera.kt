package com.kuhy.camera

import android.content.Context
import android.content.pm.PackageManager
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import com.kuhy.hidden_screen.HiddenApp
import com.kuhy.hidden_screen.Refused
import com.kuhy.hidden_screen.answer
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Camera on the hidden screen: the real photos, but a [DrawnPreview] for the camera, which stays off. No video player
 * either, because kuhy would hear it. test/hidden_camera_test.dart holds the list of answers.
 */
class HiddenCamera : HiddenApp {
    override fun attach(context: Context, engine: FlutterEngine) {
        val channel = MethodChannel(engine.dartExecutor.binaryMessenger, "suite_camera")
        val preview = DrawnPreview(engine.renderer)
        val media = MediaReader(context)
        answer(engine, "suite_camera") { call ->
            when (call.method) {
                "launchKind" -> "normal"
                "granted", "request" -> permissions(call.argument<String>("permission")!!).any {
                    context.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
                }
                "loadSettings" ->
                    context.getSharedPreferences("camera", Context.MODE_PRIVATE).getString("settings", null)
                "freeBytes" -> StatFs(Environment.getExternalStorageDirectory().path).availableBytes
                "listMedia" -> media.list()
                "loadImage" -> media.image(call.argument<String>("uri")!!, call.argument<Int>("maxSide")!!)
                "details" -> media.details(call.argument<String>("uri")!!)
                "bind" -> {
                    val shape = preview.draw(call)
                    Handler(Looper.getMainLooper()).post { channel.invokeMethod("event", shape) }
                    standIn(preview.id)
                }
                // They would change the camera or the keys of the real app; here there is neither.
                "setZoom", "setExposure", "focus", "setTorch", "setFlash", "setShutterKeys", "setLocation" -> null
                else -> throw Refused()
            }
        }
    }

    /** A camera with every button the app can show. */
    private fun standIn(texture: Long) = mapOf(
        "textureId" to texture,
        "minZoom" to 0.5,
        "maxZoom" to 8.0,
        "hasFlash" to true,
        "minExposure" to -12,
        "maxExposure" to 12,
        "exposureStep" to 1.0 / 6,
        "canSwitch" to true,
        "qualities" to listOf("uhd", "fhd", "hd"),
        "frameRates" to listOf(30, 60),
        "effects" to listOf("night", "hdr"),
    )
}
