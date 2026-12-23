package com.kuhy.phone.sms

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Telephony.Mms
import android.telephony.SmsManager
import android.telephony.SubscriptionManager
import com.google.android.mms.pdu_alt.NotificationInd
import com.google.android.mms.pdu_alt.PduHeaders
import com.google.android.mms.pdu_alt.PduParser
import com.google.android.mms.pdu_alt.PduPersister

/** The carrier announces an MMS: store the announcement, then fetch the message. */
class MmsPushReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val bytes = intent.getByteArrayExtra("data") ?: return
        val subId = intent.getIntExtra(
            SubscriptionManager.EXTRA_SUBSCRIPTION_INDEX,
            SubscriptionManager.getDefaultSmsSubscriptionId(),
        )
        inBackground {
            // Delivery and read reports are never asked for, so they are not stored.
            (PduParser(bytes, true).parse() as? NotificationInd)?.let { store(context, it, subId) }
        }
    }

    private fun store(context: Context, notice: NotificationInd, subId: Int) {
        completeLocation(context, notice, subId)
        // The carrier repeats itself until the phone has confirmed the message.
        if (isKnown(context, PduPersister.toIsoString(notice.contentLocation))) return
        val stored = PduPersister.getPduPersister(context)
            .persist(notice, Mms.Inbox.CONTENT_URI, true, true, null, subId)
        val uri = Uri.withAppendedPath(Mms.CONTENT_URI, stored.lastPathSegment)
        Rows(context).update(
            uri,
            Mms.SUBSCRIPTION_ID to subId,
            Mms.DATE to System.currentTimeMillis() / 1000,
            Mms.READ to 0,
            Mms.SEEN to 0,
        )
        MmsDownloader(context).start(uri, isAutomatic = true)
    }

    /** Some carriers leave the end of the address out. */
    private fun completeLocation(context: Context, notice: NotificationInd, subId: Int) {
        val config = Sims.manager(context, subId).carrierConfigValues ?: return
        val location = notice.contentLocation
        if (config.getBoolean(SmsManager.MMS_CONFIG_APPEND_TRANSACTION_ID) && location.lastOrNull() == '='.code.toByte()) {
            notice.contentLocation = location + notice.transactionId
        }
    }

    private fun isKnown(context: Context, location: String): Boolean {
        val since = System.currentTimeMillis() / 1000 - REPEAT_DAYS * 24 * 60 * 60
        return Rows(context).first(
            Mms.CONTENT_URI,
            listOf(Mms._ID),
            "${Mms.CONTENT_LOCATION}=? AND ${Mms.DATE}>$since",
            listOf(location),
        ) { true } == true
    }

    private companion object {
        // Addresses may be used again for another message much later.
        const val REPEAT_DAYS = 14L
    }
}

/** What Dart shows of an MMS that is not here yet, in the row's `st` column. */
object MmsState {
    const val LOADING = PduHeaders.STATUS_RETRIEVED
    const val RETRY = PduHeaders.STATUS_REJECTED
    const val GONE = PduHeaders.STATUS_UNREACHABLE
}
