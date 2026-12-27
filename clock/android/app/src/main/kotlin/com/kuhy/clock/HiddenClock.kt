package com.kuhy.clock

import android.content.Context
import com.github.dart_lang.jni.JniPlugin
import com.kuhy.hidden_screen.HiddenApp
import com.kuhy.hidden_screen.Refused
import com.kuhy.hidden_screen.answer
import com.kuhy.hidden_screen.answerPermissions
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugins.sharedpreferences.SharedPreferencesPlugin

/** Clock on the hidden screen: it shows the real alarms and timers, and changes none. test/hidden_clock_test.dart. */
class HiddenClock : HiddenApp {
    override fun attach(context: Context, engine: FlutterEngine) {
        engine.plugins.add(setOf(JniPlugin(), SharedPreferencesPlugin())) // the second calls Kotlin through the first
        answerPermissions(context, engine)
        answer(engine, "kuhy_clock/clock") { call ->
            when (call.method) {
                "canCoverLockScreen" -> canCoverLockScreen(context)
                else -> throw Refused()
            }
        }
        EventChannel(engine.dartExecutor.binaryMessenger, "kuhy_clock/events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink) =
                    sink.success(stateOf(ClockStore(context)))

                override fun onCancel(arguments: Any?) = Unit
            },
        )
    }
}
