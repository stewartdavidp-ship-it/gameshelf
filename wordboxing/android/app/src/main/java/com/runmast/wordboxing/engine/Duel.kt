package com.runmast.wordboxing.engine

/** One corner of a match. */
class Side(var name: String) {
    /** This round's secret word ("" until picked). */
    var word = ""
    /** Advanced mode: the three words, one per round. */
    var plan: List<String> = emptyList()
    /** What this corner has uncovered in the OTHER corner's word, by position. */
    var revealed = BooleanArray(Rules.LENGTH)
    /** Letters this corner has guessed this round, in order. */
    val guessed = mutableListOf<Char>()
    var wins = 0
}

/** How a round ended. */
enum class RoundEnd { solved, wrongSolve, forfeit }

sealed interface Phase {
    /** Words are being picked: one or both corners still need theirs. */
    data object Picking : Phase
    data object Fight : Phase
    data class RoundOver(val winner: Corner, val how: RoundEnd) : Phase
    data class MatchOver(val winner: Corner, val how: RoundEnd) : Phase
}

/**
 * A whole match played on this phone (against the computer, or Pass & Play): best of three rounds. Corner-based, like the
 * website's Firebase game, so the same rules serve every way to play. No UI. The iPhone app's is Duel.swift.
 */
class Duel(val mode: Mode, red: String, blue: String) {
    var round = 1; private set
    val red = Side(red)
    val blue = Side(blue)
    var phase: Phase = Phase.Picking; private set
    /** Whose swing it is during a fight. */
    var turn = Corner.red

    operator fun get(c: Corner) = if (c == Corner.red) red else blue

    val over get() = phase is Phase.MatchOver
    val winner: Corner? get() = when (val p = phase) {
        is Phase.MatchOver -> p.winner
        is Phase.RoundOver -> p.winner
        else -> null
    }
    val guessCount get() = red.guessed.size + blue.guessed.size

    fun needsWord(c: Corner): Boolean {
        if (phase != Phase.Picking) return false
        return if (mode == Mode.advanced && round == 1) this[c].plan.size < 3 else this[c].word.isEmpty()
    }

    // Picking

    /** Beginner: a corner's word for this round. Returns false if it isn't a word or is a blocked word. */
    fun pick(c: Corner, word: String): Boolean {
        val w = word.uppercase()
        if (phase != Phase.Picking || !Words.shared.canPick(w)) return false
        this[c].word = w
        startIfReady()
        return true
    }

    /** Advanced: a corner's three words. Returns false if the plan breaks a rule. */
    fun plan(c: Corner, words: List<String>): Boolean {
        val ws = words.map { it.uppercase() }
        if (phase != Phase.Picking || ws.size != 3 || !Rules.checkPlan(ws).ok) return false
        this[c].plan = ws
        this[c].word = ws[round - 1]
        startIfReady()
        return true
    }

    private fun startIfReady() {
        if (red.word.isEmpty() || blue.word.isEmpty()) return
        red.revealed = Rules.freeReveals(red.word, blue.word)
        blue.revealed = Rules.freeReveals(blue.word, red.word)
        red.guessed.clear(); blue.guessed.clear()
        turn = Rules.firstTurn(red.word, blue.word)
        phase = Phase.Fight
    }

    // Fighting

    /**
     * The corner whose turn it is guesses a letter. Returns the positions uncovered (empty for a miss), or null if the guess
     * isn't allowed (not this corner's turn, or the letter was already tried).
     */
    fun guess(c: Corner, letter: Char): List<Int>? {
        val l = letter.uppercaseChar()
        if (phase != Phase.Fight || c != turn || l !in Rules.alphabet || l in this[c].guessed) return null
        this[c].guessed += l
        val hit = Rules.reveal(l, this[c.other].word, this[c].revealed)
        turn = c.other
        return hit
    }

    /** The corner whose turn it is throws the knockout. Right: it wins the round. Wrong: it loses the round. */
    fun solve(c: Corner, word: String): Boolean? {
        if (phase != Phase.Fight || c != turn || word.length != Rules.LENGTH) return null
        val right = word.uppercase() == this[c.other].word
        endRound(if (right) c else c.other, if (right) RoundEnd.solved else RoundEnd.wrongSolve)
        return right
    }

    /** A corner gives up the match. */
    fun forfeit(c: Corner) {
        if (over) return
        this[c].wins = 0
        this[c.other].wins = Rules.WINS_NEEDED
        phase = Phase.MatchOver(c.other, RoundEnd.forfeit)
    }

    private fun endRound(winner: Corner, how: RoundEnd) {
        this[winner].wins += 1
        phase = if (this[winner].wins >= Rules.WINS_NEEDED) Phase.MatchOver(winner, how) else Phase.RoundOver(winner, how)
    }

    /** After a round's result: the next round. Beginner asks both corners for new words; Advanced uses the plan. */
    fun nextRound() {
        if (phase !is Phase.RoundOver) return
        round += 1
        for (c in Corner.entries) {
            val s = this[c]
            s.revealed = BooleanArray(Rules.LENGTH)
            s.guessed.clear()
            s.word = if (mode == Mode.advanced && s.plan.size >= round) s.plan[round - 1] else ""
        }
        phase = Phase.Picking
        startIfReady()
    }

    // What a corner sees

    /** Their word as this corner sees it: the letter where uncovered, null where hidden. */
    fun view(c: Corner): List<Char?> {
        val w = this[c.other].word
        return (0 until Rules.LENGTH).map { i -> if (i < w.length && this[c].revealed[i]) w[i] else null }
    }

    /** Positions of their word this corner got free (shared letters), as opposed to uncovered by guessing. */
    fun free(c: Corner): BooleanArray {
        if (this[c].word.isEmpty() || this[c.other].word.isEmpty()) return BooleanArray(Rules.LENGTH)
        return Rules.freeReveals(this[c].word, this[c.other].word)
    }

    /** How many letters of this corner's own word the other corner has uncovered. */
    fun damage(c: Corner) = this[c.other].revealed.count { it }
}
