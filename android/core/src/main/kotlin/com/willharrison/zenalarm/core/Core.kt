package com.willharrison.zenalarm.core

import java.time.DayOfWeek
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale
import java.util.UUID
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

// Same rules as ios/Packages/ZenCore. See SPEC.md.

enum class Meridiem(val label: String) { AM("AM"), PM("PM") }

/** A wall-clock time. AM/PM is always explicit. */
data class ClockTime(val hour12: Int, val minute: Int, val meridiem: Meridiem) {
    init {
        require(hour12 in 1..12 && minute in 0..59)
    }

    val hour24: Int
        get() = when {
            meridiem == Meridiem.AM && hour12 == 12 -> 0
            meridiem == Meridiem.AM -> hour12
            hour12 == 12 -> 12
            else -> hour12 + 12
        }

    val localTime: LocalTime get() = LocalTime.of(hour24, minute)
    val display: String get() = "%d:%02d %s".format(hour12, minute, meridiem.label)

    companion object {
        fun of24(hour: Int, minute: Int) = ClockTime(
            if (hour % 12 == 0) 12 else hour % 12, minute, if (hour < 12) Meridiem.AM else Meridiem.PM
        )
    }
}

/** Picker state. meridiem starts null; nothing but an explicit tap sets it. */
data class ClockTimeDraft(val hour12: Int = 7, val minute: Int = 0, val meridiem: Meridiem? = null) {
    fun withHour(h: Int) = copy(hour12 = h.coerceIn(1, 12))   // never touches AM/PM
    val resolved: ClockTime? get() = meridiem?.let { ClockTime(hour12, minute, it) }
}

sealed class RepeatRule {
    data class Once(val date: LocalDate) : RepeatRule()
    data class Weekly(val days: Set<DayOfWeek>) : RepeatRule()

    /**
     * NEXT rings the next time that hour comes around. ONCE rings on a date; it can't be chosen any more,
     * but alarms saved with it keep their date.
     */
    enum class Preset(val label: String) {
        NEXT("None"), ONCE("Once"), CUSTOM("Custom"), WEEKDAYS("Weekdays"), WEEKENDS("Weekends"), EVERY_DAY("Every day")
    }

    val preset: Preset
        get() = when (this) {
            is Once -> Preset.ONCE
            is Weekly -> when (days) {
                WEEKDAYS -> Preset.WEEKDAYS
                WEEKENDS -> Preset.WEEKENDS
                EVERY_DAY -> Preset.EVERY_DAY
                else -> Preset.CUSTOM
            }
        }

    val isRepeating: Boolean get() = this is Weekly

    fun summary(): String = when (this) {
        is Once -> Format.dayLabel(date)
        is Weekly -> when (preset) {
            Preset.WEEKDAYS, Preset.WEEKENDS, Preset.EVERY_DAY -> preset.label
            else -> DayOfWeek.values().filter { it in days }   // Monday first
                .joinToString(", ") { it.name.take(1) + it.name.substring(1, 3).lowercase() }
        }
    }

    companion object {
        val WEEKDAYS = setOf(DayOfWeek.MONDAY, DayOfWeek.TUESDAY, DayOfWeek.WEDNESDAY, DayOfWeek.THURSDAY, DayOfWeek.FRIDAY)
        val WEEKENDS = setOf(DayOfWeek.SATURDAY, DayOfWeek.SUNDAY)
        val EVERY_DAY = DayOfWeek.values().toSet()

        /** How the editor lays the choices out. */
        val PRESET_ROWS = listOf(listOf(Preset.NEXT, Preset.CUSTOM), listOf(Preset.WEEKDAYS, Preset.WEEKENDS, Preset.EVERY_DAY))
    }
}

data class ZenBuildUp(val minutes: Int = 10, val steepness: Double = ZenCurve.STANDARD) {
    companion object {
        const val MOST = 60

        /**
         * The most minutes [alarm] can have. One that rings once has only the time left until then. A repeating
         * one keeps what was chosen, because only its first build-up could be cut short.
         */
        fun most(alarm: AlarmSpec, now: Instant, zone: ZoneId): Int {
            val ring = if (alarm.rule.isRepeating) null else Planner.nextRing(alarm, now, zone)
            return ring?.let { Duration.between(now, it.toInstant()).toMinutes().toInt().coerceIn(1, MOST) } ?: MOST
        }
    }
}

