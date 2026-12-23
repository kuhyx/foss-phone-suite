package com.kuhy.phone

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.ContactsContract.PhoneLookup
import android.telecom.TelecomManager
import kotlin.concurrent.thread

/** The buttons of a call notification that open no window. */
class CallActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) =
        Calls.act(context, mapOf("action" to intent.action, "id" to intent.getStringExtra(EXTRA_ID)))

    companion object {
        const val EXTRA_ID = "id"
    }
}

/** Android leaves the missed call notification to the default phone app. */
class MissedCallReceiver : BroadcastReceiver() {
    @Suppress("DEPRECATION") // The typed getter starts with Android 13.
    override fun onReceive(context: Context, intent: Intent) {
        val count = intent.getIntExtra(TelecomManager.EXTRA_NOTIFICATION_COUNT, 0)
        if (count == 0) return Notifications.cancelMissed(context)
        val number = intent.getStringExtra(TelecomManager.EXTRA_NOTIFICATION_PHONE_NUMBER)
        val dismiss = intent.getParcelableExtra<PendingIntent>(CLEAR_MISSED)
        val pending = goAsync()
        thread {
            Notifications.showMissed(context, count, number, contactName(context, number), dismiss)
            pending.finish()
        }
    }

    private companion object {
        /** `TelecomManager.EXTRA_CLEAR_MISSED_CALLS_INTENT`, which the public SDK leaves out. */
        const val CLEAR_MISSED = "android.telecom.extra.CLEAR_MISSED_CALLS_INTENT"
    }

    private fun contactName(context: Context, number: String?): String? = runCatching {
        if (number.isNullOrBlank()) return null
        val uri = Uri.withAppendedPath(PhoneLookup.CONTENT_FILTER_URI, Uri.encode(number))
        context.contentResolver.query(uri, arrayOf(PhoneLookup.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
    }.getOrNull()
}
