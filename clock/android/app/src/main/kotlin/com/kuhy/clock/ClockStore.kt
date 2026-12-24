package com.kuhy.clock

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import java.time.ZoneId

/**
 * Every alarm and timer, and the one place that tells Android when to ring.
 * Kept in device-protected storage: an alarm must ring after a restart in the
 * night, before anyone has unlocked the phone. Main thread only.
 */
class ClockStore(base: Context) {
    private val context = base.applicationContext
    private val prefs = context.createDeviceProtectedStorageContext()
        .getSharedPreferences("clock", Context.MODE_PRIVATE)
    private val manager = context.getSystemService(AlarmManager::class.java)
    private val notices = Notices(context)
    private val zone get() = ZoneId.systemDefault()
    private val now get() = System.currentTimeMillis()

    val alarms: List<Alarm> get() = listOfJson(prefs.getString(ALARMS, null), ::alarmOf)
    val timers: List<Countdown> get() = listOfJson(prefs.getString(TIMERS, null), ::countdownOf)

    /** Adds [alarm] (id 0) or replaces it, switched on. Returns it with its next ring. */
    fun save(alarm: Alarm): Alarm {
        val saved = (if (alarm.id == 0) alarm.copy(id = newId()) else alarm).switched(true, now, zone)
        writeAlarms(alarms.filter { it.id != saved.id } + saved)
        return saved
    }

    /** Sets the alarm another app asks for; see [answer]. */
    fun saveAsked(asked: Alarm, replace: Boolean) {
        val answer = alarms.answer(asked, replace)
        answer.superfluous.forEach(::deleteAlarm)
        save(answer.alarm)
    }

    fun deleteAlarm(id: Int) {
        writeAlarms(alarms.filter { it.id != id })
        cancel(RingReceiver.ALARM, id)
        notices.cancelUpcoming(id)
    }

    fun switchAlarm(id: Int, on: Boolean) = changeAlarm(id) { it.switched(on, now, zone) }

    fun skipAlarm(id: Int) = changeAlarm(id) { it.skipped(now, zone) }

    /** Rings again later, unless it was deleted while it rang. */
    fun snooze(ring: Ring) = changeAlarm(ring.id) { it.snoozed(now) }

    /** Gives up the snooze; one that repeats stays on for its next day. */
    fun dismissSnooze(id: Int) = changeAlarm(id) { it.rung(now, zone) }

    /** The alarm that just went off, already planned for its next day; null when it is gone or off. */
    fun alarmRings(id: Int): Ring? {
        val alarm = alarms.find { it.id == id && it.enabled } ?: return null
        changeAlarm(id) { it.rung(now, zone) }
        return Ring(id, alarm.label, now, alarm.snoozeMinutes, alarm.sound, alarm.vibrate)
    }

    fun startTimer(lengthMs: Long, label: String) {
        val timer = Countdown(newId(), lengthMs, label).started(now)
        writeTimers(timers + timer)
    }

    fun changeTimer(id: Int, change: Countdown.(Long) -> Countdown) =
        writeTimers(timers.map { if (it.id == id) it.change(now) else it })

    fun deleteTimer(id: Int) {
        writeTimers(timers.filter { it.id != id })
        cancel(RingReceiver.TIMER, id)
        notices.cancelTimer(id)
    }

    fun timerRings(id: Int): Ring? {
        val timer = timers.find { it.id == id && it.endsAt != 0L } ?: return null
        changeTimer(id) { rung() }
        return Ring(id, timer.label, now)
    }

    /** After a restart, an update or a change of clock or time zone nothing is planned any more. */
    fun planAgain() {
        val (missed, kept) = alarms.partition { it.missed(now) }
        missed.forEach { notices.missed(Ring(it.id, it.label, it.nextAt, it.snoozeMinutes)) }
        writeAlarms(
            missed.map { it.rung(now, zone) } +
                // One that is a few minutes late keeps its time, and so rings at once.
                kept.map { if (it.nextAt in 1 until now) it else it.planned(now, zone) },
        )
        writeTimers(timers)
    }

    private fun changeAlarm(id: Int, change: (Alarm) -> Alarm) =
        writeAlarms(alarms.map { if (it.id == id) change(it) else it })

    private fun writeAlarms(all: List<Alarm>) {
        val sorted = all.sortedWith(compareBy({ it.hour }, { it.minute }, { it.id }))
        prefs.edit().putString(ALARMS, sorted.toJsonArray { it.toJson() }.toString()).commit()
        for (alarm in sorted) {
            if (alarm.nextAt == 0L) {
                cancel(RingReceiver.ALARM, alarm.id)
            } else {
                // Shows in the status bar and wakes the phone from any sleep.
                manager.setAlarmClock(
                    AlarmManager.AlarmClockInfo(alarm.nextAt, notices.openApp()),
                    pending(RingReceiver.ALARM, alarm.id),
                )
            }
            if (alarm.snoozedUntil > now) notices.snoozed(alarm) else notices.cancelUpcoming(alarm.id)
        }
        changed()
    }

    private fun writeTimers(all: List<Countdown>) {
        prefs.edit().putString(TIMERS, all.toJsonArray { it.toJson() }.toString()).commit()
        for (timer in all) {
            if (timer.endsAt == 0L) {
                cancel(RingReceiver.TIMER, timer.id)
                notices.cancelTimer(timer.id)
            } else {
                manager.setExactAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP, timer.endsAt, pending(RingReceiver.TIMER, timer.id),
                )
                notices.running(timer)
            }
        }
        changed()
    }

    private fun newId(): Int {
        val id = prefs.getInt(LAST_ID, 0) + 1
        prefs.edit().putInt(LAST_ID, id).commit()
        return id
    }

    private fun cancel(action: String, id: Int) = manager.cancel(pending(action, id))

    private fun pending(action: String, id: Int): PendingIntent = PendingIntent.getBroadcast(
        context,
        id,
        Intent(context, RingReceiver::class.java).setAction(action).putExtra(RingReceiver.ID, id),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    companion object {
        private const val ALARMS = "alarms"
        private const val TIMERS = "timers"
        private const val LAST_ID = "lastId"

        /** Open screens that show alarms and timers. */
        val listeners = mutableSetOf<() -> Unit>()

        fun changed() = listeners.toList().forEach { it() }
    }
}
