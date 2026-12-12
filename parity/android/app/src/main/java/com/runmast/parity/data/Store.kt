package com.runmast.parity.data

import android.content.Context
import android.content.SharedPreferences
import androidx.core.content.edit
import com.runmast.parity.engine.DayKey
import com.runmast.parity.engine.Game
import com.runmast.parity.engine.Level
import com.runmast.parity.engine.Rules
import com.runmast.parity.engine.Stats
import kotlinx.serialization.json.Json

/** What Parity keeps on the phone: the record, the level, settings, the board in progress and today's finished boards (Store.swift). */
class Store(context: Context) {
    private val prefs: SharedPreferences = context.getSharedPreferences("parity", Context.MODE_PRIVATE)

    var stats: Stats = get("stats") ?: Stats()
        set(v) { field = v; put("stats", v) }
    /** New players start on Starter, as on the website. */
    var level: Level
        get() = runCatching { Level.valueOf(prefs.getString("level", "starter")!!) }.getOrDefault(Level.starter)
        set(v) = prefs.edit { putString("level", v.name) }
    /** Free play's board length (the website's slider, 3 to the level's longest). */
    var freeTarget: Int
        get() = prefs.getInt("freeTarget", 25)
        set(v) = prefs.edit { putInt("freeTarget", v) }
    var lessonsDone: Boolean
        get() = prefs.getBoolean("lessonsDone", false)
        set(v) = prefs.edit { putBoolean("lessonsDone", v) }
    var hapticsOn: Boolean
        get() = prefs.getBoolean("haptics", true)
        set(v) = prefs.edit { putBoolean("haptics", v) }
    var reminderOn: Boolean
        get() = prefs.getBoolean("reminder", false)
        set(v) = prefs.edit { putBoolean("reminder", v) }
    /** Whether the player has been asked about the reminder once (after their first daily solve). */
    var reminderAsked: Boolean
        get() = prefs.getBoolean("reminderAsked", false)
        set(v) = prefs.edit { putBoolean("reminderAsked", v) }
    var reminderHour: Int
        get() = prefs.getInt("reminderHour", 8)
        set(v) = prefs.edit { putInt("reminderHour", v) }
    var reminderMinute: Int
        get() = prefs.getInt("reminderMinute", 0)
        set(v) = prefs.edit { putInt("reminderMinute", v) }
    /** The Play Games name card, shown once. */
    var nameAsked: Boolean
        get() = prefs.getBoolean("playGames.nameAsked", false)
        set(v) = prefs.edit { putBoolean("playGames.nameAsked", v) }

    /** The board in progress, if there is one worth resuming (a daily only on its own day). */
    fun gameInProgress(today: DayKey): Game? {
        val g = get<Game>("game") ?: return null
        if (g.over || g.kind.isLesson) return null
        val d = g.kind.day
        if (d != null && d != today) return null
        return g
    }

    fun saveInProgress(game: Game?) {
        if (game != null && !game.over && !game.kind.isLesson) put("game", game) else prefs.edit { remove("game") }
    }

    /** Today's finished daily board for these rules, kept so the result can be shown again. */
    fun finishedDaily(day: DayKey, rules: Rules): Game? = get<Game>("daily.${rules.name}")?.takeIf { it.kind.day == day }

    fun saveFinishedDaily(game: Game) {
        if (!game.kind.isDaily || !game.over) return
        put("daily.${game.rules.name}", game)
    }

    fun playedToday(today: DayKey = DayKey.today()) = stats.playedDaily(today)

    /** Debug builds only: start from nothing (the tap test). */
    fun reset() { prefs.edit(commit = true) { clear() }; stats = Stats() }

    private inline fun <reified T> put(key: String, value: T) = prefs.edit { putString(key, json.encodeToString(value)) }
    private inline fun <reified T> get(key: String): T? =
        prefs.getString(key, null)?.let { runCatching { json.decodeFromString<T>(it) }.getOrNull() }

    companion object {
        val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    }
}
