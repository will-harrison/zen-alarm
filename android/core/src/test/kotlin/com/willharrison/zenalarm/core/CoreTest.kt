package com.willharrison.zenalarm.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.DayOfWeek
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime
import java.util.UUID

class CoreTest {
    private val zone = ZoneId.of("America/Chicago")
    private fun at(y: Int, mo: Int, d: Int, h: Int = 0, mi: Int = 0): Instant =
        ZonedDateTime.of(y, mo, d, h, mi, 0, 0, zone).toInstant()

    @Test fun meridiem() {
        assertEquals(0, ClockTime(12, 0, Meridiem.AM).hour24)
        assertEquals(12, ClockTime(12, 30, Meridiem.PM).hour24)
        assertEquals(15, ClockTime(3, 0, Meridiem.PM).hour24)
        assertEquals("12:05 AM", ClockTime.of24(0, 5).display)
    }

    @Test fun draftRequiresMeridiemAndHourNeverFlipsIt() {
        var d = ClockTimeDraft(11, 0)
        assertNull(d.resolved)
        d = d.copy(meridiem = Meridiem.AM).withHour(3)
        assertEquals(3, d.resolved!!.hour24)
    }

    @Test fun confirmation() {
        val now = at(2026, 12, 14, 20, 48)
        val t = ClockTime(3, 0, Meridiem.AM)
        val a = AlarmSpec(time = t, rule = RepeatRule.Once(LocalDate.of(2026, 12, 15)))
        val fire = Planner.nextRing(a, now, zone)!!
        assertEquals("Rings Tue, Dec 15 at 3:00 AM\nin 6 h 12 m", Format.confirmation(fire, t, now))
    }

    @Test fun presets() {
        assertEquals("Weekdays", RepeatRule.Weekly(RepeatRule.WEEKDAYS).summary())
        assertEquals("Weekends", RepeatRule.Weekly(RepeatRule.WEEKENDS).summary())
        assertEquals("Every day", RepeatRule.Weekly(RepeatRule.EVERY_DAY).summary())
        assertEquals("Mon, Wed, Fri", RepeatRule.Weekly(setOf(DayOfWeek.FRIDAY, DayOfWeek.MONDAY, DayOfWeek.WEDNESDAY)).summary())
    }

    @Test fun skipsAndResume() {
        val a = AlarmSpec(
            time = ClockTime(6, 30, Meridiem.AM), rule = RepeatRule.Weekly(RepeatRule.WEEKDAYS),
            skipDays = setOf(LocalDate.of(2026, 12, 24), LocalDate.of(2026, 12, 25)),
        )
        val now = at(2026, 12, 23, 22)
        assertEquals(at(2026, 12, 28, 6, 30), Planner.nextRing(a, now, zone)!!.toInstant())
        assertEquals("Skipping Thu, Dec 24 +1 more · resumes Mon, Dec 28", Planner.skipStatus(a, now, zone))
        assertTrue(Planner.pruneSkips(a, at(2026, 12, 26), zone).skipDays.isEmpty())
    }

    @Test fun tomorrowsSkipShowsEvenIfTheAlarmRingsTodayFirst() {
        val daily = AlarmSpec(time = ClockTime(9, 0, Meridiem.PM), rule = RepeatRule.Weekly(RepeatRule.EVERY_DAY), skipDays = setOf(LocalDate.of(2026, 12, 24)))
        val now = at(2026, 12, 23, 15)
        assertEquals("Skipping Thu, Dec 24 · resumes Fri, Dec 25", Planner.skipStatus(daily, now, zone))
        assertNull(Planner.skipStatus(daily.copy(skipDays = setOf(LocalDate.of(2026, 12, 26))), now, zone))
    }

    @Test fun wakeSet() {
        val set = UUID.randomUUID()
        val a1 = AlarmSpec(time = ClockTime(6, 30, Meridiem.AM), rule = RepeatRule.Weekly(RepeatRule.EVERY_DAY), wakeSetId = set)
        val a2 = a1.copy(id = UUID.randomUUID(), time = ClockTime(6, 40, Meridiem.AM))
        val other = AlarmSpec(time = ClockTime(6, 45, Meridiem.AM), rule = RepeatRule.Weekly(RepeatRule.EVERY_DAY))
        val stoppedAt = at(2026, 12, 11, 6, 31)
        val after = WakeSet.afterStop(a1, listOf(a1, a2, other), stoppedAt, zone)
        assertEquals(at(2026, 12, 12, 6, 40), Planner.nextRing(after[1], stoppedAt, zone)!!.toInstant())
        assertEquals(at(2026, 12, 11, 6, 45), Planner.nextRing(after[2], stoppedAt, zone)!!.toInstant())
    }

