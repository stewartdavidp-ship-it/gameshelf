package com.runmast.rungs.engine

import kotlinx.serialization.Serializable
import kotlin.math.roundToInt

/** Lifetime stats for the daily puzzle, the website's rungsStats (updateStats) rules, as Stats.swift. */
@Serializable
data class Stats(
    var gamesPlayed: Int = 0,
    var gamesWon: Int = 0,
    var currentStreak: Int = 0,
    var maxStreak: Int = 0,
    var totalAttempts: Int = 0,
    var lastPlayedDate: String? = null,
    /** How many games were won in 1, 2, 3 or 4 tries, and lost ("X"). */
    var dist: MutableMap<String, Int> = ROWS.associateWith { 0 }.toMutableMap(),
    /** Every daily game's result by date, for the Past climbs calendar. */
    var history: MutableMap<String, DayResult> = mutableMapOf(),
    /** The puzzle kinds the player has climbed, for the "All six kinds" achievement. */
    var kindsClimbed: MutableList<String> = mutableListOf(),
) {
    val winPercent: Int get() = if (gamesPlayed == 0) 0 else (gamesWon.toDouble() / gamesPlayed * 100).roundToInt()
    val averageTries: Double? get() = if (gamesWon == 0) null else totalAttempts.toDouble() / gamesWon

    /** Records a finished daily game once. A second finish on the same day doesn't count, as on the website. */
    fun record(game: Game) {
        val today = game.day.toString()
        if (!game.counts || !game.over || lastPlayedDate == today) return
        gamesPlayed += 1
        val row = if (game.won) "${game.tries}" else "X"
        dist[row] = (dist[row] ?: 0) + 1
        if (game.won) {
            gamesWon += 1
            totalAttempts += game.tries
            val last = lastPlayedDate?.let(DayKey::parse)
            currentStreak = if (last != null && last.daysTo(game.day) == 1) currentStreak + 1 else 1
            maxStreak = maxOf(maxStreak, currentStreak)
            val k = game.puzzle.kindValue.name
            if (k !in kindsClimbed) kindsClimbed.add(k)
        } else {
            currentStreak = 0
        }
        lastPlayedDate = today
        history[today] = DayResult(game)
    }

    /** The streak as it stands today: one whose last win was before yesterday has already lapsed. */
    fun liveStreak(today: DayKey = DayKey.today()): Int {
        val last = lastPlayedDate?.let(DayKey::parse) ?: return 0
        return if (last.daysTo(today) <= 1) currentStreak else 0
    }

    companion object { val ROWS = listOf("1", "2", "3", "4", "X") }
}

@Serializable
data class DayResult(val won: Boolean, val tries: Int, val help: Boolean, val puzzleNumber: Int) {
    constructor(game: Game) : this(game.won, game.tries, game.usedHelp, game.puzzleNumber)
}

/** Past puzzles played for practice: never in the streak, the stats or Play Games (the website's rungsPracticeStats). */
@Serializable
data class PracticeStats(
    var played: Int = 0,
    var won: Int = 0,
    var history: MutableMap<String, DayResult> = mutableMapOf(),
) {
    fun record(game: Game) {
        val d = game.day.toString()
        if (!game.practice || !game.over || history.containsKey(d)) return
        played += 1
        if (game.won) won += 1
        history[d] = DayResult(game)
    }
}

/** What a finished daily game earns in Play Games, as achievement keys and steps (the iPhone app's GameCenter.earned). */
object Earned {
    enum class Achievement { first_climb, first_try, named_ladder, hard_climb, all_kinds, last_try, streak_7, streak_30 }

    /** Each achievement with how far along it is (0–100). */
    fun of(game: Game, stats: Stats): List<Pair<Achievement, Int>> {
        val list = mutableListOf<Pair<Achievement, Int>>()
        if (game.won) {
            list += Achievement.first_climb to 100
            if (game.perfect) list += Achievement.first_try to 100
            if (game.puzzle.difficulty == "hard") list += Achievement.hard_climb to 100
            if (game.tries == Rungs.MAX_ATTEMPTS) list += Achievement.last_try to 100
        }
        if (game.ladderFound) list += Achievement.named_ladder to 100
        val kinds = stats.kindsClimbed.size * 100 / Kind.entries.size
        if (kinds > 0) list += Achievement.all_kinds to minOf(100, kinds)
        for ((a, n) in listOf(Achievement.streak_7 to 7, Achievement.streak_30 to 30)) {
            if (stats.currentStreak > 0) list += a to minOf(100, stats.currentStreak * 100 / n)
        }
        return list
    }
}
