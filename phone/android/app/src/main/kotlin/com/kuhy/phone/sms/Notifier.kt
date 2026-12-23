package com.kuhy.phone.sms

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Person
import android.app.RemoteInput
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.net.Uri
import com.kuhy.phone.MainActivity
import com.kuhy.phone.R

/** One notification for each conversation with unread messages. */
class Notifier(private val context: Context) {
    private val manager = context.getSystemService(NotificationManager::class.java).apply {
        createNotificationChannels(
            listOf(
                NotificationChannel(MESSAGES, "Messages", NotificationManager.IMPORTANCE_HIGH),
                NotificationChannel(PROBLEMS, "Messages not sent", NotificationManager.IMPORTANCE_DEFAULT),
            ),
        )
    }

    /** Shows what is unread, unless the user mutes or is looking at it. */
    fun announce(threadId: Long) {
        if (threadId == openThread || SmsPrefs(context).isMuted(threadId)) return
        val unread = Unread(context).of(threadId)
        if (unread.isEmpty()) return clear(threadId)
        val numbers = Rows(context).numbersOf(threadId)
        val senders = (unread.map { it.sender } + numbers).distinct().associateWith { Sender.of(context, it) }
        val people = senders.mapValues { (number, sender) ->
            Person.Builder().setKey(number).setName(sender.name).setIcon(sender.icon).build()
        }
        val isGroup = numbers.size > 1
        val style = Notification.MessagingStyle(Person.Builder().setName("You").build())
            .setGroupConversation(isGroup)
            .setConversationTitle(if (isGroup) numbers.joinToString { senders.getValue(it).name } else null)
        unread.forEach { style.addMessage(it.text, it.date, people[it.sender]) }
        val builder = base(MESSAGES, threadId)
            .setCategory(Notification.CATEGORY_MESSAGE)
            .setStyle(style)
            .setWhen(unread.last().date)
            .setShowWhen(true)
        Codes.find(unread.last().text)?.let { builder.addAction(action("Copy $it", AnswerReceiver.COPY, threadId, it)) }
        // Names with letters, such as a bank's, take no answer.
        if (numbers.isNotEmpty() && numbers.none { number -> number.any(Char::isLetter) }) {
            builder.addAction(reply(threadId))
        }
        builder.addAction(action("Mark as read", AnswerReceiver.READ, threadId))
        manager.notify(MESSAGES, threadId.toInt(), builder.build())
    }

    /**
     * Adds what the user answered in the notification, or nothing when it could not be sent.
     * Android shows the answer as on its way until the notification is posted again. Android 15
     * and newer also keep it until then whatever the app does; only then can [clear] remove it.
     */
    fun answered(threadId: Long, text: String?) {
        val shown = manager.activeNotifications.find { it.tag == MESSAGES && it.id == threadId.toInt() } ?: return
        val builder = Notification.Builder.recoverBuilder(context, shown.notification)
        if (text != null) {
            (builder.style as? Notification.MessagingStyle)
                ?.addMessage(text, System.currentTimeMillis(), null as Person?)
        }
        manager.notify(MESSAGES, threadId.toInt(), builder.setOnlyAlertOnce(true).build())
    }

    /** For a message that could not be stored: here it can at least be read. */
    fun unsaved(sender: String, text: String) = manager.notify(
        "unsaved",
        text.hashCode(),
        base(MESSAGES, null)
            .setContentTitle("${Sender.of(context, sender).name} (not saved: is the phone full?)")
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setAutoCancel(false)
            .build(),
    )

    fun notSent(threadId: Long, text: String? = null) {
        if (threadId == openThread && text == null) return
        val names = Rows(context).numbersOf(threadId).joinToString { Sender.of(context, it).name }
        val detail = if (text == null) "Tap to open it and try again." else "Not sent: $text"
        manager.notify(
            PROBLEMS,
            threadId.toInt(),
            base(PROBLEMS, threadId)
                .setContentTitle(if (names.isEmpty()) "Message not sent" else "Message to $names not sent")
                .setContentText(detail)
                .setStyle(Notification.BigTextStyle().bigText(detail))
                .build(),
        )
    }

    fun clear(threadId: Long) {
        manager.cancel(MESSAGES, threadId.toInt())
        manager.cancel(PROBLEMS, threadId.toInt())
    }

    private fun base(channel: String, threadId: Long?) = Notification.Builder(context, channel)
        .setSmallIcon(R.drawable.ic_sms)
        .setAutoCancel(true)
        .setContentIntent(open(threadId))

    private fun open(threadId: Long?): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (threadId != null) intent.setAction(ACTION_OPEN).putExtra(EXTRA_THREAD, threadId)
        return PendingIntent.getActivity(
            context,
            threadId?.toInt() ?: 0,
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    private fun reply(threadId: Long): Notification.Action {
        // Android puts the typed text into the intent, so it has to be mutable.
        val done = answer(AnswerReceiver.REPLY, threadId, null, PendingIntent.FLAG_MUTABLE)
        return Notification.Action.Builder(icon, "Reply", done)
            .addRemoteInput(RemoteInput.Builder(AnswerReceiver.EXTRA_TEXT).setLabel("Reply").build())
            .setSemanticAction(Notification.Action.SEMANTIC_ACTION_REPLY)
            .setAllowGeneratedReplies(true)
            .build()
    }

    private fun action(label: String, name: String, threadId: Long, text: String? = null): Notification.Action =
        Notification.Action.Builder(icon, label, answer(name, threadId, text, PendingIntent.FLAG_IMMUTABLE)).build()

    private fun answer(name: String, threadId: Long, text: String?, mutability: Int): PendingIntent {
        // The address tells the buttons of different conversations apart.
        val intent = Intent(name, Uri.parse("thread:$threadId"), context, AnswerReceiver::class.java)
            .putExtra(EXTRA_THREAD, threadId)
            .putExtra(AnswerReceiver.EXTRA_TEXT, text)
        return PendingIntent.getBroadcast(context, 0, intent, mutability or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    private val icon get() = Icon.createWithResource(context, R.drawable.ic_sms)

    companion object {
        const val ACTION_OPEN = "com.kuhy.phone.sms.OPEN"
        const val EXTRA_THREAD = "threadId"
        private const val MESSAGES = "messages"
        private const val PROBLEMS = "message_problems"

        /** The conversation on screen; Dart keeps it current. */
        @Volatile
        var openThread: Long? = null
    }
}
