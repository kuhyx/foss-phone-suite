package com.kuhy.phone.sms

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Telephony.Mms
import android.telephony.SmsManager
import com.google.android.mms.pdu_alt.CharacterSets
import com.google.android.mms.pdu_alt.EncodedStringValue
import com.google.android.mms.pdu_alt.PduBody
import com.google.android.mms.pdu_alt.PduComposer
import com.google.android.mms.pdu_alt.PduHeaders
import com.google.android.mms.pdu_alt.PduParser
import com.google.android.mms.pdu_alt.PduPart
import com.google.android.mms.pdu_alt.PduPersister
import com.google.android.mms.pdu_alt.SendConf
import com.google.android.mms.pdu_alt.SendReq

/** A picture or file to send. */
class Attachment(val bytes: ByteArray, val type: String, val name: String)

/** Sends MMS messages. Every one is stored first and then sent from its row. */
class MmsSender(private val context: Context) {
    private val rows = Rows(context)
    private val persister = PduPersister.getPduPersister(context)

    fun send(threadId: Long, numbers: List<String>, text: String, files: List<Attachment>, simId: Int?): Uri {
        requireSmsRole(context)
        val subId = Sims.choose(context, simId)
        val request = SendReq().apply {
            to = numbers.map(::EncodedStringValue).toTypedArray()
            date = System.currentTimeMillis() / 1000
            messageClass = PduHeaders.MESSAGE_CLASS_PERSONAL_STR.toByteArray()
            expiry = 7L * 24 * 60 * 60
            priority = PduHeaders.PRIORITY_NORMAL
            deliveryReport = PduHeaders.VALUE_NO
            readReport = PduHeaders.VALUE_NO
            messageSize = files.sumOf { it.bytes.size.toLong() } + text.toByteArray().size
            body = body(text, files)
        }
        val uri = persister.persist(request, Mms.Outbox.CONTENT_URI, true, true, null, subId)
        rows.update(uri, Mms.THREAD_ID to threadId, Mms.READ to 1, Mms.SEEN to 1, Mms.SUBSCRIPTION_ID to subId)
        val row = Uri.withAppendedPath(Mms.CONTENT_URI, uri.lastPathSegment)
        submit(row, subId)
        return row
    }

    fun retry(uri: Uri) {
        requireSmsRole(context)
        val stored = rows.first(uri, listOf(Mms.SUBSCRIPTION_ID)) { it.getInt(0) }
            ?: throw SmsError("not_found", "This message was deleted.")
        val subId = Sims.choose(context, stored.takeIf { it >= 0 })
        rows.update(
            uri,
            Mms.MESSAGE_BOX to Mms.MESSAGE_BOX_OUTBOX,
            Mms.DATE to System.currentTimeMillis() / 1000,
        )
        submit(uri, subId)
    }

    private fun submit(uri: Uri, subId: Int) {
        try {
            val bytes = PduComposer(context, persister.load(uri)).make() ?: error("The message cannot be encoded.")
            val file = MmsFiles.create(context, "${uri.lastPathSegment}.out").apply { writeBytes(bytes) }
            val done = Intent(ACTION_SENT, uri, context, MmsSentReceiver::class.java)
            Sims.manager(context, subId).sendMultimediaMessage(
                context,
                MmsFiles.uri(context, file),
                null,
                null,
                // Android adds the carrier's answer to the intent, so it has to be mutable.
                PendingIntent.getBroadcast(context, 0, done, PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT),
            )
        } catch (_: Exception) {
            failed(context, uri)
        }
    }

    private fun body(text: String, files: List<Attachment>) = PduBody().apply {
        val parts = files.mapIndexed { i, file -> part(file.type, "file$i${suffix(file.name)}", file.bytes, file.name) } +
            if (text.isEmpty()) emptyList() else listOf(part("text/plain", "text.txt", text.toByteArray(), "text.txt"))
        val smil = part("application/smil", "smil.xml", smil(parts).toByteArray(), "smil.xml")
        // The carrier's gateway expects the layout first.
        (listOf(smil) + parts).forEach { addPart(it) }
    }

    private fun suffix(name: String) = name.substringAfterLast('.', "").filter { it.isLetterOrDigit() }
        .let { if (it.isEmpty()) "" else ".$it" }

    private fun part(type: String, location: String, bytes: ByteArray, name: String) = PduPart().apply {
        contentType = type.toByteArray()
        contentLocation = location.toByteArray()
        contentId = location.substringBefore('.').toByteArray()
        setName(name.toByteArray())
        data = bytes
        if (type.startsWith("text/")) charset = CharacterSets.UTF_8
    }

    private fun smil(parts: List<PduPart>): String {
        val slides = parts.joinToString("") {
            val type = String(it.contentType)
            val tag = when (type.substringBefore('/')) {
                "image" -> "img"
                "text" -> "text"
                "video" -> "video"
                "audio" -> "audio"
                else -> "ref"
            }
            val region = if (tag == "text") "Text" else "Image"
            "<par dur=\"5000ms\"><$tag src=\"${String(it.contentLocation)}\" region=\"$region\"/></par>"
        }
        return "<smil><head><layout><root-layout/>" +
            "<region id=\"Image\" top=\"0\" left=\"0\" height=\"80%\" width=\"100%\" fit=\"meet\"/>" +
            "<region id=\"Text\" top=\"80%\" left=\"0\" height=\"20%\" width=\"100%\" fit=\"scroll\"/>" +
            "</layout></head><body>$slides</body></smil>"
    }

    companion object {
        const val ACTION_SENT = "com.kuhy.phone.sms.MMS_SENT"

        fun failed(context: Context, uri: Uri) {
            val rows = Rows(context)
            rows.update(uri, Mms.MESSAGE_BOX to Mms.MESSAGE_BOX_FAILED)
            rows.threadOf(uri)?.let { Notifier(context).notSent(it) }
        }
    }
}

/** Hears from Android whether the carrier took an MMS. */
class MmsSentReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val uri = intent.data ?: return
        val code = resultCode
        inBackground {
            MmsFiles.create(context, "${uri.lastPathSegment}.out").delete()
            val answer = intent.getByteArrayExtra(SmsManager.EXTRA_MMS_DATA)
                ?.let { PduParser(it, true).parse() as? SendConf }
            val isTaken = answer == null || answer.responseStatus == PduHeaders.RESPONSE_STATUS_OK
            if (code == Activity.RESULT_OK && isTaken) {
                Rows(context).update(
                    uri,
                    Mms.MESSAGE_BOX to Mms.MESSAGE_BOX_SENT,
                    Mms.MESSAGE_ID to answer?.messageId?.let(PduPersister::toIsoString),
                )
            } else {
                MmsSender.failed(context, uri)
            }
        }
    }
}
