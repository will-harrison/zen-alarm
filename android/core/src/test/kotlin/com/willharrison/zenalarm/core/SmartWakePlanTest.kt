package com.willharrison.zenalarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.DayOfWeek
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import java.util.UUID

/** 4.8: smart wake belongs to an alarm or its wake-up set. */
class SmartWakePlanTest {
    private val zone = ZoneId.of("America/Chicago")
    private val set = UUID.randomUUID()
    private val night = at(23, 22, 0)
    private fun at(day: Int, h: Int, m: Int): Instant = ZonedDateTime.of(2026, 12, day, h, m, 0, 0, zone).toInstant()
    private fun alarm(h: Int, m: Int, set: UUID? = null, smartWake: Int? = null, snooze: Int = 0, enabled: Boolean = true) =
        AlarmSpec(time = ClockTime.of24(h, m), rule = RepeatRule.Weekly(RepeatRule.EVERY_DAY), enabled = enabled,
            snoozeMinutes = snooze, wakeSetId = set, smartWake = smartWake)

    @Test fun windowEndsAtTheFirstAlarmOfTheSet() {
        val first = alarm(7, 30, set, 30)
        val plans = SmartWake.plans(listOf(alarm(7, 52, set, 30), first, alarm(7, 50, set, 30)), night, zone)
        assertEquals(listOf(SmartWakePlan(first.id, set, at(24, 7, 30), at(24, 7, 52), Duration.ofMinutes(30))), plans)
    }

    @Test fun aloneTheAlarmIsBothFirstAndLast() {
        val plan = SmartWake.plans(listOf(alarm(6, 0, smartWake = 20)), night, zone).single()
        assertEquals(at(24, 6, 0), plan.first)
        assertEquals(plan.first, plan.last)
    }

    @Test fun theNextToRingComesFirstAndOnlyAlarmsWithItOnCount() {
        val nap = alarm(23, 30, smartWake = 10)
        val work = alarm(7, 0, smartWake = 30)
        val plans = SmartWake.plans(listOf(work, alarm(5, 0), alarm(4, 0, smartWake = 30, enabled = false), nap), night, zone)
        assertEquals(listOf(nap.id, work.id), plans.map { it.alarmId })
        assertTrue(SmartWake.plans(emptyList(), night, zone).isEmpty())
    }

    @Test fun skippedAndFarAlarmsAreLeftOut() {
        val skipped = alarm(6, 30, set, 30).copy(skipDays = setOf(LocalDate.of(2026, 12, 24)))
        val first = alarm(7, 0, set, 30)
        val plan = SmartWake.plans(listOf(alarm(21, 0, set, 30), skipped, first), at(24, 0, 10), zone).single()
        assertEquals(first.id, plan.alarmId)
        assertEquals(at(24, 7, 0), plan.last)
    }

    @Test fun nothingSnoozesPastTheLastAlarm() {
        val first = alarm(7, 30, set, 30, snooze = 10)
        val last = alarm(7, 50, set, 30, snooze = 10)
        val all = listOf(first, last)
        assertTrue(SmartWake.snoozeFits(first, at(24, 7, 30), all, zone))
        assertTrue(SmartWake.snoozeFits(first, at(24, 7, 40), all, zone))   // rings with the last, not after
        assertFalse(SmartWake.snoozeFits(first, at(24, 7, 41), all, zone))  // snoozed again, a minute too late
        assertFalse(SmartWake.snoozeFits(last, at(24, 7, 50), all, zone))
        val alone = alarm(6, 0, smartWake = 20, snooze = 5)
        assertFalse(SmartWake.snoozeFits(alone, at(24, 6, 0), listOf(alone), zone))
    }

    @Test fun snoozeIsUntouchedWithoutSmartWake() {
        val last = alarm(7, 50, set, snooze = 10)
        assertTrue(SmartWake.snoozeFits(last, at(24, 7, 50), listOf(last, alarm(7, 30, set)), zone))
        val alone = alarm(6, 0, snooze = 60)
        assertTrue(SmartWake.snoozeFits(alone, at(24, 6, 0), listOf(alone), zone))
    }

    @Test fun changingOneAlarmChangesItsSet() {
        val changed = alarm(7, 0, set, null)
        val other = alarm(8, 0, smartWake = 15)
        val all = WakeSet.shareSmartWake(changed, listOf(changed, alarm(7, 10, set, 30), other))
        assertEquals(listOf(null, null, 15), all.map { it.smartWake })
        assertEquals(all, WakeSet.shareSmartWake(other.copy(smartWake = null), all))
    }

    @Test fun bedtimeReminderComesTheNightBeforeEachRing() {
        val work = alarm(7, 0, smartWake = 30).copy(bedtime = ClockTime.of24(22, 30),
            rule = RepeatRule.Weekly(setOf(DayOfWeek.THURSDAY, DayOfWeek.FRIDAY)))      // Dec 24, Dec 25
        val noon = at(23, 12, 0)
        val found = SmartWake.bedtimeReminders(listOf(work), noon, zone).map { it.at }
        assertEquals(listOf(at(23, 22, 30), at(24, 22, 30), at(30, 22, 30), at(31, 22, 30)), found)

        // After midnight is still the night before; a passed reminder isn't sent late.
        val late = work.copy(bedtime = ClockTime.of24(0, 15))
        assertEquals(at(25, 0, 15), SmartWake.bedtimeReminders(listOf(late), at(24, 0, 20), zone).first().at)

        // A set shares one reminder, a skipped day has none, and it needs smart wake.
        val second = work.copy(id = UUID.randomUUID(), time = ClockTime.of24(7, 10))
        assertEquals(found, SmartWake.bedtimeReminders(listOf(work, second), noon, zone).map { it.at })
        assertEquals(found.drop(1), SmartWake.bedtimeReminders(listOf(work.copy(skipDays = setOf(LocalDate.of(2026, 12, 24)))), noon, zone).map { it.at })
        assertTrue(SmartWake.bedtimeReminders(listOf(work.copy(smartWake = null)), noon, zone).isEmpty())
    }
}
