package com.willharrison.zenalarm.ui

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Star
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import com.willharrison.zenalarm.alarm.ChimeReceiver
import com.willharrison.zenalarm.core.ActiveTimer
import com.willharrison.zenalarm.core.ClockTimeDraft
import com.willharrison.zenalarm.core.Format
import com.willharrison.zenalarm.core.SleepMinute
import com.willharrison.zenalarm.core.SmartWake
import com.willharrison.zenalarm.core.TimerBuildUp
import com.willharrison.zenalarm.core.TimerEnd
import com.willharrison.zenalarm.core.TimerRecents
import com.willharrison.zenalarm.core.WorldClock
import com.willharrison.zenalarm.core.ZenCurve
import com.willharrison.zenalarm.core.ZenLead
import com.willharrison.zenalarm.data.Repository
import com.willharrison.zenalarm.data.WorldPlace
import com.willharrison.zenalarm.sleep.SleepService
import kotlinx.coroutines.delay
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.UUID

/** Re-reads the clock every [periodMs] so countdowns move. */
@Composable
fun rememberNow(periodMs: Long = 1000): Instant {
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(periodMs) { while (true) { delay(periodMs); now = System.currentTimeMillis() } }
    return Instant.ofEpochMilli(now)
}

// ---------------- Timers ----------------

