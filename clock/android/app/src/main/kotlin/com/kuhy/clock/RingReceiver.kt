package com.kuhy.clock

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** What Android and the notification buttons tell the app, whether or not it is open. */
class RingReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val store = ClockStore(context)
        val id = intent.getIntExtra(ID, 0)
        when (intent.action) {
            ALARM -> store.alarmRings(id)?.let { RingService.ring(context, it) }
            TIMER -> store.timerRings(id)?.let { RingService.ring(context, it) }
            DISMISS_SNOOZE -> store.dismissSnooze(id)
            PAUSE_TIMER -> store.changeTimer(id) { paused(it) }
            EXTEND_TIMER -> store.changeTimer(id) { extended(it) }
            // Restart, app update, new time or time zone.
            else -> store.planAgain()
        }
    }

    companion object {
        const val ID = "id"
        const val ALARM = "com.kuhy.clock.ALARM"
        const val TIMER = "com.kuhy.clock.TIMER"
        const val DISMISS_SNOOZE = "com.kuhy.clock.DISMISS_SNOOZE"
        const val PAUSE_TIMER = "com.kuhy.clock.PAUSE_TIMER"
        const val EXTEND_TIMER = "com.kuhy.clock.EXTEND_TIMER"
    }
}
