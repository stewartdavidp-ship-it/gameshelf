package com.runmast.slate.data

import android.content.Context
import android.content.SharedPreferences
import androidx.core.content.edit
import com.runmast.slate.engine.DayKey
import com.runmast.slate.engine.Game
import com.runmast.slate.engine.Mode
import com.runmast.slate.engine.PracticeStats
import com.runmast.slate.engine.Stats
import kotlinx.serialization.json.Json

/** What Slate keeps on the phone: stats, settings, the game in progress and today's finished game (as Store.swift). */
class Store(context: Context) {
    private val prefs: SharedPreferences = context.getSharedPreferences("slate", Context.MODE_PRIVATE)

    var stats: Stats = get("stats") ?: Stats()
        set(v) { field = v; put("stats", v) }
    var practiceStats: PracticeStats = get("practiceStats") ?: PracticeStats()
        set(v) { field = v; put("practiceStats", v) }
    var mode: Mode
        get() = runCatching { Mode.valueOf(prefs.getString("mode", "easy")!!) }.getOrDefault(Mode.easy)
        set(v) = prefs.edit { putString("mode", v.name) }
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
    /** The Play Games name card, shown once (decision 3, 2026-12-09). */
    var nameAsked: Boolean
        get() = prefs.getBoolean("playGames.nameAsked", false)
        set(v) = prefs.edit { putBoolean("playGames.nameAsked", v) }

    /** The daily game in progress, if it's for [day]. */
    fun gameInProgress(day: DayKey): Game? =
        get<Game>("gameInProgress")?.takeIf { it.day == day && !it.over && !it.practice }

    fun saveInProgress(game: Game?) {
        if (game != null && !game.practice && !game.over) put("gameInProgress", game) else prefs.edit { remove("gameInProgress") }
    }

    /** Today's finished daily game, kept so the app can show the board again. */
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
