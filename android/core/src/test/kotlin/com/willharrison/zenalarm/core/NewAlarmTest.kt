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
        assertEquals(ClockTime.of24(7, 0), alarm.time)
        assertEquals(0, alarm.snoozeMinutes)
        assertEquals(RepeatRule.Preset.WEEKDAYS, alarm.preset)
    }
}
