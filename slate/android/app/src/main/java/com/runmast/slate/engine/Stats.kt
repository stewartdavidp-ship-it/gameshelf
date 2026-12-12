package com.runmast.slate.engine

import kotlinx.serialization.Serializable
import kotlin.math.roundToInt

/** Lifetime stats for the daily puzzle, the website's slateStats (updateStats) rules. */
@Serializable
data class Stats(
    var gamesPlayed: Int = 0,
    var gamesWon: Int = 0,
    var currentStreak: Int = 0,
    var maxStreak: Int = 0,
    var totalScore: Int = 0,
    var bestScore: Int? = null,
    var lastPlayedDate: String? = null,
    var ratingDistribution: MutableMap<String, Int> = Rating.keys.associateWith { 0 }.toMutableMap(),
    /** Every daily game's result by date. */
    var history: MutableMap<String, DayResult> = mutableMapOf(),
) {
    val winPercent: Int get() = if (gamesPlayed == 0) 0 else (gamesWon.toDouble() / gamesPlayed * 100).roundToInt()
    val averageScore: Double? get() = if (gamesWon == 0) null else totalScore.toDouble() / gamesWon

    /** Records today's finished daily game once. Replays the same day don't count, as on the website. */
    fun record(game: Game) {
        val today = game.day.toString()
        if (game.practice || lastPlayedDate == today) return
        gamesPlayed += 1
        if (game.won) {
            gamesWon += 1
            totalScore += game.score
            if (bestScore == null || game.score < bestScore!!) bestScore = game.score
            val key = Rating.of(game.score, game.mode).key
            ratingDistribution[key] = (ratingDistribution[key] ?: 0) + 1
            val last = lastPlayedDate?.let(DayKey::parse)
            currentStreak = if (last != null && last.daysTo(game.day) == 1) currentStreak + 1 else 1
            maxStreak = maxOf(maxStreak, currentStreak)
        } else {
            currentStreak = 0
        }
        lastPlayedDate = today
        history[today] = DayResult(game)
    }

    /** The streak as it stands today: a streak whose last win was before yesterday has already lapsed. */
    fun liveStreak(today: DayKey = DayKey.today()): Int {
        val last = lastPlayedDate?.let(DayKey::parse) ?: return 0
        return if (last.daysTo(today) <= 1) currentStreak else 0
    }
}

@Serializable
data class DayResult(
    val won: Boolean,
    val score: Int,
    val wordsCompleted: Int,
    val mode: Mode,
    val revealCount: Int,
    val penaltyCount: Int,
) {
    constructor(game: Game) : this(game.won, game.score, game.wordsCompleted, game.mode, game.revealCount, game.penaltyCount)
}

@Serializable
data class PracticeStats(
    var played: Int = 0,
    var won: Int = 0,
    var history: MutableMap<String, DayResult> = mutableMapOf(),
) {
    fun record(game: Game) {
        val d = game.day.toString()
        if (!game.practice || history.containsKey(d)) return
        played += 1
        if (game.won) won += 1
        history[d] = DayResult(game)
    }
}
