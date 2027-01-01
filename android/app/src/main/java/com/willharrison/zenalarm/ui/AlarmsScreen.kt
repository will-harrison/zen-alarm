package com.willharrison.zenalarm.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Star
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.willharrison.zenalarm.core.AlarmList
import com.willharrison.zenalarm.core.AlarmSpec
import com.willharrison.zenalarm.core.ClockTimeDraft
import com.willharrison.zenalarm.core.Format
import com.willharrison.zenalarm.core.Planner
import com.willharrison.zenalarm.core.RepeatRule
import com.willharrison.zenalarm.core.SmartWake
import com.willharrison.zenalarm.core.SmartWakePlan
import com.willharrison.zenalarm.core.SnoozeHabit
import com.willharrison.zenalarm.core.WakeSet
import com.willharrison.zenalarm.core.ZenBuildUp
import com.willharrison.zenalarm.data.Repository
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset
import java.time.ZonedDateTime
import java.util.UUID
import kotlin.math.min

@Composable
fun AlarmsScreen() {
    val state by Repository.state.collectAsState()
    var editing by remember { mutableStateOf<Pair<AlarmSpec, Boolean>?>(null) }
    var skipping by remember { mutableStateOf<AlarmSpec?>(null) }
    val now = rememberNow(10_000)      // what rings next, and in how long, depends on the time
    val plans = SmartWake.plans(state.alarms, now, Repository.zone)
    val groups = AlarmList.groups(state.alarms, state.wakeSetNames, now, Repository.zone)

    val newAlarm = { editing = Repository.newAlarmTemplate() to true }

    Column(Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
        ScreenTitle("Alarms", "New alarm", newAlarm)
        LazyColumn(Modifier.fillMaxSize()) {
            if (state.unreadable) item {
                Card(Modifier.fillMaxWidth().padding(vertical = 4.dp), colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.primaryContainer)) {
                    Column(Modifier.padding(12.dp)) {
                        Text("Some saved alarms or timers couldn't be read", fontWeight = FontWeight.SemiBold)
                        Text("Check the list below. A missing alarm still rings the next time it was due, then stops. A copy of the old file is kept.",
                            style = MaterialTheme.typography.bodySmall)
                        TextButton(onClick = { Repository.update { it.copy(unreadable = false) } }) { Text("OK") }
                    }
                }
            }
            items(state.snoozes, key = { "s" + it.key }) { sn ->
                Card(
                    Modifier.fillMaxWidth().padding(vertical = 4.dp),
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.primaryContainer),
                ) {
                    Row(Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text("Snoozed · ${sn.label}", fontWeight = FontWeight.SemiBold)
                            Text(monoNumbers("Rings again at " + timeText(sn.until)), style = MaterialTheme.typography.bodySmall)
                        }
                        Button(
                            onClick = { Repository.update { s -> s.copy(snoozes = s.snoozes.filter { it.key != sn.key }) } },
                            colors = ButtonDefaults.buttonColors(containerColor = ZenColors.stop),
                        ) { Text("Cancel snooze") }
                    }
                }
            }
            groups.next?.let { next ->
                item { Text(monoNumbers("Next: " + Format.timeAndDay(next, now, Repository.zone)), color = ZenColors.tint, fontWeight = FontWeight.SemiBold) }
            }
            groups.active.forEachIndexed { i, group ->
                item(key = "g${group.id}") {
                    if (i > 0) GroupLine()
                    group.name?.let { name ->
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(Modifier.weight(1f)) { SectionTitle(name) }
                            val awake = WakeSet.isAwake(group.id, state.alarms, now)
                            val offered = awake || WakeSet.canBeAwake(group.id, state.alarms, state.isSnoozed(group.id), now, Repository.zone)
                            if (offered) AwakeSwitch(awake) { on ->
                                Repository.update { s ->
                                    if (on) s.imUp(group.id, Instant.now(), Repository.zone) else s.copy(alarms = WakeSet.ringAgain(group.id, s.alarms))
                                }
                            }
                        }
                    }
                }
                plans.firstOrNull { it.id == group.id && group.name != null }?.let { plan -> item(key = "z${group.id}") { WakeZone(plan, now) } }
                items(group.alarms, key = { it.id }) { a ->
                    AlarmRow(a, now, onEdit = { editing = a to false }, onSkipDates = { skipping = a }, plan = plans.firstOrNull { it.id == a.id })
                }
            }
            if (groups.active.isEmpty()) {
                item { SectionTitle("Active") }
                item { EmptyStateBox("No active alarms. Tap to add one.", newAlarm) }
            }
            if (groups.recent.isNotEmpty()) {
                item { GroupLine(); SectionTitle("Recent") }
                items(groups.recent, key = { it.id }) { a -> AlarmRow(a, now, onEdit = { editing = a to false }, onSkipDates = { skipping = a }) }
                item {
                    Text(
                        "Turned-off alarms unused for 30 days are removed automatically. To keep one, press and hold it, then tap Pin.",
                        style = MaterialTheme.typography.bodySmall, modifier = Modifier.padding(vertical = 8.dp),
                    )
                }
            }
        }
    }

    editing?.let { (alarm, isNew) ->
        AlarmEditor(alarm, isNew, onDismiss = { editing = null }) { saved, setName ->
            Repository.update { s ->
                // A name already in use joins that set.
                val set = saved.wakeSetId?.let { WakeSet.assign(setName, it, s.wakeSetNames) }
                val withUse = saved.copy(lastUsed = Instant.now(), wakeSetId = set?.first)
                val alarms = if (s.alarms.any { it.id == saved.id }) s.alarms.map { if (it.id == saved.id) withUse else it } else s.alarms + withUse
                s.copy(wakeSetNames = set?.second ?: s.wakeSetNames, alarms = WakeSet.shareSmartWake(withUse, alarms))
            }
            editing = null
        }
    }
    skipping?.let { a -> SkipDateDialog(a) { skipping = null } }
}

