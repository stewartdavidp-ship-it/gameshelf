package com.runmast.quotle.data

import android.content.Context
import android.content.SharedPreferences
import androidx.core.content.edit
import com.runmast.quotle.engine.DayKey
import com.runmast.quotle.engine.Game
import com.runmast.quotle.engine.Mode
import com.runmast.quotle.engine.PracticeStats
import com.runmast.quotle.engine.Quills
import com.runmast.quotle.engine.Stats
import kotlinx.serialization.json.Json

/** What Quotle keeps on the phone: stats, quills, settings, the game in progress and today's finished game (as Store.swift). */
class Store(context: Context) {
    private val prefs: SharedPreferences = context.getSharedPreferences("quotle", Context.MODE_PRIVATE)

    var stats: Stats = get("stats") ?: Stats()
        set(v) { field = v; put("stats", v) }
    var practiceStats: PracticeStats = get("practiceStats") ?: PracticeStats()
        set(v) { field = v; put("practiceStats", v) }
    var mode: Mode
        get() = runCatching { Mode.valueOf(prefs.getString("mode", "easy")!!) }.getOrDefault(Mode.easy)
        set(v) = prefs.edit { putString("mode", v.name) }
    /** Quills (the website's tokens), spent on clues. */
    var quills: Int
        get() = prefs.getInt("quills", Quills.STARTING)
        set(v) = prefs.edit { putInt("quills", maxOf(0, v)) }
    var tutorialDone: Boolean
        get() = prefs.getBoolean("tutorialDone", false)
        set(v) = prefs.edit { putBoolean("tutorialDone", v) }
    var hapticsOn: Boolean
        get() = prefs.getBoolean("haptics", true)
        set(v) = prefs.edit { putBoolean("haptics", v) }
    var reminderOn: Boolean
        get() = prefs.getBoolean("reminder", false)
        set(v) = prefs.edit { putBoolean("reminder", v) }
    var reminderAsked: Boolean
        get() = prefs.getBoolean("reminderAsked", false)
        set(v) = prefs.edit { putBoolean("reminderAsked", v) }
    var reminderHour: Int
        get() = prefs.getInt("reminderHour", 8)
        set(v) = prefs.edit { putInt("reminderHour", v) }
    var reminderMinute: Int
        get() = prefs.getInt("reminderMinute", 0)
        set(v) = prefs.edit { putInt("reminderMinute", v) }
    /** The Play Games name card, shown once (as Slate). */
    var nameAsked: Boolean
        get() = prefs.getBoolean("playGames.nameAsked", false)
        set(v) = prefs.edit { putBoolean("playGames.nameAsked", v) }

    /** The daily game in progress, if it's for [day]. */
    fun gameInProgress(day: DayKey): Game? = get<Game>("gameInProgress")?.takeIf { it.day == day && !it.over && !it.practice }

    fun saveInProgress(game: Game?) {
        if (game != null && !game.practice && !game.over) put("gameInProgress", game) else prefs.edit { remove("gameInProgress") }
    }

    /** Today's finished daily game, kept so the app can show it again. */
    fun finishedGame(day: DayKey): Game? = get<Game>("todayGame")?.takeIf { it.day == day }

    fun saveFinished(game: Game) {
        if (game.practice) return
        put("todayGame", game)
        prefs.edit { remove("gameInProgress") }
    }

    fun playedToday() = stats.lastPlayedDate == DayKey.today().toString()

    /** Debug builds only: start from nothing (the tap test). */
    fun reset() = prefs.edit { clear() }.also { stats = Stats(); practiceStats = PracticeStats() }

    private inline fun <reified T> put(key: String, value: T) = prefs.edit { putString(key, json.encodeToString(value)) }
    private inline fun <reified T> get(key: String): T? =
        prefs.getString(key, null)?.let { runCatching { json.decodeFromString<T>(it) }.getOrNull() }

    companion object {
        val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    }
}
