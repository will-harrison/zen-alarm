package com.willharrison.zenalarm.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import androidx.core.content.ContextCompat
import com.willharrison.zenalarm.R
import com.willharrison.zenalarm.data.Repository

/** An alarm, timer, Zen deadline or snooze is due: start the ringing service. */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val service = Intent(context, RingService::class.java)
            .setAction(RingService.ACTION_RING)
            .putExtras(intent)
        ContextCompat.startForegroundService(context, service)
    }
}

/**
 * One Zen build-up chime. Played on the alarm audio stream, so on Android
 * chimes sound even in silent mode (they follow the alarm volume).
 */
class ChimeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val result = goAsync()
        val player = MediaPlayer.create(
            context, R.raw.zen_strike,
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build(),
            0,
        )
        if (player == null) { result.finish(); return }
        player.setOnCompletionListener { it.release(); result.finish() }
        player.start()
    }
}

/** Reboots, clock changes, time zone changes and app updates wipe or shift alarms: reschedule. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        Repository.init(context)
        Repository.update { it }
    }
}
