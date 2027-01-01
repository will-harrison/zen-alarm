package com.willharrison.zenalarm.data

import com.willharrison.zenalarm.core.AlarmSpec
import com.willharrison.zenalarm.core.ClockTime
import com.willharrison.zenalarm.core.Meridiem
import com.willharrison.zenalarm.core.RepeatRule
import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.Instant
import java.time.ZoneOffset
import java.util.UUID

class ImUpTest {
    /** "I'm awake" ends its set's snoozes. Another set, an alarm with no set and a timer keep theirs. */
    @Test fun endsTheSetsSnoozesAndNothingElse() {
        val now = Instant.parse("2026-12-23T06:30:00Z")
        val work = UUID.randomUUID()
        fun alarm(set: UUID?) = AlarmSpec(time = ClockTime(7, 0, Meridiem.AM), rule = RepeatRule.Weekly(RepeatRule.WEEKDAYS), wakeSetId = set)
        val alarms = listOf(alarm(work), alarm(work), alarm(UUID.randomUUID()), alarm(null))
        val keys = alarms.map { "alarm|${it.id}" } + "timer|${UUID.randomUUID()}"
        val before = AppState(alarms = alarms, snoozes = keys.map { Snooze(it, "", now.plusSeconds(600)) })

        val after = before.imUp(work, now, ZoneOffset.UTC)

        assertEquals(keys.drop(2), after.snoozes.map { it.key })
        assertEquals(listOf(true, true, false, false), after.alarms.map { it.silencedThrough != null })
    }
}