data class AlarmSpec(
    val id: UUID = UUID.randomUUID(),
    val label: String = "",
    val time: ClockTime,
    val rule: RepeatRule,
    val enabled: Boolean = true,
    val snoozeMinutes: Int = 0,           // 0 = no snooze
    val skipDays: Set<LocalDate> = emptySet(),
    val wakeSetId: UUID? = null,
    val zen: ZenBuildUp? = null,
    val pinned: Boolean = false,
    val lastUsed: Instant = Instant.now(),
    val silencedThrough: Instant? = null,  // "I'm awake" in a wake-up set
    val ringsNextTime: Boolean = false,    // repeat "None": rule is a Once whose day the app chose, not the user
    /** Minutes before the first alarm of its set (or before this one) that smart wake may ring. Null is off. Shared by a whole set. */
    val smartWake: Int? = null,
    /** When to remind the user to start sleep the night before. Goes with [smartWake]: null is no reminder. */
    val bedtime: ClockTime? = null,
    /** Minutes until that reminder comes back after Snooze. Null is no snooze. */
    val bedtimeSnooze: Int? = null,
) {
    val preset: RepeatRule.Preset get() = if (ringsNextTime) RepeatRule.Preset.NEXT else rule.preset
    fun repeatSummary(): String = if (ringsNextTime) "No repeat" else rule.summary()
    val displayLabel: String get() = label.ifBlank { "Alarm" }

    companion object {
        /** What the New Alarm screen opens with. */
        fun new(now: Instant, zone: ZoneId): AlarmSpec {
            val first = now.atZone(zone).truncatedTo(ChronoUnit.HOURS).plusHours(1)     // the next full hour
            val time = ClockTime.of24(first.hour, 0)
            return AlarmSpec(time = time, rule = RepeatRule.Once(first.toLocalDate()), ringsNextTime = true)     // no repeat
        }
    }
}

/**
 * Where a snooze starts when it's turned on: 10 minutes, or the length that two of the last three used
 * alarms with a snooze share. Read from the alarms themselves, so nothing is kept about what was chosen.
 */
object SnoozeHabit {
    fun alarm(alarms: List<AlarmSpec>): Int = usual(alarms) { a -> a.snoozeMinutes.takeIf { it > 0 } }

    /** The bedtime reminder's own. A wake-up set shares one reminder, so it counts once. */
    fun bedtime(alarms: List<AlarmSpec>): Int =
        usual(alarms.sortedByDescending { it.lastUsed }.distinctBy { it.wakeSetId ?: it.id }) { it.bedtimeSnooze }

    private fun usual(alarms: List<AlarmSpec>, minutes: (AlarmSpec) -> Int?): Int {
        val last = alarms.sortedByDescending { it.lastUsed }.mapNotNull(minutes).take(3)
        return last.firstOrNull { length -> last.count { it == length } > 1 } ?: 10
    }
}

object Format {
    private val dayFmt = DateTimeFormatter.ofPattern("EEE, MMM d", Locale.US)
    private val timeFmt = DateTimeFormatter.ofPattern("h:mm a", Locale.US)

    /** "10:42 AM" today, "1:15 AM tomorrow", or "6:30 AM Mon, Dec 28". */
    fun timeAndDay(at: Instant, now: Instant, zone: ZoneId): String {
        val t = at.atZone(zone)
        val days = java.time.temporal.ChronoUnit.DAYS.between(now.atZone(zone).toLocalDate(), t.toLocalDate())
        val suffix = when {
            days == 1L -> " tomorrow"
            days > 1L -> " " + dayLabel(t.toLocalDate())
            else -> ""
        }
        return t.format(timeFmt) + suffix
    }

    fun dayLabel(date: LocalDate): String = date.format(dayFmt)

    fun relative(from: Instant, to: Instant): String {
        val secs = max(0L, Duration.between(from, to).seconds)
        val total = ((secs + 59) / 60).toInt()
        val d = total / 1440
        val h = (total % 1440) / 60
        val m = total % 60
        return when {
            d > 0 -> if (h > 0) "in $d d $h h" else "in $d d"
            h > 0 -> "in $h h $m m"
            else -> "in $m m"
        }
    }

    /** "Rings Tue, Dec 15 at 3:00 AM", then "in 6 h 12 m" on its own line. */
    fun confirmation(fire: ZonedDateTime, time: ClockTime, now: Instant): String =
        "Rings ${dayLabel(fire.toLocalDate())} at ${time.display}\n${relative(now, fire.toInstant())}"
}

