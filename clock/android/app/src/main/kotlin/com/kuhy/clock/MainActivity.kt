package com.kuhy.clock

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/** The app itself, and over the lock screen (as [RingActivity]) only what is ringing. */
open class MainActivity : FlutterActivity() {
    private var channel: ClockChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = ClockChannel(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.close()
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /** What Dart's main starts with: nothing, or the page to open. */
    override fun getDartEntrypointArgs(): List<String> = listOfNotNull(intent.getStringExtra(PAGE))

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        intent.getStringExtra(PAGE)?.let { channel?.show(it) }
    }

    @Deprecated("The replacement needs a ComponentActivity, which FlutterActivity is not")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        channel?.onActivityResult(requestCode, resultCode, data)
    }

    companion object {
        /** Which tab to open on. */
        const val PAGE = "page"
    }
}
