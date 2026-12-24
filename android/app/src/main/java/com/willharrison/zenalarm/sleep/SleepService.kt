package com.willharrison.zenalarm.sleep

import android.annotation.SuppressLint
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import com.willharrison.zenalarm.ZenApp
import com.willharrison.zenalarm.core.SleepMinute
import com.willharrison.zenalarm.core.SmartWake
import com.willharrison.zenalarm.core.ZenCountdown
import com.willharrison.zenalarm.data.Repository
import com.willharrison.zenalarm.data.SleepNight
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import java.time.Duration
import java.time.Instant
import kotlin.math.sqrt

data class SleepLive(
    val start: Instant,
    val target: Instant?,
    val window: Duration,
    val minutes: List<SleepMinute> = emptyList(),
    val smartWokeAt: Instant? = null,
)

/**
 * Overnight microphone tracking. Audio is reduced to loudness numbers on the
 * device and discarded. Android has no built-in snore classifier, so snoring
 * is a heuristic: a regular pattern of loud bursts 2–7 seconds apart.
 */
class SleepService : Service() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private var job: Job? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START -> start(
                intent.getLongExtra(EXTRA_TARGET, 0L).takeIf { it > 0 }?.let(Instant::ofEpochMilli),
                Duration.ofMinutes(intent.getLongExtra(EXTRA_WINDOW_MIN, 30)),
            )
            ACTION_STOP -> stopTracking()
        }
        return START_STICKY
    }

    @SuppressLint("MissingPermission")   // checked by the UI before starting
    private fun start(target: Instant?, window: Duration) {
        if (job != null) return
        val notification = NotificationCompat.Builder(this, ZenApp.CHANNEL_SLEEP)
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle("Sleep tracking")
            .setContentText(target?.let { "Smart wake until " + java.time.LocalTime.ofInstant(it, Repository.zone) } ?: "Listening")
            .setOngoing(true)
            .build()
        ServiceCompat.startForeground(this, 7, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
        _live.value = SleepLive(Instant.now(), target, window)

        // Backstop: a real alarm at the target time.
        if (target != null) addWakeCountdown(target, "Wake up")

        job = scope.launch {
            val rate = 16000
            val bufSize = AudioRecord.getMinBufferSize(rate, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
            val rec = AudioRecord(MediaRecorder.AudioSource.MIC, rate, AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT, maxOf(bufSize, rate))
            rec.startRecording()
            val buf = ShortArray(rate)          // one second
            val seconds = mutableListOf<Double>()
            var floor = 1.0
            var minuteStart = Instant.now()
            try {
                while (isActive) {
                    var read = 0
                    while (read < buf.size && isActive) {
                        val n = rec.read(buf, read, buf.size - read)
                        if (n <= 0) break
                        read += n
                    }
                    var sum = 0.0
                    for (i in 0 until read) sum += buf[i].toDouble() * buf[i]
                    val rms = if (read > 0) sqrt(sum / read) else 0.0
                    floor = minOf(floor * 1.0005 + 0.01, maxOf(rms, 1.0))
                    seconds += rms / floor
                    if (seconds.size >= 60) {
                        val loud = seconds.map { it > 3.0 }
                        val activity = loud.count { it }.toDouble() / seconds.size
                        val minute = SleepMinute(minuteStart, activity, looksLikeSnoring(loud))
                        seconds.clear()
                        minuteStart = Instant.now()
                        onMinute(minute)
                    }
                }
            } finally {
                rec.stop()
                rec.release()
            }
        }
    }

    /** Snoring heuristic: 6+ loud onsets in the minute with fairly regular 2–7 s spacing. */
    private fun looksLikeSnoring(loud: List<Boolean>): Boolean {
        val onsets = loud.indices.filter { loud[it] && (it == 0 || !loud[it - 1]) }
        if (onsets.size < 6) return false
        val gaps = onsets.zipWithNext { a, b -> b - a }
        val regular = gaps.count { it in 2..7 }
        return regular >= gaps.size * 0.7
    }

    private fun onMinute(m: SleepMinute) {
        val s = _live.value ?: return
        val updated = s.copy(minutes = s.minutes + m)
        _live.value = updated
        val target = s.target ?: return
        if (s.smartWokeAt == null && SmartWake.shouldWake(updated.minutes, Instant.now(), target, s.window)) {
            // Light sleep inside the window: a short Zen build-up, then the alarm.
            val ring = SmartWake.ringTime(Instant.now(), target)
            _live.value = updated.copy(smartWokeAt = ring)
            Repository.update { st -> st.copy(countdowns = st.countdowns.filter { it.label != "Wake up" }) }
            addWakeCountdown(ring, "Wake up · light sleep", buildUpFrom = Instant.now())
        }
    }

    private fun addWakeCountdown(at: Instant, label: String, buildUpFrom: Instant = at.minusSeconds(1)) {
        Repository.update { st ->
            st.copy(countdowns = st.countdowns + ZenCountdown(label = label, start = buildUpFrom, end = at))
        }
    }

    private fun stopTracking() {
        job?.cancel()
        job = null
        _live.value?.let { s ->
            Repository.update { st ->
                st.copy(
                    nights = (listOf(SleepNight(s.start, Instant.now(), s.minutes, s.smartWokeAt)) + st.nights).take(30),
                    countdowns = st.countdowns.filter { !it.label.startsWith("Wake up") },
                )
            }
        }
        _live.value = null
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }

    companion object {
        const val ACTION_START = "com.willharrison.zenalarm.SLEEP_START"
        const val ACTION_STOP = "com.willharrison.zenalarm.SLEEP_STOP"
        const val EXTRA_TARGET = "target"
        const val EXTRA_WINDOW_MIN = "window"

        private val _live = MutableStateFlow<SleepLive?>(null)
        val live: StateFlow<SleepLive?> get() = _live

        fun start(context: Context, target: Instant?, windowMinutes: Long) {
            ContextCompat.startForegroundService(context, Intent(context, SleepService::class.java)
                .setAction(ACTION_START)
                .putExtra(EXTRA_TARGET, target?.toEpochMilli() ?: 0L)
                .putExtra(EXTRA_WINDOW_MIN, windowMinutes))
        }

        fun stop(context: Context) {
            context.startService(Intent(context, SleepService::class.java).setAction(ACTION_STOP))
        }
    }
}
