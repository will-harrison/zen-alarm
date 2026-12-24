package com.willharrison.zenalarm

import android.app.Application
import android.app.NotificationChannel
import android.app.NotificationManager
import com.willharrison.zenalarm.data.Repository

class ZenApp : Application() {
    override fun onCreate() {
        super.onCreate()
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_RING, "Alarms and timers", NotificationManager.IMPORTANCE_HIGH).apply {
                setSound(null, null)          // the ring service plays the sound on the alarm stream
                enableVibration(false)
            },
        )
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_SLEEP, "Sleep tracking", NotificationManager.IMPORTANCE_LOW),
        )
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_BEDTIME, "Bedtime reminder", NotificationManager.IMPORTANCE_HIGH),
        )
        Repository.init(this)
        Repository.update { it }   // age out old alarms and reschedule on every launch
    }

    companion object {
        const val CHANNEL_RING = "ring"
        const val CHANNEL_SLEEP = "sleep"
        const val CHANNEL_BEDTIME = "bedtime"
    }
}
