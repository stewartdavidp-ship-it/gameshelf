package com.runmast.rungs.data

import com.runmast.rungs.engine.Game
import com.runmast.rungs.engine.Rungs
import com.runmast.rungs.engine.Stats
import kotlinx.serialization.EncodeDefault
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter

/**
 * One finished daily game, in the website's Game Shelf payload shape (rungs/index.html: reportToGameShelf and _buildPayload)
 * plus `source`, so one reader handles the website, the iPhone app and this app alike. The iPhone app's is ShelfStore.swift.
 */
@OptIn(ExperimentalSerializationApi::class)
@Serializable
data class ShelfPayload(
    @EncodeDefault val gameId: String = "rungs",
    @EncodeDefault val gameName: String = "Rungs",
    @EncodeDefault val gameIcon: String = "🪜",
    /** The website sends "rungs.game" here (its init config), so the apps do too. */
    @EncodeDefault val gameUrl: String = "rungs.game",
    val gameVersion: String,
    @EncodeDefault val source: String = "android-app",
    val timestamp: String,
    val date: String,
    /**
     * The website's puzzleId is the UTC date (`new Date().toISOString().split('T')[0]`), which can be tomorrow's date in the
     * evening in the Americas. Kept the same so Game Shelf sees one result per game whichever sent it.
     */
    val puzzleId: String,
    val puzzleNumber: Int,
    val result: Result,
    val streak: Streak,
    val meta: Meta,
    val grid: String,
    val scoreLine: String,
    val shareText: String,
) {
    @Serializable
    data class Result(
        val won: Boolean, val score: Int? = null, val attempts: Int?, val maxAttempts: Int?,
        val hintsUsed: Int = 0, val gaveUp: Boolean = false, val perfect: Boolean,
    )
    @Serializable data class Streak(val current: Int, val max: Int)
    @Serializable
    data class Meta(
        val difficulty: String? = null, val mode: String? = null, val category: String? = null,
        val ladderHint: Boolean, val hint: Boolean, val stackName: String,
    )

    companion object {
        private val iso = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'").withZone(ZoneOffset.UTC)

        fun of(game: Game, stats: Stats, version: String, now: Instant = Instant.now()) = ShelfPayload(
            gameVersion = version,
            timestamp = iso.format(now),
            date = game.day.toString(),
            puzzleId = now.atZone(ZoneOffset.UTC).toLocalDate().toString(),
            puzzleNumber = game.puzzleNumber,
            result = Result(won = game.won, attempts = game.tries, maxAttempts = Rungs.MAX_ATTEMPTS, perfect = game.perfect),
            streak = Streak(stats.currentStreak, stats.maxStreak),
            meta = Meta(difficulty = game.puzzle.difficulty, ladderHint = game.ladderFound, hint = game.hintUsed,
                        stackName = game.puzzle.stackName),
            grid = game.grid,
            scoreLine = game.scoreLine(stats.currentStreak),
            shareText = game.shareText(stats.currentStreak),
        )
    }
}
