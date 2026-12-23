package com.willharrison.zenalarm.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.willharrison.zenalarm.core.ClockTimeDraft
import com.willharrison.zenalarm.core.Meridiem

/** Theme-aware colors; see Theme.kt. */
object ZenColors {
    val tint: Color @Composable get() = MaterialTheme.colorScheme.primary
    val success: Color @Composable get() = MaterialTheme.colorScheme.tertiary
    val stop: Color @Composable get() = MaterialTheme.colorScheme.error
    val snooze = Color(0xFFF59E0B)
    val night = Color(0xFF151718)       // theme dark background
}

/** Screen title on the far left; the + that adds a new entry is on the same row, far right. */
@Composable
fun ScreenTitle(text: String, addLabel: String? = null, onAdd: () -> Unit = {}) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(text, style = MaterialTheme.typography.headlineLarge, modifier = Modifier.weight(1f).padding(vertical = 12.dp))
        if (addLabel != null) IconButton(onClick = onAdd) { Icon(Icons.Default.Add, addLabel, tint = ZenColors.tint) }
    }
}

/** The box a list shows when it's empty. Tapping anywhere in it starts a new entry. */
@Composable
fun EmptyStateBox(text: String, onClick: () -> Unit) {
    Card(onClick = onClick, modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp)) {
        Text(text, Modifier.padding(16.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

/** Up/down number control (wraps around). */
@Composable
fun NumberSpinner(value: Int, range: IntRange, format: (Int) -> String = { it.toString() }, onChange: (Int) -> Unit) {
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        IconButton(onClick = { onChange(if (value >= range.last) range.first else value + 1) }) {
            Icon(Icons.Default.KeyboardArrowUp, contentDescription = "Up")
        }
        Text(format(value), fontSize = 44.sp, fontFamily = Inconsolata)
        IconButton(onClick = { onChange(if (value <= range.first) range.last else value - 1) }) {
            Icon(Icons.Default.KeyboardArrowDown, contentDescription = "Down")
        }
    }
}

/**
 * Hour, minute and an AM/PM choice that starts empty. Changing the hour never
 * changes AM/PM; only tapping AM or PM does.
 */
@Composable
fun ExplicitTimePicker(draft: ClockTimeDraft, onChange: (ClockTimeDraft) -> Unit) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            NumberSpinner(draft.hour12, 1..12) { onChange(draft.withHour(it)) }
            Text(":", fontSize = 40.sp, fontFamily = Inconsolata, modifier = Modifier.padding(horizontal = 8.dp))
            NumberSpinner(draft.minute, 0..59, { "%02d".format(it) }) { onChange(draft.copy(minute = it)) }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.fillMaxWidth()) {
            Meridiem.values().forEach { m ->
                val selected = draft.meridiem == m
                if (selected) {
                    Button(
                        onClick = { onChange(draft.copy(meridiem = m)) },
                        colors = ButtonDefaults.buttonColors(containerColor = ZenColors.tint),
                        modifier = Modifier.weight(1f).height(52.dp),
                    ) { Text(m.label, fontWeight = FontWeight.Bold, fontSize = 18.sp, fontFamily = Inconsolata) }
                } else {
                    OutlinedButton(
                        onClick = { onChange(draft.copy(meridiem = m)) },
                        modifier = Modifier.weight(1f).height(52.dp),
                    ) { Text(m.label, fontWeight = FontWeight.Bold, fontSize = 18.sp, fontFamily = Inconsolata) }
                }
            }
        }
        if (draft.meridiem == null) {
            Spacer(Modifier.height(6.dp))
            Text("Choose AM or PM", color = ZenColors.snooze, style = MaterialTheme.typography.labelLarge)
        }
    }
}

/** The original "Title" style: Montserrat, uppercase, 50% opacity. */
@Composable
fun SectionTitle(text: String) {
    Text(
        text.uppercase(), style = MaterialTheme.typography.labelMedium,
        color = MaterialTheme.colorScheme.onBackground.copy(alpha = 0.5f),
        modifier = Modifier.padding(top = 16.dp, bottom = 4.dp),
    )
}

@Composable
fun Gap(w: Int = 8) = Spacer(Modifier.width(w.dp))
