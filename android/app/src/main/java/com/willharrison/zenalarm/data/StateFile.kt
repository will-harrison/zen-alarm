package com.willharrison.zenalarm.data

import com.willharrison.zenalarm.core.ActiveTimer
import com.willharrison.zenalarm.core.AlarmSpec
import com.willharrison.zenalarm.core.ClockTime
import com.willharrison.zenalarm.core.Meridiem
import com.willharrison.zenalarm.core.RepeatRule
import com.willharrison.zenalarm.core.SleepMinute
import com.willharrison.zenalarm.core.TimerBuildUp
import com.willharrison.zenalarm.core.TimerRecent
import com.willharrison.zenalarm.core.WakeSet
import com.willharrison.zenalarm.core.ZenBuildUp
import com.willharrison.zenalarm.core.ZenCountdown
import com.willharrison.zenalarm.core.ZenCurve
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.util.UUID

data class Snooze(val key: String, val label: String, val until: Instant)
data class WorldPlace(val id: UUID = UUID.randomUUID(), val name: String, val zoneId: String)
data class SleepNight(val start: Instant, val end: Instant, val minutes: List<SleepMinute>, val smartWokeAt: Instant?)

data class AppState(
    val alarms: List<AlarmSpec> = emptyList(),
    val timerRecents: List<TimerRecent> = emptyList(),
    val timers: List<ActiveTimer> = emptyList(),
    /** The wake-up ring of a night being tracked. Zen countdowns were here too, until they became timers. */
    val countdowns: List<ZenCountdown> = emptyList(),
    val places: List<WorldPlace> = emptyList(),
    val snoozes: List<Snooze> = emptyList(),
    val nights: List<SleepNight> = emptyList(),
    val wakeSetNames: Map<UUID, String> = emptyMap(),
    /** Something in the saved file couldn't be read; the app says so until it's dismissed. */
    val unreadable: Boolean = false,
) {
    fun isSnoozed(setId: UUID) = snoozes.any { it.isIn(setId) }

    /** "I'm awake": the set's snoozes end, and its other alarms are silenced. */
    fun imUp(setId: UUID, now: Instant, zone: ZoneId) = copy(alarms = WakeSet.imUp(setId, alarms, now, zone), snoozes = snoozes.filterNot { it.isIn(setId) })

    private fun Snooze.isIn(setId: UUID) = alarms.any { it.wakeSetId == setId && key == "alarm|${it.id}" }
}

/**
 * The app's one saved file. An update must never cost anyone their alarms, so
 * whatever can't be read is kept in a copy beside it, never saved over.
 */
class StateFile(private val file: File) {
    /** True when the last [load] met something it couldn't read. */
    var lost = false
        private set

    fun load(now: Instant = Instant.now()): AppState {
        lost = false
        if (!file.exists()) return AppState()
        val state = runCatching { decode(JSONObject(file.readText())) }.getOrElse { lost = true; AppState() }.let { s ->
            // Zen countdowns had their own screen once. Now they're timers with a build-up.
            val (wake, zen) = s.countdowns.partition { it.label.startsWith("Wake up") }
            s.copy(countdowns = wake, timers = s.timers + zen.filter { it.end.isAfter(now) }.map { ActiveTimer.from(it, now) })
        }
        if (!lost) return state
        val marked = state.copy(unreadable = true)
        // Renaming needs no space. If even that fails, stop here rather than save over the file.
        check(file.renameTo(File(file.path + ".unreadable-" + System.currentTimeMillis()))) { "Couldn't keep a copy of the saved alarms" }
        save(marked)
        return marked
    }

    /** Written beside the file, then swapped in, so a crash halfway never leaves half a file. */
    fun save(s: AppState) {
        val next = File(file.path + ".new")
        next.writeText(encode(s).toString())
        check(next.renameTo(file)) { "Couldn't save" }
    }

