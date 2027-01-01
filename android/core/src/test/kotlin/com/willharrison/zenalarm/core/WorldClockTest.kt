package com.willharrison.zenalarm.core

import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime

/** What the World screen says about a place. Same cases as ios WorldClockTests. */
class WorldClockTest {
    private fun at(home: String, y: Int, mo: Int, d: Int, h: Int, mi: Int = 0): Instant =
        ZonedDateTime.of(y, mo, d, h, mi, 0, 0, ZoneId.of(home)).toInstant()

    private fun text(zone: String, home: String, now: Instant) = WorldClock.text(ZoneId.of(zone), ZoneId.of(home), now)

    @Test fun theDifferenceIsInHours() {
        mapOf("Europe/London" to "Same time", "America/New_York" to "-5 h", "Asia/Tokyo" to "+9 h", "Asia/Kolkata" to "+5.5 h")
            .forEach { (zone, words) -> assertEquals(zone, words, text(zone, "Europe/London", at("Europe/London", 2027, 1, 15, 12))) }
    }
}
