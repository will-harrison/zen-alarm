package com.willharrison.zenalarm.alarm

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.willharrison.zenalarm.ui.Inconsolata
import com.willharrison.zenalarm.ui.monoNumbers
import com.willharrison.zenalarm.ui.ZenColors
import com.willharrison.zenalarm.ui.ZenTheme
import java.time.LocalTime
import java.time.format.DateTimeFormatter

/**
 * Full-screen ringing screen. Identical for alarms, timers and Zen deadlines:
 * Snooze is always the orange button on the left, Stop always the red button
 * on the right. If snooze is off, the left slot stays empty so Stop never moves.
 */
class RingActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { ZenTheme {
            val ringing by RingService.current.collectAsState()
            LaunchedEffect(ringing) { if (ringing == null) finish() }
            ringing?.let { RingScreen(it) }
        } }
    }

    @Composable
    private fun RingScreen(r: Ringing) {
        Box(Modifier.fillMaxSize().background(ZenColors.night), contentAlignment = Alignment.Center) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.padding(24.dp)) {
                Text(LocalTime.now().format(DateTimeFormatter.ofPattern("h:mm a")), color = Color.White, fontSize = 64.sp, fontFamily = Inconsolata)
                Spacer(Modifier.height(8.dp))
                Text(r.label, color = Color.White.copy(alpha = 0.85f), fontSize = 24.sp)
                Spacer(Modifier.height(64.dp))
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                    if (r.snoozeMinutes > 0) {
                        Button(
                            onClick = { RingService.send(this@RingActivity, RingService.ACTION_SNOOZE) },
                            colors = ButtonDefaults.buttonColors(containerColor = ZenColors.snooze),
                            shape = RoundedCornerShape(20.dp),
                            modifier = Modifier.weight(1f).height(88.dp),
                        ) { Text(monoNumbers("Snooze ${r.snoozeMinutes} min"), fontSize = 20.sp, fontWeight = FontWeight.SemiBold) }
                    } else {
                        Spacer(Modifier.weight(1f))
                    }
                    Button(
                        onClick = { RingService.send(this@RingActivity, RingService.ACTION_STOP) },
                        colors = ButtonDefaults.buttonColors(containerColor = ZenColors.stop),
                        shape = RoundedCornerShape(20.dp),
                        modifier = Modifier.weight(1f).height(88.dp),
                    ) { Text("Stop", fontSize = 20.sp, fontWeight = FontWeight.SemiBold) }
                }
            }
        }
    }
}
