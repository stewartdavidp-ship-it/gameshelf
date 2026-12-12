package com.runmast.parity.services

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.runmast.parity.MainActivity
import com.runmast.parity.R
import com.runmast.parity.data.Store
import com.runmast.parity.engine.Daily
import com.runmast.parity.engine.DayKey
import com.runmast.parity.engine.Rules
import java.time.LocalDateTime
import java.time.ZoneId

/**
 * The daily "Parity is ready" reminder (Slate's decision 4). Set on the phone itself: no server, no push key. Only the next one
 * is scheduled; when it fires it skips a day already played, and schedules the one after. Asked after the first daily solve,
 * never at launch. Inexact (it may come a few minutes late): exact alarms need a permission Google keeps for alarm clocks.
 */
object Reminders {
    const val CHANNEL = "daily"
    private const val REQUEST = 4301

    fun createChannel(context: Context) {
        val nm = context.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL, "Daily reminder", NotificationManager.IMPORTANCE_DEFAULT)
            .apply { description = "Once a day, when the new Parity board is ready and you haven't played" })
    }

    fun canNotify(context: Context) = Build.VERSION.SDK_INT < 33 ||
        ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    /** Schedules the next reminder, or clears it when the reminder is off. */
    fun reschedule(context: Context, store: Store = Store(context), now: LocalDateTime = LocalDateTime.now()) {
        val am = context.getSystemService(AlarmManager::class.java)
        val pi = pending(context)
        am.cancel(pi)
        if (!store.reminderOn) return
        var fire = now.toLocalDate().atTime(store.reminderHour, store.reminderMinute)
        if (!fire.isAfter(now) || store.playedToday(DayKey.of(now.toLocalDate()))) fire = fire.plusDays(1)
        while (!fire.isAfter(now)) fire = fire.plusDays(1)
        val at = fire.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        am.setWindow(AlarmManager.RTC_WAKEUP, at, 10 * 60 * 1000L, pi)
    }

    private fun pending(context: Context) = PendingIntent.getBroadcast(
        context, REQUEST, Intent(context, ReminderReceiver::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

    /** The notification itself, unless today is already played. */
    fun show(context: Context, store: Store) {
        val today = DayKey.today()
        if (!store.reminderOn || store.playedToday(today) || !canNotify(context)) return
        val streak = store.stats.liveStreak(today)
        val open = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP), PendingIntent.FLAG_IMMUTABLE)
        val n = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle("Parity #${Daily.number(today)} is ready")
            .setContentText(if (streak > 0) "Your $streak-day streak is on the line. 🔥"
                else "Today’s Easy board is ${Daily.par(today, Rules.easy)} moves at best. Can you match par?")
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        try { NotificationManagerCompat.from(context).notify(1, n) } catch (_: SecurityException) {}
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val store = Store(context)
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || intent.action == Intent.ACTION_MY_PACKAGE_REPLACED ||
            intent.action == Intent.ACTION_TIMEZONE_CHANGED) {
            Reminders.reschedule(context, store)
            return
        }
        Reminders.show(context, store)
        Reminders.reschedule(context, store, LocalDateTime.now().plusMinutes(1))
    }
}
