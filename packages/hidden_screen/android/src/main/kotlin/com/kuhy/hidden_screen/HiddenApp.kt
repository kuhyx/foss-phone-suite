package com.kuhy.hidden_screen

import android.content.Context
import android.content.pm.PackageManager
import android.os.Environment
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Named by an app in its manifest (meta-data `com.kuhy.hidden_screen.app`): answers the app's own channels, but only
 * what reads. The context refuses to save a setting or to open an app; files and Android's databases it cannot guard.
 */
interface HiddenApp {
    fun attach(context: Context, engine: FlutterEngine)
}

/** Answers the channel [name] with what [read] gives; it throws [Refused] for all that is not reading. */
fun answer(engine: FlutterEngine, name: String, read: (MethodCall) -> Any?) =
    MethodChannel(engine.dartExecutor.binaryMessenger, name).setMethodCallHandler { call, result ->
        try {
            result.success(read(call))
        } catch (e: Refused) {
            result.error("refused", e.message, null)
        } catch (@Suppress("TooGenericExceptionCaught") e: Exception) {
            result.error("failed", e.message, null) // a photo that is gone, say
        }
    }

/** Tells suite_kit's Dart side which permissions the app has; its own plugin could also ask for more and save files. */
fun answerPermissions(context: Context, engine: FlutterEngine) = answer(engine, "suite_kit/system") { call ->
    if (call.method != "has" && call.method != "request") throw Refused()
    call.argument<List<String>>("permissions")!!.all {
        if (it == "all_files") {
            Environment.isExternalStorageManager()
        } else {
            context.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
        }
    }
}
