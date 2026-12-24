package com.willharrison.zenalarm.alarm

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import com.willharrison.zenalarm.core.Planner
import com.willharrison.zenalarm.core.SmartWake
import com.willharrison.zenalarm.core.ZenCurve
import com.willharrison.zenalarm.data.AppState
import com.willharrison.zenalarm.data.Repository
import com.willharrison.zenalarm.ui.MainActivity
import java.time.Instant

enum class RingKind { ALARM, TIMER, ZEN, SNOOZE }

/**
 * Keeps AlarmManager in line with the app state. Only the *next* ring of each
 * alarm is scheduled (setAlarmClock); it is recomputed after every ring, boot,
 * clock change and edit, so skips and wake-up sets never run out.
 */
object Scheduler {
    private const val PREFS = "scheduler"
    private const val KEY_SCHEDULED = "scheduled"
    private const val CHIME_LOOKAHEAD_SEC = 48 * 3600L
    private const val MAX_CHIMES = 50

    private data class Item(val key: String, val at: Instant, val kind: RingKind, val label: String, val isChime: Boolean = false)

    fun syncAll(context: Context, s: AppState) {
        val am = context.getSystemService(AlarmManager::class.java)
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val now = Instant.now()
        val zone = Repository.zone
        val items = mutableListOf<Item>()

        for (a in s.alarms) {
            Planner.nextRing(a, now, zone)?.let { ring ->
                items += Item("alarm|${a.id}", ring.toInstant(), RingKind.ALARM, a.displayLabel)
                a.zen?.let { z ->
                    val start = ring.toInstant().minusSeconds(z.minutes * 60L)
                    ZenCurve.chimeTimes(start, ring.toInstant(), z.steepness).forEach { t ->
                        items += Item("chime|${t.toEpochMilli()}", t, RingKind.ZEN, a.displayLabel, isChime = true)
                    }
                }
            }
        }
        for (c in s.countdowns.filter { it.end.isAfter(now) }) {
            items += Item("zen|${c.id}", c.end, RingKind.ZEN, c.label.ifBlank { "Zen countdown" })
            c.chimes.forEach { t -> items += Item("chime|${t.toEpochMilli()}", t, RingKind.ZEN, c.label, isChime = true) }
        }
        for (t in s.timers.filter { it.pausedRemainingSec == null && it.endsAt.isAfter(now) }) {
            items += Item("timer|${t.id}", t.endsAt, RingKind.TIMER, t.label.ifBlank { "Timer" })
            t.chimes(now).forEach { at -> items += Item("chime|${at.toEpochMilli()}", at, RingKind.ZEN, t.label, isChime = true) }
        }
        for (sn in s.snoozes.filter { it.until.isAfter(now) }) {
            items += Item("snooze|${sn.key}", sn.until, RingKind.SNOOZE, sn.label)
        }

        val chimes = items.filter { it.isChime && it.at.isAfter(now) && it.at.epochSecond - now.epochSecond < CHIME_LOOKAHEAD_SEC }
            .sortedBy { it.at }.take(MAX_CHIMES)
        val rings = items.filter { !it.isChime }
        val wanted = rings + chimes

        // Cancel everything scheduled last time, then schedule the current set.
        prefs.getStringSet(KEY_SCHEDULED, emptySet())!!.forEach { key ->
            pending(context, key, isChime = key.startsWith("chime|"), kind = RingKind.ALARM, label = "", create = false)
                ?.let { am.cancel(it); it.cancel() }
        }
        for (item in wanted) {
            val pi = pending(context, item.key, item.isChime, item.kind, item.label, create = true)!!
            if (item.isChime) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, item.at.toEpochMilli(), pi)
            } else {
                val show = PendingIntent.getActivity(
                    context, 0, Intent(context, MainActivity::class.java),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                )
                am.setAlarmClock(AlarmManager.AlarmClockInfo(item.at.toEpochMilli(), show), pi)
            }
        }
        prefs.edit().putStringSet(KEY_SCHEDULED, wanted.map { it.key }.toSet()).apply()

        // Only the next bedtime reminder; the receiver sets the one after it.
        val bedtime = PendingIntent.getBroadcast(context, 0, Intent(context, BedtimeReceiver::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val next = SmartWake.bedtimeReminders(s.alarms, now, zone).firstOrNull()
        if (next == null) am.cancel(bedtime)
        else am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.toEpochMilli(), bedtime)
    }

    /** Forgets what is scheduled without cancelling it, so alarms the app can no longer read still ring. */
    fun keepScheduled(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().remove(KEY_SCHEDULED).apply()
    }

    private fun pending(
        context: Context, key: String, isChime: Boolean, kind: RingKind, label: String, create: Boolean,
    ): PendingIntent? {
        val cls = if (isChime) ChimeReceiver::class.java else AlarmReceiver::class.java
        val intent = Intent(context, cls)
            .setData(Uri.parse("zenalarm://ring/" + Uri.encode(key)))
            .putExtra(EXTRA_KEY, key)
            .putExtra(EXTRA_KIND, kind.name)
            .putExtra(EXTRA_LABEL, label)
        val flags = PendingIntent.FLAG_IMMUTABLE or
            (if (create) PendingIntent.FLAG_UPDATE_CURRENT else PendingIntent.FLAG_NO_CREATE)
        return PendingIntent.getBroadcast(context, 0, intent, flags)
    }

    const val EXTRA_KEY = "key"
    const val EXTRA_KIND = "kind"
    const val EXTRA_LABEL = "label"
}