    internal fun encode(s: AppState) = JSONObject().apply {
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
                a.smartWake?.let { put("smart", it) }
                a.bedtime?.let { put("bed", it.localTime.toString()) }
                a.bedtimeSnooze?.let { put("bedSnooze", it) }
                a.silencedThrough?.let { put("silenced", it.toEpochMilli()) }
            }
        }))
        put("setNames", JSONObject(s.wakeSetNames.mapKeys { it.key.toString() }))
        put("unreadable", s.unreadable)
        put("recents", JSONArray(s.timerRecents.map {
            JSONObject().put("d", it.durationSec).put("l", it.label).put("u", it.lastUsed.toEpochMilli()).put("p", it.pinned)
                .putBuildUp(it.buildUp)
        }))
        put("timers", JSONArray(s.timers.map {
            JSONObject().put("id", it.id.toString()).put("d", it.durationSec).put("l", it.label)
                .put("end", it.endsAt.toEpochMilli()).apply { it.pausedRemainingSec?.let { p -> put("paused", p) } }.putBuildUp(it.buildUp)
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

    private fun JSONObject.putBuildUp(b: TimerBuildUp?) = apply { b?.let { put("zenSec", it.lengthSec); put("zenR", it.steepness) } }
    private fun JSONObject.buildUp() = if (has("zenSec")) TimerBuildUp(getLong("zenSec"), getDouble("zenR")) else null

    /** Reads a list entry by entry, so one that can't be read doesn't take the others with it. */
    private fun <T> JSONObject.entries(key: String, read: (JSONObject) -> T): List<T> {
        if (!has(key)) return emptyList()
        val list = optJSONArray(key) ?: run { lost = true; return emptyList() }
        return (0 until list.length()).mapNotNull { i ->
            runCatching { read(list.getJSONObject(i)) }.onFailure { lost = true }.getOrNull()
        }
    }

    private fun decode(o: JSONObject) = AppState(
        alarms = o.entries("alarms") { j ->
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
                zen = if (j.has("zenMin")) ZenBuildUp(j.getInt("zenMin"), ZenCurve.current(j.getDouble("zenR"))) else null,
                pinned = j.getBoolean("pinned"),
                lastUsed = Instant.ofEpochMilli(j.getLong("used")),
                silencedThrough = if (j.has("silenced")) Instant.ofEpochMilli(j.getLong("silenced")) else null,
                ringsNextTime = j.optBoolean("next"),
                smartWake = if (j.has("smart")) j.getInt("smart") else null,
                bedtime = if (j.has("bed")) LocalTime.parse(j.getString("bed")).let { ClockTime.of24(it.hour, it.minute) } else null,
                bedtimeSnooze = if (j.has("bedSnooze")) j.getInt("bedSnooze") else null,
            )
        },
        wakeSetNames = runCatching {
            o.optJSONObject("setNames")?.let { j -> j.keys().asSequence().associate { UUID.fromString(it) to j.getString(it) } } ?: emptyMap()
        }.onFailure { lost = true }.getOrDefault(emptyMap()),
        unreadable = o.optBoolean("unreadable"),
        timerRecents = o.entries("recents") {
            TimerRecent(it.getLong("d"), it.getString("l"), Instant.ofEpochMilli(it.getLong("u")), it.getBoolean("p"),
                // Started again, it gets today's default. A running timer keeps its own.
                it.buildUp()?.let { b -> b.copy(steepness = ZenCurve.current(b.steepness)) })
        },
        timers = o.entries("timers") {
            ActiveTimer(UUID.fromString(it.getString("id")), it.getLong("d"), it.getString("l"),
                Instant.ofEpochMilli(it.getLong("end")), if (it.has("paused")) it.getLong("paused") else null, it.buildUp())
        },
        countdowns = o.entries("countdowns") {
            ZenCountdown(UUID.fromString(it.getString("id")), it.getString("l"), Instant.ofEpochMilli(it.getLong("s")),
                Instant.ofEpochMilli(it.getLong("e")), it.getDouble("r"))
        },
        places = o.entries("places") {
            WorldPlace(UUID.fromString(it.getString("id")), it.getString("n"), it.getString("z"))
        },
        snoozes = o.entries("snoozes") {
            Snooze(it.getString("k"), it.getString("l"), Instant.ofEpochMilli(it.getLong("u")))
        },
        nights = o.entries("nights") { n ->
            val m = n.getJSONArray("m")
            SleepNight(
                Instant.ofEpochMilli(n.getLong("s")), Instant.ofEpochMilli(n.getLong("e")),
                (0 until m.length()).map { i ->
                    val r = m.getJSONArray(i)
                    SleepMinute(Instant.ofEpochMilli(r.getLong(0)), r.getDouble(1), r.getBoolean(2))
                },
                if (n.has("w")) Instant.ofEpochMilli(n.getLong("w")) else null,
            )
        },
    )
}