object Planner {
    /** Ring times after [now] within [horizonDays], skips and silenced rings removed. */
    fun occurrences(
        alarm: AlarmSpec, now: Instant, zone: ZoneId, horizonDays: Int = 21, includeSkipped: Boolean = false,
    ): List<ZonedDateTime> {
        val cutoff = if (includeSkipped) now else maxOf(now, alarm.silencedThrough ?: now)
        val today = now.atZone(zone).toLocalDate()
        return when (val r = alarm.rule) {
            is RepeatRule.Once -> {
                val d = ZonedDateTime.of(r.date, alarm.time.localTime, zone)
                if (d.toInstant().isAfter(cutoff)) listOf(d) else emptyList()
            }
            is RepeatRule.Weekly -> (0..horizonDays).mapNotNull { offset ->
                val day = today.plusDays(offset.toLong())
                if (day.dayOfWeek !in r.days) return@mapNotNull null
                if (!includeSkipped && day in alarm.skipDays) return@mapNotNull null
                val d = ZonedDateTime.of(day, alarm.time.localTime, zone)
                if (d.toInstant().isAfter(cutoff)) d else null
            }
        }
    }

    fun nextRing(alarm: AlarmSpec, now: Instant, zone: ZoneId): ZonedDateTime? {
        if (!alarm.enabled) return null
        return occurrences(alarm, now, zone, horizonDays = 400).firstOrNull()
    }

    /** The next ring that isn't skipped, silenced or not: where the alarm stands in the day. */
    fun nextDue(alarm: AlarmSpec, now: Instant, zone: ZoneId): ZonedDateTime? = nextRing(alarm.copy(silencedThrough = null), now, zone)

    /** True while the next time it's set for is skipped. Skips of a later day don't count: it still rings before that. */
    fun skipsNext(alarm: AlarmSpec, now: Instant, zone: ZoneId): Boolean = alarm.enabled && alarm.rule.isRepeating &&
        occurrences(alarm, now, zone, horizonDays = 7, includeSkipped = true).firstOrNull()?.toLocalDate() in alarm.skipDays

    /** Null when neither the next ring nor tomorrow is skipped. */
    fun skipStatus(alarm: AlarmSpec, now: Instant, zone: ZoneId): String? {
        if (!alarm.enabled || !alarm.rule.isRepeating) return null
        val all = occurrences(alarm, now, zone, horizonDays = 400, includeSkipped = true)
        val start = all.indexOfFirst { it.toLocalDate() in alarm.skipDays }
        if (start < 0 || (start > 0 && all[start].toLocalDate().isAfter(now.atZone(zone).toLocalDate().plusDays(1)))) return null
        val skipped = all.drop(start).takeWhile { it.toLocalDate() in alarm.skipDays }
        var text = "Skipping " + Format.dayLabel(all[start].toLocalDate())
        if (skipped.size > 1) text += " +${skipped.size - 1} more"
        all.drop(start + skipped.size).firstOrNull()?.let { text += " · resumes " + Format.dayLabel(it.toLocalDate()) }
        return text
    }

    fun pruneSkips(alarm: AlarmSpec, now: Instant, zone: ZoneId): AlarmSpec {
        val today = now.atZone(zone).toLocalDate()
        return alarm.copy(skipDays = alarm.skipDays.filter { !it.isBefore(today) }.toSet())
    }
}

object WakeSet {
    val SILENCE: Duration = Duration.ofHours(4)

    /**
     * "I'm awake": silences the set's alarms through its last one in the next 4 hours, and no further, so it ends by itself.
     * [stopped] is the alarm that was just stopped: moved to a later time while it rang, it still rings.
     */
    fun imUp(setId: UUID, all: List<AlarmSpec>, now: Instant, zone: ZoneId, stopped: UUID? = null): List<AlarmSpec> {
        val others = all.filter { it.wakeSetId == setId && it.enabled && it.id != stopped }
        val last = rings(others, now, now + SILENCE, zone).maxOrNull()
        return all.map { if (it in others) it.copy(silencedThrough = last) else it }
    }

    /** Stopping one alarm in a set silences the others, like "I'm awake". */
    fun afterStop(stopped: AlarmSpec, all: List<AlarmSpec>, now: Instant, zone: ZoneId): List<AlarmSpec> =
        stopped.wakeSetId?.let { imUp(it, all, now, zone, stopped.id) } ?: all

    /** Takes back "I'm awake", or the silence after one alarm of the set was stopped. */
    fun ringAgain(setId: UUID, all: List<AlarmSpec>): List<AlarmSpec> = all.map { if (it.wakeSetId == setId) it.copy(silencedThrough = null) else it }

    /** On until the last ring it silenced would have come. */
    fun isAwake(setId: UUID, all: List<AlarmSpec>, now: Instant): Boolean =
        all.any { it.wakeSetId == setId && it.silencedThrough?.isAfter(now) == true }

