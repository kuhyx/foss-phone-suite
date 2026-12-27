package com.kuhy.hidden_screen

import android.content.ContentProvider
import android.content.ContentValues
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Binder
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.os.SystemClock
import android.view.MotionEvent
import java.util.concurrent.FutureTask
import java.util.concurrent.TimeUnit

/** Takes the orders of Focuser, which has them from the PC. Answers `ok` with `text` or `bytes`, or `no` with why. */
class HiddenScreenProvider : ContentProvider() {
    private val main = Handler(Looper.getMainLooper())
    private var screen: HiddenScreen? = null

    override fun onCreate() = true

    override fun call(method: String, arg: String?, extras: Bundle?): Bundle {
        // Not a permission of our own: another app could define that name first and let itself in.
        val sameKey = context!!.packageManager.checkSignatures(Binder.getCallingUid(), Process.myUid())
        if (sameKey != PackageManager.SIGNATURE_MATCH) throw SecurityException("for apps with this app's key only")
        return try {
            answer(method, arg.orEmpty())
        } catch (e: Exception) {
            Bundle().apply { putString("no", (e.cause ?: e).message ?: e.javaClass.simpleName) }
        }
    }

    private fun answer(method: String, arg: String): Bundle {
        val ok = Bundle()
        when (method) {
            "start" -> onMain {
                screen?.close()
                screen = HiddenScreen(context!!.applicationContext, hiddenApp())
            }
            "stop" -> onMain {
                screen?.close()
                screen = null
            }
            "shot" -> ok.putByteArray("bytes", onMain { open().shot() })
            "tap" -> numbers(arg, 2).let { (x, y) -> swipe(x, y, x, y, steps = 1) }
            "swipe" -> numbers(arg, 4).let { (x, y, toX, toY) ->
                val holds = x == toX && y == toY // a long press, like `adb shell input swipe` has it
                swipe(x, y, toX, toY, steps = if (holds) 50 else 20)
            }
            "type" -> onMain { open().type(arg) }
            "back" -> onMain { open().back() }
            else -> error("unknown order $method")
        }
        ok.putString("ok", method)
        return ok
    }

    private fun swipe(x: Float, y: Float, toX: Float, toY: Float, steps: Int) {
        val down = SystemClock.uptimeMillis()
        onMain { open().touch(MotionEvent.ACTION_DOWN, down, x, y) }
        for (step in 1..steps) {
            Thread.sleep(16)
            val part = step.toFloat() / steps
            onMain { open().touch(MotionEvent.ACTION_MOVE, down, x + (toX - x) * part, y + (toY - y) * part) }
        }
        Thread.sleep(50)
        onMain { open().touch(MotionEvent.ACTION_UP, down, toX, toY) }
    }

    private fun open() = checkNotNull(screen) { "not started" }

    private fun numbers(arg: String, count: Int): List<Float> =
        arg.split(" ").map(String::toFloat).also { require(it.size == count) { "wants $count numbers" } }

    private fun hiddenApp(): HiddenApp {
        val app = context!!
        val data = app.packageManager.getApplicationInfo(app.packageName, PackageManager.GET_META_DATA).metaData
        val name = checkNotNull(data?.getString(HOOK)) { "the manifest names no HiddenApp" }
        return Class.forName(name).getDeclaredConstructor().newInstance() as HiddenApp
    }

    private fun <T> onMain(work: () -> T): T =
        FutureTask(work).also(main::post).get(TIMEOUT_S, TimeUnit.SECONDS)

    override fun query(u: Uri, p: Array<String>?, s: String?, a: Array<String>?, o: String?) = null

    override fun getType(uri: Uri) = null

    override fun insert(uri: Uri, values: ContentValues?) = null

    override fun delete(uri: Uri, s: String?, a: Array<String>?) = 0

    override fun update(uri: Uri, values: ContentValues?, s: String?, a: Array<String>?) = 0

    private companion object {
        const val HOOK = "com.kuhy.hidden_screen.app"
        const val TIMEOUT_S = 20L
    }
}
