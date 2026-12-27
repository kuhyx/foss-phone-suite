package com.kuhy.hidden_screen

import android.content.Context
import io.flutter.embedding.engine.FlutterEngine

/** Named by an app in its manifest (meta-data `com.kuhy.hidden_screen.app`): adds the app's own channels, read-only. */
interface HiddenApp {
    fun attach(context: Context, engine: FlutterEngine)
}