    @Test fun listsAgeOut() {
        val now = at(2026, 12, 10, 12)
        val old = AlarmSpec(time = ClockTime(4, 0, Meridiem.AM), rule = RepeatRule.Weekly(setOf(DayOfWeek.MONDAY)),
            enabled = false, lastUsed = at(2026, 10, 1))
        val pinned = old.copy(id = UUID.randomUUID(), pinned = true)
        val recent = old.copy(id = UUID.randomUUID(), lastUsed = at(2026, 12, 1))
        val active = AlarmSpec(time = ClockTime(7, 0, Meridiem.AM), rule = RepeatRule.Weekly(RepeatRule.EVERY_DAY))
        val aged = AlarmList.ageOut(listOf(old, pinned, recent, active), now, zone)
        assertEquals(setOf(pinned.id, recent.id, active.id), aged.map { it.id }.toSet())
        val g = AlarmList.groups(aged, emptyMap(), now, zone)
        assertEquals(listOf(listOf(active.id)), g.active.map { s -> s.alarms.map { it.id } })
        assertEquals(listOf(pinned.id, recent.id), g.recent.map { it.id })
    }

    @Test fun timerDedupe() {
        val now = at(2026, 12, 10, 12)
        var r = TimerRecents.record(emptyList(), 300, "Tea", now.minusSeconds(100))
        r = TimerRecents.record(r, 300, "tea ", now)
        r = TimerRecents.record(r, 600, "", now.minusSeconds(50))
        assertEquals(2, r.size)
        assertEquals(listOf(300L, 600L), TimerRecents.visible(r, now).map { it.durationSec })
    }

    @Test fun zenCurve() {
        val end = at(2026, 12, 11, 7)
        val ten = ZenCurve.chimeTimes(end.minusSeconds(600), end)
        val week = ZenCurve.chimeTimes(end.minusSeconds(7 * 86400), end)
        assertEquals(end.minusSeconds(600), ten.first())
        assertTrue(ten.size in 9..13)
        assertTrue(kotlin.math.abs(ten.size - week.size) <= 1)
        val gaps = ten.zipWithNext { a, b -> Duration.between(a, b).toMillis() }
        assertEquals(gaps.sortedDescending(), gaps)
    }

    @Test fun smartWake() {
        val target = at(2026, 12, 11, 7)
        val now = at(2026, 12, 11, 6, 45)
        val mins = (0 until 70).map { SleepMinute(now.minusSeconds((70L - it) * 60), 0.05, false) }.toMutableList()
        assertFalse(SmartWake.shouldWake(mins, now, target, Duration.ofMinutes(30)))
        for (i in 67 until 70) mins[i] = mins[i].copy(activity = 0.5)
        assertTrue(SmartWake.shouldWake(mins, now, target, Duration.ofMinutes(30)))
        assertFalse(SmartWake.shouldWake(mins, now, target, Duration.ofMinutes(10)))
        val snores = listOf(0, 1, 2, 10).map { SleepMinute(now.plusSeconds(it * 60L), 0.0, true) }
        assertEquals(2, SmartWake.snoreEpisodes(snores))
    }

    @Test fun timerEndTime() {
        val now = at(2026, 12, 11, 9, 7)
        assertEquals(at(2026, 12, 11, 10, 0), TimerEnd.endDate(ClockTime(10, 0, Meridiem.AM), now, zone))
        assertEquals(at(2026, 12, 12, 8, 0), TimerEnd.endDate(ClockTime(8, 0, Meridiem.AM), now, zone))
        assertEquals("Ends at 9:42 AM", TimerEnd.endsText(now.plusSeconds(35 * 60), now, zone))
        assertEquals("Ends at 1:15 AM tomorrow", TimerEnd.endsText(at(2026, 12, 12, 1, 15), now, zone))
    }

    // ---- Fixes from the first device test. Same cases as ios FirstTestFixesTests. ----

    private val start = at(2026, 12, 23, 9)
    private fun timer(sec: Long = 600) = ActiveTimer(UUID.randomUUID(), sec, "Tea", start.plusSeconds(sec))

    @Test fun endMovesWhilePausedAndTimeLeftDoesNot() {
        val t = timer().paused(start.plusSeconds(60))
        assertEquals(start.plusSeconds(600), t.endsAt(start.plusSeconds(60)))
        assertEquals(start.plusSeconds(900), t.endsAt(start.plusSeconds(360)))
        assertEquals(540, t.remainingSec(start.plusSeconds(360)))
    }

