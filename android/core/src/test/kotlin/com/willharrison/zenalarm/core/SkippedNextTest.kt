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

/** Same cases as ios SkippedNextTests. December 21, 2026 is a Monday. */
class SkippedNextTest {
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

    @Test fun skippedMeansTheNextTimeIsSkipped() {
        val a = alarm(21, days = daily).copy(skipDays = setOf(dec(23)))
        assertEquals(listOf(false, true, true, false), listOf(at(22, 12), at(22, 21), at(23, 20, 59), at(23, 21)).map { Planner.skipsNext(a, it, zone) })
        assertFalse(Planner.skipsNext(a.copy(enabled = false), at(23, 12), zone))
        assertFalse(Planner.skipsNext(once(7, 23).copy(skipDays = setOf(dec(23))), at(22, 12), zone))
    }
}