@Composable
fun TimersScreen() {
    val state by Repository.state.collectAsState()
    val now = rememberNow()
    var h by remember { mutableStateOf(0) }
    var m by remember { mutableStateOf(5) }
    var s by remember { mutableStateOf(0) }
    var label by remember { mutableStateOf("") }
    var byEndTime by remember { mutableStateOf(false) }
    var endDraft by remember { mutableStateOf(ClockTimeDraft(10, 0, null)) }
    var endDaysAhead by remember { mutableStateOf(0L) }
    var zen by remember { mutableStateOf(ZenOptions()) }
    val context = LocalContext.current
    val endDay = LocalDate.now(Repository.zone).plusDays(endDaysAhead)

    /** When the timer being set would end; null if not fully set (zero length, or no AM/PM). */
    fun plannedEnd(at: Instant): Instant? =
        if (byEndTime) endDraft.resolved?.let { TimerEnd.endDate(it, at, Repository.zone, endDay) }
        else (h * 3600L + m * 60L + s).takeIf { it > 0 }?.let { at.plusSeconds(it) }

    // End-time timers aren't added to Recent: "1:17:03" isn't worth reusing.
    fun start(sec: Long, lbl: String, buildUp: TimerBuildUp?, record: Boolean = true) {
        val at = Instant.now()
        val timer = ActiveTimer(UUID.randomUUID(), sec, lbl, at.plusSeconds(sec), buildUp = buildUp)
        Repository.update { st ->
            st.copy(
                timers = st.timers + timer,
                timerRecents = if (record) TimerRecents.record(st.timerRecents, sec, lbl, at, buildUp) else st.timerRecents,
            )
        }
        // Only later chimes are scheduled, so a build-up that starts now strikes its first one here.
        if (timer.chimes(at).firstOrNull()?.isAfter(at) == false) context.sendBroadcast(Intent(context, ChimeReceiver::class.java))
    }

    // Started from further down the screen: bring the new timer into view.
    val list = rememberLazyListState()
    var shownTimers by remember { mutableStateOf(state.timers.size) }
    LaunchedEffect(state.timers.size) {
        if (state.timers.size > shownTimers) list.scrollToItem(0)
        shownTimers = state.timers.size
    }

    LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp), state = list) {
        item { ScreenTitle("Timers") }
        if (state.timers.isNotEmpty()) item { SectionTitle("Running") }
        // Newest first, so a timer just started is at the top.
        items(state.timers.asReversed(), key = { it.id }) { t ->
            val remaining = t.remainingSec(now)
            Card(
                Modifier.fillMaxWidth().padding(vertical = 4.dp),
                colors = if (t.isNew(now)) CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.primaryContainer) else CardDefaults.cardColors(),
            ) {
              Row(Modifier.padding(start = 12.dp, top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    if (t.isNew(now)) Text("New · running", color = ZenColors.tint, fontWeight = FontWeight.SemiBold, style = MaterialTheme.typography.bodySmall)
                    Text(monoNumbers(TimerRecents.format(remaining) + if (t.pausedRemainingSec != null) " · paused" else ""), fontSize = 28.sp)
                    Text(
                        monoNumbers(t.label.ifBlank { TimerRecents.format(t.durationSec) } + " · " + TimerEnd.endsText(t.endsAt(now), now, Repository.zone)),
                        style = MaterialTheme.typography.bodySmall,
                    )
                    if (t.pausedRemainingSec == null) t.chimes(now).firstOrNull { it.isAfter(now) }?.let {
                        Text(monoNumbers("Next chime at " + Format.timeAndDay(it, now, Repository.zone)), style = MaterialTheme.typography.bodySmall)
                    }
                }
                IconButton(onClick = {
                    Repository.update { st ->
                        val at = Instant.now()
                        st.copy(timers = st.timers.map {
                            if (it.id != t.id) it else if (it.pausedRemainingSec != null) it.resumed(at) else it.paused(at)
                        })
                    }
                }) { Icon(if (t.pausedRemainingSec != null) Icons.Default.PlayArrow else Icons.Default.Pause, "Pause or resume") }
                IconButton(onClick = { Repository.update { st -> st.copy(timers = st.timers.filter { it.id != t.id }) } }) {
                    Icon(Icons.Default.Close, "Cancel", tint = ZenColors.stop)
                }
              }
              val chimes = t.chimes(now)
              if (chimes.isNotEmpty()) ChimeStrip(chimes, t.endsAt(now), now)
              else LinearProgressIndicator(progress = { remaining.toFloat() / t.durationSec }, modifier = Modifier.fillMaxWidth().padding(12.dp))
            }
        }
        item {
            SectionTitle("New timer")
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                FilterChip(selected = !byEndTime, onClick = { byEndTime = false }, label = { Text("Length") })
                FilterChip(selected = byEndTime, onClick = { byEndTime = true }, label = { Text("End time") })
            }
            if (byEndTime) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    TextButton(onClick = { endDaysAhead = (endDaysAhead - 1).coerceAtLeast(0) }) { Text("−") }
                    Text(Format.dayLabel(endDay), Modifier.weight(1f))
                    TextButton(onClick = { endDaysAhead += 1 }) { Text("+") }
                }
                ExplicitTimePicker(endDraft) { endDraft = it }
            } else {
                Row(horizontalArrangement = Arrangement.SpaceEvenly, modifier = Modifier.fillMaxWidth()) {
                    NumberSpinner(h, 0..23, { "${it}h" }) { h = it }
                    NumberSpinner(m, 0..59, { "${it}m" }) { m = it }
                    NumberSpinner(s, 0..59, { "${it}s" }) { s = it }
                }
            }
            // Always shows when the timer will end, updating every second.
            plannedEnd(now)?.let { end ->
                Text(
                    monoNumbers(TimerEnd.endsText(end, now, Repository.zone) + " · " + TimerRecents.format(Duration.between(now, end).seconds)),
                    color = ZenColors.tint, fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
                )
            }
            ZenFields(zen, plannedEnd(now)?.let { Duration.between(now, it).seconds }) { zen = it }

            OutlinedTextField(label, { label = it }, label = { Text("Timer Name") }, placeholder = { Text("Optional") }, modifier = Modifier.fillMaxWidth())
            Button(
                onClick = {
                    val n = Instant.now()
                    plannedEnd(n)?.let { end ->
                        val sec = Duration.between(n, end).seconds
                        start(sec, label, zen.buildUp(sec), record = !byEndTime)
                    }
                },
                enabled = plannedEnd(now) != null,
                modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
            ) {
                Text("Start")
            }
        }
        val recents = TimerRecents.visible(state.timerRecents, now)
        if (recents.isNotEmpty()) {
            item { SectionTitle("Recent") }
            items(recents, key = { "r" + it.key }) { r ->
                Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(TimerRecents.format(r.durationSec), fontSize = 20.sp, fontFamily = Inconsolata)
                        val detail = listOfNotNull(r.label.ifBlank { null }, r.buildUp?.let { "Zen" }).joinToString(" · ")
                        if (detail.isNotEmpty()) Text(detail, style = MaterialTheme.typography.bodySmall)
                    }
                    IconButton(onClick = {
                        Repository.update { st -> st.copy(timerRecents = st.timerRecents.map { if (it.key == r.key) it.copy(pinned = !it.pinned) else it }) }
                    }) { Icon(Icons.Default.Star, "Pin", tint = if (r.pinned) ZenColors.snooze else Color.Gray) }
                    IconButton(onClick = { start(r.durationSec, r.label, r.buildUp) }) { Icon(Icons.Default.PlayArrow, "Start", tint = ZenColors.tint) }
                }
            }
            item { Text("Tap the star to pin a timer. Unpinned timers drop off after 14 days unused.", style = MaterialTheme.typography.bodySmall) }
        }
    }
}