    @Test fun endStaysPutAfterResumeAndPausesAddUp() {
        var t = timer().paused(start.plusSeconds(60)).paused(start.plusSeconds(100)).resumed(start.plusSeconds(360))
        assertNull(t.pausedRemainingSec)
        assertEquals(start.plusSeconds(900), t.endsAt(start.plusSeconds(700)))
        t = t.resumed(start.plusSeconds(710)).paused(start.plusSeconds(720)).resumed(start.plusSeconds(730))
        assertEquals(start.plusSeconds(910), t.endsAt(start.plusSeconds(730)))
    }

    @Test fun timerIsNewForItsFirstMinuteOfRunning() {
        assertTrue(timer().isNew(start))
        assertTrue(timer().isNew(start.plusSeconds(59)))
        assertFalse(timer().isNew(start.plusSeconds(60)))
        assertFalse(timer(30).isNew(start.plusSeconds(30)))
        assertFalse(timer().paused(start.plusSeconds(10)).isNew(start.plusSeconds(11)))
    }

    @Test fun newAlarmsHaveSnoozeOff() {
        assertEquals(0, AlarmSpec(time = ClockTime(7, 0, Meridiem.AM), rule = RepeatRule.Weekly(RepeatRule.WEEKDAYS)).snoozeMinutes)
    }

    @Test fun noneRingsOnceThenTurnsOffAndIsNotOnce() {
        assertEquals(listOf(listOf("None", "Once", "Custom"), listOf("Weekdays", "Weekends", "Every day")),
            RepeatRule.PRESET_ROWS.map { row -> row.map { it.label } })
        val once = AlarmSpec(time = ClockTime(7, 0, Meridiem.AM), rule = RepeatRule.Once(LocalDate.of(2026, 12, 24)))
        val none = once.copy(ringsNextTime = true)
        assertEquals(RepeatRule.Preset.ONCE, once.preset)
        assertEquals("Thu, Dec 24", once.repeatSummary())
        assertEquals(RepeatRule.Preset.NEXT, none.preset)
        assertEquals("No repeat", none.repeatSummary())
        assertEquals(at(2026, 12, 24, 7), Planner.nextRing(none, start, zone)!!.toInstant())
        assertFalse(AlarmList.ageOut(listOf(none), at(2026, 12, 24, 7, 1), zone).single().enabled)
    }

    private val work = UUID.randomUUID()
    private val gym = UUID.randomUUID()
    private fun alarm(h: Int, m: Int = 0, days: Set<DayOfWeek> = RepeatRule.WEEKDAYS, set: UUID? = null, enabled: Boolean = true) =
        AlarmSpec(time = ClockTime.of24(h, m), rule = RepeatRule.Weekly(days), wakeSetId = set, enabled = enabled, lastUsed = start)

    @Test fun groupsBySetThenRepeatDaysThenTime() {
        val now = at(2026, 12, 23, 20)
        val late = alarm(7, set = work)
        val early = alarm(6, 30, set = work)
        val weekend = alarm(5, days = RepeatRule.WEEKENDS, set = work)
        val run = alarm(5, 30, RepeatRule.EVERY_DAY, gym)
        val once = alarm(4).copy(rule = RepeatRule.Once(LocalDate.of(2026, 12, 26)))
        val loose = alarm(9)
        val off = alarm(3, set = gym, enabled = false)
        val g = AlarmList.groups(listOf(once, weekend, loose, late, off, run, early), mapOf(work to "Work", gym to "gym"), now, zone)
        assertEquals(listOf("gym", "Work", null), g.active.map { it.name })
        assertEquals(listOf(listOf(run.id), listOf(early.id, late.id, weekend.id), listOf(loose.id, once.id)), g.active.map { s -> s.alarms.map { it.id } })
        assertEquals(listOf(off.id), g.recent.map { it.id })
        assertEquals(at(2026, 12, 24, 5, 30), g.next)
        assertEquals("5:30 AM tomorrow", Format.timeAndDay(g.next!!, now, zone))
        assertNull(AlarmList.groups(emptyList(), emptyMap(), now, zone).next)
    }

    @Test fun wakeSetNames() {
        val other = UUID.randomUUID()
        val alarms = listOf(alarm(6, 40, set = work), alarm(6, 30, set = work), alarm(6, 30, set = other))
        assertEquals(setOf("Set from 6:30 AM", "Set from 6:30 AM 2"), WakeSet.names(alarms, emptyMap()).values.toSet())
        assertEquals(mapOf(work to "Work", other to "Gym"), WakeSet.names(alarms, mapOf(work to "Work", other to "Gym", gym to "Old")))

        val names = mapOf(work to "Work")
        assertEquals(work to names, WakeSet.assign("  wORK ", gym, names))
        assertEquals(work to mapOf(work to "Early shift"), WakeSet.assign(" Early shift ", work, names))
        assertEquals(gym to mapOf(work to "Work", gym to "Gym"), WakeSet.assign("Gym", gym, names))
        assertNull(WakeSet.cleanName(" \n "))
        assertEquals(WakeSet.MAX_NAME_LENGTH, WakeSet.cleanName("a".repeat(500))!!.length)
    }

