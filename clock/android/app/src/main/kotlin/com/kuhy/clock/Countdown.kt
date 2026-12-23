package com.kuhy.clock

/** One timer: running while [endsAt] is set, otherwise [leftMs] waits (0 once it has rung). */
data class Countdown(
    val id: Int,
    val lengthMs: Long,
    val label: String = "",
    val leftMs: Long = lengthMs,
    val endsAt: Long = 0,
) {
    fun paused(now: Long): Countdown =
        if (endsAt == 0L) this else copy(leftMs = maxOf(0, endsAt - now), endsAt = 0)

    /** Starts it, from the full length when nothing is left. */
    fun started(now: Long): Countdown =
        if (endsAt != 0L) this else copy(endsAt = now + if (leftMs == 0L) lengthMs else leftMs)

    /** One minute more; one that has rung starts again with that minute. */
    fun extended(now: Long): Countdown = when {
        endsAt != 0L -> copy(endsAt = endsAt + Alarm.MINUTE)
        leftMs == 0L -> copy(endsAt = now + Alarm.MINUTE)
        else -> copy(leftMs = leftMs + Alarm.MINUTE)
    }

    fun rung(): Countdown = copy(leftMs = 0, endsAt = 0)

    fun reset(): Countdown = copy(leftMs = lengthMs, endsAt = 0)
}
