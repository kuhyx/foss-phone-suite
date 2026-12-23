package com.kuhy.phone.sms

import android.app.RemoteInput
import android.app.Service
import android.content.BroadcastReceiver
import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.IBinder
import android.os.PersistableBundle
import android.util.Log
import kotlin.concurrent.thread

/** The buttons of a message notification. */
class AnswerReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val threadId = intent.getLongExtra(Notifier.EXTRA_THREAD, -1)
        when (intent.action) {
            COPY -> copy(context, intent.getStringExtra(EXTRA_TEXT).orEmpty())
            READ -> inBackground { read(context, threadId) }
            REPLY -> {
                val text = RemoteInput.getResultsFromIntent(intent)?.getCharSequence(EXTRA_TEXT)?.toString()
                if (!text.isNullOrBlank()) inBackground { reply(context, threadId, text) }
            }
        }
    }

    private fun read(context: Context, threadId: Long) {
        Rows(context).markRead(threadId)
        Notifier(context).clear(threadId)
    }

    private fun reply(context: Context, threadId: Long, text: String) {
        val prefs = SmsPrefs(context)
        val numbers = Rows(context).numbersOf(threadId)
        try {
            // The conversation may be deleted while its notification is still there.
            if (numbers.isEmpty()) throw SmsError("not_found", "This conversation was deleted.")
            if (numbers.size > 1 && !prefs.groupSms) {
                MmsSender(context).send(threadId, numbers, text, emptyList(), null)
            } else {
                TextSender(context).send(threadId, numbers, text, null, prefs.deliveryReports)
            }
        } catch (e: Exception) {
            Log.w("PhoneSms", "A reply was not sent", e)
            Notifier(context).answered(threadId, null)
            Notifier(context).notSent(threadId, text)
            return
        }
        Rows(context).markRead(threadId)
        Notifier(context).answered(threadId, text)
    }

    private fun copy(context: Context, code: String) {
        val clip = ClipData.newPlainText("Code", code)
        clip.description.extras = PersistableBundle().apply {
            putBoolean(ClipDescription.EXTRA_IS_SENSITIVE, true)
        }
        context.getSystemService(ClipboardManager::class.java).setPrimaryClip(clip)
    }

    companion object {
        const val REPLY = "com.kuhy.phone.sms.REPLY"
        const val READ = "com.kuhy.phone.sms.READ"
        const val COPY = "com.kuhy.phone.sms.COPY"
        const val EXTRA_TEXT = "text"
    }
}

/** Sends the quick answer when a call is declined with a message elsewhere. */
class RespondService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val number = intent?.data?.schemeSpecificPart?.substringBefore('?')?.let(Uri::decode)
        val text = intent?.getStringExtra(Intent.EXTRA_TEXT)
        if (number.isNullOrBlank() || text.isNullOrBlank()) {
            stopSelf(startId)
            return START_NOT_STICKY
        }
        thread {
            runCatching {
                val threadId = Rows(this).threadFor(listOf(number))
                runCatching {
                    TextSender(this).send(threadId, listOf(number), text, null, SmsPrefs(this).deliveryReports)
                }.onFailure { Notifier(this).notSent(threadId, text) }
            }
            stopSelf(startId)
        }
        // Runs again with the same answer if Android ends the app before it is stored.
        return START_REDELIVER_INTENT
    }
}