fun timeText(i: Instant): String =
    i.atZone(Repository.zone).toLocalTime().format(java.time.format.DateTimeFormatter.ofPattern("h:mm a"))

/** On while the set is silenced. Off, what's left of it rings again. */
@Composable
private fun AwakeSwitch(on: Boolean, onChange: (Boolean) -> Unit) {
    Text("I'm awake", fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(end = 8.dp))
    Switch(checked = on, colors = SwitchDefaults.colors(checkedTrackColor = ZenColors.success), onCheckedChange = onChange)
}

/** Sets a group of alarms apart from the one above it. */
@Composable
private fun GroupLine() = HorizontalDivider(Modifier.padding(vertical = 12.dp))

/** [plan] is its smart wake, when it has no set. A set says it above its alarms. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun AlarmRow(a: AlarmSpec, now: Instant, onEdit: () -> Unit, onSkipDates: () -> Unit, plan: SmartWakePlan? = null) {
    var menu by remember { mutableStateOf(false) }
    val zone = Repository.zone
    // A skipped alarm is on but won't ring next: its time and switch are dimmed, the words that say so aren't.
    val dimmed = Modifier.alpha(if (Planner.skipsNext(a, now, zone)) 0.5f else 1f)
    Box {
        Row(
            Modifier.fillMaxWidth().combinedClickable(onClick = onEdit, onLongClick = { menu = true }).padding(vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f)) {
                Row(dimmed, verticalAlignment = Alignment.Bottom) {
                    Text("${a.time.hour12}:%02d".format(a.time.minute), fontSize = 44.sp, fontFamily = Inconsolata)
                    Text(" " + a.time.meridiem.label, fontSize = 18.sp, fontWeight = FontWeight.SemiBold, fontFamily = Inconsolata, modifier = Modifier.padding(bottom = 6.dp))
                    if (a.pinned) Icon(Icons.Default.Star, contentDescription = "Pinned", tint = ZenColors.snooze)
                }
                Text(
                    listOfNotNull(a.label.ifBlank { null }, a.repeatSummary(), a.zen?.let { "Zen ${it.minutes} min" }, a.smartWake?.takeIf { plan == null }?.let { "Smart wake" },
                        a.wakeSetId?.takeIf { !a.enabled }?.let { "Wake-up set" }).joinToString(" · "),
                    style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                plan?.let { WakeZone(it, now) }
                val skip = Planner.skipStatus(a, now, zone)
                val silenced = a.silencedThrough?.let { through -> Planner.nextDue(a, now, zone)?.toInstant()?.let { it <= through } } == true
                if (skip != null) Text(monoNumbers(skip), color = ZenColors.tint, style = MaterialTheme.typography.bodySmall)
                if (silenced) Text("Silenced: you're awake", style = MaterialTheme.typography.bodySmall)
                Planner.nextRing(a, now, zone)?.let {
                    Text(monoNumbers("Rings " + Format.relative(now, it.toInstant())), style = MaterialTheme.typography.bodySmall)
                }
            }
            Switch(checked = a.enabled, modifier = dimmed, onCheckedChange = { on ->
                Repository.update { s ->
                    s.copy(alarms = s.alarms.map {
                        if (it.id != a.id) it else {
                            var x = it.copy(enabled = on, lastUsed = Instant.now(), silencedThrough = if (on) null else it.silencedThrough)
                            // Re-enabling a past one-time alarm moves it to the next time that time comes around.
                            if (on && x.rule is RepeatRule.Once && Planner.nextRing(x, Instant.now(), zone) == null) {
                                x = x.copy(rule = RepeatRule.Once(nextDay(x.time.localTime)))
                            }
                            x
                        }
                    })
                }
            })
        }
        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
            DropdownMenuItem(text = { Text("Edit") }, onClick = { menu = false; onEdit() })
            if (a.rule.isRepeating && a.enabled) {
                DropdownMenuItem(text = { Text("Skip next") }, onClick = {
                    menu = false
                    Planner.nextRing(a, Instant.now(), zone)?.let { ring ->
                        Repository.update { s -> s.copy(alarms = s.alarms.map { if (it.id == a.id) it.copy(skipDays = it.skipDays + ring.toLocalDate()) else it }) }
                    }
                })
                DropdownMenuItem(text = { Text("Skip a date…") }, onClick = { menu = false; onSkipDates() })
            }
            if (a.skipDays.isNotEmpty()) {
                DropdownMenuItem(text = { Text("Clear skips") }, onClick = {
                    menu = false
                    Repository.update { s -> s.copy(alarms = s.alarms.map { if (it.id == a.id) it.copy(skipDays = emptySet()) else it }) }
                })
            }
            DropdownMenuItem(text = { Text(if (a.pinned) "Unpin" else "Pin") }, onClick = {
                menu = false
                Repository.update { s -> s.copy(alarms = s.alarms.map { if (it.id == a.id) it.copy(pinned = !a.pinned) else if (!a.enabled && it.id in AlarmList.copies(a, s.alarms)) it.copy(pinned = false) else it }) }
            })
            DropdownMenuItem(text = { Text("Delete") }, onClick = {
                menu = false
                Repository.update { s -> s.copy(alarms = s.alarms.filter { it.id !in (if (a.enabled) setOf(a.id) else AlarmList.copies(a, s.alarms)) }) }
            })
        }
    }
}

/** When smart wake may wake you: before the first alarm of a set, or of an alarm with no set. */
@Composable
private fun WakeZone(plan: SmartWakePlan, now: Instant) = Text(
    monoNumbers("Smart wake zone ${timeText(plan.first - plan.window)} to ${Format.timeAndDay(plan.first, now, Repository.zone)}"),
    style = MaterialTheme.typography.bodySmall,
)

