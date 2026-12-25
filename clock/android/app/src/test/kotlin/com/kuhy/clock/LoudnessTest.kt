package com.kuhy.clock

import org.junit.Assert.assertEquals
import org.junit.Test

class LoudnessTest {
    private fun assertLoudness(expected: Float, ms: Long, isTimer: Boolean) =
        assertEquals(expected, loudness(ms, isTimer), 0.001f)

    @Test
    fun `a timer is at full volume after 13 and a half seconds`() {
        assertLoudness(0.1f, 0, isTimer = true)
        assertLoudness(0.5f, 6_000, isTimer = true)
        assertLoudness(1f, 13_500, isTimer = true)
        assertLoudness(1f, 600_000, isTimer = true)
    }

    @Test
    fun `an alarm grows louder ten times slower than a timer`() {
        for (ms in 0L..20_000L step 500) {
            assertLoudness(loudness(ms, isTimer = true), ms * 10, isTimer = false)
        }
    }

    @Test
    fun `an alarm is still far from full volume after 45 seconds`() {
        assertLoudness(0.4f, 45_000, isTimer = false)
        assertLoudness(1f, 135_000, isTimer = false)
    }
}