    /**
     * Whether to offer "I'm awake": from an hour before the set's first alarm until its last.
     * A snoozed alarm of the set is its next alarm. Not while its next alarm is skipped.
     */
    fun canBeAwake(setId: UUID, all: List<AlarmSpec>, snoozed: Boolean, now: Instant, zone: ZoneId): Boolean {
        if (snoozed) return true
        val set = all.filter { it.wakeSetId == setId }
        val active = set.filter { it.enabled }
        val next = active.mapNotNull { Planner.nextDue(it, now, zone)?.toInstant() }.minOrNull() ?: return false
        val skips = active.mapNotNull { Planner.occurrences(it, now, zone, horizonDays = 7, includeSkipped = true).firstOrNull()?.toInstant() }
        if (skips.any { it < next }) return false
        if (next <= now + Duration.ofHours(1)) return true
        // Between its first and last. A one-time alarm is turned off once it has rung.
        return rings(set.filter { it.enabled || !it.rule.isRepeating }, now - SILENCE, now, zone).any { next <= it + SILENCE }
    }

    /** Every ring that isn't skipped, silenced or not. */
    private fun rings(alarms: List<AlarmSpec>, after: Instant, through: Instant, zone: ZoneId): List<Instant> =
        alarms.flatMap { Planner.occurrences(it.copy(silencedThrough = null), after, zone, horizonDays = 1) }.map { it.toInstant() }.filter { it <= through }

    const val MAX_NAME_LENGTH = 40

    /** The name to save, or null when nothing usable was typed. */
    fun cleanName(name: String): String? = name.trim().take(MAX_NAME_LENGTH).ifEmpty { null }

    /** Names (or renames) a set. A name another set already has joins that set instead. */
    fun assign(name: String, id: UUID, names: Map<UUID, String>): Pair<UUID, Map<UUID, String>> {
        val clean = cleanName(name) ?: return id to names
        val used = names.entries.firstOrNull { it.key != id && it.value.lowercase() == clean.lowercase() }
        return if (used != null) used.key to names else id to names + (id to clean)
    }

    /**
     * Names for the sets that still have alarms. A set saved before names existed
     * gets "Set from 6:30 AM", after its first alarm.
     */
    fun names(alarms: List<AlarmSpec>, keeping: Map<UUID, String>): Map<UUID, String> {
        val sets = alarms.filter { it.wakeSetId != null }.groupBy { it.wakeSetId!! }
        val result = keeping.filterKeys { it in sets }.toMutableMap()
        for ((id, members) in sets) {
            if (id in result) continue
            val base = "Set from " + members.minBy { it.time.localTime }.time.display
            result[id] = generateSequence(1) { it + 1 }.map { if (it == 1) base else "$base $it" }.first { it !in result.values }
        }
        return result
    }

    /** Smart wake is a setting of the whole set: what was just chosen on one alarm goes for the others. */
    fun shareSmartWake(from: AlarmSpec, all: List<AlarmSpec>): List<AlarmSpec> =
        if (from.wakeSetId == null) all else all.map { if (it.wakeSetId == from.wakeSetId) it.copy(smartWake = from.smartWake, bedtime = from.bedtime, bedtimeSnooze = from.bedtimeSnooze) else it }
}

object AlarmList {
    const val RECENT_DAYS = 30L

    /** A wake-up set, or alarms with no set that ring one after the other: then id is the first alarm's and name is null. */
    data class Group(val id: UUID, val name: String?, val alarms: List<AlarmSpec>)

    /** next = the soonest ring of any alarm. */
    data class Groups(val next: Instant?, val active: List<Group>, val recent: List<AlarmSpec>)

    /** Repeat days from Monday (weekdays before weekends), one-time alarms last by date, then time. */
    private val order = compareBy<AlarmSpec>(
        { a -> (a.rule as? RepeatRule.Weekly)?.days?.map { it.value }?.sorted()?.joinToString("") ?: "8" },
        { a -> (a.rule as? RepeatRule.Once)?.date },
        { a -> a.time.localTime },
    )

    /**
     * Enabled alarms by what rings next, a wake-up set standing where its soonest alarm does. A skipped day
     * moves an alarm down. Silence doesn't, so a set doesn't leave from under the finger that said "I'm awake".
     */
    fun groups(alarms: List<AlarmSpec>, setNames: Map<UUID, String>, now: Instant, zone: ZoneId): Groups {
        val active = alarms.filter { it.enabled }.sortedWith(order).sortedBy { Planner.nextDue(it, now, zone)?.toInstant() ?: Instant.MAX }
        return Groups(active.mapNotNull { Planner.nextRing(it, now, zone)?.toInstant() }.minOrNull(), grouped(active, setNames), recent(alarms, now))
    }

