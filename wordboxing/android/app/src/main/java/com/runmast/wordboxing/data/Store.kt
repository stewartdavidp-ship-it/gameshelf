package com.runmast.wordboxing.data

import android.content.Context
import android.content.SharedPreferences
import androidx.core.content.edit
import com.runmast.wordboxing.engine.Bot
import com.runmast.wordboxing.engine.Mode
import com.runmast.wordboxing.engine.Stats
import kotlinx.serialization.json.Json

/** What Word Boxing keeps on the phone: the record and the last choices made (as Store.swift). */
class Store(context: Context) {
    private val prefs: SharedPreferences = context.getSharedPreferences("wordboxing", Context.MODE_PRIVATE)

    var stats: Stats = get("stats") ?: Stats()
        set(v) { field = v; put("stats", v) }
    var level: Bot.Level
        get() = runCatching { Bot.Level.valueOf(prefs.getString("level", "rookie")!!) }.getOrDefault(Bot.Level.rookie)
        set(v) = prefs.edit { putString("level", v.name) }
    var mode: Mode
        get() = runCatching { Mode.valueOf(prefs.getString("mode", "beginner")!!) }.getOrDefault(Mode.beginner)
        set(v) = prefs.edit { putString("mode", v.name) }
    var redName: String
        get() = prefs.getString("redName", "Red") ?: "Red"
        set(v) = prefs.edit { putString("redName", v) }
    var blueName: String
        get() = prefs.getString("blueName", "Blue") ?: "Blue"
        set(v) = prefs.edit { putString("blueName", v) }
    var hapticsOn: Boolean
        get() = prefs.getBoolean("haptics", true)
        set(v) = prefs.edit { putBoolean("haptics", v) }
    /** The Play Games name card, shown once (as Slate's). */
    var nameAsked: Boolean
        get() = prefs.getBoolean("playGames.nameAsked", false)
        set(v) = prefs.edit { putBoolean("playGames.nameAsked", v) }

    /** Debug builds only: start from nothing (the tap test). */
    fun reset() = prefs.edit { clear() }.also { stats = Stats() }

    private inline fun <reified T> put(key: String, value: T) = prefs.edit { putString(key, json.encodeToString(value)) }
    private inline fun <reified T> get(key: String): T? =
        prefs.getString(key, null)?.let { runCatching { json.decodeFromString<T>(it) }.getOrNull() }

    companion object {
        val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    }
}
