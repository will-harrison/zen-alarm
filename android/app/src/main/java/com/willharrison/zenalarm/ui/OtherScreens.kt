package com.willharrison.zenalarm.ui

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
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
import com.willharrison.zenalarm.core.TimerEnd
import com.willharrison.zenalarm.core.TimerRecents
import com.willharrison.zenalarm.core.ZenCountdown
import com.willharrison.zenalarm.core.ZenCurve
import com.willharrison.zenalarm.data.Repository
import com.willharrison.zenalarm.data.WorldPlace
import com.willharrison.zenalarm.sleep.SleepService
import kotlinx.coroutines.delay
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime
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

    /** When the timer being set would end; null if not fully set (zero length, or no AM/PM). */
    fun plannedEnd(at: Instant): Instant? =
        if (byEndTime) endDraft.resolved?.let { TimerEnd.endDate(it, at, Repository.zone) }
        else (h * 3600L + m * 60L + s).takeIf { it > 0 }?.let { at.plusSeconds(it) }

    // End-time timers aren't added to Recent: "1:17:03" isn't worth reusing.
    fun start(sec: Long, lbl: String, record: Boolean = true) = Repository.update { st ->
        st.copy(
            timers = st.timers + ActiveTimer(UUID.randomUUID(), sec, lbl, Instant.now().plusSeconds(sec)),
            timerRecents = if (record) TimerRecents.record(st.timerRecents, sec, lbl, Instant.now()) else st.timerRecents,
        )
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
              LinearProgressIndicator(progress = { remaining.toFloat() / t.durationSec }, modifier = Modifier.fillMaxWidth().padding(12.dp))
            }
        }
        item {
            SectionTitle("New timer")
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                FilterChip(selected = !byEndTime, onClick = { byEndTime = false }, label = { Text("Length") })
                FilterChip(selected = byEndTime, onClick = { byEndTime = true }, label = { Text("End time") })
            }
            if (byEndTime) {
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
            OutlinedTextField(label, { label = it }, placeholder = { Text("Label (optional)") }, modifier = Modifier.fillMaxWidth())
            Button(
                onClick = {
                    val n = Instant.now()
                    plannedEnd(n)?.let { end -> start(Duration.between(n, end).seconds, label, record = !byEndTime) }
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
                        if (r.label.isNotBlank()) Text(r.label, style = MaterialTheme.typography.bodySmall)
                    }
                    IconButton(onClick = {
                        Repository.update { st -> st.copy(timerRecents = st.timerRecents.map { if (it.key == r.key) it.copy(pinned = !it.pinned) else it }) }
                    }) { Icon(Icons.Default.Star, "Pin", tint = if (r.pinned) ZenColors.snooze else Color.Gray) }
                    IconButton(onClick = { start(r.durationSec, r.label) }) { Icon(Icons.Default.PlayArrow, "Start", tint = ZenColors.tint) }
                }
            }
            item { Text("One row per timer, no duplicates. Unpinned timers drop off after 14 days unused.", style = MaterialTheme.typography.bodySmall) }
        }
    }
}

// ---------------- Zen ----------------

@Composable
fun ZenScreen() {
    val context = LocalContext.current
    val state by Repository.state.collectAsState()
    val now = rememberNow(30_000)
    var creating by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
        ScreenTitle("Zen", "New Zen countdown") { creating = true }
        Text(
            "A chime, then another a little sooner, then sooner again, until it rings at the deadline. Any scale, from minutes to weeks. On Android the chimes use the alarm volume, so they sound in silent mode.",
            style = MaterialTheme.typography.bodySmall,
        )
        val active = state.countdowns.filter { it.end.isAfter(now) && !it.label.startsWith("Wake up") }.sortedBy { it.end }
        if (active.isEmpty()) EmptyStateBox("No Zen countdowns. Tap to add one.") { creating = true }
        active.forEach { c ->
            Card(Modifier.fillMaxWidth().padding(vertical = 6.dp)) {
                Column(Modifier.padding(12.dp)) {
                    Row {
                        Text(c.label.ifBlank { "Zen countdown" }, Modifier.weight(1f), fontWeight = FontWeight.SemiBold)
                        Text(monoNumbers(Format.relative(now, c.end)))
                    }
                    ChimeStrip(c, now)
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(monoNumbers("Rings " + c.end.atZone(Repository.zone).format(DateTimeFormatter.ofPattern("EEE MMM d, h:mm a"))),
                            Modifier.weight(1f), style = MaterialTheme.typography.bodySmall)
                        TextButton(onClick = { Repository.update { st -> st.copy(countdowns = st.countdowns.filter { it.id != c.id }) } }) {
                            Text("Delete", color = ZenColors.stop)
                        }
                    }
                }
            }
        }
    }
    if (creating) CountdownDialog { c ->
        c?.let { new ->
            Repository.update { st -> st.copy(countdowns = st.countdowns + new) }
            // Only later chimes are scheduled, so a build-up that starts now strikes its first one here.
            if (!new.start.isAfter(Instant.now())) context.sendBroadcast(Intent(context, ChimeReceiver::class.java))
        }
        creating = false
    }
}

