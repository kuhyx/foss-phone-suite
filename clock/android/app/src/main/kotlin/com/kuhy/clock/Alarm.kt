package com.kuhy.clock

import java.time.Instant
import java.time.ZoneId

/**
 * One alarm. Bit 0 of [days] is Monday; no days at all means it rings once.
 * [sound] is null for the phone's default alarm sound, [SILENT], or a content URI.
 * The three times are epoch milliseconds, 0 when they do not apply.
 */
data class Alarm(
    val id: Int,
    val hour: Int,
    val minute: Int,
    val days: Int = 0,
    val enabled: Boolean = true,
    val label: String = "",
    val sound: String? = null,
    val soundName: String = "",
    val vibrate: Boolean = true,
    val snoozeMinutes: Int = 10,
    val snoozedUntil: Long = 0,
    val skipUntil: Long = 0,
    val nextAt: Long = 0,
) {
    /** This alarm with [nextAt] worked out afresh. */
    fun planned(now: Long, zone: ZoneId): Alarm = copy(nextAt = next(now, zone))

    private fun next(now: Long, zone: ZoneId): Long {
        if (!enabled) return 0
        if (snoozedUntil > now) return snoozedUntil
        val from = Instant.ofEpochMilli(maxOf(now, skipUntil)).atZone(zone)
        return generateSequence(from.toLocalDate()) { it.plusDays(1) }
            .filter { days == 0 || days shr (it.dayOfWeek.value - 1) and 1 == 1 }
            // A time the clocks jump over in spring rings as much later as they jump.
            .map { it.atTime(hour, minute).atZone(zone) }
            .first { it.isAfter(from) }
            .toInstant().toEpochMilli()
    }

    /** Switched on or off by hand, which forgets any snooze or skip. */
    fun switched(on: Boolean, now: Long, zone: ZoneId): Alarm =
        copy(enabled = on, snoozedUntil = 0, skipUntil = 0).planned(now, zone)

    /** What is left once it has started ringing: the next day it repeats on, or nothing. */
    fun rung(now: Long, zone: ZoneId): Alarm =
        copy(enabled = days != 0, snoozedUntil = 0).planned(now, zone)

    fun snoozed(now: Long): Alarm {
        val until = now + snoozeMinutes * MINUTE
        return copy(enabled = true, snoozedUntil = until, nextAt = until)
    }

    /** Leaves out the next ring; one that rings once has nothing after it, so it goes off. */
    fun skipped(now: Long, zone: ZoneId): Alarm =
        if (days == 0) switched(false, now, zone) else copy(snoozedUntil = 0, skipUntil = nextAt).planned(now, zone)

    /** Whether it should have rung while the phone was off, too long ago to still ring now. */
    fun missed(now: Long): Boolean = nextAt in 1 until now - GRACE

    companion object {
        const val SILENT = "silent"
        const val MINUTE = 60_000L
        const val GRACE = 10 * MINUTE
    }
}

/** The alarm to save when another app asked for one, and the ids of those it makes superfluous. */
data class Answer(val alarm: Alarm, val superfluous: Set<Int>)

/** The alarms an app means when it drops its own: those with exactly its [label]. */
fun List<Alarm>.labelled(label: String): Set<Int> =
    filter { label.isNotEmpty() && it.label == label }.map { it.id }.toSet()

/**
 * Asking twice must not add a second alarm. The one already there, with the same time,
 * days and label, is used again and keeps its sound and snooze. With [replace] the label
 * alone decides: an app whose alarm moves has one alarm, not one for every time it had.
 */
fun List<Alarm>.answer(asked: Alarm, replace: Boolean): Answer {
    val same = filter {
        it.label == asked.label && (
            replace && asked.label.isNotEmpty() ||
                it.hour == asked.hour && it.minute == asked.minute && it.days == asked.days
        )
    }
    val kept = same.firstOrNull() ?: return Answer(asked, emptySet())
    return Answer(
        kept.copy(hour = asked.hour, minute = asked.minute, days = asked.days),
        same.drop(1).map { it.id }.toSet(),
    )
}