// ---------------- Zen, as part of a timer ----------------

/** The Zen settings of a timer being set. */
private data class ZenOptions(
    val on: Boolean = false, val rightAway: Boolean = true,
    /** As chosen. A shorter timer shows and uses less of it, and a longer one brings it back. */
    val lead: ZenLead = ZenLead(10, ZenLead.Unit.MINUTES),
    val steepness: Double = ZenCurve.STANDARD,
) {
    fun buildUp(durationSec: Long): TimerBuildUp? =
        if (!on) null else TimerBuildUp.of(if (rightAway) null else lead.fitted(durationSec)?.let { Duration.ofSeconds(it.seconds) }, durationSec, steepness)
}

/** The Zen part of the timer form: one switch until it's turned on. */
@Composable
private fun ZenFields(o: ZenOptions, leftSec: Long?, onChange: (ZenOptions) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text("Zen build-up", Modifier.weight(1f))
        Switch(checked = o.on, onCheckedChange = { onChange(o.copy(on = it)) })
    }
    if (!o.on) return
    Text(
        "A chime, then another a little sooner, then sooner again, until the timer rings. The chimes use the alarm volume, so they sound in silent mode.",
        style = MaterialTheme.typography.bodySmall,
    )
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text("Start right away", Modifier.weight(1f))
        Switch(checked = o.rightAway, onCheckedChange = { onChange(o.copy(rightAway = it)) })
    }
    val lead = o.lead.fitted(leftSec)
    if (!o.rightAway && lead == null) {
        Text("Under a minute is left, so it starts right away.", style = MaterialTheme.typography.bodySmall)
    } else if (!o.rightAway && lead != null) {
        fun set(amount: Int) = onChange(o.copy(lead = ZenLead(amount.coerceIn(1, lead.unit.most(leftSec)), lead.unit)))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(monoNumbers("${lead.text} before the end"), Modifier.weight(1f))
            TextButton(onClick = { set(lead.amount - 1) }) { Text("−") }
            TextButton(onClick = { set(lead.amount + 1) }) { Text("+") }
        }
        // Only the units that fit. With minutes alone there is nothing to pick.
        val units = ZenLead.Unit.values().filter { it.most(leftSec) > 0 }
        if (units.size > 1) Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            units.forEach { u ->
                FilterChip(selected = lead.unit == u, onClick = { onChange(o.copy(lead = o.lead.copy(unit = u))) }, label = { Text(u.label) })
            }
        }
    }
    Text("Steepness: lower = chimes bunch up near the end.", style = MaterialTheme.typography.bodySmall)
    Slider(o.steepness.toFloat(), { onChange(o.copy(steepness = it.toDouble())) },
        valueRange = ZenCurve.STEEPNESS_RANGE.start.toFloat()..ZenCurve.STEEPNESS_RANGE.endInclusive.toFloat())
}

@Composable
private fun ChimeStrip(chimes: List<Instant>, end: Instant, now: Instant) {
    val start = chimes.first()
    val span = Duration.between(start, end).toMillis().coerceAtLeast(1).toFloat()
    val tint = ZenColors.tint
    Canvas(Modifier.fillMaxWidth().padding(12.dp).height(8.dp)) {
        drawRect(Color.Gray.copy(alpha = 0.2f), size = Size(size.width, 4f), topLeft = Offset(0f, size.height / 2 - 2))
        chimes.forEach { t ->
            val x = size.width * Duration.between(start, t).toMillis() / span
            drawCircle(if (t.isAfter(now)) Color.Gray else tint, radius = 8f, center = Offset(x, size.height / 2))
        }
    }
}

// ---------------- Sleep ----------------

