package com.kuhy.hidden_screen

import io.flutter.embedding.engine.plugins.FlutterPlugin

/** Flutter wants a plugin class to take the package's Android code in. */
class HiddenScreenPlugin : FlutterPlugin {
    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) = Unit

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) = Unit
}