@Composable
private fun ChimeStrip(c: ZenCountdown, now: Instant) {
    val span = Duration.between(c.start, c.end).toMillis().coerceAtLeast(1).toFloat()
    val tint = ZenColors.tint
    Canvas(Modifier.fillMaxWidth().height(20.dp).padding(vertical = 6.dp)) {
        drawRect(Color.Gray.copy(alpha = 0.2f), size = Size(size.width, 4f), topLeft = Offset(0f, size.height / 2 - 2))
        c.chimes.forEach { t ->
            val x = size.width * Duration.between(c.start, t).toMillis() / span
            drawCircle(if (t.isAfter(now)) Color.Gray else tint, radius = 8f, center = Offset(x, size.height / 2))
        }
    }
}

@Composable
private fun CountdownDialog(onDone: (ZenCountdown?) -> Unit) {
    var label by remember { mutableStateOf("") }
    var daysAhead by remember { mutableStateOf(0) }
    var draft by remember { mutableStateOf(ClockTimeDraft(5, 0, null)) }
    var startNow by remember { mutableStateOf(false) }
    var amount by remember { mutableStateOf(1) }
    var unit by remember { mutableStateOf("hours") }
    var steep by remember { mutableStateOf(ZenCurve.GOLDEN.toFloat()) }
    val unitSec = mapOf("minutes" to 60L, "hours" to 3600L, "days" to 86400L, "weeks" to 604800L)

    val end = draft.resolved?.let { t ->
        ZonedDateTime.of(java.time.LocalDate.now(Repository.zone).plusDays(daysAhead.toLong()), t.localTime, Repository.zone).toInstant()
    }
    val countdown = end?.takeIf { it.isAfter(Instant.now()) }?.let {
        val lead = if (startNow) null else Duration.ofSeconds(amount * unitSec.getValue(unit))
        ZenCountdown(label = label, start = ZenCountdown.buildUpStart(lead, it, Instant.now()), end = it, steepness = steep.toDouble())
    }

    AlertDialog(
        onDismissRequest = { onDone(null) },
        confirmButton = { TextButton(onClick = { onDone(countdown) }, enabled = countdown != null) { Text("Start") } },
        dismissButton = { TextButton(onClick = { onDone(null) }) { Text("Cancel") } },
        title = { Text("Zen countdown") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                SectionTitle("Deadline day")
                Row(verticalAlignment = Alignment.CenterVertically) {
                    TextButton(onClick = { daysAhead = (daysAhead - 1).coerceAtLeast(0) }) { Text("−") }
                    Text(Format.dayLabel(java.time.LocalDate.now(Repository.zone).plusDays(daysAhead.toLong())), Modifier.weight(1f))
                    TextButton(onClick = { daysAhead += 1 }) { Text("+") }
                }
                ExplicitTimePicker(draft) { draft = it }
                SectionTitle(if (startNow) "Build-up starts" else "Build-up starts $amount $unit before")
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("Right away", Modifier.weight(1f))
                    Switch(checked = startNow, onCheckedChange = { startNow = it })
                }
                if (!startNow) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        TextButton(onClick = { amount = (amount - 1).coerceAtLeast(1) }) { Text("−") }
                        TextButton(onClick = { amount += 1 }) { Text("+") }
                    }
                    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        unitSec.keys.forEach { u -> FilterChip(selected = unit == u, onClick = { unit = u }, label = { Text(u) }) }
                    }
                }
                SectionTitle("Steepness %.2f".format(steep))
                Slider(steep, { steep = it }, valueRange = ZenCurve.STEEPNESS_RANGE.start.toFloat()..ZenCurve.STEEPNESS_RANGE.endInclusive.toFloat())
                OutlinedTextField(label, { label = it }, placeholder = { Text("Leave for the airport") })
                countdown?.let { Text("${it.chimes.size} chimes, then the alarm.", style = MaterialTheme.typography.bodySmall) }
            }
        },
    )
}

