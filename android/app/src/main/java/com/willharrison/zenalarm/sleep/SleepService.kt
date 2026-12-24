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
import com.willharrison.zenalarm.core.SmartWakePlan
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
import java.time.Instant
import kotlin.math.sqrt

data class SleepLive(
    val start: Instant,
    val plan: SmartWakePlan?,       // what smart wake is waiting for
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
            ACTION_START -> start(planFor(intent.getStringExtra(EXTRA_PLAN)))
            ACTION_STOP -> stopTracking()
        }
        return START_STICKY
    }

    @SuppressLint("MissingPermission")   // checked by the UI before starting
    private fun start(plan: SmartWakePlan?) {
        if (job != null) return
        val notification = NotificationCompat.Builder(this, ZenApp.CHANNEL_SLEEP)
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle("Sleep tracking")
            .setContentText(plan?.let { "Smart wake until " + java.time.LocalTime.ofInstant(it.first, Repository.zone) } ?: "Listening")
            .setOngoing(true)
            .build()
        ServiceCompat.startForeground(this, 7, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
        _live.value = SleepLive(Instant.now(), plan)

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
        val now = Instant.now()
        // Follow alarms that were moved or turned off since. Once the first one rings, smart wake is over.
        val plan = s.plan?.let { if (now.isBefore(it.first)) planFor(it.id.toString()) else it }
        val updated = s.copy(minutes = s.minutes + m, plan = plan)
        _live.value = updated
        if (plan == null || s.smartWokeAt != null || !SmartWake.shouldWake(updated.minutes, now, plan.first, plan.window)) return
        // Light sleep inside the window: a short Zen build-up, then an early alarm. The alarms themselves stay as they're set.
        val ring = SmartWake.ringTime(now, plan.first)
        _live.value = updated.copy(smartWokeAt = ring)
        if (ring.isBefore(plan.first)) Repository.update { st ->
            st.copy(countdowns = st.countdowns + ZenCountdown(label = "Wake up · light sleep", start = now, end = ring))
        }
    }

    private fun planFor(id: String?) =
        SmartWake.plans(Repository.state.value.alarms, Instant.now(), Repository.zone).firstOrNull { it.id.toString() == id }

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
        const val EXTRA_PLAN = "plan"

        private val _live = MutableStateFlow<SleepLive?>(null)
        val live: StateFlow<SleepLive?> get() = _live

        fun start(context: Context, plan: SmartWakePlan?) {
            ContextCompat.startForegroundService(context, Intent(context, SleepService::class.java)
                .setAction(ACTION_START)
                .putExtra(EXTRA_PLAN, plan?.id?.toString()))
        }

        fun stop(context: Context) {
            context.startService(Intent(context, SleepService::class.java).setAction(ACTION_STOP))
        }
    }
}
