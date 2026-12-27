package com.kuhy.diagnostics

import android.content.Context
import com.github.dart_lang.jni.JniPlugin
import com.kuhy.hidden_screen.HiddenApp
import com.kuhy.hidden_screen.Refused
import com.kuhy.hidden_screen.answerPermissions
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.sharedpreferences.SharedPreferencesPlugin

/**
 * Diagnostics on the hidden screen: it reads the real parts, but nothing sounds, shakes, shines or records, and no
 * result is saved. test/hidden_diagnostics_test.dart holds the list of answers.
 */
class HiddenDiagnostics : HiddenApp {
    override fun attach(context: Context, engine: FlutterEngine) {
        engine.plugins.add(setOf(JniPlugin(), SharedPreferencesPlugin())) // the second calls Kotlin through the first
        answerPermissions(context, engine)
        val phone = Phone(context)
        val sensors = Sensors(context)
        val messenger = engine.dartExecutor.binaryMessenger
        // Not answer(): the sensors answer later.
        MethodChannel(messenger, "kuhy_diagnostics/device").setMethodCallHandler { call, result ->
            when (call.method) {
                // Without a "records" folder in it Dart leaves no record of the run, which the PC would fetch.
                "info" -> result.success(phone.info())
                "battery" -> result.success(phone.battery())
                "radio" -> result.success(phone.radio(call.argument<String>("name")!!))
                "samples" -> sensors.samples(
                    call.argument<String>("sensor")!!,
                    call.argument<Int>("ms")!!.toLong(),
                    result::success,
                )
                "vibrationOn" -> result.success(phone.vibrationOn())
                "volume" -> result.success(Sound(context).volume)
                // No camera was opened and there are no edges to swipe from.
                "closeCamera", "ownEdges" -> result.success(null)
                else -> result.error("refused", Refused().message, null)
            }
        }
        EventChannel(messenger, "kuhy_diagnostics/screen").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) = Unit

                override fun onCancel(arguments: Any?) = Unit
            },
        )
    }
}
