package com.kuhy.clock

import org.junit.Assert.assertEquals
import org.junit.Test

class CountdownTest {
    private val timer = Countdown(1, 90_000)

    @Test
    fun `pauses and goes on where it stopped`() {
        val running = timer.started(1_000)
        assertEquals(91_000, running.endsAt)
        assertEquals(running, running.started(5_000))
        val paused = running.paused(31_000)
        assertEquals(60_000, paused.leftMs)
        assertEquals(paused, paused.paused(40_000))
        assertEquals(110_000, paused.started(50_000).endsAt)
        assertEquals(0, running.paused(95_000).leftMs)
    }

    @Test
    fun `gets a minute more in any state`() {
        assertEquals(151_000, timer.started(1_000).extended(2_000).endsAt)
        assertEquals(150_000, timer.extended(2_000).leftMs)
        assertEquals(62_000, timer.rung().extended(2_000).endsAt)
    }

    @Test
    fun `starts over after ringing`() {
        assertEquals(95_000, timer.rung().started(5_000).endsAt)
        assertEquals(timer, timer.started(1_000).reset())
    }
}
