package com.kuhy.phone.sms

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Telephony.Mms
import android.telephony.SmsManager
import com.google.android.mms.pdu_alt.AcknowledgeInd
import com.google.android.mms.pdu_alt.EncodedStringValue
import com.google.android.mms.pdu_alt.GenericPdu
import com.google.android.mms.pdu_alt.NotifyRespInd
import com.google.android.mms.pdu_alt.PduComposer
import com.google.android.mms.pdu_alt.PduHeaders
import com.google.android.mms.pdu_alt.PduParser
import com.google.android.mms.pdu_alt.PduPersister
import com.google.android.mms.pdu_alt.RetrieveConf

/** Fetches announced MMS messages through Android's MMS service. */
class MmsDownloader(private val context: Context) {
    private val rows = Rows(context)

    private class Notice(val location: String, val transaction: String, val subId: Int)

    private fun notice(uri: Uri): Notice? =
        rows.first(uri, listOf(Mms.CONTENT_LOCATION, Mms.TRANSACTION_ID, Mms.SUBSCRIPTION_ID, Mms.MESSAGE_TYPE)) {
            if (it.getInt(3) != PduHeaders.MESSAGE_TYPE_NOTIFICATION_IND) return@first null
            Notice(it.getString(0), it.getString(1).orEmpty(), it.getInt(2))
        }

    fun start(uri: Uri, isAutomatic: Boolean) {
        requireSmsRole(context)
        val notice = notice(uri) ?: throw SmsError("not_found", "This message is no longer on the phone.")
        rows.update(uri, Mms.STATUS to MmsState.LOADING)
        try {
            // Its age tells when the download began, see [recover].
            val file = file(uri).apply { delete(); createNewFile() }
            val done = Intent(ACTION_DOWNLOADED, uri, context, MmsDownloadedReceiver::class.java)
                .putExtra(EXTRA_AUTOMATIC, isAutomatic)
            Sims.manager(context, notice.subId).downloadMultimediaMessage(
                context,
                notice.location,
                MmsFiles.uri(context, file),
                null,
                PendingIntent.getBroadcast(context, 0, done, PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT),
            )
        } catch (_: Exception) {
            failed(uri, isAutomatic, isGone = false)
        }
    }

    private fun file(uri: Uri) = MmsFiles.create(context, "${uri.lastPathSegment}.in")

    fun finished(uri: Uri, code: Int, httpStatus: Int, isAutomatic: Boolean) {
        val file = file(uri)
        val bytes = file.takeIf { it.exists() }?.readBytes()
        val message = bytes?.takeIf { code == Activity.RESULT_OK && it.isNotEmpty() }
            ?.let { PduParser(it, true).parse() as? RetrieveConf }
        val status = message?.retrieveStatus ?: 0
        val notice = notice(uri) ?: return
        if (message == null || status >= PduHeaders.RETRIEVE_STATUS_ERROR_TRANSIENT_FAILURE) {
            val isGone = httpStatus == 404 || httpStatus == 410 ||
                status >= PduHeaders.RETRIEVE_STATUS_ERROR_PERMANENT_FAILURE
            return failed(uri, isAutomatic, isGone)
        }
        // On a full phone the announcement stays, so nothing is lost.
        val thread = runCatching { store(message, notice) }
            .getOrElse { return failed(uri, isAutomatic, isGone = false) }
        rows.delete(uri)
        file.delete()
        Notifier(context).announce(thread)
        confirm(uri, message, notice, isAutomatic)
    }

    private fun store(message: RetrieveConf, notice: Notice): Long {
        val stored = PduPersister.getPduPersister(context)
            .persist(message, Mms.Inbox.CONTENT_URI, false, true, null, notice.subId)
        val row = Uri.withAppendedPath(Mms.CONTENT_URI, stored.lastPathSegment)
        val thread = rows.threadFor(people(message, notice.subId))
        rows.update(
            row,
            Mms.THREAD_ID to thread,
            Mms.SUBSCRIPTION_ID to notice.subId,
            // Kept to recognise a repeated announcement.
            Mms.CONTENT_LOCATION to notice.location,
            // The carrier's clock would sort it wrongly among the SMS.
            Mms.DATE to System.currentTimeMillis() / 1000,
            Mms.DATE_SENT to message.date,
            Mms.READ to 0,
            Mms.SEEN to 0,
        )
        return thread
    }

