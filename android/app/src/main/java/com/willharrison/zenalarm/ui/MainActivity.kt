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
import androidx.compose.material.icons.filled.NotificationsActive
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
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp

enum class Tab(val title: String) { ALARMS("Alarms"), TIMERS("Timers"), ZEN("Zen"), SLEEP("Sleep"), WORLD("World") }

class MainActivity : ComponentActivity() {
    private val askNotifications = registerForActivityResult(ActivityResultContracts.RequestPermission()) {}

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 33) askNotifications.launch(Manifest.permission.POST_NOTIFICATIONS)
        setContent { ZenTheme { Root() } }
    }

    @Composable
    private fun Root() {
        var tab by rememberSaveable { mutableStateOf(Tab.ALARMS) }   // Alarms is always the landing screen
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
                                        Tab.ZEN -> Icons.Default.NotificationsActive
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
                    Tab.ZEN -> ZenScreen()
                    Tab.SLEEP -> SleepScreen()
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