@Composable
fun SleepScreen(startNow: Boolean, onStarted: () -> Unit) {
    val context = LocalContext.current
    val state by Repository.state.collectAsState()
    val live by SleepService.live.collectAsState()
    val plans = SmartWake.plans(state.alarms, Instant.now(), Repository.zone)
    // The alarm or set to wake for: the next to ring, until another is picked.
    var picked by remember { mutableStateOf<UUID?>(null) }
    var offTonight by remember { mutableStateOf(false) }
    val plan = if (offTonight) null else plans.firstOrNull { it.id == picked } ?: plans.firstOrNull()
    var refused by remember { mutableStateOf(false) }

    val mic = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ok ->
        refused = !ok
        if (ok) SleepService.start(context, plan)
    }
    val start = {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) SleepService.start(context, plan)
        else mic.launch(Manifest.permission.RECORD_AUDIO)
    }
    LaunchedEffect(startNow) {      // the bedtime reminder's button
        if (startNow) { if (live == null) start(); onStarted() }
    }

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
        ScreenTitle("Sleep")
        val l = live
        if (l != null) {
            Text(monoNumbers("Tracking since ${timeText(l.start)}"), fontWeight = FontWeight.SemiBold)
            l.plan?.let { Text("Smart wake between ${timeText(it.first - it.window)} and ${timeText(it.first)}") }
            ActivityBars(l.minutes)
            Text("${SmartWake.snoreEpisodes(l.minutes)} snoring episodes so far", style = MaterialTheme.typography.bodySmall)
            Button(onClick = { SleepService.stop(context) }, colors = ButtonDefaults.buttonColors(containerColor = ZenColors.stop),
                modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp)) { Text("I'm awake: stop tracking") }
            Text("Keep the phone plugged in near the bed.", style = MaterialTheme.typography.bodySmall)
        } else {
            if (plans.isEmpty()) {
                Text("To be woken in light sleep, turn on Smart wake in an alarm.", style = MaterialTheme.typography.bodySmall)
            } else {
                Text("Smart wake")
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    plans.forEach { p ->
                        val name = p.wakeSetId?.let { state.wakeSetNames[it] } ?: state.alarms.first { it.id == p.alarmId }.displayLabel
                        FilterChip(selected = plan?.id == p.id, onClick = { picked = p.id; offTonight = false },
                            label = { Text(monoNumbers("$name, ${timeText(p.first)}")) })
                    }
                    FilterChip(selected = offTonight, onClick = { offTonight = true }, label = { Text("Off tonight") })
                }
            }
            plan?.let {
                Text("Wakes you in light sleep between ${timeText(it.first - it.window)} and ${timeText(it.first)}. " +
                    if (it.last.isAfter(it.first)) "If not, your alarms ring as set, the last at ${timeText(it.last)}." else "If not, your alarm rings at ${timeText(it.first)}.",
                    style = MaterialTheme.typography.bodySmall)
            }
            Button(onClick = start, modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp)) { Text("Start sleep") }
            if (refused) Text("Sleep didn't start: microphone access is off. Turn it on in Settings. Your alarms still ring when they're set.", color = ZenColors.stop)
        }
        if (state.nights.isNotEmpty()) SectionTitle("Past nights")
        state.nights.forEach { n ->
            Column(Modifier.padding(vertical = 6.dp)) {
                Text(n.start.atZone(Repository.zone).format(DateTimeFormatter.ofPattern("EEE MMM d, h:mm a")) +
                    " · " + TimerRecents.format(Duration.between(n.start, n.end).seconds), fontWeight = FontWeight.SemiBold)
                ActivityBars(n.minutes)
                Text("${SmartWake.snoreEpisodes(n.minutes)} snoring episodes" + (n.smartWokeAt?.let { " · smart wake at ${timeText(it)}" } ?: ""),
                    style = MaterialTheme.typography.bodySmall)
            }
            HorizontalDivider()
        }
    }
}

@Composable
private fun ActivityBars(minutes: List<SleepMinute>) {
    val tint = ZenColors.tint
    val snooze = ZenColors.snooze
    Canvas(Modifier.fillMaxWidth().height(60.dp).padding(vertical = 4.dp)) {
        if (minutes.isEmpty()) return@Canvas
        val w = size.width / minutes.size
        minutes.forEachIndexed { i, m ->
            val h = (size.height * m.activity.toFloat()).coerceAtLeast(1f)
            drawRect(if (m.snoring) snooze else tint, topLeft = Offset(i * w, size.height - h), size = Size(w, h))
        }
    }
}

// ---------------- World clock ----------------

