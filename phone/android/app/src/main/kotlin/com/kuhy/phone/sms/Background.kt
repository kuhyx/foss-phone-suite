package com.kuhy.phone.sms

import android.content.BroadcastReceiver
import android.util.Log
import kotlin.concurrent.thread

/** Does the work of a broadcast off the main thread while Android waits. */
fun BroadcastReceiver.inBackground(work: () -> Unit) {
    val pending = goAsync()
    thread {
        try {
            work()
        } catch (e: Exception) {
            Log.e("PhoneSms", "A message broadcast failed", e)
        } finally {
            pending.finish()
        }
    }
}
