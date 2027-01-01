package com.willharrison.zenalarm.core

import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The same rules as ZenCore's ZenFitTests. */
class ZenFitTest {
    private val zone = ZoneId.of("America/Chicago")
    private fun at(d: Int, h: Int, m: Int): Instant = ZonedDateTime.of(2026, 12, d, h, m, 0, 0, zone).toInstant()

    @Test fun aBuildUpFitsInTheTimeLeft() {
        val minutes = ZenLead.Unit.MINUTES
        val hours = ZenLead.Unit.HOURS
        assertEquals(ZenLead(6, minutes), ZenLead(10, minutes).fitted(360))
        assertEquals(ZenLead(2, hours), ZenLead(3, hours).fitted(9000))
        assertEquals(ZenLead(6, minutes), ZenLead(1, hours).fitted(360))
        assertEquals(ZenLead(5, hours), ZenLead(2, ZenLead.Unit.WEEKS).fitted(5 * 3600))
        for (unit in ZenLead.Unit.values()) for (amount in listOf(1, 10, 120)) {
            for (left in listOf(0L, 59, 60, 3599, 3600, 86400, 604799, 5_000_000)) {
                val fitted = ZenLead(amount, unit).fitted(left)
                if (left < 60) assertNull(fitted) else assertTrue(fitted!!.seconds <= left && fitted.amount > 0)
            }
            assertEquals(ZenLead(amount, unit), ZenLead(amount, unit).fitted(null))
        }
        assertEquals("1 minute", ZenLead(1, minutes).text)
    }

    @Test fun aOneTimeAlarmFitsTooAndARepeatingOneKeepsItsOwn() {
        val now = at(30, 18, 54)
        val once = AlarmSpec(time = ClockTime.of24(19, 0), rule = RepeatRule.Once(LocalDate.of(2026, 12, 30)))
        assertEquals(6, ZenBuildUp.most(once, now, zone))
        assertEquals(1, ZenBuildUp.most(once, now + Duration.ofSeconds(345), zone))
        assertEquals(60, ZenBuildUp.most(once, now - Duration.ofHours(2), zone))
        assertEquals(60, ZenBuildUp.most(once.copy(rule = RepeatRule.Weekly(RepeatRule.EVERY_DAY)), now, zone))
    }
}
