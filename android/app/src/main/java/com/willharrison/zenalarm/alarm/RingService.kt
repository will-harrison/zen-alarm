package com.willharrison.zenalarm.alarm

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import com.willharrison.zenalarm.R
import com.willharrison.zenalarm.ZenApp
import com.willharrison.zenalarm.core.SmartWake
import com.willharrison.zenalarm.core.WakeSet
import com.willharrison.zenalarm.data.Repository
import com.willharrison.zenalarm.data.Snooze
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import java.time.Instant
import java.util.UUID

/** What is ringing right now, for the full-screen ring screen. */
data class Ringing(val key: String, val kind: RingKind, val label: String, val snoozeMinutes: Int)

class RingService : Service() {
    private var player: MediaPlayer? = null
    private val handler = Handler(Looper.getMainLooper())

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_RING -> ring(intent)
            ACTION_STOP -> current.value?.let { stop(it) }
            ACTION_SNOOZE -> current.value?.let { snooze(it) }
        }
        return START_NOT_STICKY
    }

    private fun ring(intent: Intent) {
        val key = intent.getStringExtra(Scheduler.EXTRA_KEY) ?: return
        var kind = RingKind.valueOf(intent.getStringExtra(Scheduler.EXTRA_KIND) ?: RingKind.ALARM.name)
        val label = intent.getStringExtra(Scheduler.EXTRA_LABEL) ?: "Alarm"
        // A snooze rings as whatever it snoozed.
        val originalKey = if (kind == RingKind.SNOOZE) key.removePrefix("snooze|") else key
        if (kind == RingKind.SNOOZE) kind = kindOf(originalKey)
        val ringing = Ringing(originalKey, kind, label, snoozeMinutesFor(originalKey, kind))
        _current.value = ringing

        ServiceCompat.startForeground(
            this, NOTIFICATION_ID, notification(ringing),
            ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
        )
        startSound()
        // Give up after 10 minutes so a forgotten alarm doesn't ring forever.
        handler.removeCallbacksAndMessages(null)
        handler.postDelayed({ current.value?.let { stop(it) } }, 10 * 60 * 1000L)
    }

    private fun startSound() {
        player?.release()
        player = MediaPlayer.create(
            this, R.raw.zen_chime,
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build(),
            0,
        )?.apply { isLooping = true; start() }
        getSystemService(Vibrator::class.java)?.vibrate(
            VibrationEffect.createWaveform(longArrayOf(0, 600, 1400), 0),
            AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build(),
        )
    }

    private fun stop(r: Ringing) {
        val now = Instant.now()
        Repository.update { s ->
            var alarms = s.alarms
            if (r.kind == RingKind.ALARM) {
                val id = UUID.fromString(r.key.removePrefix("alarm|"))
                alarms.firstOrNull { it.id == id }?.let { stopped ->
                    alarms = WakeSet.afterStop(stopped, alarms, now, Repository.zone)        // "stop one = I'm awake"
                        .map { if (it.id == id) it.copy(lastUsed = now) else it }
                }
            }
            s.copy(
                alarms = alarms,
                snoozes = s.snoozes.filter { it.key != r.key },
                timers = if (r.kind == RingKind.TIMER) s.timers.filter { "timer|${it.id}" != r.key } else s.timers,
            )
        }
        finish()
    }

    private fun snooze(r: Ringing) {
        if (r.snoozeMinutes <= 0) return
        // With smart wake, nothing rings after the set's last alarm, so a snooze that would ends here.
        if (snoozeMinutesFor(r.key, r.kind) == 0) return finish()
        val until = Instant.now().plusSeconds(r.snoozeMinutes * 60L)
        Repository.update { s ->
            s.copy(snoozes = s.snoozes.filter { it.key != r.key } + Snooze(r.key, r.label, until))
        }
        finish()
    }

    private fun finish() {
        handler.removeCallbacksAndMessages(null)
        player?.release()
        player = null
        getSystemService(Vibrator::class.java)?.cancel()
        _current.value = null
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        player?.release()
        getSystemService(Vibrator::class.java)?.cancel()
        super.onDestroy()
    }

    private fun notification(r: Ringing): Notification {
        val full = PendingIntent.getActivity(
            this, 0, Intent(this, RingActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val b = NotificationCompat.Builder(this, ZenApp.CHANNEL_RING)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(r.label)
            .setContentText(if (r.kind == RingKind.TIMER) "Timer done" else "Ringing")
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setOngoing(true)
            .setFullScreenIntent(full, true)
            .setContentIntent(full)
        // Same order for alarms and timers: Snooze first, Stop second.
        if (r.snoozeMinutes > 0) b.addAction(0, "Snooze", serviceIntent(this, ACTION_SNOOZE))
        b.addAction(0, "Stop", serviceIntent(this, ACTION_STOP))
        return b.build()
    }

    private fun kindOf(key: String) = when {
        key.startsWith("timer|") -> RingKind.TIMER
        key.startsWith("zen|") -> RingKind.ZEN
        else -> RingKind.ALARM
    }

    private fun snoozeMinutesFor(key: String, kind: RingKind): Int = when (kind) {
        // A finished timer can only be stopped. ZEN is the early smart wake; the alarms themselves are still to come.
        RingKind.TIMER, RingKind.ZEN -> 0
        else -> {
            val id = runCatching { UUID.fromString(key.removePrefix("alarm|")) }.getOrNull()
            val alarms = Repository.state.value.alarms
            val alarm = alarms.firstOrNull { it.id == id }
            if (alarm == null) 9 else if (SmartWake.snoozeFits(alarm, Instant.now(), alarms, Repository.zone)) alarm.snoozeMinutes else 0
        }
    }

    companion object {
        const val ACTION_RING = "com.willharrison.zenalarm.RING"
        const val ACTION_STOP = "com.willharrison.zenalarm.STOP"
        const val ACTION_SNOOZE = "com.willharrison.zenalarm.SNOOZE"
        private const val NOTIFICATION_ID = 42

        private val _current = MutableStateFlow<Ringing?>(null)
        val current: StateFlow<Ringing?> get() = _current

        fun serviceIntent(context: Context, action: String): PendingIntent = PendingIntent.getService(
            context, action.hashCode(), Intent(context, RingService::class.java).setAction(action),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        fun send(context: Context, action: String) {
            context.startService(Intent(context, RingService::class.java).setAction(action))
        }

        @Suppress("unused")
        fun cancelNotification(context: Context) =
            context.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)
    }
}
