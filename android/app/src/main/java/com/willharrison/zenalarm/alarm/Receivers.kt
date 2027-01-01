package com.willharrison.zenalarm.alarm

import android.annotation.SuppressLint
import android.app.AlarmManager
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
import com.willharrison.zenalarm.core.SmartWake
import com.willharrison.zenalarm.data.Repository
import com.willharrison.zenalarm.sleep.SleepService
import com.willharrison.zenalarm.ui.MainActivity
import java.time.Instant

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

/**
 * Bedtime for an alarm with smart wake: a notification with a "Start sleep" button. With its snooze on, a Snooze
 * button too, which brings it back later but never once its alarm has rung.
 */
class BedtimeReceiver : BroadcastReceiver() {
    @SuppressLint("MissingPermission")   // without permission, Android drops the notification
    override fun onReceive(context: Context, intent: Intent) {
        val now = Instant.now()
        val ring = Instant.ofEpochMilli(intent.getLongExtra(EXTRA_RING, 0))
        val snooze = intent.getIntExtra(EXTRA_SNOOZE, 0)
        val again = SmartWake.Reminder(now.plusSeconds(snooze * 60L), ring, snooze)
        val canSnooze = snooze > 0 && again.at.isBefore(ring)
        if (intent.action == SNOOZE) {
            NotificationManagerCompat.from(context).cancel(NOTIFICATION_ID)
            if (canSnooze) context.getSystemService(AlarmManager::class.java)
                .setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, again.at.toEpochMilli(), pending(context, AGAIN, again))
            return
        }
        Repository.update { it }        // schedules the next reminder
        if (SleepService.live.value != null) return
        // Its alarm may have been turned off or skipped since it was snoozed.
        if (intent.action == AGAIN && !SmartWake.snoozedReminderFits(now, Repository.state.value.alarms, now, Repository.zone)) return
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
            .apply { if (canSnooze) addAction(0, "Snooze", pending(context, SNOOZE, again)) }
            .setAutoCancel(true)
            .build())
    }

    companion object {
        const val NOTIFICATION_ID = 8
        const val DUE = "due"
        private const val AGAIN = "again"
        private const val SNOOZE = "snooze"
        private const val EXTRA_RING = "ring"
        private const val EXTRA_SNOOZE = "snooze"

        /** One per [action]: setting it again replaces it. */
        fun pending(context: Context, action: String, reminder: SmartWake.Reminder?): PendingIntent = PendingIntent.getBroadcast(
            context, 0,
            Intent(context, BedtimeReceiver::class.java).setAction(action)
                .putExtra(EXTRA_RING, reminder?.ring?.toEpochMilli() ?: 0).putExtra(EXTRA_SNOOZE, reminder?.snooze ?: 0),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }
}

/** Reboots, clock changes, time zone changes and app updates wipe or shift alarms: reschedule. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        Repository.init(context)
        Repository.update { it }
    }
}
