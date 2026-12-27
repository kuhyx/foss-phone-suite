package com.kuhy.recorder

import android.content.Context
import com.github.dart_lang.jni.JniPlugin
import com.kuhy.hidden_screen.HiddenApp
import com.kuhy.hidden_screen.Refused
import com.kuhy.hidden_screen.answer
import com.kuhy.hidden_screen.answerPermissions
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugins.sharedpreferences.SharedPreferencesPlugin

/** Recorder on the hidden screen: it only lists the real recordings. test/hidden_recorder_test.dart. */
class HiddenRecorder : HiddenApp {
    override fun attach(context: Context, engine: FlutterEngine) {
        engine.plugins.add(setOf(JniPlugin(), SharedPreferencesPlugin())) // the second calls Kotlin through the first
        answerPermissions(context, engine)
        answer(engine, "kuhy_recorder/recorder") { call ->
            when (call.method) {
                // Dart renames and deletes the files itself, so it gets paths that lead nowhere.
                "list" -> recordings().map { it + ("path" to "/hidden${it["path"]}") }
                else -> throw Refused()
            }
        }
    }
}
