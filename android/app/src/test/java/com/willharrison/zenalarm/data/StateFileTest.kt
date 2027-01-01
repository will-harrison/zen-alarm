package com.willharrison.zenalarm.data

import com.willharrison.zenalarm.core.ActiveTimer
import com.willharrison.zenalarm.core.AlarmSpec
import com.willharrison.zenalarm.core.ClockTime
import com.willharrison.zenalarm.core.RepeatRule
import com.willharrison.zenalarm.core.TimerBuildUp
import com.willharrison.zenalarm.core.TimerRecent
import com.willharrison.zenalarm.core.ZenBuildUp
import com.willharrison.zenalarm.core.ZenCountdown
import com.willharrison.zenalarm.core.ZenCurve
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.time.Instant
import java.util.UUID

/** An update must never cost anyone their alarms. */
class StateFileTest {
    @get:Rule val folder = TemporaryFolder()
    private val file by lazy { File(folder.root, "state.json") }
    private val store by lazy { StateFile(file) }
    private fun copies() = folder.root.listFiles()!!.filter { ".unreadable-" in it.name }
    private val before = Instant.ofEpochMilli(1798000000000)
    private fun sample(name: String) = javaClass.getResource("/saved-states/$name")!!.readText()

    /** Every file in saved-states was written by an earlier version. All of them must load whole. */
    @Test fun everyEarlierVersionsFileLoadsWhole() {
        val samples = File(javaClass.getResource("/saved-states")!!.toURI()).listFiles()!!
        assertTrue(samples.isNotEmpty())
        for (s in samples) {
            file.writeText(s.readText())
            val state = store.load(before)
            assertFalse(s.name, store.lost || state.unreadable)
            // The Zen countdown is a timer now, with the same end and chimes. The plain timer is untouched.
            assertTrue(s.name, state.countdowns.isEmpty())
            assertEquals(s.name, listOf("Tea", "Leave"), state.timers.map { it.label })
            assertEquals(s.name, 540L, state.timers[0].pausedRemainingSec)
            assertEquals(s.name, before.plusSeconds(3600), state.timers[1].endsAt)
            assertEquals(s.name, before, state.timers[1].chimes(before).first())
            assertEquals(s.name, 2, state.alarms.size)
            assertEquals(s.name, listOf(10, 0), state.alarms.map { it.snoozeMinutes })
            store.save(state)
            assertEquals(s.name, state, store.load(before))
        }
        assertTrue(copies().isEmpty())
    }

    @Test fun oneBadEntryDoesNotTakeTheOthersWithIt() {
        val original = sample("0.1.0-before-named-sets.json").replaceFirst("\"mer\":\"AM\"", "\"mer\":\"??\"")
        file.writeText(original)
        val state = store.load(before)
        assertEquals(listOf("6f1d3a53-0b0e-4c58-9c0c-2b1e6e1b7a03"), state.alarms.map { it.id.toString() })
        assertEquals(2, state.timers.size)
        assertTrue(store.lost && state.unreadable)
        assertEquals(original, copies().single().readText())
        // Said until dismissed, but not a new loss at the next start.
        assertTrue(store.load().unreadable)
        assertFalse(store.lost)
        assertEquals(1, copies().size)
    }

    @Test fun aFileThatIsNotReadableAtAllIsKept() {
        for (junk in listOf("", "{\"alarms\":[", "[]", "{\"alarms\":\"none\"}")) {
            folder.root.listFiles()!!.forEach { it.delete() }
            file.writeText(junk)
            val state = store.load()
            assertTrue(junk, store.lost && state.unreadable && state.alarms.isEmpty())
            store.save(AppState())
            assertEquals(junk, copies().single().readText())
        }
    }

    @Test fun zenTimersAndTheNightsWakeUpSurviveSaving() {
        val zen = TimerBuildUp(600, 0.5)
        val state = AppState(
            timers = listOf(ActiveTimer(UUID.randomUUID(), 600, "Tea", before.plusSeconds(600), buildUp = zen)),
            timerRecents = listOf(TimerRecent(600, "Tea", before, buildUp = zen)),
            countdowns = listOf(ZenCountdown(label = "Wake up", start = before, end = before.plusSeconds(9000))),
        )
        store.save(state)
        assertEquals(state, store.load(before))
    }

    /** Alarms and recent timers saved with the old default follow the new one. A running timer, and a chosen steepness, don't change. */
    @Test fun theOldDefaultSteepnessFollowsTheNewOne() {
        fun zen(r: Double) = TimerBuildUp(600, r)
        store.save(AppState(
            alarms = listOf(AlarmSpec(time = ClockTime.of24(7, 0), rule = RepeatRule.Weekly(RepeatRule.WEEKDAYS), lastUsed = before, zen = ZenBuildUp(10, ZenCurve.GOLDEN))),
            timers = listOf(ActiveTimer(UUID.randomUUID(), 600, "Tea", before.plusSeconds(600), buildUp = zen(ZenCurve.GOLDEN))),
            timerRecents = listOf(TimerRecent(600, "Tea", before, buildUp = zen(ZenCurve.GOLDEN)), TimerRecent(600, "", before, buildUp = zen(0.7))),
        ))
        val state = store.load(before)
        assertEquals(ZenCurve.STANDARD, state.alarms.single().zen!!.steepness, 0.0)
        assertEquals(listOf(ZenCurve.STANDARD, 0.7), state.timerRecents.map { it.buildUp!!.steepness })
        assertEquals(ZenCurve.GOLDEN, state.timers.single().buildUp!!.steepness, 0.0)
    }

    @Test fun smartWakeAndItsReminderSurviveSaving() {
        val alarm = AlarmSpec(time = ClockTime.of24(7, 0), rule = RepeatRule.Weekly(RepeatRule.WEEKDAYS), lastUsed = before,
            smartWake = 30, bedtime = ClockTime.of24(22, 30), bedtimeSnooze = 24)
        store.save(AppState(alarms = listOf(alarm)))
        assertEquals(listOf(alarm), store.load(before).alarms)
    }

    @Test fun firstLaunchHasNothingToSay() {
        val state = store.load()
        assertFalse(store.lost || state.unreadable)
        assertTrue(copies().isEmpty())
    }
}