    /** In the order given: a set comes where its first alarm is, and alarms with no set between two sets share a group. */
    private fun grouped(alarms: List<AlarmSpec>, setNames: Map<UUID, String>): List<Group> {
        val groups = mutableListOf<Group>()
        for (a in alarms) {
            val last = groups.lastOrNull()
            when {
                a.wakeSetId != null -> if (groups.none { it.id == a.wakeSetId }) {
                    groups += Group(a.wakeSetId, setNames[a.wakeSetId] ?: "Wake-up set", alarms.filter { it.wakeSetId == a.wakeSetId })
                }
                last != null && last.name == null -> groups[groups.lastIndex] = last.copy(alarms = last.alarms + a)
                else -> groups += Group(a.id, null, listOf(a))
            }
        }
        return groups
    }

    /**
     * Disabled alarms used in the last 30 days or pinned, last used first. The same alarm shows once, and not at
     * all while it's on. Alarms at the same time sit together, where the last used of them is.
     */
    private fun recent(alarms: List<AlarmSpec>, now: Instant): List<AlarmSpec> {
        val cutoff = now - Duration.ofDays(RECENT_DAYS)
        val on = alarms.filter { it.enabled }.map(::settings).toSet()
        val rows = alarms.filter { !it.enabled && (it.pinned || !it.lastUsed.isBefore(cutoff)) }.groupBy(::settings).filterKeys { it !in on }.values
            .map { copies -> copies.sortedWith(compareBy({ it.pinned }, { it.lastUsed })).last().copy(lastUsed = copies.maxOf { it.lastUsed }) }
        val used = rows.groupBy { it.time }.mapValues { (_, same) -> same.maxOf { it.lastUsed } }
        return rows.sortedWith(compareByDescending<AlarmSpec> { used.getValue(it.time) }.thenByDescending { it.time.localTime }.thenByDescending { it.lastUsed })
    }

    /** The off alarms one row in Recent stands for, itself included. */
    fun copies(of: AlarmSpec, all: List<AlarmSpec>): Set<UUID> =
        all.filter { !it.enabled && settings(it) == settings(of) }.map { it.id }.toSet() + of.id

    private val NO_ID = UUID(0, 0)

    /** What makes two alarms the same: everything that was set, not which one it is or when it was used. */
    private fun settings(a: AlarmSpec) = a.copy(
        id = NO_ID, enabled = false, pinned = false, lastUsed = Instant.EPOCH, silencedThrough = null,
        // With repeat "None" the app chose the day, not the user.
        rule = if (a.ringsNextTime) RepeatRule.Weekly(emptySet()) else a.rule,
    )

    fun ageOut(alarms: List<AlarmSpec>, now: Instant, zone: ZoneId): List<AlarmSpec> {
        val cutoff = now - Duration.ofDays(RECENT_DAYS)
        return alarms.mapNotNull { a0 ->
            var a = Planner.pruneSkips(a0, now, zone)
            // Silenced isn't passed: the silence can still be taken back.
            if (a.enabled && a.rule is RepeatRule.Once && Planner.nextDue(a, now, zone) == null) a = a.copy(enabled = false)
            if (!a.enabled && !a.pinned && a.lastUsed.isBefore(cutoff)) null else a
        }
    }
}

data class TimerRecent(
    val durationSec: Long, val label: String, val lastUsed: Instant, val pinned: Boolean = false, val buildUp: TimerBuildUp? = null,
) {
    val key: String get() = "$durationSec|${label.trim().lowercase()}" + (buildUp?.let { "|zen ${it.lengthSec} ${it.steepness}" } ?: "")
}

object TimerRecents {
    const val MAX_SHOWN = 6
    const val AGE_OUT_DAYS = 14L

    fun record(list: List<TimerRecent>, durationSec: Long, label: String, now: Instant, buildUp: TimerBuildUp? = null): List<TimerRecent> {
        val new = TimerRecent(durationSec, label, now, buildUp = buildUp)
        return if (list.any { it.key == new.key }) list.map { if (it.key == new.key) it.copy(lastUsed = now) else it }
        else list + new
    }

    fun visible(list: List<TimerRecent>, now: Instant): List<TimerRecent> {
        val kept = prune(list, now)
        val pinned = kept.filter { it.pinned }.sortedBy { it.durationSec }
        val rest = kept.filter { !it.pinned }.sortedByDescending { it.lastUsed }
        return (pinned + rest).take(max(MAX_SHOWN, pinned.size))
    }

