package com.kuhy.phone

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Person
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.telecom.Call
import android.telephony.PhoneNumberUtils
import android.telephony.TelephonyManager

/** The ringing, running and missed call notifications. */
object Notifications {
    private const val RINGING = "ringing"
    private const val ONGOING = "ongoing"
    private const val MISSED = "missed"
    private const val CALL_ID = 1
    private const val MISSED_ID = 2
    /** Its own, because an update of the running call's notification alerts nobody. */
    private const val RINGING_ID = 3
    private const val FIXED = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT

    /** The number in the notice of missed calls, and how to show that notice again without a sound. */
    private var missedNumber: String? = null
    private var showMissedAgain: () -> Unit = {}

    private fun manager(context: Context): NotificationManager {
        val manager = context.getSystemService(NotificationManager::class.java)
        // Android itself plays the ringtone.
        val ringing = NotificationChannel(RINGING, "Incoming calls", NotificationManager.IMPORTANCE_HIGH)
            .apply { setSound(null, null) }
        manager.createNotificationChannels(
            listOf(
                ringing,
                NotificationChannel(ONGOING, "Calls in progress", NotificationManager.IMPORTANCE_LOW),
                NotificationChannel(MISSED, "Missed calls", NotificationManager.IMPORTANCE_DEFAULT),
            ),
        )
        return manager
    }

    /** Whether an incoming call can light up a locked screen by notification. */
    fun canRing(context: Context): Boolean {
        val manager = manager(context)
        return manager.areNotificationsEnabled() &&
            manager.getNotificationChannel(RINGING).importance >= NotificationManager.IMPORTANCE_HIGH &&
            (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE || manager.canUseFullScreenIntent())
    }

    fun showCalls(context: Context) {
        val live = Calls.all().filter { Calls.status(it.value) != "ending" && it.value.parent == null }
        val (ringing, running) = live.entries.partition { Calls.status(it.value) == "ringing" }
        // The call screen in front already has the buttons.
        val alert = ringing.firstOrNull().takeUnless { CallActivity.isShown }
        val quiet = running.firstOrNull { Calls.status(it.value) != "holding" }
            ?: running.firstOrNull()
            ?: ringing.firstOrNull().takeIf { alert == null }
        show(context, RINGING_ID, alert?.let { incoming(context, it.key, it.value) })
        show(context, CALL_ID, quiet?.let { ongoing(context, it.key, it.value) })
    }

    private fun show(context: Context, id: Int, notification: Notification?) =
        manager(context).run { if (notification == null) cancel(id) else notify(id, notification) }

    private fun name(call: Call): String = call.details.contactDisplayName
        ?: call.details.callerDisplayName?.takeIf { it.isNotBlank() }
        ?: Calls.number(call)?.takeIf { it.isNotBlank() }
        ?: "Hidden number"

    private fun openCall(context: Context, answer: String? = null): PendingIntent =
        PendingIntent.getActivity(context, if (answer == null) 0 else 1, CallActivity.intent(context, answer), FIXED)

