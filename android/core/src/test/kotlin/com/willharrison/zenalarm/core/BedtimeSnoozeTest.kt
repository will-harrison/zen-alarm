package com.willharrison.zenalarm.core

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import java.util.UUID
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The same rules as ZenCore's BedtimeSnoozeTests. */
class BedtimeSnoozeTest {
    private val zone = ZoneId.of("America/Chicago")
    private fun at(d: Int, h: Int, m: Int): Instant = ZonedDateTime.of(2026, 12, d, h, m, 0, 0, zone).toInstant()

    private fun alarm(snooze: Int, used: Int, bedtime: Int? = null, set: UUID? = null) = AlarmSpec(
        time = ClockTime.of24(7, 0), rule = RepeatRule.Weekly(RepeatRule.EVERY_DAY), snoozeMinutes = snooze, wakeSetId = set,
        lastUsed = at(30, 12, used), smartWake = 30, bedtime = ClockTime.of24(22, 30), bedtimeSnooze = bedtime)

    @Test fun theBedtimeReminderHasItsOwnHabit() {
        val set = UUID.randomUUID()
        val one = listOf(alarm(24, 3, 15, set), alarm(24, 2, 15, set), alarm(24, 1))
        assertEquals(24, SnoozeHabit.alarm(one))
        assertEquals(10, SnoozeHabit.bedtime(one))
        assertEquals(15, SnoozeHabit.bedtime(one + alarm(0, 4, 15)))
        assertEquals(listOf(15, 15), WakeSet.shareSmartWake(one[0], listOf(one[0], one[1].copy(bedtimeSnooze = null))).map { it.bedtimeSnooze })
    }

    @Test fun aSnoozedReminderComesOnlyBeforeItsAlarm() {
        val a = alarm(0, 0, 10)
        fun fits(time: Instant, alarm: AlarmSpec = a, now: Instant = at(23, 22, 31)) = SmartWake.snoozedReminderFits(time, listOf(alarm), now, zone)
        assertTrue(fits(at(23, 22, 41)))
        assertTrue(fits(at(24, 6, 59)))
        assertFalse(fits(at(24, 7, 0)))
        assertFalse(fits(at(23, 22, 20), now = at(23, 22, 10)))
        assertFalse(fits(at(23, 22, 41), a.copy(enabled = false)))
        assertFalse(fits(at(23, 22, 41), a.copy(skipDays = setOf(LocalDate.of(2026, 12, 24)))))
        val first = SmartWake.bedtimeReminders(listOf(a.copy(time = ClockTime.of24(7, 10)), a), at(23, 12, 0), zone).first()
        assertEquals(SmartWake.Reminder(at(23, 22, 30), at(24, 7, 0), 10), first)
    }
}
