package com.willharrison.zenalarm.data

import android.content.Context
import com.willharrison.zenalarm.alarm.Scheduler
import com.willharrison.zenalarm.core.AlarmList
import com.willharrison.zenalarm.core.AlarmSpec
import com.willharrison.zenalarm.core.ClockTime
import com.willharrison.zenalarm.core.Meridiem
import com.willharrison.zenalarm.core.RepeatRule
import com.willharrison.zenalarm.core.TimerRecents
import com.willharrison.zenalarm.core.WakeSet
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import java.io.File
import java.time.Instant
import java.time.ZoneId

/** Single source of truth, persisted as JSON. Every change reschedules alarms. */
object Repository {
    private lateinit var file: StateFile
    private lateinit var appContext: Context
    private val _state = MutableStateFlow(AppState())
    val state: StateFlow<AppState> get() = _state
    val zone: ZoneId get() = ZoneId.systemDefault()

    fun init(context: Context) {
        appContext = context.applicationContext
        file = StateFile(File(appContext.filesDir, "zenalarm-state.json"))
        _state.value = file.load().let { it.copy(wakeSetNames = WakeSet.names(it.alarms, it.wakeSetNames)) }
        // Alarms that couldn't be read still ring the next time they were due.
        if (file.lost) Scheduler.keepScheduled(appContext)
    }

    @Synchronized
    fun update(transform: (AppState) -> AppState) {
        val now = Instant.now()
        var s = transform(_state.value)
        s = s.copy(
            alarms = AlarmList.ageOut(s.alarms, now, zone),
            timerRecents = TimerRecents.prune(s.timerRecents, now),
            countdowns = s.countdowns.filter { it.end.isAfter(now.minusSeconds(3600)) },
            snoozes = s.snoozes.filter { it.until.isAfter(now) },
            timers = s.timers.filter { it.pausedRemainingSec != null || it.endsAt.isAfter(now.minusSeconds(3600)) },
        )
        s = s.copy(wakeSetNames = WakeSet.names(s.alarms, s.wakeSetNames))
        _state.value = s
        file.save(s)
        Scheduler.syncAll(appContext, s)
    }

    fun newAlarmTemplate() = AlarmSpec(time = ClockTime(7, 0, Meridiem.AM), rule = RepeatRule.Weekly(RepeatRule.WEEKDAYS))
}
