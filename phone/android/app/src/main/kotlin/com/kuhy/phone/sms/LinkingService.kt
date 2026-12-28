package com.kuhy.phone.sms

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.IBinder
import com.kuhy.phone.MainActivity
import com.kuhy.phone.R

/**
 * Runs while the user taps the emoji in Google Messages. Android soon takes the internet from an app that is not on
 * screen, and the answer would be lost. Its notification shows the emoji there.
 */
class LinkingService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Refused when the app has left the screen already. The waiting then goes on without it.
        val shown = notification(intent?.getStringExtra(EMOJI).orEmpty())
        runCatching { startForeground(ID, shown) }.onFailure { stopSelf() }
        return START_NOT_STICKY
    }

    /** Android allows three minutes. */
    override fun onTimeout(startId: Int) = stopSelf()

    private fun notification(emoji: String): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, "Linking to Google Messages", NotificationManager.IMPORTANCE_LOW),
        )
        val back = Intent(this, MainActivity::class.java)
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_sms)
            .setContentTitle("Tap $emoji in Google Messages")
            .setContentText("Then come back to Phone.")
            .setContentIntent(PendingIntent.getActivity(this, ID, back, PendingIntent.FLAG_IMMUTABLE))
            .setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            .setOngoing(true)
            .build()
    }

    companion object {
        private const val CHANNEL = "linking"
        private const val EMOJI = "emoji"
        private const val ID = 7101

        /** Does [work] while the service runs. */
        fun <T> around(context: Context, emoji: String, work: () -> T): T {
            val service = Intent(context, LinkingService::class.java).putExtra(EMOJI, emoji)
            // Not allowed when the app has left the screen already.
            runCatching { context.startService(service) }
            try {
                return work()
            } finally {
                context.stopService(service)
            }
        }
    }
}
