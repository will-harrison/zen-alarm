package com.willharrison.zenalarm.core

import java.time.Instant
import org.junit.Assert.assertEquals
import org.junit.Test

/** The same rules as ZenCore's SnoozeHabitTests. */
class SnoozeHabitTest {
    private fun alarm(snooze: Int, used: Long) = AlarmSpec(
        time = ClockTime.of24(7, 0), rule = RepeatRule.Weekly(RepeatRule.EVERY_DAY), snoozeMinutes = snooze, lastUsed = Instant.ofEpochSecond(1_800_000_000 + used))

    @Test fun snoozeFollowsWhatIsChosenTwice() {
        for ((newestFirst, usual) in listOf(
            emptyList<Int>() to 10, listOf(24) to 10, listOf(24, 24) to 24, listOf(24, 15) to 10, listOf(24, 15, 24) to 24,
            listOf(15, 24, 24) to 24, listOf(10, 10, 24, 24, 24) to 10, listOf(5, 24, 24, 10, 10, 10) to 24, listOf(0, 0, 24, 0, 24) to 24,
        )) {
            val alarms = newestFirst.mapIndexed { i, m -> alarm(m, 50L - i) }
            assertEquals("$newestFirst", usual, SnoozeHabit.alarm(alarms))
            assertEquals("$newestFirst", usual, SnoozeHabit.alarm(alarms.reversed()))
        }
    }
}
