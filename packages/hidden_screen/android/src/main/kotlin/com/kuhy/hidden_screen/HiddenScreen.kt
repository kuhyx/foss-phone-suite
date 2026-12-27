package com.kuhy.hidden_screen

import android.app.Presentation
import android.content.Context
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.media.Image
import android.media.ImageReader
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.InputDevice
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager.LayoutParams
import android.view.inputmethod.EditorInfo
import io.flutter.embedding.android.FlutterTextureView
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import java.io.ByteArrayOutputStream

/** The app, running a second time on a private display that only this process can see. Main thread only. */
internal class HiddenScreen(context: Context, app: HiddenApp) {
    private val metrics = context.resources.displayMetrics
    private val reader =
        ImageReader.newInstance(metrics.widthPixels, metrics.heightPixels, PixelFormat.RGBA_8888, 3)
    private var latest: Image? = null
    private val display =
        context.getSystemService(DisplayManager::class.java).createVirtualDisplay(
            "hidden screen",
            reader.width,
            reader.height,
            metrics.densityDpi,
            reader.surface,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_OWN_CONTENT_ONLY,
        )
    private val readOnly = ReadOnlyContext(context)

    /** No plugin registers by itself: [app] adds those that cannot change a thing. */
    private val engine = FlutterEngine(readOnly, null, false)
    private val window = Presentation(context, display.display)
    private val view = FlutterView(window.context, FlutterTextureView(window.context))

    init {
        reader.setOnImageAvailableListener({ source ->
            source.acquireLatestImage()?.let {
                latest?.close()
                latest = it
            }
        }, Handler(Looper.getMainLooper()))
        app.attach(readOnly, engine)
        // Never focusable: a window that takes the focus closes the keyboard kuhy types on.
        window.window!!.addFlags(LayoutParams.FLAG_NOT_FOCUSABLE or LayoutParams.FLAG_HARDWARE_ACCELERATED)
        window.setContentView(view)
        window.show()
        view.attachToFlutterEngine(engine)
        // Dart's main() hears of it, for an app whose Dart code could change things by itself: Files.
        engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault(), listOf("hidden"))
        engine.lifecycleChannel.appIsResumed()
        engine.lifecycleChannel.aWindowIsFocused()
    }

    fun shot(): ByteArray {
        val image = checkNotNull(latest) { "nothing drawn yet" }
        val plane = image.planes[0]
        val wide = Bitmap.createBitmap(plane.rowStride / plane.pixelStride, image.height, Bitmap.Config.ARGB_8888)
        wide.copyPixelsFromBuffer(plane.buffer.rewind())
        val picture = Bitmap.createBitmap(wide, 0, 0, image.width, image.height)
        val pictures = sequenceOf(80, 50, 20).map { jpeg(picture, it) }
        return pictures.firstOrNull { it.size < MAX_BYTES } ?: error("the picture is too big to send")
    }

    private fun jpeg(picture: Bitmap, quality: Int) =
        ByteArrayOutputStream().also { picture.compress(Bitmap.CompressFormat.JPEG, quality, it) }.toByteArray()

    /** One step of a touch, straight into the view: Android's own input never hears of it. */
    fun touch(action: Int, down: Long, x: Float, y: Float) {
        val event = MotionEvent.obtain(down, SystemClock.uptimeMillis(), action, x, y, 0)
        event.source = InputDevice.SOURCE_TOUCHSCREEN
        (view as View).dispatchTouchEvent(event)
        event.recycle()
    }

    fun type(text: String) {
        val field = checkNotNull(view.onCreateInputConnection(EditorInfo())) { "no text field is open: tap one first" }
        field.commitText(text, 1)
    }

    fun back() = engine.navigationChannel.popRoute()

    fun close() {
        view.detachFromFlutterEngine()
        window.dismiss()
        engine.destroy()
        display.release()
        latest?.close()
        reader.close()
    }

    private companion object {
        /** Android passes at most 1 MB from app to app. */
        const val MAX_BYTES = 700_000
    }
}
