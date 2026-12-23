package com.kuhy.phone.sms

import android.content.ContentResolver
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.net.Uri
import android.provider.Telephony.Mms
import android.provider.Telephony.Sms
import android.provider.Telephony.TextBasedSmsColumns
import android.provider.Telephony.Threads
import android.telephony.SmsMessage

/** Android's message store, for what has to work without Dart. */
class Rows(private val context: Context) {
    private val resolver: ContentResolver = context.contentResolver

    fun threadFor(numbers: Collection<String>): Long =
        Threads.getOrCreateThreadId(context, numbers.toSet())

    /** Stores a message that just came in; [parts] are the pieces of a long one. */
    fun insertReceived(parts: List<SmsMessage>, subId: Int): Long {
        val first = parts.first()
        val sender = sender(parts)
        val thread = threadFor(listOf(sender))
        val values = ContentValues().apply {
            put(Sms.ADDRESS, sender)
            put(Sms.BODY, body(parts))
            put(Sms.THREAD_ID, thread)
            put(Sms.DATE, System.currentTimeMillis())
            put(Sms.DATE_SENT, first.timestampMillis)
            put(Sms.PROTOCOL, first.protocolIdentifier)
            put(Sms.SERVICE_CENTER, first.serviceCenterAddress)
            put(Sms.REPLY_PATH_PRESENT, if (first.isReplyPathPresent) 1 else 0)
            put(Sms.READ, 0)
            put(Sms.SEEN, 0)
            put(Sms.SUBSCRIPTION_ID, subId)
        }
        resolver.insert(Sms.Inbox.CONTENT_URI, values) ?: error("The message was not stored.")
        return thread
    }

    fun insertOutgoing(threadId: Long, number: String, text: String, subId: Int, date: Long, report: Boolean): Uri {
        val values = ContentValues().apply {
            put(Sms.ADDRESS, number)
            put(Sms.BODY, text)
            put(Sms.THREAD_ID, threadId)
            put(Sms.TYPE, TextBasedSmsColumns.MESSAGE_TYPE_OUTBOX)
            put(Sms.DATE, date)
            put(Sms.READ, 1)
            put(Sms.SEEN, 1)
            put(Sms.SUBSCRIPTION_ID, subId)
            put(Sms.STATUS, if (report) Sms.STATUS_PENDING else Sms.STATUS_NONE)
        }
        // Sms.CONTENT_URI keeps the type; the outbox URI would do the same.
        val uri = resolver.insert(Sms.CONTENT_URI, values) ?: error("The message was not stored.")
        return Uri.withAppendedPath(Sms.CONTENT_URI, uri.lastPathSegment)
    }

    fun update(uri: Uri, vararg values: Pair<String, Any?>, where: String? = null): Int {
        val row = ContentValues().apply {
            values.forEach { (name, value) -> if (value == null) putNull(name) else put(name, value.toString()) }
        }
        return resolver.update(uri, row, where, null)
    }

    fun delete(uri: Uri) = resolver.delete(uri, null, null)

    fun <T> first(uri: Uri, columns: List<String>, where: String? = null, args: List<String> = emptyList(), read: (Cursor) -> T): T? =
        resolver.query(uri, columns.toTypedArray(), where, args.toTypedArray(), null)
            ?.use { if (it.moveToFirst()) read(it) else null }

    fun <T> all(uri: Uri, columns: List<String>, where: String? = null, sort: String? = null, read: (Cursor) -> T): List<T> =
        resolver.query(uri, columns.toTypedArray(), where, null, sort)
            ?.use { cursor -> buildList { while (cursor.moveToNext()) add(read(cursor)) } }
            .orEmpty()

    fun threadOf(uri: Uri): Long? = first(uri, listOf(Sms.THREAD_ID)) { it.getLong(0) }

    /** Everyone in a conversation except the user. */
    fun numbersOf(threadId: Long): List<String> {
        val ids = first(CONVERSATIONS, listOf(Threads.RECIPIENT_IDS), "_id=?", listOf("$threadId")) { it.getString(0) }
            ?: return emptyList()
        return ids.split(' ').filter { it.isNotEmpty() }.mapNotNull { id ->
            first(Uri.withAppendedPath(ADDRESSES, id), listOf("address")) { it.getString(0) }
        }
    }

    fun markRead(threadId: Long) {
        for (table in listOf(Sms.CONTENT_URI, Mms.CONTENT_URI)) {
            update(table, Sms.READ to 1, Sms.SEEN to 1, where = "thread_id=$threadId AND read=0")
        }
    }

    companion object {
        private val CONVERSATIONS = Uri.parse("content://mms-sms/conversations?simple=true")
        private val ADDRESSES = Uri.parse("content://mms-sms/canonical-address")

        fun sender(parts: List<SmsMessage>): String =
            parts.first().displayOriginatingAddress?.takeIf { it.isNotBlank() } ?: "Unknown sender"

        fun body(parts: List<SmsMessage>): String =
            parts.joinToString("") { it.displayMessageBody.orEmpty() }
    }
}