fun nextDay(t: java.time.LocalTime): LocalDate {
    val now = ZonedDateTime.now(Repository.zone)
    return if (now.toLocalTime().isBefore(t)) now.toLocalDate() else now.toLocalDate().plusDays(1)
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SkipDateDialog(a: AlarmSpec, onDone: () -> Unit) {
    val picker = rememberDatePickerState()
    DatePickerDialog(
        onDismissRequest = onDone,
        confirmButton = {
            TextButton(onClick = {
                picker.selectedDateMillis?.let { ms ->
                    val day = Instant.ofEpochMilli(ms).atZone(ZoneOffset.UTC).toLocalDate()
                    Repository.update { s -> s.copy(alarms = s.alarms.map { if (it.id == a.id) it.copy(skipDays = it.skipDays + day) else it }) }
                }
                onDone()
            }) { Text("Skip this day") }
        },
        dismissButton = { TextButton(onClick = onDone) { Text("Cancel") } },
    ) { DatePicker(picker) }
}

/** How long a snooze lasts, 1 to 60 minutes. */
@Composable
private fun MinutesMenu(minutes: Int, onChange: (Int) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        TextButton(onClick = { open = true }) { Text(monoNumbers("$minutes min")) }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            (1..60).forEach { m -> DropdownMenuItem(text = { Text(monoNumbers("$m min")) }, onClick = { onChange(m); open = false }) }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AlarmEditor(original: AlarmSpec, isNew: Boolean, onDismiss: () -> Unit, onSave: (AlarmSpec, String) -> Unit) {
    var draft by remember {
        mutableStateOf(
            if (isNew) ClockTimeDraft(original.time.hour12, original.time.minute, null)
            else ClockTimeDraft(original.time.hour12, original.time.minute, original.time.meridiem),
        )
    }
    var preset by remember { mutableStateOf(original.preset) }
    var custom by remember { mutableStateOf((original.rule as? RepeatRule.Weekly)?.days ?: emptySet()) }
    var onceDate by remember { mutableStateOf((original.rule as? RepeatRule.Once)?.date) }
    var label by remember { mutableStateOf(original.label) }
    var snooze by remember { mutableStateOf(original.snoozeMinutes) }
    var zenOn by remember { mutableStateOf(original.zen != null) }
    var zenMinutes by remember { mutableStateOf(original.zen?.minutes ?: 10) }
    var setId by remember { mutableStateOf(original.wakeSetId) }
    var smartWake by remember { mutableStateOf(original.smartWake) }
    var reminds by remember { mutableStateOf(original.bedtime != null) }
    var bedtime by remember { mutableStateOf(original.bedtime?.let { ClockTimeDraft(it.hour12, it.minute, it.meridiem) } ?: ClockTimeDraft(10, 30, null)) }
    var bedtimeSnooze by remember { mutableStateOf(original.bedtimeSnooze) }
    var pickingDate by remember { mutableStateOf(false) }
    val names = Repository.state.value.wakeSetNames
    var setName by remember { mutableStateOf(names[original.wakeSetId] ?: "") }
    val newSet = remember { UUID.randomUUID() }

    val time = draft.resolved
    val rule: RepeatRule? = when (preset) {
        RepeatRule.Preset.NEXT -> time?.let { RepeatRule.Once(nextDay(it.localTime)) }
        RepeatRule.Preset.ONCE -> time?.let { RepeatRule.Once(onceDate?.takeIf { d -> ZonedDateTime.of(d, it.localTime, Repository.zone).toInstant().isAfter(Instant.now()) } ?: nextDay(it.localTime)) }
        RepeatRule.Preset.WEEKDAYS -> RepeatRule.Weekly(RepeatRule.WEEKDAYS)
        RepeatRule.Preset.WEEKENDS -> RepeatRule.Weekly(RepeatRule.WEEKENDS)
        RepeatRule.Preset.EVERY_DAY -> RepeatRule.Weekly(RepeatRule.EVERY_DAY)
        RepeatRule.Preset.CUSTOM -> custom.takeIf { it.isNotEmpty() }?.let { RepeatRule.Weekly(it) }
    }
    val mostZen = if (time != null && rule != null) ZenBuildUp.most(AlarmSpec(time = time, rule = rule), Instant.now(), Repository.zone) else ZenBuildUp.MOST
    val named = setId == null || WakeSet.cleanName(setName) != null
    val remindAt = if (smartWake != null && reminds) bedtime.resolved else null
    val reminderSet = smartWake == null || !reminds || remindAt != null
    val result = if (time != null && rule != null && named && reminderSet) original.copy(
        time = time, rule = rule, ringsNextTime = preset == RepeatRule.Preset.NEXT, label = label, snoozeMinutes = snooze,
        zen = if (zenOn) ZenBuildUp(min(zenMinutes, mostZen)) else null,
        wakeSetId = setId,
        smartWake = smartWake, bedtime = remindAt,
        bedtimeSnooze = if (remindAt != null) bedtimeSnooze else null,
        enabled = true, silencedThrough = null,
    ) else null

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Card(Modifier.fillMaxSize()) {
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    TextButton(onClick = onDismiss) { Text("Cancel") }
                    Text(if (isNew) "New Alarm" else "Edit Alarm", Modifier.weight(1f), style = MaterialTheme.typography.titleMedium)
                    TextButton(onClick = { result?.let { onSave(it, setName) } }, enabled = result != null) { Text("Save") }
                }
                ExplicitTimePicker(draft) { draft = it }
                if (result != null) {
                    Planner.nextRing(result, Instant.now(), Repository.zone)?.let {
                        Text(
                            monoNumbers(Format.confirmation(it, result.time, Instant.now())), color = ZenColors.tint,
                            fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(top = 12.dp),
                        )
                    }
                }

                SectionTitle("Label")
                OutlinedTextField(label, { label = it }, placeholder = { Text("Alarm") }, modifier = Modifier.fillMaxWidth())

                SectionTitle("Repeat")
                RepeatRule.PRESET_ROWS.forEach { row ->
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        row.forEach { p ->
                            FilterChip(selected = preset == p, onClick = { preset = p }, label = { Text(p.label) }, modifier = Modifier.weight(1f))
                        }
                    }
                }
                if (preset == RepeatRule.Preset.NEXT) {
                    Text("Rings the next time that hour comes around, then turns off.", style = MaterialTheme.typography.bodySmall)
                }
                if (preset == RepeatRule.Preset.CUSTOM) {
                    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        DayOfWeek.values().forEach { d ->
                            FilterChip(selected = d in custom, onClick = { custom = if (d in custom) custom - d else custom + d },
                                label = { Text(d.name.take(2).lowercase().replaceFirstChar { it.uppercase() }) })
                        }
                    }
                }
                // Only for an alarm saved with a date, back when one could be chosen.
                if (preset == RepeatRule.Preset.ONCE) {
                    TextButton(onClick = { pickingDate = true }) {
                        Text("Date: " + ((rule as? RepeatRule.Once)?.date?.let(Format::dayLabel) ?: "next time it comes around"))
                    }
                }

                SectionTitle("Snooze")
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(if (snooze > 0) "Snooze for" else "Off", Modifier.weight(1f))
                    if (snooze > 0) MinutesMenu(snooze) { snooze = it }
                    Switch(checked = snooze > 0, onCheckedChange = { snooze = if (it) SnoozeHabit.alarm(Repository.state.value.alarms) else 0 })
                }

                SectionTitle("Zen build-up")
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(if (zenOn) "Chimes start ${min(zenMinutes, mostZen)} min before" else "Off", Modifier.weight(1f))
                    if (zenOn) {
                        TextButton(onClick = { zenMinutes = (min(zenMinutes, mostZen) - 1).coerceAtLeast(min(2, mostZen)) }) { Text("−") }
                        TextButton(onClick = { zenMinutes = (zenMinutes + 1).coerceAtMost(mostZen) }) { Text("+") }
                    }
                    Switch(checked = zenOn, onCheckedChange = { zenOn = it })
                }

                SectionTitle("Wake-up set")
                Text("Stopping any alarm in a set silences the rest for 4 hours. Snooze doesn't.", style = MaterialTheme.typography.bodySmall)
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    FilterChip(selected = setId == null, onClick = { setId = null }, label = { Text("None") })
                    names.entries.sortedBy { it.value.lowercase() }.forEach { (id, name) ->
                        FilterChip(selected = setId == id, onClick = {
                            setId = id; setName = name
                            // Smart wake belongs to the set, so joining one takes over its setting.
                            Repository.state.value.alarms.firstOrNull { it.wakeSetId == id && it.id != original.id }?.let { member ->
                                smartWake = member.smartWake
                                reminds = member.bedtime != null
                                member.bedtime?.let { bedtime = ClockTimeDraft(it.hour12, it.minute, it.meridiem) }
                                bedtimeSnooze = member.bedtimeSnooze
                            }
                        }, label = { Text(name) })
                    }
                    FilterChip(selected = setId == newSet, onClick = { setId = newSet; setName = "" }, label = { Text("New set") })
                }
                setId?.let { id ->
                    OutlinedTextField(setName, { setName = it }, label = { Text("Set name") }, modifier = Modifier.fillMaxWidth())
                    if (!named) Text("Name this set", color = ZenColors.snooze, style = MaterialTheme.typography.labelLarge)
                    else if (WakeSet.assign(setName, id, names).first != id) {
                        Text("You already have a set with this name, so this alarm joins it.", style = MaterialTheme.typography.bodySmall)
                    }
                }

                SectionTitle("Smart wake")
                Row(verticalAlignment = Alignment.CenterVertically) {
                    val minutes = smartWake
                    Text(if (minutes != null) "Up to $minutes min early" else "Off", Modifier.weight(1f))
                    if (minutes != null) {
                        TextButton(onClick = { smartWake = (minutes - 5).coerceAtLeast(10) }) { Text("−") }
                        TextButton(onClick = { smartWake = (minutes + 5).coerceAtMost(60) }) { Text("+") }
                    }
                    Switch(checked = minutes != null, onCheckedChange = { smartWake = if (it) 30 else null })
                }
                if (smartWake != null) {
                    Text(if (setId == null) "Rings early if you sleep lightly just before this alarm, once you've tapped Start sleep. The alarm can't be snoozed."
                        else "Goes for the whole set. Rings early if you sleep lightly just before its first alarm, once you've tapped Start sleep. Nothing rings after its last alarm, snoozes included.",
                        style = MaterialTheme.typography.bodySmall)
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("Bedtime reminder", Modifier.weight(1f))
                        Switch(checked = reminds, onCheckedChange = { reminds = it })
                    }
                    if (reminds) ExplicitTimePicker(bedtime) { bedtime = it }
                    if (reminds) Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(if (bedtimeSnooze != null) "Remind again after" else "Snooze reminder", Modifier.weight(1f))
                        bedtimeSnooze?.let { MinutesMenu(it) { m -> bedtimeSnooze = m } }
                        Switch(checked = bedtimeSnooze != null,
                            onCheckedChange = { bedtimeSnooze = if (it) SnoozeHabit.bedtime(Repository.state.value.alarms) else null })
                    }
                }
            }
        }
    }

    if (pickingDate) {
        val state = rememberDatePickerState()
        DatePickerDialog(
            onDismissRequest = { pickingDate = false },
            confirmButton = {
                TextButton(onClick = {
                    state.selectedDateMillis?.let { onceDate = Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate() }
                    pickingDate = false
                }) { Text("OK") }
            },
        ) { DatePicker(state) }
    }
}
