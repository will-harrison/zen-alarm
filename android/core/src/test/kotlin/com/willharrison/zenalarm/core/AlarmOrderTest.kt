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

/** Same cases as ios AlarmOrderTests. December 21, 2026 is a Monday. */
class AlarmOrderTest {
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
    private fun ids(g: AlarmList.Groups) = g.active.map { s -> s.alarms.map { it.id } }

    @Test fun whatRingsNextComesFirst() {
        val late = alarm(7, 30, set = work); val early = alarm(7, set = work)
        val run = alarm(5, 30, weekend, gym); val bins = alarm(6); val pills = alarm(9); val one = once(4, 26)
        val all = listOf(one, pills, late, alarm(3, set = gym, on = false), run, early, bins)
        val g = groups(all, at(23, 20))
        assertEquals(listOf(listOf(bins.id), listOf(early.id, late.id), listOf(pills.id, one.id), listOf(run.id)), ids(g))
        assertEquals(listOf(null, "Work", null, "Gym"), g.active.map { it.name })
        assertEquals(at(24, 6), g.next)
        assertEquals("6:00 AM tomorrow", Format.timeAndDay(g.next!!, at(23, 20), zone))
        assertEquals(listOf(listOf(late.id, early.id), listOf(pills.id, bins.id, one.id), listOf(run.id)), ids(groups(all, at(24, 7, 10))))
        assertEquals(AlarmList.Groups(null, emptyList(), emptyList()), groups(emptyList(), at(23, 20)))
    }

    @Test fun skippedAlarmsMoveDownAndSilencedOnesStay() {
        val set = listOf(alarm(7, set = work), alarm(7, 30, set = work)); val saturday = alarm(10, days = weekend)
        val skipped = set.map { it.copy(skipDays = setOf(dec(25))) }
        assertEquals(listOf(set.map { it.id }, listOf(saturday.id)), ids(groups(set + saturday, at(24, 18))))
        assertEquals(listOf(listOf(set[1].id, set[0].id), listOf(saturday.id)), ids(groups(listOf(skipped[0], set[1], saturday), at(24, 18))))
        assertEquals(listOf(listOf(saturday.id), set.map { it.id }), ids(groups(skipped + saturday, at(24, 18))))
        val awake = set.map { it.copy(silencedThrough = at(22, 7, 30)) } + alarm(9)
        assertEquals(set.map { it.id }, ids(groups(awake, at(22, 6, 30))).first())
        assertEquals(at(22, 9), groups(awake, at(22, 6, 30)).next)
    }
}
