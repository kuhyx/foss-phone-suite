package com.kuhy.phone.sms

import android.content.Context
import android.database.ContentObserver
import android.os.Handler
import android.os.Looper
import android.provider.Telephony.MmsSms

/** Tells [changed] once the stored messages have been quiet for a moment. */
class MessageChanges(private val context: Context, private val changed: () -> Unit) {
    private val main = Handler(Looper.getMainLooper())
    private val send = Runnable { changed() }
    private var isWatching = false
    private val observer = object : ContentObserver(main) {
        override fun onChange(selfChange: Boolean) {
            main.removeCallbacks(send)
            main.postDelayed(send, 300)
        }
    }

    /** True when it starts now; needs the permission to read messages. */
    fun start(): Boolean {
        if (isWatching) return false
        isWatching = try {
            context.contentResolver.registerContentObserver(MmsSms.CONTENT_URI, true, observer)
            true
        } catch (_: SecurityException) {
            false
        }
        return isWatching
    }

    fun stop() {
        context.contentResolver.unregisterContentObserver(observer)
        main.removeCallbacks(send)
    }
}
