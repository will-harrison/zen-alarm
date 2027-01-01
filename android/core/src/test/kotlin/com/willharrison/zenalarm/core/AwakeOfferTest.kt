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

/** Same cases as ios AwakeOfferTests. December 21, 2026 is a Monday. */
class AwakeOfferTest {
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

    @Test fun offeredFromAnHourBeforeTheFirstAlarmThroughTheLast() {
        assertFalse(offered(morning, at(22, 5, 59)))
        for (now in listOf(at(22, 6), at(22, 7), at(22, 7, 49))) assertTrue(offered(morning, now))
        for (now in listOf(at(22, 7, 50), at(22, 23), at(26, 6, 30))) assertFalse(offered(morning, now))
        assertTrue(offered(morning, at(22, 7, 55), snoozed = true))
        assertFalse(offered(listOf(alarm(7, set = gym), alarm(7), alarm(7, set = work, on = false)), at(22, 6, 30)))
    }

    @Test fun offeredBetweenAlarmsFarApartAndAcrossMidnight() {
        val spread = listOf(alarm(6, set = work), alarm(8, 30, set = work))
        assertTrue(offered(spread, at(22, 6, 5)))
        assertTrue(offered(listOf(once(6, 22, work, on = false), spread[1]), at(22, 6, 5)))
        assertFalse(offered(listOf(once(6, 22, work, on = false), spread[1]), at(22, 5, 30)))
        assertFalse(offered(listOf(alarm(6, set = work), alarm(20, set = work)), at(22, 6, 5)))
        val night = listOf(alarm(0, 30, daily, work))
        assertFalse(offered(night, at(22, 23, 29)))
        assertTrue(offered(night, at(22, 23, 30)))
        assertFalse(offered(night, at(23, 0, 30)))
    }

    @Test fun anHourIsAnHourWhenTheClocksChange() {
        val three = listOf(alarm(3, 30, daily, work))
        assertFalse(offered(three, at(14, 1, 29, 3, 2027)))
        assertTrue(offered(three, at(14, 1, 30, 3, 2027)))
        val two = listOf(alarm(2, 30, daily, work))
        assertFalse(offered(two, at(7, 1, 15, 11, 2027)))
        assertTrue(offered(two, at(7, 1, 15, 11, 2027).plusSeconds(4500)))
    }
}
