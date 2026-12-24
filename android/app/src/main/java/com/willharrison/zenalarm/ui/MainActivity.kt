package com.willharrison.zenalarm.ui

import android.Manifest
import android.app.NotificationManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Alarm
import androidx.compose.material.icons.filled.Bedtime
import androidx.compose.material.icons.filled.Public
import androidx.compose.material.icons.filled.Timer
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.willharrison.zenalarm.alarm.BedtimeReceiver

enum class Tab(val title: String) { ALARMS("Alarms"), TIMERS("Timers"), SLEEP("Sleep"), WORLD("World") }

class MainActivity : ComponentActivity() {
    private val askNotifications = registerForActivityResult(ActivityResultContracts.RequestPermission()) {}

    private var tab by mutableStateOf(Tab.ALARMS)   // Alarms is always the landing screen
    private var startSleep by mutableStateOf(false)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        savedInstanceState?.getString("tab")?.let { tab = Tab.valueOf(it) } ?: fromReminder(intent)
        if (Build.VERSION.SDK_INT >= 33) askNotifications.launch(Manifest.permission.POST_NOTIFICATIONS)
        setContent { ZenTheme { Root() } }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        fromReminder(intent)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putString("tab", tab.name)
    }

    /** The bedtime reminder opens the Sleep screen; its button starts sleep there. */
    private fun fromReminder(intent: Intent?) {
        if (intent?.getBooleanExtra(EXTRA_SLEEP, false) != true) return
        tab = Tab.SLEEP
        startSleep = intent.getBooleanExtra(EXTRA_START_SLEEP, false)
        getSystemService(NotificationManager::class.java).cancel(BedtimeReceiver.NOTIFICATION_ID)
    }

    companion object {
        const val EXTRA_SLEEP = "sleep"
        const val EXTRA_START_SLEEP = "startSleep"
    }

    @Composable
    private fun Root() {
        Scaffold(
            bottomBar = {
                NavigationBar {
                    Tab.values().forEach { t ->
                        NavigationBarItem(
                            selected = tab == t, onClick = { tab = t }, label = { Text(t.title) },
                            icon = {
                                Icon(
                                    when (t) {
                                        Tab.ALARMS -> Icons.Default.Alarm
                                        Tab.TIMERS -> Icons.Default.Timer
                                        Tab.SLEEP -> Icons.Default.Bedtime
                                        Tab.WORLD -> Icons.Default.Public
                                    },
                                    contentDescription = t.title,
                                )
                            },
                        )
                    }
                }
            },
        ) { pad ->
            Column(Modifier.padding(pad).fillMaxSize()) {
                FullScreenPermissionBanner()
                when (tab) {
                    Tab.ALARMS -> AlarmsScreen()
                    Tab.TIMERS -> TimersScreen()
                    Tab.SLEEP -> SleepScreen(startNow = startSleep, onStarted = { startSleep = false })
                    Tab.WORLD -> WorldScreen()
                }
            }
        }
    }

    /** Android 14+ can withhold full-screen alarms from sideloaded apps; offer the setting. */
    @Composable
    private fun FullScreenPermissionBanner() {
        if (Build.VERSION.SDK_INT < 34) return
        val nm = getSystemService(NotificationManager::class.java)
        if (nm.canUseFullScreenIntent()) return
        Column(Modifier.fillMaxWidth().background(ZenColors.stop.copy(alpha = 0.15f)).padding(12.dp)) {
            Text("Alarms can't take over the lock screen yet.")
            TextButton(onClick = {
                startActivity(Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, Uri.parse("package:$packageName")))
            }) { Text("Allow full-screen alarms") }
        }
    }
}
