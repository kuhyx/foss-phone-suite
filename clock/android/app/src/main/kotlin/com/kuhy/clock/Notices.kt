package com.kuhy.clock

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.text.format.DateFormat
import java.util.Date

/** Every notification of the app. */
class Notices(private val context: Context) {
    private val manager = context.getSystemService(NotificationManager::class.java)

    fun openApp(): PendingIntent = PendingIntent.getActivity(
        context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
    )

    /** What rings now; opens over the lock screen by itself. */
    fun ringing(ring: Ring): Notification {
        val screen = PendingIntent.getActivity(
            context,
            1,
            Intent(context, RingActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val later = if (ring.isTimer) "+1 minute" else "Snooze ${ring.snoozeMinutes} min"
        return builder(RINGING, "Ringing", NotificationManager.IMPORTANCE_HIGH)
            .setContentTitle(title(ring))
            .setContentText(ring.label.ifEmpty { time(ring.at) })
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            .setFullScreenIntent(screen, true)
            .setContentIntent(screen)
            .addAction(action(later, service(RingService.LATER)))
            .addAction(action("Stop", service(RingService.STOP)))
            .build()
    }

    fun missed(ring: Ring) = manager.notify(
        tag(MISSED, ring.id),
        0,
        builder(MISSED, "Missed alarms", NotificationManager.IMPORTANCE_DEFAULT)
            .setContentTitle(if (ring.isTimer) "Timer finished at ${time(ring.at)}" else "Missed alarm, ${time(ring.at)}")
            .setContentText(ring.label)
            .setContentIntent(openApp())
            .setAutoCancel(true)
            .build(),
    )

    fun snoozed(alarm: Alarm) = manager.notify(
        tag(SNOOZED, alarm.id),
        0,
        builder(SNOOZED, "Snoozed alarms", NotificationManager.IMPORTANCE_LOW)
            .setContentTitle("Snoozed until ${time(alarm.snoozedUntil)}")
            .setContentText(alarm.label)
            .setContentIntent(openApp())
            .setOngoing(true)
            .addAction(action("Dismiss", receiver(RingReceiver.DISMISS_SNOOZE, alarm.id)))
            .build(),
    )

    fun cancelUpcoming(id: Int) = manager.cancel(tag(SNOOZED, id), 0)

    /** A running timer, counting down without the app doing anything. */
    fun running(timer: Countdown) = manager.notify(
        tag(RUNNING, timer.id),
        0,
        builder(RUNNING, "Running timers", NotificationManager.IMPORTANCE_LOW)
            .setContentTitle(timer.label.ifEmpty { "Timer" })
            .setContentIntent(openApp())
            .setOngoing(true)
            .setWhen(timer.endsAt)
            .setShowWhen(true)
            .setUsesChronometer(true)
            .setChronometerCountDown(true)
            .addAction(action("Pause", receiver(RingReceiver.PAUSE_TIMER, timer.id)))
            .addAction(action("+1 minute", receiver(RingReceiver.EXTEND_TIMER, timer.id)))
            .build(),
    )

    fun cancelTimer(id: Int) = manager.cancel(tag(RUNNING, id), 0)

    private fun title(ring: Ring) = if (ring.isTimer) "Time is up" else "Alarm"

    private fun time(at: Long): String = DateFormat.getTimeFormat(context).format(Date(at))

    private fun tag(kind: String, id: Int) = "$kind-$id"

    private fun builder(channel: String, name: String, importance: Int): Notification.Builder {
        val made = NotificationChannel(channel, name, importance).apply {
            // The service plays the sound itself, on the alarm volume.
            setSound(null, null)
            setBypassDnd(channel == RINGING)
        }
        manager.createNotificationChannel(made)
        return Notification.Builder(context, channel).setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
    }

    private fun action(label: String, intent: PendingIntent) =
        Notification.Action.Builder(null as Icon?, label, intent).build()

    private fun service(action: String): PendingIntent = PendingIntent.getService(
        context, 0, RingService.intent(context, action), PendingIntent.FLAG_IMMUTABLE,
    )

    private fun receiver(action: String, id: Int): PendingIntent = PendingIntent.getBroadcast(
        context,
        id,
        Intent(context, RingReceiver::class.java).setAction(action).putExtra(RingReceiver.ID, id),
        PendingIntent.FLAG_IMMUTABLE,
    )

    private companion object {
        const val RINGING = "ringing"
        const val MISSED = "missed"
        const val SNOOZED = "snoozed"
        const val RUNNING = "running"
    }
}