    fun prune(list: List<TimerRecent>, now: Instant): List<TimerRecent> {
        val cutoff = now - Duration.ofDays(AGE_OUT_DAYS)
        return list.filter { it.pinned || !it.lastUsed.isBefore(cutoff) }
    }

    fun format(sec: Long): String {
        val h = sec / 3600
        val m = (sec % 3600) / 60
        val s = sec % 60
        return when {
            h >= 24 -> if (h % 24 > 0) "${h / 24} d ${h % 24} h" else "${h / 24} d"
            h > 0 -> if (s > 0) "%d:%02d:%02d".format(h, m, s) else if (m > 0) "$h h $m m" else "$h h"
            m > 0 -> if (s > 0) "%d:%02d".format(m, s) else "$m min"
            else -> "$s s"
        }
    }
}

/** Progressive chimes: chime k at end - D * r^k until gaps drop below max(2 s, 0.3% of D). */
object ZenCurve {
    val GOLDEN = (sqrt(5.0) - 1) / 2
    val STEEPNESS_RANGE = 0.15..0.85

    /** Where the steepness slider starts, and what every alarm uses. */
    // It gives 5 chimes, or fewer for a build-up under 2:51, which has no room for 5 with 2 seconds between them.
    const val STANDARD = 0.25

    /** What a saved steepness is now: one that was the default then follows the default. */
    fun current(saved: Double): Double = if (saved == GOLDEN) STANDARD else saved

    fun chimeTimes(start: Instant, end: Instant, steepness: Double = STANDARD): List<Instant> {
        val d = Duration.between(start, end).toMillis() / 1000.0
        if (d <= 0) return emptyList()
        val r = min(max(steepness, STEEPNESS_RANGE.start), STEEPNESS_RANGE.endInclusive)
        val gapFloor = max(2.0, d * 0.003)
        val out = mutableListOf<Instant>()
        var remaining = d
        while (remaining > 0) {
            out += end.minusMillis((remaining * 1000).toLong())
            val next = remaining * r
            if (remaining - next < gapFloor) break
            remaining = next
        }
        return out
    }
}

data class ZenCountdown(
    val id: UUID = UUID.randomUUID(),
    val label: String,
    val start: Instant,
    val end: Instant,
    val steepness: Double = ZenCurve.STANDARD,
) {
    val chimes: List<Instant> get() = ZenCurve.chimeTimes(start, end, steepness)
}

data class SleepMinute(val start: Instant, val activity: Double, val snoring: Boolean)

/** When smart wake may ring: in the [window] before the first alarm of a set, or of one alarm by itself. */
data class SmartWakePlan(
    val alarmId: UUID,        // the alarm that rings first
    val wakeSetId: UUID?,
    val first: Instant,
    val last: Instant,        // nothing rings after this, snoozes included
    val window: Duration,
) {
    val id: UUID get() = wakeSetId ?: alarmId
}

object SmartWake {
    /** A reminder to start sleep, and the ring it's for. [snooze] is in minutes, or null for none. */
    data class Reminder(val at: Instant, val ring: Instant, val snooze: Int?)

    /** Every alarm or set with smart wake on, the next to ring first. */
    fun plans(alarms: List<AlarmSpec>, now: Instant, zone: ZoneId): List<SmartWakePlan> =
        alarms.filter { it.enabled && it.smartWake != null }.groupBy { it.wakeSetId ?: it.id }.values.mapNotNull { members ->
            val rings = members.mapNotNull { a -> Planner.nextRing(a, now, zone)?.let { a to it.toInstant() } }
            val (alarm, first) = rings.minByOrNull { it.second } ?: return@mapNotNull null
            // The same reach as stopping one alarm of a set: later ones are another wake-up.
            val last = rings.map { it.second }.filter { it <= first + WakeSet.SILENCE }.max()
            SmartWakePlan(alarm.id, alarm.wakeSetId, first, last, Duration.ofMinutes(alarm.smartWake!!.toLong()))
        }.sortedBy { it.first }

    /** When to remind someone to start sleep: at each alarm's bedtime, the last one before it rings. */
    fun bedtimeReminders(alarms: List<AlarmSpec>, now: Instant, zone: ZoneId): List<Reminder> =
        reminders(alarms, now, zone).filter { it.at.isAfter(now) }

    /** Whether a reminder snoozed until [time] still makes sense: tonight's has come, and its alarm rings later than that. */
    fun snoozedReminderFits(time: Instant, alarms: List<AlarmSpec>, now: Instant, zone: ZoneId): Boolean =
        reminders(alarms, now, zone).any { !it.at.isAfter(now) && time.isBefore(it.ring) }

