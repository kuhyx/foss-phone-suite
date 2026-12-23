package com.kuhy.phone.sms

import android.content.Context
import android.graphics.BitmapFactory
import android.graphics.drawable.Icon
import android.net.Uri
import android.provider.ContactsContract.PhoneLookup
import android.provider.Telephony.Mms
import android.provider.Telephony.Sms
import com.google.android.mms.pdu_alt.PduHeaders

/** A message to announce. */
class UnreadMessage(val sender: String, val text: String, val date: Long)

/** The unread messages of a conversation, oldest first. */
class Unread(private val context: Context) {
    private val rows = Rows(context)

    fun of(threadId: Long): List<UnreadMessage> =
        (sms(threadId) + mms(threadId)).sortedBy { it.date }.takeLast(MOST)

    private fun sms(threadId: Long) = rows.all(
        Sms.Inbox.CONTENT_URI,
        listOf(Sms.ADDRESS, Sms.BODY, Sms.DATE),
        "thread_id=$threadId AND read=0",
        "date DESC LIMIT $MOST",
    ) { UnreadMessage(it.getString(0).orEmpty(), it.getString(1).orEmpty(), it.getLong(2)) }

    private fun mms(threadId: Long) = rows.all(
        Mms.Inbox.CONTENT_URI,
        listOf(Mms._ID, Mms.DATE, Mms.MESSAGE_TYPE),
        "thread_id=$threadId AND read=0",
        "date DESC LIMIT $MOST",
    ) {
        val id = it.getLong(0)
        val isHere = it.getInt(2) != PduHeaders.MESSAGE_TYPE_NOTIFICATION_IND
        val text = if (isHere) mmsText(id) else "Picture message, not downloaded yet"
        UnreadMessage(mmsSender(id), text, it.getLong(1) * 1000)
    }

    private fun mmsSender(id: Long): String = rows.first(
        Uri.withAppendedPath(Mms.CONTENT_URI, "$id/addr"),
        listOf(Mms.Addr.ADDRESS),
        "${Mms.Addr.TYPE}=${PduHeaders.FROM}",
    ) { it.getString(0) }.orEmpty()

    private fun mmsText(id: Long): String {
        val parts = rows.all(
            Uri.withAppendedPath(Mms.CONTENT_URI, "$id/part"),
            listOf(
                Mms.Part.CONTENT_TYPE,
                Mms.Part.TEXT,
                Mms.Part.CONTENT_LOCATION,
                Mms.Part.CONTENT_DISPOSITION,
                Mms.Part.FILENAME,
            ),
        ) {
            val type = it.getString(0).orEmpty()
            val isText = type == "text/plain" &&
                !isTextFile(it.getString(2).orEmpty(), it.getString(3).orEmpty(), it.getString(4).orEmpty())
            type to if (isText) it.getString(1).orEmpty() else ""
        }
        val text = parts.map { it.second }.filter { it.isNotEmpty() }.joinToString("\n")
        return text.ifBlank { if (parts.any { it.first.startsWith("image/") }) "Picture" else "File" }
    }

    /** The rule of `_isTextFile` in message_store.dart. */
    private fun isTextFile(location: String, disposition: String, fileName: String) =
        OWN_FILE.containsMatchIn(location) ||
            disposition.equals("attachment", ignoreCase = true) && fileName.isNotEmpty()

    private companion object {
        const val MOST = 8
        val OWN_FILE = Regex("^file\\d+(\\.|$)")
    }
}

/** Name and photo from the contacts, or just the number. */
class Sender(val name: String, val icon: Icon?) {
    companion object {
        fun of(context: Context, number: String): Sender = runCatching {
            val uri = Uri.withAppendedPath(PhoneLookup.CONTENT_FILTER_URI, Uri.encode(number))
            Rows(context).first(uri, listOf(PhoneLookup.DISPLAY_NAME, PhoneLookup.PHOTO_THUMBNAIL_URI)) {
                Sender(it.getString(0) ?: number, it.getString(1)?.let { photo -> icon(context, photo) })
            }
        }.getOrNull() ?: Sender(number.ifBlank { "Unknown sender" }, null)

        private fun icon(context: Context, photo: String): Icon? = runCatching {
            context.contentResolver.openInputStream(Uri.parse(photo))
                ?.use(BitmapFactory::decodeStream)?.let(Icon::createWithBitmap)
        }.getOrNull()
    }
}
