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
        mapOf(
            "Europe/London" to "-0 hours", "Africa/Abidjan" to "-0 hours", "America/New_York" to "-5 hours", "Asia/Tokyo" to "+9 hours",
            "Europe/Paris" to "+1 hour", "Atlantic/Azores" to "-1 hour", "Asia/Kolkata" to "+5.5 hours", "Asia/Kathmandu" to "+5.75 hours",
            "America/St_Johns" to "-3.5 hours", "Pacific/Marquesas" to "-9.5 hours",
        ).forEach { (zone, words) -> assertEquals(zone, "Today, $words", text(zone, "Europe/London", at("Europe/London", 2027, 1, 15, 12))) }
    }

    @Test fun theDayIsTheOneThere() {
        val la = "America/Los_Angeles"
        val paris = "Europe/Paris"
        val ny = "America/New_York"
        for ((y, m, d) in listOf(Triple(2027, 1, 15), Triple(2027, 1, 1), Triple(2027, 2, 1), Triple(2027, 3, 1), Triple(2028, 3, 1))) {
            assertEquals("Yesterday, -3 hours", text(la, ny, at(ny, y, m, d, 0, 30)))
            assertEquals("Tomorrow, +9 hours", text(paris, la, at(paris, y, m, d, 0, 30)))
        }
        assertEquals("Today, -3 hours", text(la, ny, at(ny, 2027, 1, 15, 3)))
    }
}
