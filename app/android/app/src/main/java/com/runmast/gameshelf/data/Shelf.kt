package com.runmast.gameshelf.data

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.ui.graphics.Color
import kotlinx.serialization.json.Json
import java.io.File

/**
 * The five Game Shelf Originals. Each has an Android app of its own that keeps its results for Game Shelf. onPlay: the app
 * has a public Play Store page, so Play opens it when the app isn't installed; otherwise the game's website opens. Slate's
 * page isn't public yet (play.google.com says Not Found, 2026-12-13): set it to true once it is.
 */
data class Original(val id: String, val name: String, val icon: String, val color: Color, val web: String, val onPlay: Boolean) {
    /** The game's Android app. */
    val packageName get() = "com.runmast.$id"

    companion object {
        val all = listOf(
            Original("slate", "Slate", "🪨", Color(0.24f, 0.30f, 0.36f), "https://gameshelf.co/slate/", onPlay = false),
            Original("parity", "Parity", "🔢", Color(0.15f, 0.22f, 0.45f), "https://gameshelf.co/parity/", onPlay = true),
            Original("rungs", "Rungs", "🪜", Color(0.50f, 0.31f, 0.12f), "https://gameshelf.co/rungs/", onPlay = true),
            Original("quotle", "Quotle", "💬", Color(0.36f, 0.20f, 0.43f), "https://gameshelf.co/quotle/", onPlay = true),
            Original("wordboxing", "Word Boxing", "🥊", Color(0.48f, 0.13f, 0.17f), "https://gameshelf.co/wordboxing/", onPlay = true),
        )
        fun find(id: String) = all.firstOrNull { it.id == id }
        fun byPackage(pkg: String) = all.firstOrNull { it.packageName == pkg }
    }
}

/** What the shelf looks like for one game: enough to draw it anywhere, the widget included. */
data class ShelfGame(val id: String, val name: String, val icon: String, val color: Color, val url: String?) {
    val isOriginal get() = Original.find(id) != null

    companion object {
        private val palette = listOf(
            Color(0.18f, 0.35f, 0.19f), Color(0.35f, 0.29f, 0.10f), Color(0.12f, 0.30f, 0.38f),
            Color(0.38f, 0.16f, 0.30f), Color(0.25f, 0.25f, 0.40f), Color(0.40f, 0.22f, 0.14f),
        )
        /** A color for a game that isn't one of ours, steady across launches (the iPhone app's formula). */
        fun color(id: String): Color {
            var sum = 0
            for (c in id.codePoints()) sum = (sum * 31 + c) and 0xFFFF
            return palette[sum % palette.size]
        }
    }
}

/** Where Game Shelf keeps its files: the games' results as last read, and its own pasted results. */
object Folders {
    fun root(context: Context) = File(context.filesDir, "GameShelf")
    /** Each game's results file, as last read from the game (so a game's history stays if its app goes). */
    fun results(context: Context) = File(root(context), "results")
    fun pasted(context: Context) = File(root(context), "hub/pasted.json")
}

/** The player's choices. */
class ShelfSettings(context: Context) {
    val prefs: SharedPreferences = context.getSharedPreferences("shelf", Context.MODE_PRIVATE)

    var shelf: List<String>
        get() = prefs.getString("shelf", null)?.split(",")?.filter { it.isNotEmpty() } ?: defaultShelf
        set(v) = prefs.edit().putString("shelf", v.joinToString(",")).apply()

    /** How many games a day counts as a full day. 0 means the whole shelf. */
    var goal: Int
        get() = prefs.getInt("goal", 0)
        set(v) = prefs.edit().putInt("goal", v).apply()

    fun goalCount(shelfSize: Int) = if (goal > 0) goal else maxOf(1, shelfSize)

    var hapticsOn: Boolean
        get() = prefs.getBoolean("haptics", true)
        set(v) = prefs.edit().putBoolean("haptics", v).apply()
    var reminderOn: Boolean
        get() = prefs.getBoolean("reminder", false)
        set(v) = prefs.edit().putBoolean("reminder", v).apply()
    var reminderHour: Int
        get() = prefs.getInt("reminderHour", 19)
        set(v) = prefs.edit().putInt("reminderHour", v).apply()
    var reminderMinute: Int
        get() = prefs.getInt("reminderMinute", 30)
        set(v) = prefs.edit().putInt("reminderMinute", v).apply()
    /** Asked once, after the first result arrives from a game. Never at launch. */
    var reminderAsked: Boolean
        get() = prefs.getBoolean("reminderAsked", false)
        set(v) = prefs.edit().putBoolean("reminderAsked", v).apply()
    /** The one-time Play Games name card. */
    var nameAsked: Boolean
        get() = prefs.getBoolean("nameAsked", false)
        set(v) = prefs.edit().putBoolean("nameAsked", v).apply()
    var lastVisit: Long
        get() = prefs.getLong("lastVisit", 0)
        set(v) = prefs.edit().putLong("lastVisit", v).apply()
    /** Results already seen on Today, so only new ones light up. */
    fun seen(day: DayKey): Set<String> = prefs.getStringSet("seen-$day", emptySet()) ?: emptySet()
    fun setSeen(day: DayKey, ids: Set<String>) = prefs.edit().putStringSet("seen-$day", ids).apply()

