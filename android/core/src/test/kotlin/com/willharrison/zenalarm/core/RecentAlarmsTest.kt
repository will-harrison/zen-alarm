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

/** Same cases as ios RecentAlarmsTests. December 21, 2026 is a Monday. */
class RecentAlarmsTest {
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

    private fun groups(all: List<AlarmSpec>, now: Instant) = AlarmList.groups(all, mapOf(work to "Work", gym to "Gym"), now, zone)
    private fun recent(vararg all: AlarmSpec) = groups(all.toList(), at(22, 12)).recent.map { it.id }

    @Test fun theSameAlarmShowsOnce() {
        val old = alarm(7, on = false, used = at(10, 8)); val new = alarm(7, on = false, used = at(20, 8))
        assertEquals(listOf(new.id), recent(old, new))
        assertEquals(listOf(old.id), recent(old.copy(pinned = true), new))
        assertEquals(setOf(old.id, new.id), AlarmList.copies(new, listOf(old, new, alarm(7), alarm(8, on = false))))
        assertEquals(2, recent(once(7, 20, on = false), once(7, 21, on = false)).size)
        assertEquals(1, recent(once(7, 20, on = false).copy(ringsNextTime = true), once(7, 21, on = false).copy(ringsNextTime = true)).size)
        assertEquals(emptyList<UUID>(), recent(alarm(7), new))
        for (other in listOf(old.copy(label = "Work"), old.copy(snoozeMinutes = 5), old.copy(zen = ZenBuildUp()), old.copy(wakeSetId = work), old.copy(smartWake = 30))) {
            assertEquals(2, recent(other.copy(id = UUID.randomUUID()), new).size)
        }
    }

    @Test fun sameTimesSitTogetherAndLastUsedComesFirst() {
        val zen = alarm(7, on = false, used = at(12, 8)).copy(zen = ZenBuildUp()); val seven = alarm(7, on = false, used = at(21, 8))
        val eight = alarm(8, on = false, used = at(20, 8)); val six = alarm(6, on = false, used = at(1, 8)).copy(pinned = true)
        assertEquals(listOf(seven, zen, eight, six).map { it.id }, recent(six, zen, eight, seven))
    }
}
