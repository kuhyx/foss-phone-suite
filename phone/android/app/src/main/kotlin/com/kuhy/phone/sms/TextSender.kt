package com.kuhy.phone.sms

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Telephony.Sms
import android.telephony.SmsManager
import android.telephony.SmsMessage

/** Sends SMS messages. Every one is stored first and then sent from its row. */
class TextSender(private val context: Context) {
    private val rows = Rows(context)

    fun send(threadId: Long, numbers: List<String>, text: String, simId: Int?, report: Boolean): List<Uri> {
        requireSmsRole(context)
        val subId = Sims.choose(context, simId)
        val date = System.currentTimeMillis()
        val uris = numbers.map { rows.insertOutgoing(threadId, it, text, subId, date, report) }
        numbers.zip(uris).forEach { (number, uri) -> submit(uri, number, text, subId, report) }
        return uris
    }

    fun retry(uri: Uri) {
        requireSmsRole(context)
        val columns = listOf(Sms.ADDRESS, Sms.BODY, Sms.SUBSCRIPTION_ID, Sms.STATUS)
        val again = rows.first(uri, columns) {
            val number = it.getString(0)
            val text = it.getString(1).orEmpty()
            val subId = Sims.choose(context, it.getInt(2).takeIf { id -> id >= 0 })
            val report = it.getInt(3) != Sms.STATUS_NONE;
            { submit(uri, number, text, subId, report) }
        } ?: throw SmsError("not_found", "This message was deleted.")
        rows.update(
            uri,
            Sms.TYPE to Sms.MESSAGE_TYPE_OUTBOX,
            Sms.DATE to System.currentTimeMillis(),
            Sms.ERROR_CODE to 0,
        )
        again()
    }

    /** The row exists by now, so a failure is written there and not thrown. */
    private fun submit(uri: Uri, number: String, text: String, subId: Int, report: Boolean) {
        try {
            val manager = Sims.manager(context, subId)
            val parts = manager.divideMessage(text)
            val last = parts.lastIndex
            manager.sendMultipartTextMessage(
                number,
                null,
                parts,
                ArrayList(parts.indices.map { result(ACTION_SENT, uri, it, it == last) }),
                if (report) ArrayList(parts.indices.map { result(ACTION_DELIVERED, uri, it, it == last) }) else null,
            )
        } catch (_: Exception) {
            failed(context, uri, SmsManager.RESULT_ERROR_GENERIC_FAILURE)
        }
    }

    private fun result(action: String, uri: Uri, part: Int, isLast: Boolean): PendingIntent {
        val intent = Intent(action, uri, context, SmsResultReceiver::class.java)
            .putExtra(EXTRA_LAST, isLast)
        // Android adds the delivery report to the intent, so it has to be mutable.
        val flags = PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        return PendingIntent.getBroadcast(context, part, intent, flags)
    }

    companion object {
        const val ACTION_SENT = "com.kuhy.phone.sms.SENT"
        const val ACTION_DELIVERED = "com.kuhy.phone.sms.DELIVERED"
        const val EXTRA_LAST = "last"

        fun failed(context: Context, uri: Uri, code: Int) {
            val rows = Rows(context)
            rows.update(uri, Sms.TYPE to Sms.MESSAGE_TYPE_FAILED, Sms.ERROR_CODE to code)
            rows.threadOf(uri)?.let { Notifier(context).notSent(it) }
        }
    }
}

/** Hears from Android what happened to each part of a sent message. */
class SmsResultReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val uri = intent.data ?: return
        val code = resultCode
        val isLast = intent.getBooleanExtra(TextSender.EXTRA_LAST, true)
        inBackground {
            when {
                intent.action == TextSender.ACTION_DELIVERED -> delivered(context, uri, intent, isLast)
                code != Activity.RESULT_OK -> TextSender.failed(context, uri, code)
                // An earlier part that failed must stay visible.
                isLast -> Rows(context).update(
                    uri,
                    Sms.TYPE to Sms.MESSAGE_TYPE_SENT,
                    where = "type=${Sms.MESSAGE_TYPE_OUTBOX}",
                )
            }
        }
    }

    private fun delivered(context: Context, uri: Uri, intent: Intent, isLast: Boolean) {
        val pdu = intent.getByteArrayExtra("pdu") ?: return
        val status = SmsMessage.createFromPdu(pdu, intent.getStringExtra("format"))?.status ?: return
        val rows = Rows(context)
        when {
            // GSM 03.40: 32 to 63 means the network is still trying.
            status >= Sms.STATUS_FAILED -> rows.update(uri, Sms.STATUS to Sms.STATUS_FAILED)
            status < Sms.STATUS_PENDING && isLast ->
                rows.update(uri, Sms.STATUS to Sms.STATUS_COMPLETE, where = "status=${Sms.STATUS_PENDING}")
        }
    }
}
