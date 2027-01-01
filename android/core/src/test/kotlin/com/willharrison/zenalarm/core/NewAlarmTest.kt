package com.willharrison.zenalarm.core

import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime
import org.junit.Assert.assertEquals
import org.junit.Test

/** The same rules as ZenCore's NewAlarmTests. */
class NewAlarmTest {
    private val zone = ZoneId.of("America/Chicago")
    private fun at(d: Int, h: Int, m: Int, s: Int = 0, month: Int = 12): Instant = ZonedDateTime.of(2026, month, d, h, m, s, 0, zone).toInstant()

    /** Opened at 6:14 PM on Wednesday, December 30. */
    @Test fun opensWithTheseDefaults() {
        val alarm = AlarmSpec.new(at(30, 18, 14), zone)
        assertEquals(ClockTime.of24(19, 0), alarm.time)
        assertEquals(0, alarm.snoozeMinutes)
        assertEquals(RepeatRule.Preset.WEEKDAYS, alarm.preset)
    }

    @Test fun startsAtTheNextFullHour() {
        for ((now, ring) in listOf(
            at(30, 18, 0) to at(30, 19, 0), at(30, 18, 59, 59) to at(30, 19, 0),
            at(30, 11, 30) to at(30, 12, 0), at(30, 23, 5) to at(31, 0, 0),
        )) assertEquals(ring, Planner.nextRing(AlarmSpec.new(now, zone), now, zone)!!.toInstant())
        // 1:30 AM on the day the clock jumps from 2 to 3, and on the day it goes back from 2 to 1.
        assertEquals(3, AlarmSpec.new(ZonedDateTime.of(2027, 3, 14, 1, 30, 0, 0, zone).toInstant(), zone).time.hour24)
        assertEquals(1, AlarmSpec.new(at(1, 1, 30, month = 11), zone).time.hour24)
    }
}
