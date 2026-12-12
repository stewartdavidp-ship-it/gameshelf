package com.runmast.wordboxing.engine

import kotlinx.serialization.Serializable

/** How a finished match was played (the iPhone app's MatchKind). */
@Serializable
data class MatchKind(val type: Type, val level: Bot.Level? = null, val rated: Boolean = false) {
    enum class Type { computer, passPlay, online }

    val matchType get() = if (type == Type.online) "online" else "local"
    val label get() = when (type) {
        Type.computer -> "vs ${level?.label}"
        Type.passPlay -> "Pass & Play"
        Type.online -> "Online"
    }
    val isPassPlay get() = type == Type.passPlay

    companion object {
        fun computer(level: Bot.Level) = MatchKind(Type.computer, level)
        val passPlay = MatchKind(Type.passPlay)
        fun online(rated: Boolean) = MatchKind(Type.online, rated = rated)
    }
}

/** One finished match, from this phone's player's side (Pass & Play: from Red's side). */
@Serializable
data class MatchResult(
    val kind: MatchKind,
    val mode: Mode,
    val won: Boolean,
    val myWins: Int,
    val theirWins: Int,
    val opponent: String,
    val forfeit: Boolean = false,
    /** Rounds this player won by knocking out with only one letter of their word uncovered. */
    val oneLetterKO: Boolean = false,
    val code: String? = null,
    val date: Long = System.currentTimeMillis(),
) {
    val flawless get() = won && theirWins == 0
}

/**
 * The record kept on the phone. The win streak counts matches against the computer (and online, later), in a row; Pass & Play
 * doesn't touch it (both players are on this phone).
 */
@Serializable
data class Stats(
    val played: Int = 0,
    val wins: Int = 0,
    val losses: Int = 0,
    val streak: Int = 0,
    val bestStreak: Int = 0,
    val flawless: Int = 0,
    val passPlay: Int = 0,
    val onlineWins: Int = 0,
    val advancedWins: Int = 0,
    /** Wins against the computer, by level. */
    val beat: Map<String, Int> = emptyMap(),
    val recent: List<MatchResult> = emptyList(),
) {
    fun recording(r: MatchResult): Stats {
        val base = copy(played = played + 1, recent = (listOf(r) + recent).take(30))
        if (r.kind.isPassPlay) return base.copy(passPlay = passPlay + 1)
        if (!r.won) return base.copy(losses = losses + 1, streak = 0)
        val s = streak + 1
        return base.copy(
            wins = wins + 1, streak = s, bestStreak = maxOf(bestStreak, s),
            flawless = flawless + if (r.flawless) 1 else 0,
            advancedWins = advancedWins + if (r.mode == Mode.advanced) 1 else 0,
            onlineWins = onlineWins + if (r.kind.type == MatchKind.Type.online) 1 else 0,
            beat = if (r.kind.type == MatchKind.Type.computer && r.kind.level != null)
                beat + (r.kind.level.name to (beat[r.kind.level.name] ?: 0) + 1) else beat,
        )
    }
}
