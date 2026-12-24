package com.willharrison.zenalarm.alarm

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.willharrison.zenalarm.R
import com.willharrison.zenalarm.ZenApp
import com.willharrison.zenalarm.data.Repository
import com.willharrison.zenalarm.sleep.SleepService
import com.willharrison.zenalarm.ui.MainActivity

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

/** Bedtime for an alarm with smart wake: a notification with a "Start sleep" button. */
class BedtimeReceiver : BroadcastReceiver() {
    @SuppressLint("MissingPermission")   // without permission, Android drops the notification
    override fun onReceive(context: Context, intent: Intent) {
        Repository.update { it }        // schedules the next reminder
        if (SleepService.live.value != null) return
        // Android lets the microphone start only while the app is on screen, so the button opens it.
        fun open(startSleep: Boolean) = PendingIntent.getActivity(
            context, if (startSleep) 1 else 2,
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                .putExtra(MainActivity.EXTRA_SLEEP, true).putExtra(MainActivity.EXTRA_START_SLEEP, startSleep),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, NotificationCompat.Builder(context, ZenApp.CHANNEL_BEDTIME)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle("Time for bed")
            .setContentText("Start sleep, so smart wake can wake you in light sleep.")
            .setContentIntent(open(startSleep = false))
            .addAction(0, "Start sleep", open(startSleep = true))
            .setAutoCancel(true)
            .build())
    }

    companion object { const val NOTIFICATION_ID = 8 }
}

/** Reboots, clock changes, time zone changes and app updates wipe or shift alarms: reschedule. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        Repository.init(context)
        Repository.update { it }
    }
}
