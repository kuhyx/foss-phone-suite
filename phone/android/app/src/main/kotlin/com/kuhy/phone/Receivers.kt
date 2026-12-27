package com.kuhy.phone

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.CallLog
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

/** Without a [number] the caller hid it; without a [date] nobody knows when it was. */
class MissedCall(val number: String?, val date: Long?)

/** Android leaves the missed call notification to the default phone app. */
class MissedCallReceiver : BroadcastReceiver() {
    @Suppress("DEPRECATION") // The typed getter starts with Android 13.
    override fun onReceive(context: Context, intent: Intent) {
        val count = intent.getIntExtra(TelecomManager.EXTRA_NOTIFICATION_COUNT, 0)
        if (count == 0) return Notifications.cancelMissed(context)
        val named = MissedCall(intent.getStringExtra(TelecomManager.EXTRA_NOTIFICATION_PHONE_NUMBER), null)
        val dismiss = intent.getParcelableExtra<PendingIntent>(CLEAR_MISSED)
        val pending = goAsync()
        thread {
            val call = newest(context) ?: named
            Notifications.showMissed(context, count, call, contactName(context, call.number), dismiss)
            pending.finish()
        }
    }

    private companion object {
        /** `TelecomManager.EXTRA_CLEAR_MISSED_CALLS_INTENT`, which the public SDK leaves out. */
        const val CLEAR_MISSED = "android.telecom.extra.CLEAR_MISSED_CALLS_INTENT"
    }

    /**
     * Android names a call but not its time. After a restart it also announces every unseen call
     * again, in any order, so only the call log knows which one is the last and when it was.
     */
    private fun newest(context: Context): MissedCall? = runCatching {
        context.contentResolver.query(
            CallLog.Calls.CONTENT_URI,
            arrayOf(CallLog.Calls.NUMBER, CallLog.Calls.DATE, CallLog.Calls.NUMBER_PRESENTATION),
            "${CallLog.Calls.TYPE} = ${CallLog.Calls.MISSED_TYPE} AND " +
                "${CallLog.Calls.NEW} = 1 AND ${CallLog.Calls.IS_READ} = 0",
            null,
            "${CallLog.Calls.DATE} DESC",
        )?.use {
            if (!it.moveToFirst()) return null
            val shown = it.getInt(2) == CallLog.Calls.PRESENTATION_ALLOWED
            MissedCall(if (shown) it.getString(0) else null, it.getLong(1))
        }
    }.getOrNull()

    private fun contactName(context: Context, number: String?): String? = runCatching {
        if (number.isNullOrBlank()) return null
        val uri = Uri.withAppendedPath(PhoneLookup.CONTENT_FILTER_URI, Uri.encode(number))
        context.contentResolver.query(uri, arrayOf(PhoneLookup.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
    }.getOrNull()
}
