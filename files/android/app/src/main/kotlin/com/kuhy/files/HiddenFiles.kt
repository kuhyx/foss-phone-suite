package com.kuhy.files

import android.content.Context
import com.github.dart_lang.jni.JniPlugin
import com.kuhy.hidden_screen.HiddenApp
import com.kuhy.hidden_screen.Refused
import com.kuhy.hidden_screen.answer
import com.kuhy.hidden_screen.answerPermissions
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugins.sharedpreferences.SharedPreferencesPlugin

/** Files on the hidden screen: it shows the real files, and changes none. test/hidden_files_test.dart. */
class HiddenFiles : HiddenApp {
    override fun attach(context: Context, engine: FlutterEngine) {
        engine.plugins.add(setOf(JniPlugin(), SharedPreferencesPlugin())) // the second calls Kotlin through the first
        answerPermissions(context, engine)
        answer(engine, "kuhy_files/storage") { call ->
            when (call.method) {
                // Dart changes the files itself, so it gets paths that only lib/src/hidden_disk.dart understands.
                "volumes" -> volumes(context).map { it + ("path" to "/hidden${it["path"]}") }
                else -> throw Refused()
            }
        }
    }
}
