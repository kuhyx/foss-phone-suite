package com.kuhy.clock

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.provider.AlarmClock

/** Alarms and timers other apps ask for, such as a voice assistant. */
class RequestActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val page = when (intent.action) {
            AlarmClock.ACTION_SET_ALARM -> setAlarm()
            AlarmClock.ACTION_DISMISS_ALARM -> dismissAlarm()
            AlarmClock.ACTION_SET_TIMER -> setTimer()
            AlarmClock.ACTION_SHOW_TIMERS -> "timers"
            else -> "alarms"
        }
        if (page != null) {
            startActivity(
                // An app that holds the screen asks for the alarms when one rings: it hides the notification.
                if (RingService.ringing.isNotEmpty()) {
                    Intent(this, RingActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                } else {
                    Intent(this, MainActivity::class.java).putExtra(MainActivity.PAGE, page)
                },
            )
        }
        finish()
    }

    /** Returns the page to show, or null when the other app wants none. */
    private fun setAlarm(): String? {
        val hour = intent.getIntExtra(AlarmClock.EXTRA_HOUR, -1)
        if (hour !in 0..23) return "alarms"
        // Calendar counts days from Sunday = 1, an alarm from Monday = bit 0.
        val days = intent.getIntegerArrayListExtra(AlarmClock.EXTRA_DAYS).orEmpty()
            .fold(0) { bits, day -> bits or (1 shl (day + 5) % 7) }
        ClockStore(this).saveAsked(
            Alarm(
                id = 0,
                hour = hour,
                minute = intent.getIntExtra(AlarmClock.EXTRA_MINUTES, 0).coerceIn(0, 59),
                days = days,
                label = intent.getStringExtra(AlarmClock.EXTRA_MESSAGE).orEmpty(),
                vibrate = intent.getBooleanExtra(AlarmClock.EXTRA_VIBRATE, true),
            ),
            replace = intent.getBooleanExtra(EXTRA_REPLACE, false),
        )
        return "alarms".takeUnless { quiet() }
    }

    /** Leaves out the next ring of the alarms with a label. Asked any other way, the user picks one. */
    private fun dismissAlarm(): String? {
        val mode = intent.getStringExtra(AlarmClock.EXTRA_ALARM_SEARCH_MODE)
        if (mode != AlarmClock.ALARM_SEARCH_MODE_LABEL) return "alarms"
        val store = ClockStore(this)
        store.alarms.labelled(intent.getStringExtra(AlarmClock.EXTRA_MESSAGE).orEmpty()).forEach(store::skipAlarm)
        return "alarms".takeUnless { quiet() }
    }

    private fun setTimer(): String? {
        val seconds = intent.getIntExtra(AlarmClock.EXTRA_LENGTH, 0)
        if (seconds !in 1..86_400) return "timers"
        ClockStore(this).startTimer(seconds * 1000L, intent.getStringExtra(AlarmClock.EXTRA_MESSAGE).orEmpty())
        return "timers".takeUnless { quiet() }
    }

    private fun quiet() = intent.getBooleanExtra(AlarmClock.EXTRA_SKIP_UI, false)

    private companion object {
        /** Our own addition to SET_ALARM: this replaces the alarms with the same label. */
        const val EXTRA_REPLACE = "com.kuhy.clock.extra.REPLACE"
    }
}
