package com.willharrison.zenalarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import java.util.UUID

/** Same cases as ios AwakeSkippedTests. December 21, 2026 is a Monday. */
class AwakeSkippedTest {
    private val zone = ZoneId.of("America/Chicago")
    private fun at(day: Int, h: Int, mi: Int = 0, month: Int = 12, year: Int = 2026): Instant = ZonedDateTime.of(year, month, day, h, mi, 0, 0, zone).toInstant()
    private fun dec(day: Int) = LocalDate.of(2026, 12, day)
    private val work = UUID.randomUUID()
    private val gym = UUID.randomUUID()
    private val daily = RepeatRule.EVERY_DAY
    private val weekend = RepeatRule.WEEKENDS

    private fun alarm(h: Int, m: Int = 0, days: Set<DayOfWeek> = RepeatRule.WEEKDAYS, set: UUID? = null, on: Boolean = true, used: Instant = at(20, 12)) =
        AlarmSpec(time = ClockTime.of24(h, m), rule = RepeatRule.Weekly(days), wakeSetId = set, enabled = on, lastUsed = used)
    private fun once(h: Int, day: Int, set: UUID? = null, on: Boolean = true) = alarm(h, set = set, on = on).copy(rule = RepeatRule.Once(dec(day)))

    private val morning = listOf(alarm(7, set = work), alarm(7, 30, set = work), alarm(7, 50, set = work))
    private fun offered(all: List<AlarmSpec>, now: Instant, snoozed: Boolean = false) = WakeSet.canBeAwake(work, all, snoozed, now, zone)

    @Test fun notOfferedWhileTheNextAlarmIsSkipped() {
        val first = listOf(morning[0].copy(skipDays = setOf(dec(22)))) + morning.drop(1)
        assertFalse(offered(first, at(22, 6, 45)))
        assertTrue(offered(first, at(22, 7, 5)))
        assertFalse(offered(morning.map { it.copy(skipDays = setOf(dec(22))) }, at(22, 6, 45)))
        assertTrue(offered(morning.map { it.copy(skipDays = setOf(dec(23))) }, at(22, 6, 45)))
    }
}
