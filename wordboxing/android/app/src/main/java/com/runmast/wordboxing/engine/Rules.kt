package com.runmast.wordboxing.engine

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.io.InputStream
import kotlin.math.floor
import kotlin.math.pow

/**
 * Word Boxing's rules, ported from wordboxing/index.html with no UI (as the iPhone app's Rules.swift), so tests can run them
 * on made-up words. The word list and letter points come from the website itself (wordboxing/ios/tools/gen-fixture.mjs makes
 * wordboxing-words.json), and the parity test checks every rule here against the website's own functions.
 */
class Words private constructor(
    /** Scrabble-style points per letter (the website's LETTER_VALUES). */
    val points: Map<Char, Int>,
    /** Every word a player may pick or solve with, in the website's order (VALID_WORDS), for the computer's search. */
    val list: List<String>,
    /** Everyday words the computer picks from: Word Boxing's list and Slate's everyday-word list together. */
    val everyday: List<String>,
    /**
     * Words a player may not pick or plan as their secret word, because the other boxer sees it (the website's BLOCKED_WORDS:
     * slurs, sexual and crude words). They are still words: a knockout guess may be one, and simply misses.
     */
    val blocked: Set<String>,
) {
    val valid: Set<String> = list.toHashSet()
    val everydaySet: Set<String> = everyday.toHashSet()

    fun isWord(w: String) = w in valid
    /** A word a player may pick or plan as their secret word. */
    fun canPick(w: String) = isWord(w) && w !in blocked

    @Serializable private data class File(val values: Map<String, Int>, val valid: List<String>, val blocked: List<String>, val bot: List<String>)

    companion object {
        /** Loaded once at start (WordBoxingApplication, or the unit tests). */
        lateinit var shared: Words

        fun load(input: InputStream): Words {
            val f = Json { ignoreUnknownKeys = true }.decodeFromString<File>(input.readBytes().decodeToString())
            return Words(f.values.mapKeys { it.key.first() }, f.valid, f.bot, f.blocked.toHashSet())
        }
    }
}

enum class Corner {
    red, blue;
    val other get() = if (this == red) blue else red
    val label get() = if (this == red) "Red" else "Blue"
}

enum class Mode(val label: String, val blurb: String) {
    beginner("Beginner", "Pick a new word each round."),
    advanced("Advanced", "Plan all three words up front. No letter can appear in two of them."),
}

object Rules {
    const val LENGTH = 5
    const val WINS_NEEDED = 2
    val alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ".toList()

    private val words get() = Words.shared

    /** calculateWordScore: the sum of the letters' points. */
    fun score(word: String) = word.sumOf { words.points[it] ?: 0 }

    /** triggerBattleStart: the lower-scoring word swings first; red on a tie. */
    fun firstTurn(red: String, blue: String) = if (score(red) <= score(blue)) Corner.red else Corner.blue

    /** setupBattleUI's free reveals: a letter of their word that is also anywhere in mine shows from the start. */
    fun freeReveals(mine: String, theirs: String): BooleanArray {
        val have = mine.toSet()
        return BooleanArray(theirs.length) { theirs[it] in have }
    }

    /** guessLetter: every hidden copy of the letter in their word is uncovered. Returns the positions uncovered. */
    fun reveal(letter: Char, theirs: String, revealed: BooleanArray): List<Int> {
        val hit = mutableListOf<Int>()
        for (i in theirs.indices) if (theirs[i] == letter && !revealed[i]) { revealed[i] = true; hit += i }
        return hit
    }

    /** secretWordProblem: why a five-letter word can't be a player's secret word, in the website's words; null if it can. */
    fun secretWordProblem(word: String): String? = when {
        !words.isWord(word) -> "\"$word\" is not a valid word"
        word in words.blocked -> "\"$word\" isn't allowed. Pick another word."
        else -> null
    }

    /** validateWord: Beginner mode's word. The message (only for a blocked word) and Submit's state are the website's own. */
    data class PickCheck(val message: String, val ok: Boolean)

    fun checkPick(word: String): PickCheck = when {
        word.length != LENGTH -> PickCheck("", false)
        words.canPick(word) -> PickCheck("", true)
        else -> PickCheck(if (word in words.blocked) secretWordProblem(word) ?: "" else "", false)
    }

    /** validatePlan: Advanced mode's three words. The message and Submit's state are the website's own. */
    data class PlanCheck(val message: String, val ok: Boolean, val badWords: List<Int>, val repeated: List<Char>)

    fun checkPlan(plan: List<String>): PlanCheck {
        val errors = mutableListOf<String>()
        val bad = mutableListOf<Int>()
        val lettersByWord = mutableListOf<List<Char>>()
        plan.forEachIndexed { i, word ->
            val unique = mutableListOf<Char>()
            for (c in word) if (c !in unique) unique += c
            lettersByWord += unique
            val problem = if (word.length == LENGTH) secretWordProblem(word) else null
            if (problem != null) {
                errors += problem
                bad += i
            }
        }
        // Letters in the order the website's object first meets them.
        val order = mutableListOf<Char>()
        val count = mutableMapOf<Char, Int>()
        for (letters in lettersByWord) for (c in letters) {
            if (c !in count) order += c
            count[c] = (count[c] ?: 0) + 1
        }
        val repeated = order.filter { (count[it] ?: 0) > 1 }
        if (repeated.isNotEmpty()) errors += "Letters used in multiple words: ${repeated.joinToString(", ")}"
        errors.firstOrNull()?.let { return PlanCheck(it, false, bad, repeated) }
        if (plan.any { it.length < LENGTH }) return PlanCheck("Enter all 3 words", false, bad, repeated)
        return PlanCheck("✓ All words valid! No letters repeated across words.", true, bad, repeated)
    }
}

/** The online rating: the website's Elo (calculateNewRating) and rank names (RANK_TIERS). */
object Elo {
    const val K = 32.0
    const val K_PROVISIONAL = 48.0
    const val PROVISIONAL_GAMES = 10
    const val STARTING = 1200

    fun expected(mine: Int, theirs: Int) = 1 / (1 + 10.0.pow((theirs - mine) / 400.0))

    fun newRating(mine: Int, theirs: Int, won: Boolean, gamesPlayed: Int): Int {
        val k = if (gamesPlayed < PROVISIONAL_GAMES) K_PROVISIONAL else K
        return jsRound(mine + k * ((if (won) 1 else 0) - expected(mine, theirs))).toInt()
    }

    /** JavaScript's Math.round: halves go up, also for negatives. */
    fun jsRound(x: Double) = floor(x + 0.5)

    fun rank(rating: Int): Pair<String, String> = when {
        rating < 1000 -> "Rookie" to "🥉"
        rating < 1200 -> "Contender" to "🥈"
        rating < 1400 -> "Fighter" to "🥇"
        rating < 1600 -> "Champion" to "🏆"
        else -> "Legend" to "👑"
    }
}
