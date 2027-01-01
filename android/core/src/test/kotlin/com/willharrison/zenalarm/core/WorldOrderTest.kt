package com.willharrison.zenalarm.core

import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime

/** The order of places on the World screen. Same cases as ios WorldOrderTests. */
class WorldOrderTest {
    private fun at(home: String, y: Int, mo: Int, d: Int, h: Int, mi: Int = 0): Instant =
        ZonedDateTime.of(y, mo, d, h, mi, 0, 0, ZoneId.of(home)).toInstant()

    private fun lineup(zones: List<String>, home: String, now: Instant): List<List<String>> =
        WorldClock.lineup(zones, ZoneId.of(home), now) { ZoneId.of(it) }.let { listOf(it.behind, it.same, it.ahead) }

    private val noon = at("Europe/London", 2027, 1, 15, 12)

    @Test fun placesGoFromFurthestBehindToFurthestAhead() {
        val added = listOf("Asia/Tokyo", "America/New_York", "Asia/Kathmandu", "Europe/London", "Pacific/Honolulu", "Asia/Kolkata", "Africa/Abidjan")
        assertEquals(
            listOf(
                listOf("Pacific/Honolulu", "America/New_York"), listOf("Europe/London", "Africa/Abidjan"),
                listOf("Asia/Kolkata", "Asia/Kathmandu", "Asia/Tokyo"),
            ),
            lineup(added, "Europe/London", noon),
        )
        // The phone is taken to Tokyo.
        assertEquals(listOf("Asia/Tokyo"), lineup(added, "Asia/Tokyo", noon)[1])
        assertEquals(emptyList<String>(), lineup(added, "Asia/Tokyo", noon)[2])
        assertEquals(List(3) { emptyList<String>() }, lineup(emptyList(), "Asia/Tokyo", noon))
    }

    @Test fun placesAtTheSameOffsetStayInTheOrderTheyWereAdded() {
        val paris = listOf("Europe/Rome", "Europe/Berlin", "Europe/Paris", "Europe/Madrid")
        assertEquals(paris, lineup(paris, "Europe/London", noon)[2])
        assertEquals(paris.reversed(), lineup(paris.reversed(), "Europe/Paris", noon)[1])
    }

    /** Denver and Phoenix share a time in winter only. Across the date line, a later clock can still be behind. */
    @Test fun theOrderFollowsDaylightSavingAndTheDate() {
        val den = "America/Denver"
        val phx = listOf("America/Phoenix")
        val none = emptyList<String>()
        assertEquals(listOf(none, phx, none), lineup(phx, den, at(den, 2027, 1, 15, 12)))
        assertEquals(listOf(phx, none, none), lineup(phx, den, at(den, 2027, 7, 15, 12)))
        // The same night, a minute before and after the clocks change.
        assertEquals(phx, lineup(phx, den, at(den, 2027, 3, 14, 1, 59))[1])
        assertEquals(phx, lineup(phx, den, at(den, 2027, 3, 14, 3))[0])
        assertEquals(
            listOf(listOf("Pacific/Pago_Pago"), none, listOf("Pacific/Auckland")),
            lineup(listOf("Pacific/Auckland", "Pacific/Pago_Pago"), "Europe/London", noon),
        )
    }
}