    /** The sender, and in a group everyone else but this phone. */
    private fun people(message: RetrieveConf, subId: Int): List<String> {
        val from = message.from?.string?.takeIf { it.isNotBlank() } ?: "Unknown sender"
        val others = (message.to.orEmpty().toList() + message.cc.orEmpty()).map(EncodedStringValue::getString)
        // One addressee is this phone, even when the SIM does not know its number.
        if (others.size < 2) return listOf(from)
        val own = Sims.ownNumber(context, subId)
        return listOf(from) + others.filterNot { own != null && isSame(it, own) }
    }

    private fun isSame(a: String, b: String): Boolean {
        val (x, y) = listOf(a, b).map { number -> number.filter(Char::isDigit).takeLast(9) }
        return x.isNotEmpty() && x == y
    }

    private fun failed(uri: Uri, isAutomatic: Boolean, isGone: Boolean) {
        rows.update(uri, Mms.STATUS to if (isGone) MmsState.GONE else MmsState.RETRY)
        file(uri).delete()
        if (isAutomatic) rows.threadOf(uri)?.let { Notifier(context).announce(it) }
    }

    /** Without an answer the carrier announces the same message again. */
    private fun confirm(uri: Uri, message: RetrieveConf, notice: Notice, isAutomatic: Boolean) = runCatching {
        val version = PduHeaders.CURRENT_MMS_VERSION
        val answer: GenericPdu = if (isAutomatic) {
            NotifyRespInd(version, notice.transaction.toByteArray(Charsets.ISO_8859_1), PduHeaders.STATUS_RETRIEVED)
        } else {
            AcknowledgeInd(version, message.transactionId ?: return@runCatching)
        }
        val file = MmsFiles.create(context, "${uri.lastPathSegment}.answer").apply { writeBytes(PduComposer(context, answer).make()) }
        val manager = Sims.manager(context, notice.subId)
        val toSender = manager.carrierConfigValues
            ?.getBoolean(SmsManager.MMS_CONFIG_NOTIFY_WAP_MMSC_ENABLED) == true
        manager.sendMultimediaMessage(
            context, MmsFiles.uri(context, file), if (toSender) notice.location else null, null, null,
        )
    }

    /** A download whose end was missed, by a restart for example, can be tried again. */
    fun recover() {
        MmsFiles.dropOld(context)
        if (!holdsSmsRole(context)) return
        val limit = System.currentTimeMillis() - 10 * 60 * 1000
        rows.all(
            Mms.CONTENT_URI,
            listOf(Mms._ID),
            "m_type=${PduHeaders.MESSAGE_TYPE_NOTIFICATION_IND} AND st=${MmsState.LOADING}",
        ) { Uri.withAppendedPath(Mms.CONTENT_URI, it.getString(0)) }
            // A missing file has the age 0.
            .filter { file(it).lastModified() < limit }
            .forEach { failed(it, isAutomatic = false, isGone = false) }
    }

    companion object {
        const val ACTION_DOWNLOADED = "com.kuhy.phone.sms.MMS_DOWNLOADED"
        const val EXTRA_AUTOMATIC = "automatic"
    }
}

/** Hears from Android that an MMS was fetched, or why not. */
class MmsDownloadedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val uri = intent.data ?: return
        val code = resultCode
        val http = intent.getIntExtra(SmsManager.EXTRA_MMS_HTTP_STATUS, 0)
        val isAutomatic = intent.getBooleanExtra(MmsDownloader.EXTRA_AUTOMATIC, true)
        inBackground { MmsDownloader(context).finished(uri, code, http, isAutomatic) }
    }
}