    private fun action(context: Context, name: String, id: String): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, CallActionReceiver::class.java).setAction(name)
                .putExtra(CallActionReceiver.EXTRA_ID, id),
            FIXED,
        )

    private fun base(context: Context, channel: String) = Notification.Builder(context, channel)
        .setSmallIcon(R.drawable.ic_call)
        .setCategory(Notification.CATEGORY_CALL)
        .setOngoing(true)
        // Shown again on every change of the call.
        .setOnlyAlertOnce(true)
        .setContentIntent(openCall(context))

    private fun incoming(context: Context, id: String, call: Call): Notification {
        val caller = Person.Builder().setName(name(call)).setImportant(true).build()
        return base(context, RINGING)
            .setFullScreenIntent(openCall(context), true)
            .setContentText(Calls.warning(Calls.number(call)))
            .setStyle(
                Notification.CallStyle.forIncomingCall(
                    caller,
                    action(context, "decline", id),
                    openCall(context, answer = id),
                ),
            )
            .build()
    }

    private fun ongoing(context: Context, id: String, call: Call): Notification {
        val status = Calls.status(call)
        val connected = call.details.connectTimeMillis
        val hangUp = Notification.Action.Builder(
            Icon.createWithResource(context, R.drawable.ic_call),
            if (status == "ringing") "Decline" else "Hang up",
            action(context, if (status == "ringing") "decline" else "hangUp", id),
        )
        return base(context, ONGOING)
            .setContentTitle(name(call))
            .setContentText(
                when (status) {
                    "ringing" -> "Incoming call"
                    "active" -> "In call"
                    "holding" -> "On hold"
                    else -> "Calling…"
                },
            )
            .setShowWhen(status == "active")
            .setUsesChronometer(status == "active")
            .setWhen(connected)
            .addAction(hangUp.build())
            .build()
    }

    @Synchronized // With the warning, which may come at the same time.
    fun showMissed(context: Context, count: Int, missed: MissedCall, name: String?, onDismiss: PendingIntent?) {
        missedNumber = missed.number
        showMissedAgain = { notifyMissed(context, count, missed, name, onDismiss, again = true) }
        notifyMissed(context, count, missed, name, onDismiss, again = false)
    }

    /** What speaks against a caller who rang only once is known after the notice of his call. */
    @Synchronized
    fun warnOfMissed(context: Context, number: String) {
        if (number == missedNumber) showMissedAgain()
    }

    private fun notifyMissed(
        context: Context,
        count: Int,
        missed: MissedCall,
        name: String?,
        onDismiss: PendingIntent?,
        again: Boolean,
    ) {
        val number = missed.number
        val log = Intent(context, MainActivity::class.java).setAction(MainActivity.ACTION_CALL_LOG)
        val caller = name ?: number?.takeIf { it.isNotBlank() }?.let { spaced(context, it) } ?: "Hidden number"
        val text = listOfNotNull(if (count == 1) caller else "Last: $caller", Calls.warning(number)).joinToString("\n")
        val builder = Notification.Builder(context, MISSED)
            .setOnlyAlertOnce(again)
            .setSmallIcon(R.drawable.ic_missed)
            .setCategory(Notification.CATEGORY_MISSED_CALL)
            .setContentTitle(if (count == 1) "Missed call" else "$count missed calls")
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(PendingIntent.getActivity(context, 2, log, FIXED))
            .setDeleteIntent(onDismiss)
            .setAutoCancel(true)
            .setShowWhen(missed.date != null)
        missed.date?.let {
            builder.setWhen(it)
            // It already made its sound before the phone restarted.
            if (it < System.currentTimeMillis() - SystemClock.elapsedRealtime()) silence(builder)
        }
        if (count == 1 && !number.isNullOrBlank()) {
            val call = Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", number, null))
                .setClass(context, MainActivity::class.java)
            val write = Intent(Intent.ACTION_SENDTO, Uri.fromParts("smsto", number, null))
            builder.addAction(button(context, R.drawable.ic_call, "Call back", 3, call))
            builder.addAction(button(context, R.drawable.ic_missed, "Message", 4, write))
        }
        manager(context).notify(MISSED_ID, builder.build())
    }

    private fun spaced(context: Context, number: String): String {
        val country = context.getSystemService(TelephonyManager::class.java).networkCountryIso.uppercase()
        return PhoneNumberUtils.formatNumber(number, country) ?: number
    }

    /** Android has no plain switch for it: only a group's summary makes a sound, and there is none. */
    private fun silence(builder: Notification.Builder) =
        builder.setGroup("silent").setGroupAlertBehavior(Notification.GROUP_ALERT_SUMMARY)

    private fun button(context: Context, icon: Int, label: String, code: Int, intent: Intent) =
        Notification.Action.Builder(
            Icon.createWithResource(context, icon),
            label,
            PendingIntent.getActivity(context, code, intent, FIXED),
        ).build()

    @Synchronized
    fun cancelMissed(context: Context) {
        missedNumber = null
        showMissedAgain = {}
        manager(context).cancel(MISSED_ID)
    }
}
