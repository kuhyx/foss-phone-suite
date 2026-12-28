package com.kuhy.phone

import android.content.Context
import android.content.Intent
import com.kuhy.phone.sms.RelayPlugin
import com.kuhy.phone.sms.SmsPlugin
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/** The window during a call. The manifest lets it show over the lock screen. */
class CallActivity : FlutterActivity() {
    private var bridge: Bridge? = null

    override fun getDartEntrypointFunctionName() = "callMain"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bridge = Bridge(this, flutterEngine.dartExecutor.binaryMessenger)
        flutterEngine.plugins.add(SmsPlugin())
        flutterEngine.plugins.add(RelayPlugin())
        answerIfAsked(intent)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        bridge?.close()
        bridge = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        answerIfAsked(intent)
    }

    override fun onStart() {
        super.onStart()
        isShown = true
        Calls.changed()
    }

    override fun onStop() {
        isShown = false
        Calls.changed()
        super.onStop()
    }

    /** Back leaves the call running, with its screen ready to return to. */
    override fun popSystemNavigator(): Boolean {
        moveTaskToBack(true)
        return true
    }

    private fun answerIfAsked(intent: Intent) {
        val id = intent.getStringExtra(EXTRA_ANSWER) ?: return
        intent.removeExtra(EXTRA_ANSWER)
        Calls.act(this, mapOf("action" to "answer", "id" to id))
    }

    companion object {
        private const val EXTRA_ANSWER = "answer"

        var isShown = false
            private set

        fun intent(context: Context, answer: String? = null): Intent =
            Intent(context, CallActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                .apply { if (answer != null) putExtra(EXTRA_ANSWER, answer) }
    }
}
