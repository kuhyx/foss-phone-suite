package com.kuhy.clock

private const val FIRST = 0.1f
private const val TIMER_CLIMB_MS = 13_500L

/**
 * Ten times a timer's climb. An alarm once took those 13.5 seconds too: on 2026-12-25 that was
 * nearly full volume at once, and kuhy restarted the phone so that it would not wake the house.
 */
private const val ALARM_CLIMB_MS = 10 * TIMER_CLIMB_MS

/** The volume, up to 1, of something that has been ringing for [ms]. */
fun loudness(ms: Long, isTimer: Boolean): Float {
    val climb = if (isTimer) TIMER_CLIMB_MS else ALARM_CLIMB_MS
    return minOf(1f, FIRST + (1f - FIRST) * ms / climb)
}