    /** One for each bedtime before a ring still ahead, past bedtimes too. It belongs to the first alarm it's for. */
    private fun reminders(alarms: List<AlarmSpec>, now: Instant, zone: ZoneId): List<Reminder> =
        alarms.filter { it.enabled && it.smartWake != null }.flatMap { alarm ->
            val bedtime = alarm.bedtime?.localTime ?: return@flatMap emptyList()
            Planner.occurrences(alarm, now, zone, horizonDays = 14).map { ring ->
                val same = ZonedDateTime.of(ring.toLocalDate(), bedtime, zone)
                val evening = if (same.isBefore(ring)) same else ZonedDateTime.of(ring.toLocalDate().minusDays(1), bedtime, zone)
                Reminder(evening.toInstant(), ring.toInstant(), alarm.bedtimeSnooze)
            }
        }.sortedWith(compareBy({ it.at }, { it.ring })).distinctBy { it.at }

    /**
     * Whether [alarm], snoozed at [now], would ring again no later than the last alarm of its set.
     * Without smart wake there is no last moment, so it always does.
     */
    fun snoozeFits(alarm: AlarmSpec, now: Instant, alarms: List<AlarmSpec>, zone: ZoneId): Boolean {
        if (alarm.smartWake == null) return true
        val set = alarm.wakeSetId ?: return false
        val again = now.plusSeconds(alarm.snoozeMinutes * 60L)
        return alarms.filter { it.wakeSetId == set && it.enabled }.any { other ->
            Planner.occurrences(other, now, zone, horizonDays = 1).any { it.toInstant() in again..(now + WakeSet.SILENCE) }
        }
    }

    /** When to ring once light sleep is found: after a 3-minute build-up, but never past the target. */
    fun ringTime(now: Instant, target: Instant): Instant = minOf(now.plusSeconds(180), target)

    fun shouldWake(minutes: List<SleepMinute>, now: Instant, target: Instant, window: Duration): Boolean {
        if (now.isBefore(target - window) || !now.isBefore(target)) return false
        val recent = minutes.filter { it.start.isAfter(now.minusSeconds(180)) && !it.start.isAfter(now) }
        val earlier = minutes.filter { !it.start.isAfter(now.minusSeconds(180)) && it.start.isAfter(now.minusSeconds(3780)) }
        if (recent.size < 2 || earlier.size < 10) return false
        val recentMean = recent.map { it.activity }.average()
        val sorted = earlier.map { it.activity }.sorted()
        val baseline = sorted[sorted.size / 2]
        return recentMean > max(baseline * 2, 0.15)
    }

    /** Snoring minutes within 2 minutes of each other count as one episode. */
    fun snoreEpisodes(minutes: List<SleepMinute>): Int {
        var count = 0
        var lastEnd: Instant? = null
        for (m in minutes.filter { it.snoring }.sortedBy { it.start }) {
            if (lastEnd == null || Duration.between(lastEnd, m.start).seconds > 120) count++
            lastEnd = m.start.plusSeconds(60)
        }
        return count
    }
}

/** How long before a timer's end its build-up starts, as the timer form sets it: "10 minutes". */
data class ZenLead(val amount: Int, val unit: Unit) {
    enum class Unit(val label: String, val seconds: Long) {
        MINUTES("minutes", 60), HOURS("hours", 3600), DAYS("days", 86400), WEEKS("weeks", 604800);

        /** The most of this unit that fits in [leftSec]. Null is a timer whose end isn't set yet. */
        fun most(leftSec: Long?): Int = min((leftSec ?: Long.MAX_VALUE) / seconds, 120L).toInt()
    }

    val seconds: Long get() = amount * unit.seconds
    val text: String get() = "$amount " + if (amount == 1) unit.label.dropLast(1) else unit.label

    /**
     * The same, lowered to fit in [leftSec]: in its own unit if one of those fits, or else in the next smaller one
     * that does. Null when less than a minute is left.
     */
    fun fitted(leftSec: Long?): ZenLead? {
        val fits = Unit.values().lastOrNull { it <= unit && it.most(leftSec) > 0 } ?: return null
        return ZenLead(if (fits == unit) min(amount, unit.most(leftSec)) else fits.most(leftSec), fits)
    }
}

