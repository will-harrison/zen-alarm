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

/** Same cases as ios AwakeTests. December 21, 2026 is a Monday. */
class AwakeTest {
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
    private fun rings(all: List<AlarmSpec>, now: Instant) = all.flatMap { Planner.occurrences(it, now, zone) }.map { it.toInstant() }.sorted()

    @Test fun silencesThisMorningAndNothingElse() {
        for (now in listOf(at(22, 6), at(22, 7), at(22, 7, 31), at(22, 7, 49))) {
            val all = morning + alarm(7, 40) + alarm(7, 45, set = gym)
            val after = WakeSet.imUp(work, all, now, zone)
            assertEquals(listOf(at(22, 7), at(22, 7, 30), at(22, 7, 50)).filter { it > now }, rings(all, now) - rings(after, now).toSet())
            assertTrue(WakeSet.isAwake(work, after, at(22, 7, 49)))
            assertFalse(WakeSet.isAwake(work, after, at(22, 7, 50)))
        }
    }

    @Test fun neverReachesPastFourHoursOrToAnAlarmThatIsOff() {
        val all = listOf(alarm(6, set = work), alarm(9, 59, set = work), alarm(10, 1, set = work), alarm(9, set = work, on = false))
        val after = WakeSet.imUp(work, all, at(22, 6), zone)
        assertEquals(at(22, 10, 1), rings(after.filter { it.enabled }, at(22, 6)).first())
        assertEquals(null, after.last().silencedThrough)
        assertTrue(WakeSet.imUp(work, all, at(22, 12), zone).all { it.silencedThrough == null })
    }

    @Test fun turningItOffBringsTheRestBack() {
        val all = morning + once(7, 22, work).copy(time = ClockTime.of24(7, 40))
        val now = at(22, 7, 10)
        val awake = WakeSet.imUp(work, all, at(22, 6, 30), zone)
        assertEquals(rings(all, now), rings(WakeSet.ringAgain(work, awake), now))
    }

    @Test fun stoppingSilencesTheOthersOnly() {
        assertEquals(at(22, 7, 30), rings(WakeSet.afterStop(morning[1], morning, at(22, 7), zone), at(22, 7)).first())
    }
}
