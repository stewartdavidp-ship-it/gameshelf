package com.runmast.slate.data

import com.runmast.slate.engine.Game
import com.runmast.slate.engine.Slate
import com.runmast.slate.engine.Stats
import kotlinx.serialization.EncodeDefault
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.Serializable
import java.time.Instant

/**
 * One finished daily game, in the website's Game Shelf payload shape (slate/index.html: _buildPayload) plus `source`, so one
 * reader handles the website, the iPhone app and this app alike. The iPhone app's is ShelfStore.swift.
 */
@OptIn(ExperimentalSerializationApi::class)
@Serializable
data class ShelfPayload(
    @EncodeDefault val gameId: String = "slate",
    @EncodeDefault val gameName: String = "Slate",
    @EncodeDefault val gameIcon: String = "🪨",
    @EncodeDefault val gameUrl: String = Slate.GAME_URL,
    val gameVersion: String,
    @EncodeDefault val source: String = "android-app",
    val timestamp: String,
    val date: String,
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
        val won: Boolean, val score: Int?, val attempts: Int? = null, val maxAttempts: Int? = null,
        val hintsUsed: Int = 0, val gaveUp: Boolean = false, val perfect: Boolean,
    )
    @Serializable data class Streak(val current: Int, val max: Int)
    @Serializable
    data class Meta(
        val difficulty: String? = null, val mode: String, val category: String? = null,
        val consonantCount: Int, val wordsCompleted: Int, val rating: String,
    )

    companion object {
        fun of(game: Game, stats: Stats, version: String, now: Instant = Instant.now()) = ShelfPayload(
            gameVersion = version,
            timestamp = now.toString(),
            date = game.day.toString(),
            puzzleId = game.day.toString(),
            puzzleNumber = game.puzzleNumber,
            result = Result(won = game.won, score = game.score, perfect = game.won && game.score == 0),
            streak = Streak(stats.currentStreak, stats.maxStreak),
            meta = Meta(mode = game.mode.name, consonantCount = game.consonantCount, wordsCompleted = game.wordsCompleted,
                        rating = game.rating?.emoji ?: "💀"),
            grid = game.emojiGrid,
            scoreLine = game.scoreLine,
            shareText = game.shareText(stats.currentStreak),
        )
    }
}