    /** Light sleep found late in the window must not ring after the set time. */
    @Test fun smartWakeNeverRingsAfterTheTarget() {
        val target = at(2026, 12, 24, 7)
        assertEquals(target.minusSeconds(1620), SmartWake.ringTime(target.minusSeconds(1800), target))
        for (left in 0L..180L) assertEquals(target, SmartWake.ringTime(target.minusSeconds(left), target))
    }

    // ---- Zen is a build-up on a timer. Same cases as ios ZenTimerTests. ----

    private fun zen(sec: Long, lead: Duration?) = timer(sec).copy(buildUp = TimerBuildUp.of(lead, sec, ZenCurve.GOLDEN))

    @Test fun zenTimerChimesBackFromItsEnd() {
        assertTrue(timer().chimes(start).isEmpty())
        for (sec in listOf(60L, 3600L, 7 * 86400L)) assertEquals(start, zen(sec, null).chimes(start).first())
        assertEquals(start.plusSeconds(3600), zen(7200, Duration.ofHours(1)).chimes(start).first())
        assertEquals(start, zen(7200, Duration.ofDays(1)).chimes(start).first())
    }

    @Test fun pausingMovesTheChimes() {
        val t = zen(600, null)
        val before = t.chimes(start)
        val after = t.paused(start.plusSeconds(100)).resumed(start.plusSeconds(400)).chimes(start.plusSeconds(500))
        assertEquals(before.map { it.plusSeconds(300) }, after)
    }

    @Test fun savedCountdownBecomesATimerWithTheSameEndAndChimes() {
        for (offset in listOf(-1000L, 0L, 5000L)) {
            val c = ZenCountdown(label = "Flight", start = start.plusSeconds(offset), end = start.plusSeconds(90_000), steepness = 0.5)
            val t = ActiveTimer.from(c, start)
            assertEquals(c.id, t.id)
            assertEquals(c.end, t.endsAt(start))
            assertEquals(c.chimes, t.chimes(start))
        }
    }

    @Test fun recentsKeepZenAndPlainTimersApart() {
        val b = TimerBuildUp.of(null, 300, 0.5)
        var r = TimerRecents.record(emptyList(), 300, "Tea", start)
        r = TimerRecents.record(r, 300, "Tea", start.plusSeconds(1), b)
        r = TimerRecents.record(r, 300, "tea", start.plusSeconds(2), b)
        assertEquals(listOf(null, b), r.map { it.buildUp })
    }

    @Test fun longTimersReadInDays() {
        assertEquals("23:59:59", TimerRecents.format(86399))
        assertEquals("1 d", TimerRecents.format(86400))
        assertEquals("7 d 9 h", TimerRecents.format(7 * 86400L + 9 * 3600 + 59))
    }

    @Test fun endTimeOnAChosenDay() {
        val now = at(2027, 3, 10, 9)
        val six = ClockTime(6, 0, Meridiem.AM)
        val ten = ClockTime(10, 0, Meridiem.AM)
        val today = LocalDate.of(2027, 3, 10)
        assertEquals(at(2027, 3, 10, 10), TimerEnd.endDate(ten, now, zone, today))
        assertEquals(at(2027, 3, 11, 6), TimerEnd.endDate(six, now, zone, today))
        assertEquals(at(2027, 3, 10, 10), TimerEnd.endDate(ten, now, zone, LocalDate.of(2027, 3, 1)))
        assertEquals(at(2027, 3, 17, 6), TimerEnd.endDate(six, now, zone, LocalDate.of(2027, 3, 17)))
    }

    /** Silenced with its set, a one-time alarm isn't over until its time has passed. */
    @Test fun aSilencedOneTimeAlarmTurnsOffOnlyAfterItsTime() {
        val now = at(2026, 12, 23, 22)
        val once = alarm(6, 30, set = work).copy(rule = RepeatRule.Once(LocalDate.of(2026, 12, 24)), silencedThrough = at(2026, 12, 24, 10), lastUsed = now)
        assertEquals(listOf(once), AlarmList.ageOut(listOf(once), now, zone))
        assertFalse(AlarmList.ageOut(listOf(once), at(2026, 12, 24, 7), zone).single().enabled)
    }
}
