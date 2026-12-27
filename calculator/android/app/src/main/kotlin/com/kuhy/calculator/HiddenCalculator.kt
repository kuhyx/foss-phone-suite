package com.kuhy.calculator

import android.content.Context
import com.github.dart_lang.jni.JniPlugin
import com.kuhy.hidden_screen.HiddenApp
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugins.sharedpreferences.SharedPreferencesPlugin

/** Calculator on the hidden screen: it shows the real history, and what is worked out there is not saved. */
class HiddenCalculator : HiddenApp {
    override fun attach(context: Context, engine: FlutterEngine) {
        engine.plugins.add(setOf(JniPlugin(), SharedPreferencesPlugin())) // the second calls Kotlin through the first
    }
}