    fun reset() = prefs.edit().clear().apply()

    companion object {
        val defaultShelf = listOf("slate", "parity", "rungs", "quotle", "wordboxing", "wordle", "connections", "strands")
    }
}

/** Results pasted into Game Shelf (Wordle and the other games without an app of ours). */
object PastedStore {
    private val json = Json { ignoreUnknownKeys = true; prettyPrint = true; explicitNulls = false }

    fun load(context: Context): List<ShelfResult> =
        runCatching { json.decodeFromString<List<ShelfResult>>(Folders.pasted(context).readText()) }.getOrDefault(emptyList())

    @Synchronized
    fun save(context: Context, list: List<ShelfResult>): Boolean = runCatching {
        val f = Folders.pasted(context)
        f.parentFile!!.mkdirs()
        val tmp = File(f.parentFile, f.name + ".tmp")
        tmp.writeText(json.encodeToString(list))
        tmp.renameTo(f)
    }.getOrDefault(false)

    /** Adds results, replacing any earlier paste of the same game on the same day. Returns how many were new. */
    fun add(context: Context, new: List<ShelfResult>): Int {
        val list = load(context).toMutableList()
        var added = 0
        for (r in new) {
            if (list.none { it.id == r.id }) added++
            list.removeAll { it.id == r.id }
            list.add(0, r)
        }
        save(context, list.take(2000))
        return added
    }

    fun remove(context: Context, r: ShelfResult) = save(context, load(context).filter { it.id != r.id })
}

/** Everything known, from the games' results and from pasting, with the numbers worked out from it. */
class ShelfHistory(all: List<ShelfResult>) {
    val results: List<ShelfResult>
    val byDay: Map<DayKey, List<ShelfResult>>

    init {
        // A game's own result wins over a paste of the same game, day and mode.
        val seen = HashSet<String>()
        results = all.sortedBy { if (it.source == "paste") 1 else 0 }.filter { seen.add(it.id) }
            .sortedWith(compareByDescending<ShelfResult> { it.day }.thenByDescending { it.gameId })
        byDay = results.groupBy { it.day }
    }

    fun on(day: DayKey) = byDay[day].orEmpty()
    fun forGame(game: String) = results.filter { it.gameId == game }
    fun gamesPlayed(day: DayKey) = on(day).map { it.gameId }.toSet()

    /** Days in a row with anything played, ending today (or yesterday, while today is still open). */
    fun shelfStreak(today: DayKey) = Streaks.current(byDay.keys, today)
    fun bestShelfStreak() = Streaks.best(byDay.keys)
    fun stats(game: String, today: DayKey) = GameStats(forGame(game), today)

    companion object {
        fun load(context: Context) = ShelfHistory(ResultsReader.results(Folders.results(context)) + PastedStore.load(context))
    }
}

object Streaks {
    /** The website's rule: playing counts (a loss too); a streak ends after a day with nothing. */
    fun current(days: Set<DayKey>, today: DayKey): Int {
        var day = if (today in days) today else today.adding(-1)
        var n = 0
        while (day in days) { n++; day = day.adding(-1) }
        return n
    }

    fun best(days: Set<DayKey>): Int {
        var best = 0; var run = 0; var previous: DayKey? = null
        for (d in days.sorted()) {
            run = if (previous?.adding(1) == d) run + 1 else 1
            best = maxOf(best, run)
            previous = d
        }
        return best
    }
}

/** One game's record. */
class GameStats(results: List<ShelfResult>, today: DayKey) {
    val played: Int
    val won: Int
    val current: Int
    val best: Int
    /** Tries to solve, for games that count them (1…max, then the misses). */
    val tries: Map<Int, Int>
    val misses: Int
    val maxTries: Int?

    init {
        val days = results.groupBy { it.day }
        played = days.size
        won = days.values.count { list -> list.any { it.won } }
        current = Streaks.current(days.keys, today)
        best = Streaks.best(days.keys)
        val counted = results.filter { it.attempts != null && it.maxAttempts != null }
        maxTries = counted.mapNotNull { it.maxAttempts }.maxOrNull()
        val t = HashMap<Int, Int>(); var m = 0
        for (r in counted) if (r.won && r.attempts != null) t[r.attempts] = (t[r.attempts] ?: 0) + 1 else m++
        tries = t; misses = m
    }

    val winPercent get() = if (played == 0) 0 else Math.round(won.toDouble() / played * 100).toInt()
}
