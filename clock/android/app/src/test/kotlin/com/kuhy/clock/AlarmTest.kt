package com.kuhy.clock

import java.time.LocalDateTime
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AlarmTest {
    private val zone = ZoneId.of("Europe/Warsaw")

    private fun at(text: String) = LocalDateTime.parse(text).atZone(zone).toInstant().toEpochMilli()

    private fun next(alarm: Alarm, now: String) = alarm.planned(at(now), zone).nextAt

    @Test
    fun `rings once today or tomorrow`() {
        val alarm = Alarm(1, 7, 30)
        assertEquals(at("2026-12-23T07:30"), next(alarm, "2026-12-23T07:29"))
        assertEquals(at("2026-12-24T07:30"), next(alarm, "2026-12-23T07:30"))
        assertEquals(0, next(alarm.copy(enabled = false), "2026-12-23T07:00"))
    }

    @Test
    fun `repeats on the chosen weekdays`() {
        val workdays = Alarm(1, 7, 0, days = 0b0011111)
        // 2026-12-25 is a Friday.
        assertEquals(at("2026-12-28T07:00"), next(workdays, "2026-12-25T07:00"))
        val friday = Alarm(1, 7, 0, days = 0b0010000)
        assertEquals(at("2027-01-01T07:00"), next(friday, "2026-12-25T08:00"))
        assertEquals(at("2026-12-25T07:00"), next(friday, "2026-12-25T06:00"))
    }

    @Test
    fun `keeps to the wall clock when the clocks change`() {
        val daily = Alarm(1, 7, 0, days = 0b1111111)
        assertEquals(at("2026-03-29T07:00"), next(daily, "2026-03-28T08:00"))
        assertEquals(at("2026-10-25T07:00"), next(daily, "2026-10-24T08:00"))
        // 02:30 does not exist on 2026-03-29.
        assertEquals(at("2026-03-29T03:30"), next(Alarm(1, 2, 30), "2026-03-29T01:00"))
    }

    @Test
    fun `snoozes, rings again and then repeats`() {
        val now = at("2026-12-23T07:00")
        val alarm = Alarm(1, 7, 0, days = 0b1111111, snoozeMinutes = 5)
        val snoozed = alarm.rung(now, zone).snoozed(now)
        assertEquals(at("2026-12-23T07:05"), snoozed.nextAt)
        assertEquals(snoozed, snoozed.planned(now, zone))
        assertEquals(at("2026-12-24T07:00"), snoozed.rung(at("2026-12-23T07:05"), zone).nextAt)
    }

    @Test
    fun `one that rings once is off afterwards, unless snoozed`() {
        val now = at("2026-12-23T07:00")
        val rung = Alarm(1, 7, 0).planned(now - 1, zone).rung(now, zone)
        assertFalse(rung.enabled)
        assertEquals(0, rung.nextAt)
        assertTrue(rung.snoozed(now).enabled)
        assertEquals(0, rung.snoozed(now).switched(false, now, zone).snoozedUntil)
    }

    @Test
    fun `skips one ring`() {
        val now = at("2026-12-23T06:00")
        val daily = Alarm(1, 7, 0, days = 0b1111111).planned(now, zone)
        val skipped = daily.skipped(now, zone)
        assertEquals(at("2026-12-24T07:00"), skipped.nextAt)
        assertEquals(skipped, skipped.planned(now, zone))
        assertEquals(daily, skipped.switched(true, now, zone))
        assertFalse(Alarm(1, 7, 0).planned(now, zone).skipped(now, zone).enabled)
    }

    @Test
    fun `knows what was missed while the phone was off`() {
        val alarm = Alarm(1, 7, 0).planned(at("2026-12-23T06:00"), zone)
        assertFalse(alarm.missed(at("2026-12-23T07:09")))
        assertTrue(alarm.missed(at("2026-12-23T07:11")))
        assertFalse(alarm.copy(nextAt = 0).missed(at("2026-12-23T07:11")))
    }

    @Test
    fun `an alarm another app asks for twice is the one already there`() {
        val there = Alarm(3, 7, 19, label = "Wake Alarm", snoozeMinutes = 5, sound = Alarm.SILENT)
        val asked = Alarm(0, 7, 19, label = "Wake Alarm")
        val all = listOf(Alarm(1, 7, 19), Alarm(2, 8, 0, label = "Wake Alarm"), there, there.copy(id = 4))
        val answer = all.answer(asked, replace = false)
        // Still with the sound and snooze chosen for it; its double goes.
        assertEquals(Answer(there, setOf(4)), answer)
        val onMondays = asked.copy(days = 1)
        assertEquals(Answer(onMondays, emptySet()), all.answer(onMondays, replace = false))
        assertEquals(Answer(asked, emptySet()), emptyList<Alarm>().answer(asked, replace = false))
    }

    @Test
    fun `an app that drops its alarm names it by the whole label`() {
        val once = Alarm(3, 7, 18, label = "Wake Alarm")
        val repeats = Alarm(4, 6, 0, days = 1, label = "Wake Alarm")
        val all = listOf(once, repeats, Alarm(5, 7, 18, label = "Pills"), Alarm(6, 8, 0))
        assertEquals(setOf(3, 4), all.labelled("Wake Alarm"))
        assertEquals(emptySet<Int>(), all.labelled("Wake"))
        assertEquals(emptySet<Int>(), all.labelled(""))
    }

    @Test
    fun `an app that replaces its alarm has one, at the new time`() {
        val old = Alarm(2, 7, 19, enabled = false, label = "Wake Alarm")
        val all = listOf(Alarm(1, 7, 0, label = "Pills"), old, old.copy(id = 3), old.copy(id = 4, hour = 8))
        val answer = all.answer(Alarm(0, 7, 17, label = "Wake Alarm"), replace = true)
        assertEquals(Answer(old.copy(minute = 17), setOf(3, 4)), answer)
    }

    @Test
    fun `without a label only the same alarm is replaced`() {
        val mine = Alarm(1, 6, 0)
        val asked = Alarm(0, 7, 0)
        assertEquals(Answer(asked, emptySet()), listOf(mine).answer(asked, replace = true))
        assertEquals(Answer(mine, emptySet()), listOf(mine).answer(asked.copy(hour = 6), replace = true))
    }
}