// ---------------- Sleep ----------------

@Composable
fun SleepScreen() {
    val context = LocalContext.current
    val state by Repository.state.collectAsState()
    val live by SleepService.live.collectAsState()
    var smart by remember { mutableStateOf(true) }
    var draft by remember { mutableStateOf(ClockTimeDraft(7, 0, null)) }
    var window by remember { mutableStateOf(30) }
    var pendingStart by remember { mutableStateOf(false) }

    val target = draft.resolved?.takeIf { smart }?.let { t ->
        ZonedDateTime.of(nextDay(t.localTime), t.localTime, Repository.zone).toInstant()
    }
    val mic = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ok ->
        if (ok && pendingStart) SleepService.start(context, target, window.toLong())
        pendingStart = false
    }

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
        ScreenTitle("Sleep")
        val l = live
        if (l != null) {
            Text(monoNumbers("Tracking since ${timeText(l.start)}"), fontWeight = FontWeight.SemiBold)
            l.target?.let { Text("Smart wake between ${timeText(it.minus(l.window))} and ${timeText(it)}") }
            ActivityBars(l.minutes)
            Text("${SmartWake.snoreEpisodes(l.minutes)} snoring episodes so far", style = MaterialTheme.typography.bodySmall)
            Button(onClick = { SleepService.stop(context) }, colors = ButtonDefaults.buttonColors(containerColor = ZenColors.stop),
                modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp)) { Text("I'm awake: stop tracking") }
            Text("Keep the phone plugged in near the bed.", style = MaterialTheme.typography.bodySmall)
        } else {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Smart wake", Modifier.weight(1f))
                Switch(checked = smart, onCheckedChange = { smart = it })
            }
            if (smart) {
                ExplicitTimePicker(draft) { draft = it }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("Window: $window min", Modifier.weight(1f))
                    TextButton(onClick = { window = (window - 5).coerceAtLeast(10) }) { Text("−") }
                    TextButton(onClick = { window = (window + 5).coerceAtMost(60) }) { Text("+") }
                }
                target?.let {
                    Text("Wakes you in light sleep between ${timeText(it.minusSeconds(window * 60L))} and ${timeText(it)}. A real alarm at ${timeText(it)} is the backstop.",
                        style = MaterialTheme.typography.bodySmall)
                }
            }
            Button(
                onClick = {
                    if (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
                        SleepService.start(context, target, window.toLong())
                    } else {
                        pendingStart = true
                        mic.launch(Manifest.permission.RECORD_AUDIO)
                    }
                },
                enabled = !smart || target != null,
                modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
            ) { Text("Start sleep tracking") }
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
        state.places.forEach { p ->
            val z = runCatching { ZoneId.of(p.zoneId) }.getOrDefault(Repository.zone)
            val local = now.atZone(z)
            Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(p.name, fontWeight = FontWeight.SemiBold)
                    val diffH = (local.offset.totalSeconds - now.atZone(Repository.zone).offset.totalSeconds) / 3600.0
                    Text(monoNumbers(if (diffH == 0.0) "Same time" else "%+.1f h".format(diffH).replace(".0", "")), style = MaterialTheme.typography.bodySmall)
                }
                Text(local.format(DateTimeFormatter.ofPattern("h:mm a")), fontSize = 32.sp, fontFamily = Inconsolata)
                IconButton(onClick = { Repository.update { st -> st.copy(places = st.places.filter { it.id != p.id }) } }) {
                    Icon(Icons.Default.Close, "Remove")
                }
            }
        }
    }
    if (adding) AddPlaceDialog { p -> p?.let { new -> Repository.update { st -> st.copy(places = st.places + new) } }; adding = false }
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
