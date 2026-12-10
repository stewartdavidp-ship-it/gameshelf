package com.runmast.quotle.engine

import kotlinx.serialization.Serializable
import kotlin.math.roundToInt

/** Lifetime stats for the daily quote, the website's quotleStats rules (endGame), plus each day's result. As Stats.swift. */
@Serializable
data class Stats(
    var gamesPlayed: Int = 0,
    var gamesWon: Int = 0,
    var currentStreak: Int = 0,
    var maxStreak: Int = 0,
    /** Wins by tries used, "1" to "4" (the website's guessDistribution). */
    val guessDistribution: MutableMap<String, Int> = mutableMapOf("1" to 0, "2" to 0, "3" to 0, "4" to 0),
    var lastPlayedDate: String? = null,
    var hardModeWins: Int = 0,
    val categoryWins: MutableMap<String, Int> = mutableMapOf(),
    val periodWins: MutableMap<String, Int> = mutableMapOf(),
    var mixupsSpotted: Int = 0,
    val history: MutableMap<String, DayResult> = mutableMapOf(),
) {
    val winPercent get() = if (gamesPlayed == 0) 0 else (gamesWon.toDouble() / gamesPlayed * 100).roundToInt()
    val firstTryWins get() = guessDistribution["1"] ?: 0

    /** Records a finished daily game once; a second finish on the same day doesn't count, as on the website. */
    fun record(game: Game) {
        val today = game.day.toString()
        if (game.practice || lastPlayedDate == today) return
        gamesPlayed++
        if (game.won) {
            gamesWon++
            guessDistribution["${game.attempts}"] = (guessDistribution["${game.attempts}"] ?: 0) + 1
            val last = lastPlayedDate?.let(DayKey::parse)
            currentStreak = if (last != null && last.daysTo(game.day) == 1) currentStreak + 1 else 1
            maxStreak = maxOf(maxStreak, currentStreak)
            if (game.mode == Mode.hard) hardModeWins++
            categoryWins[game.quote.category] = (categoryWins[game.quote.category] ?: 0) + 1
            periodWins[game.quote.period] = (periodWins[game.quote.period] ?: 0) + 1
        } else {
            currentStreak = 0
        }
        if (game.mixupsSpotted.isNotEmpty()) mixupsSpotted++
        lastPlayedDate = today
        history[today] = DayResult.of(game)
    }

    /** The streak as it stands today: one whose last game was before yesterday has already lapsed. */
    fun liveStreak(today: DayKey = DayKey.today()): Int {
        val last = lastPlayedDate?.let(DayKey::parse) ?: return 0
        return if (last.daysTo(today) <= 1) currentStreak else 0
    }
}

@Serializable
data class DayResult(val won: Boolean, val attempts: Int, val gaveUp: Boolean, val mode: Mode, val quoteNumber: Int, val author: String) {
    companion object {
        fun of(g: Game) = DayResult(g.won, g.attempts, g.gaveUp, g.mode, g.quote.number, g.quote.name)
    }
}

@Serializable
data class PracticeStats(var played: Int = 0, var won: Int = 0, val history: MutableMap<String, DayResult> = mutableMapOf()) {
    fun record(game: Game) {
        val d = game.day.toString()
        if (!game.practice || d in history) return
        played++
        if (game.won) won++
        history[d] = DayResult.of(game)
    }
}

/** Quills, the website's tokens: start with 3, earn them by winning the daily game, spend them on clues. */
object Quills {
    const val STARTING = 3

    /** The website's reward: 3 for a first-try win, 2 for a second, 1 after that, and 1 more on a 7-day streak. */
    fun reward(game: Game, streak: Int): Int {
        if (!game.won || game.practice) return 0
        val base = if (game.attempts == 1) 3 else if (game.attempts <= 2) 2 else 1
        return base + if (streak >= 7) 1 else 0
    }
}

/** The eras in time order, for the list of people and its index rail, as Theme.swift. */
object Eras {
    val all = listOf("Ancient", "1200s", "1300s", "1400s", "1500s", "1600s", "1700s", "1800s", "1900s", "2000s")
    fun label(period: String) = if (period == "Ancient") "Ancient times" else "The $period"
    fun short(period: String) = if (period == "Ancient") "ANC" else period.take(4)
    /** How many different eras a win in each of earns "Every Era". */
    const val GOAL = 6
}
