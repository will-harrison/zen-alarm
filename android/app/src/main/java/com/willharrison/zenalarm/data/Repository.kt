package com.willharrison.zenalarm.data

import android.content.Context
import com.willharrison.zenalarm.alarm.Scheduler
import com.willharrison.zenalarm.core.ActiveTimer
import com.willharrison.zenalarm.core.AlarmList
import com.willharrison.zenalarm.core.AlarmSpec
import com.willharrison.zenalarm.core.ClockTime
import com.willharrison.zenalarm.core.Meridiem
import com.willharrison.zenalarm.core.RepeatRule
import com.willharrison.zenalarm.core.SleepMinute
import com.willharrison.zenalarm.core.TimerRecent
import com.willharrison.zenalarm.core.TimerRecents
import com.willharrison.zenalarm.core.WakeSet
import com.willharrison.zenalarm.core.ZenBuildUp
import com.willharrison.zenalarm.core.ZenCountdown
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

data class Snooze(val key: String, val label: String, val until: Instant)
data class WorldPlace(val id: UUID = UUID.randomUUID(), val name: String, val zoneId: String)
data class SleepNight(val start: Instant, val end: Instant, val minutes: List<SleepMinute>, val smartWokeAt: Instant?)

data class AppState(
    val alarms: List<AlarmSpec> = emptyList(),
    val timerRecents: List<TimerRecent> = emptyList(),
    val timers: List<ActiveTimer> = emptyList(),
    val countdowns: List<ZenCountdown> = emptyList(),
    val places: List<WorldPlace> = emptyList(),
    val snoozes: List<Snooze> = emptyList(),
    val nights: List<SleepNight> = emptyList(),
    val wakeSetNames: Map<UUID, String> = emptyMap(),
)

/** Single source of truth, persisted as JSON. Every change reschedules alarms. */
object Repository {
    private lateinit var file: File
    private lateinit var appContext: Context
    private val _state = MutableStateFlow(AppState())
    val state: StateFlow<AppState> get() = _state
    val zone: ZoneId get() = ZoneId.systemDefault()

    fun init(context: Context) {
        appContext = context.applicationContext
        file = File(appContext.filesDir, "zenalarm-state.json")
        _state.value = runCatching { decode(JSONObject(file.readText())) }.getOrDefault(AppState())
            .let { it.copy(wakeSetNames = WakeSet.names(it.alarms, it.wakeSetNames)) }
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
        file.writeText(encode(s).toString())
        Scheduler.syncAll(appContext, s)
    }

    fun newAlarmTemplate() = AlarmSpec(time = ClockTime(7, 0, Meridiem.AM), rule = RepeatRule.Weekly(RepeatRule.WEEKDAYS))

    // ---- JSON ----

    private fun encode(s: AppState) = JSONObject().apply {
        put("alarms", JSONArray(s.alarms.map { a ->
            JSONObject().apply {
                put("id", a.id.toString()); put("label", a.label)
                put("h", a.time.hour12); put("m", a.time.minute); put("mer", a.time.meridiem.name)
                when (val r = a.rule) {
                    is RepeatRule.Once -> put("once", r.date.toString())
                    is RepeatRule.Weekly -> put("days", JSONArray(r.days.map { it.value }))
                }
                put("enabled", a.enabled); put("snooze", a.snoozeMinutes)
                put("skips", JSONArray(a.skipDays.map { it.toString() }))
                a.wakeSetId?.let { put("set", it.toString()) }
                a.zen?.let { put("zenMin", it.minutes); put("zenR", it.steepness) }
                put("pinned", a.pinned); put("used", a.lastUsed.toEpochMilli())
                if (a.ringsNextTime) put("next", true)
                a.silencedThrough?.let { put("silenced", it.toEpochMilli()) }
            }
        }))
        put("setNames", JSONObject(s.wakeSetNames.mapKeys { it.key.toString() }))
        put("recents", JSONArray(s.timerRecents.map {
            JSONObject().put("d", it.durationSec).put("l", it.label).put("u", it.lastUsed.toEpochMilli()).put("p", it.pinned)
        }))
        put("timers", JSONArray(s.timers.map {
            JSONObject().put("id", it.id.toString()).put("d", it.durationSec).put("l", it.label)
                .put("end", it.endsAt.toEpochMilli()).apply { it.pausedRemainingSec?.let { p -> put("paused", p) } }
        }))
        put("countdowns", JSONArray(s.countdowns.map {
            JSONObject().put("id", it.id.toString()).put("l", it.label).put("s", it.start.toEpochMilli())
                .put("e", it.end.toEpochMilli()).put("r", it.steepness)
        }))
        put("places", JSONArray(s.places.map { JSONObject().put("id", it.id.toString()).put("n", it.name).put("z", it.zoneId) }))
        put("snoozes", JSONArray(s.snoozes.map { JSONObject().put("k", it.key).put("l", it.label).put("u", it.until.toEpochMilli()) }))
        put("nights", JSONArray(s.nights.map { n ->
            JSONObject().put("s", n.start.toEpochMilli()).put("e", n.end.toEpochMilli())
                .apply { n.smartWokeAt?.let { put("w", it.toEpochMilli()) } }
                .put("m", JSONArray(n.minutes.map { JSONArray().put(it.start.toEpochMilli()).put(it.activity).put(it.snoring) }))
        }))
    }