/** Zen on a timer: chimes that speed up over the last [lengthSec] seconds before it rings. */
data class TimerBuildUp(val lengthSec: Long, val steepness: Double) {
    companion object {
        /** [lead] before the end, but never before the timer starts. Null starts with the timer. */
        fun of(lead: Duration?, durationSec: Long, steepness: Double) =
            TimerBuildUp(min(lead?.seconds ?: durationSec, durationSec), steepness)
    }
}

/** A running or paused timer. While it is paused, its end time moves with the clock. */
data class ActiveTimer(
    val id: UUID, val durationSec: Long, val label: String, val endsAt: Instant,
    val pausedRemainingSec: Long? = null, val buildUp: TimerBuildUp? = null,
) {
    /** Every chime of the build-up, past ones included. They hang off the end, so a pause moves them with it. */
    fun chimes(now: Instant): List<Instant> {
        val end = endsAt(now)
        return buildUp?.let { ZenCurve.chimeTimes(end.minusSeconds(it.lengthSec), end, it.steepness) } ?: emptyList()
    }

    companion object {
        /** A Zen countdown saved when those had their own screen: same end, same chimes. */
        fun from(c: ZenCountdown, now: Instant): ActiveTimer {
            val sec = Duration.between(minOf(c.start, now), c.end).seconds
            return ActiveTimer(c.id, sec, c.label, c.end, buildUp = TimerBuildUp.of(Duration.between(c.start, c.end), sec, c.steepness))
        }
    }

    fun remainingSec(now: Instant): Long = pausedRemainingSec ?: max(0L, Duration.between(now, endsAt).seconds)

    /** When it will ring; for a paused timer, when it would ring if resumed at [now]. */
    fun endsAt(now: Instant): Instant = pausedRemainingSec?.let { now.plusSeconds(it) } ?: endsAt

    /** True for the first minute of running, so a timer just started stands out. */
    fun isNew(now: Instant): Boolean = pausedRemainingSec == null && durationSec - remainingSec(now) < min(60L, durationSec)

    fun paused(now: Instant) = copy(pausedRemainingSec = remainingSec(now))
    fun resumed(now: Instant) = copy(endsAt = endsAt(now), pausedRemainingSec = null)
}

/** Timers can be set by length or by the clock time they should end. */
object TimerEnd {
    /** [time] on [day]. For today (or no day), the next time the clock shows [time]: tomorrow if it has passed. */
    fun endDate(time: ClockTime, now: Instant, zone: ZoneId, day: LocalDate? = null): Instant {
        if (day != null && day.isAfter(now.atZone(zone).toLocalDate())) return ZonedDateTime.of(day, time.localTime, zone).toInstant()
        val today = ZonedDateTime.of(now.atZone(zone).toLocalDate(), time.localTime, zone)
        return if (today.toInstant().isAfter(now)) today.toInstant() else today.plusDays(1).toInstant()
    }

    /** "Ends at 10:42 AM", or "Ends at 1:15 AM tomorrow" when it crosses midnight. */
    fun endsText(end: Instant, now: Instant, zone: ZoneId): String {
        return "Ends at " + Format.timeAndDay(end, now, zone)
    }
}

/** The rules of the World screen. */
object WorldClock {
    /** The day there and how far its clock is from the one at [home]. */
    fun text(zone: ZoneId, home: ZoneId, now: Instant): String {
        val hours = offsetSec(zone, home, now) / 3600.0
        val here = now.atZone(home).toLocalDate()
        val there = now.atZone(zone).toLocalDate()
        val day = if (there == here) "Today" else if (there > here) "Tomorrow" else "Yesterday"
        val number = abs(hours).toString().removeSuffix(".0")
        return "$day, ${if (hours > 0) "+" else "-"}$number ${if (abs(hours) == 1.0) "hour" else "hours"}"
    }

    /** Places around the time here. */
    data class Lineup<P>(val behind: List<P>, val same: List<P>, val ahead: List<P>)

    /** Furthest behind [home] first, furthest ahead last. Places at one offset stay in the order given. */
    fun <P> lineup(places: List<P>, home: ZoneId, now: Instant, zone: (P) -> ZoneId): Lineup<P> {
        val sorted = places.map { it to offsetSec(zone(it), home, now) }.sortedBy { it.second }
        fun only(isIn: (Int) -> Boolean) = sorted.filter { isIn(it.second) }.map { it.first }
        return Lineup(only { it < 0 }, only { it == 0 }, only { it > 0 })
    }

    /** Seconds the clock in [zone] is ahead of the one at [home]. */
    fun offsetSec(zone: ZoneId, home: ZoneId, now: Instant): Int =
        now.atZone(zone).offset.totalSeconds - now.atZone(home).offset.totalSeconds
}