@Composable
fun WorldScreen() {
    val state by Repository.state.collectAsState()
    val now = rememberNow(30_000)
    var adding by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
        ScreenTitle("World", "Add place") { adding = true }
        if (state.places.isEmpty()) EmptyStateBox("Add any place, named however you like.") { adding = true }
        // Your time opens in the middle of the screen, however few places there are.
        else BoxWithConstraints {
            val lineup = WorldClock.lineup(state.places, Repository.zone, now) { it.zone }
            key(lineup) {
                val list = rememberLazyListState(lineup.behind.size + lineup.same.size / 2)
                LazyColumn(Modifier.fillMaxSize(), state = list, contentPadding = PaddingValues(vertical = maxHeight / 2 - 32.dp)) {
                    items(lineup.behind) { SavedPlace(it, now) }
                    if (lineup.same.isEmpty()) item { PlaceRow("Here", Repository.zone, now) {} }
                    items(lineup.same + lineup.ahead) { SavedPlace(it, now) }
                }
            }
        }
    }
    if (adding) AddPlaceDialog { p -> p?.let { new -> Repository.update { st -> st.copy(places = st.places + new) } }; adding = false }
}

@Composable
private fun SavedPlace(place: WorldPlace, now: Instant) = PlaceRow(place.name, place.zone, now) {
    IconButton(onClick = { Repository.update { st -> st.copy(places = st.places.filter { it.id != place.id }) } }) {
        Icon(Icons.Default.Close, "Remove")
    }
}

private val WorldPlace.zone: ZoneId get() = runCatching { ZoneId.of(zoneId) }.getOrDefault(Repository.zone)

@Composable
private fun PlaceRow(name: String, zone: ZoneId, now: Instant, end: @Composable () -> Unit) {
    val yours = WorldClock.offsetSec(zone, Repository.zone, now) == 0
    Row(
        Modifier.fillMaxWidth()
            .background(if (yours) MaterialTheme.colorScheme.primaryContainer else Color.Transparent, MaterialTheme.shapes.medium)
            .padding(horizontal = 12.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            if (yours) Text("Your time", color = ZenColors.tint, fontWeight = FontWeight.SemiBold, style = MaterialTheme.typography.bodySmall)
            Text(name, fontWeight = FontWeight.SemiBold)
            Text(monoNumbers(WorldClock.text(zone, Repository.zone, now)), style = MaterialTheme.typography.bodySmall)
        }
        Text(now.atZone(zone).format(DateTimeFormatter.ofPattern("h:mm a")), fontSize = 32.sp, fontFamily = Inconsolata)
        end()
    }
}

/**
 * Android can't look up a time zone from a place name offline, so you name the
 * place yourself ("Sandpoint, ID") and pick its zone from a searchable list.
 */
@Composable
private fun AddPlaceDialog(onDone: (WorldPlace?) -> Unit) {
    var name by remember { mutableStateOf("") }
    var query by remember { mutableStateOf("") }
    var zone by remember { mutableStateOf<String?>(null) }
    val zones = remember { ZoneId.getAvailableZoneIds().filter { "/" in it && !it.startsWith("Etc") }.sorted() }
    val matches = zones.filter { it.replace('_', ' ').contains(query, ignoreCase = true) }.take(30)

    AlertDialog(
        onDismissRequest = { onDone(null) },
        confirmButton = {
            TextButton(onClick = { zone?.let { onDone(WorldPlace(name = name.ifBlank { it.substringAfterLast('/').replace('_', ' ') }, zoneId = it)) } },
                enabled = zone != null) { Text("Add") }
        },
        dismissButton = { TextButton(onClick = { onDone(null) }) { Text("Cancel") } },
        title = { Text("Add place") },
        text = {
            Column {
                OutlinedTextField(name, { name = it }, label = { Text("Place name") }, placeholder = { Text("Sandpoint, ID") })
                OutlinedTextField(query, { query = it }, label = { Text("Time zone search") }, placeholder = { Text("Los Angeles, Denver, Chicago…") })
                LazyColumn(Modifier.heightIn(max = 240.dp)) {
                    items(matches) { z ->
                        Text(
                            z.replace('_', ' '),
                            Modifier.fillMaxWidth().clickable { zone = z }.padding(vertical = 8.dp),
                            color = if (zone == z) ZenColors.tint else Color.Unspecified,
                            fontWeight = if (zone == z) FontWeight.Bold else FontWeight.Normal,
                        )
                    }
                }
            }
        },
    )
}
