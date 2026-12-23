package com.kuhy.clock

import android.os.Bundle
import android.view.WindowManager

/** What is ringing, shown over the lock screen; gone as soon as nothing rings. */
class RingActivity : MainActivity() {
    private val closeWhenQuiet = { if (RingService.ringing.isEmpty()) finishAndRemoveTask() }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        ClockStore.listeners += closeWhenQuiet
        closeWhenQuiet()
    }

    override fun onDestroy() {
        ClockStore.listeners -= closeWhenQuiet
        super.onDestroy()
    }

    override fun getDartEntrypointArgs(): List<String> = listOf("ring")
}
