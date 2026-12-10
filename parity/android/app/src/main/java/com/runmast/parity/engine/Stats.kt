package com.runmast.parity.engine

import kotlinx.serialization.Serializable

/**
 * Lifetime record and level progress: the website's save.stats and its level counters, with one fix. The website's streak
 * adds one for every daily solved on a new day and never resets; here it counts days in a row. The iPhone app's Stats.swift.
 */
@Serializable
data class Stats(
    val played: Int = 0,
    val solved: Int = 0,
    val perfect: Int = 0,
    val streak: Int = 0,
    val maxStreak: Int = 0,
    /** The last day a daily board was solved. */
    val lastDaily: String? = null,
    /** Finished boards by how far over par: par, 1-2, 3-5, 6+, shown. */
    val dist: Map<String, Int> = emptyMap(),
    /** Daily results, keyed "date|easy" or "date|hard". */
    val history: Map<String, DayResult> = emptyMap(),
    // Level progress (the website's starterStep, starterSolves, easySolves and the two snoozes).
    val starterStep: Int = 0,
    val starterSolves: Int = 0,
    val snoozeStarter: Int = 0,
    val easySolves: Int = 0,
    val snoozeEasy: Int = 0,
) {
    val starterDone get() = starterStep >= Level.starterLadder.size

    fun result(day: DayKey, rules: Rules) = history[key(day, rules)]

    /** Counts a finished board once. [level] is the level it was played at. */
    fun record(game: Game, level: Level): Stats {
        var s = copy(dist = dist + (game.distRow to (dist[game.distRow] ?: 0) + 1))
        val day = game.kind.day
        if (!game.won) {
            if (day != null) s = s.copy(history = s.history + (key(day, game.rules) to DayResult.of(game)))
            return s
        }
        s = s.copy(solved = s.solved + 1, perfect = s.perfect + if (game.overPar == 0) 1 else 0)
        if (day != null) {
            s = s.copy(history = s.history + (key(day, game.rules) to DayResult.of(game)))
            val last = s.lastDaily?.let(DayKey::parse)
            if (last != day) {
                val streak = if (last != null && last.daysTo(day) == 1) s.streak + 1 else 1
                s = s.copy(streak = streak, maxStreak = maxOf(s.maxStreak, streak), lastDaily = day.toString())
            }
        }
        when (game.kind) {
            is Kind.Starter -> s = s.copy(starterSolves = s.starterSolves + 1,
                starterStep = if (s.starterStep < Level.starterLadder.size) s.starterStep + 1 else s.starterStep)
            is Kind.Daily, Kind.Free -> if (level == Level.easy && game.rules == Rules.easy) s = s.copy(easySolves = s.easySolves + 1)
            is Kind.Lesson -> {}
        }
        return s
    }

    /** The streak as it stands today: one whose last solve was before yesterday has lapsed. */
    fun liveStreak(today: DayKey = DayKey.today()): Int {
        val last = lastDaily?.let(DayKey::parse) ?: return 0
        return if (last.daysTo(today) <= 1) streak else 0
    }

    fun playedDaily(day: DayKey) = Rules.entries.any { history[key(day, it)] != null }

    /** A nudge up, never a push (the website's suggestion()). */
    fun suggestion(after: Game, level: Level): Suggestion? {
        if (level == Level.starter && after.kind.isStarter && starterDone && starterSolves >= snoozeStarter) {
            return Suggestion(Level.easy, "You’ve got the moves. Ready for the daily board?", "Try today’s Easy board", "More practice")
        }
        if (level == Level.easy && after.rules == Rules.easy && !after.kind.isStarter && easySolves >= EASY_TO_HARD && easySolves >= snoozeEasy) {
            return Suggestion(Level.hard, "That’s $easySolves Easy boards solved. Ready for Hard? Same tiles, but the 5 can’t jump home.",
                "Try Hard", "Not yet")
        }
        return null
    }

    fun snooze(s: Suggestion) =
        if (s.to == Level.easy) copy(snoozeStarter = starterSolves + 3) else copy(snoozeEasy = easySolves + SNOOZE)

    companion object {
        val distRows = listOf("par" to "Par", "1-2" to "+1–2", "3-5" to "+3–5", "6+" to "+6 or more", "shown" to "Shown")
        const val EASY_TO_HARD = 5
        const val SNOOZE = 5
        fun key(day: DayKey, rules: Rules) = "$day|${rules.name}"
    }
}

data class Suggestion(val to: Level, val text: String, val yes: String, val no: String)

@Serializable
data class DayResult(val won: Boolean, val moves: Int, val par: Int, val hints: Int) {
    companion object {
        fun of(g: Game) = DayResult(g.won, g.moves, g.par, g.hintsUsed)
    }
}