    private fun JSONArray.objects() = (0 until length()).map { getJSONObject(it) }

    private fun decode(o: JSONObject) = AppState(
        alarms = o.optJSONArray("alarms")?.objects()?.map { j ->
            AlarmSpec(
                id = UUID.fromString(j.getString("id")),
                label = j.optString("label"),
                time = ClockTime(j.getInt("h"), j.getInt("m"), Meridiem.valueOf(j.getString("mer"))),
                rule = if (j.has("once")) RepeatRule.Once(LocalDate.parse(j.getString("once")))
                else RepeatRule.Weekly(j.getJSONArray("days").let { a -> (0 until a.length()).map { DayOfWeek.of(a.getInt(it)) }.toSet() }),
                enabled = j.getBoolean("enabled"),
                snoozeMinutes = j.getInt("snooze"),
                skipDays = j.getJSONArray("skips").let { a -> (0 until a.length()).map { LocalDate.parse(a.getString(it)) }.toSet() },
                wakeSetId = if (j.has("set")) UUID.fromString(j.getString("set")) else null,
                zen = if (j.has("zenMin")) ZenBuildUp(j.getInt("zenMin"), j.getDouble("zenR")) else null,
                pinned = j.getBoolean("pinned"),
                lastUsed = Instant.ofEpochMilli(j.getLong("used")),
                silencedThrough = if (j.has("silenced")) Instant.ofEpochMilli(j.getLong("silenced")) else null,
                ringsNextTime = j.optBoolean("next"),
            )
        } ?: emptyList(),
        wakeSetNames = o.optJSONObject("setNames")?.let { j -> j.keys().asSequence().associate { UUID.fromString(it) to j.getString(it) } } ?: emptyMap(),
        timerRecents = o.optJSONArray("recents")?.objects()?.map {
            TimerRecent(it.getLong("d"), it.getString("l"), Instant.ofEpochMilli(it.getLong("u")), it.getBoolean("p"))
        } ?: emptyList(),
        timers = o.optJSONArray("timers")?.objects()?.map {
            ActiveTimer(UUID.fromString(it.getString("id")), it.getLong("d"), it.getString("l"),
                Instant.ofEpochMilli(it.getLong("end")), if (it.has("paused")) it.getLong("paused") else null)
        } ?: emptyList(),
        countdowns = o.optJSONArray("countdowns")?.objects()?.map {
            ZenCountdown(UUID.fromString(it.getString("id")), it.getString("l"), Instant.ofEpochMilli(it.getLong("s")),
                Instant.ofEpochMilli(it.getLong("e")), it.getDouble("r"))
        } ?: emptyList(),
        places = o.optJSONArray("places")?.objects()?.map {
            WorldPlace(UUID.fromString(it.getString("id")), it.getString("n"), it.getString("z"))
        } ?: emptyList(),
        snoozes = o.optJSONArray("snoozes")?.objects()?.map {
            Snooze(it.getString("k"), it.getString("l"), Instant.ofEpochMilli(it.getLong("u")))
        } ?: emptyList(),
        nights = o.optJSONArray("nights")?.objects()?.map { n ->
            val m = n.getJSONArray("m")
            SleepNight(
                Instant.ofEpochMilli(n.getLong("s")), Instant.ofEpochMilli(n.getLong("e")),
                (0 until m.length()).map { i ->
                    val r = m.getJSONArray(i)
                    SleepMinute(Instant.ofEpochMilli(r.getLong(0)), r.getDouble(1), r.getBoolean(2))
                },
                if (n.has("w")) Instant.ofEpochMilli(n.getLong("w")) else null,
            )
        } ?: emptyList(),
    )
}
