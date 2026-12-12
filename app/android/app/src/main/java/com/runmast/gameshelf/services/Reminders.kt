package com.runmast.gameshelf.services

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
import com.runmast.gameshelf.MainActivity
import com.runmast.gameshelf.R
import com.runmast.gameshelf.data.CatalogSource
import com.runmast.gameshelf.data.DayKey
import com.runmast.gameshelf.data.GameApps
import com.runmast.gameshelf.data.Original
import com.runmast.gameshelf.data.ShelfHistory
import com.runmast.gameshelf.data.ShelfSettings
import java.time.LocalDateTime
import java.time.ZoneId

/**
 * The evening reminder: "Rungs and Word Boxing are still on today's shelf." Set on the phone itself: no server, no push key.
 * Only the next one is scheduled; when it fires it asks the games for their results, stays quiet when the shelf is done, and
 * names what's left. Asked after the first result arrives from a game, never at launch. Inexact (a few minutes late at most):
 * exact alarms need a permission Google keeps for alarm clocks.
 */
object Reminders {
    const val CHANNEL = "evening"
    private const val REQUEST = 4301

    fun createChannel(context: Context) {
        context.getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, "Evening reminder", NotificationManager.IMPORTANCE_DEFAULT)
                .apply { description = "Once a day, when something on your shelf is still unplayed" })
    }

    fun canNotify(context: Context) = Build.VERSION.SDK_INT < 33 ||
        ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    /** The text for today's reminder. `left` names what's unplayed. */
    fun message(left: List<String>, streak: Int): String {
        val s = if (streak > 1) " Your streak is $streak days." else ""
        return when (left.size) {
            0 -> "Today's games are ready.$s"
            1 -> "${left[0]} is still on today's shelf.$s"
            2 -> "${left[0]} and ${left[1]} are still on today's shelf.$s"
            else -> "${left.size} games are still on today's shelf.$s"
        }
    }

    /** Schedules the next reminder, or clears it when the reminder is off. */
    fun reschedule(context: Context, settings: ShelfSettings = ShelfSettings(context), shelfDone: Boolean = false,
                   now: LocalDateTime = LocalDateTime.now()) {
        val am = context.getSystemService(AlarmManager::class.java)
        val pi = pending(context)
        am.cancel(pi)
        if (!settings.reminderOn) return
        var fire = now.toLocalDate().atTime(settings.reminderHour, settings.reminderMinute)
        if (!fire.isAfter(now) || shelfDone) fire = fire.plusDays(1)
        while (!fire.isAfter(now)) fire = fire.plusDays(1)
        am.setWindow(AlarmManager.RTC_WAKEUP, fire.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli(), 10 * 60 * 1000L, pi)
    }

    private fun pending(context: Context) = PendingIntent.getBroadcast(
        context, REQUEST, Intent(context, ReminderReceiver::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

    /** The notification itself, unless today's shelf is done. Blocking (asks the games): from a receiver's background work. */
    fun show(context: Context) {
        val settings = ShelfSettings(context)
        if (!settings.reminderOn || !canNotify(context)) return
        GameApps.refresh(context)
        val history = ShelfHistory.load(context)
        val today = DayKey.today()
        val shelf = settings.shelf
        val played = history.gamesPlayed(today)
        val done = shelf.count { it in played }
        if (shelf.isEmpty() || done >= settings.goalCount(shelf.size)) return
        val catalog = CatalogSource.offline(context)
        fun name(id: String) = Original.find(id)?.name ?: catalog.firstOrNull { it.id == id }?.name ?: id.replaceFirstChar(Char::uppercase)
        val open = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP), PendingIntent.FLAG_IMMUTABLE)
        val n = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle("Game Shelf")
            .setContentText(message(shelf.filter { it !in played }.map(::name), history.shelfStreak(today)))
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        try { NotificationManagerCompat.from(context).notify(1, n) } catch (_: SecurityException) {}
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || intent.action == Intent.ACTION_MY_PACKAGE_REPLACED ||
            intent.action == Intent.ACTION_TIMEZONE_CHANGED) {
            Reminders.reschedule(context)
            return
        }
        val done = goAsync()
        Thread {
            try {
                Reminders.show(context)
                Reminders.reschedule(context, now = LocalDateTime.now().plusMinutes(1))
            } finally { done.finish() }
        }.start()
    }
}
