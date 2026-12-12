package com.runmast.rungs.engine

import kotlinx.serialization.Serializable
import java.time.ZoneId

/**
 * One game of Rungs: the rules only, no UI, so the tests can play made-up boards. The same rules as the website's
 * stackSelected, unstackSelected, moveStackItem, swapPairWords, validateStack, guessLadder and showHint, ported from the
 * iPhone app's Game.swift line for line.
 */
@Serializable
class Game(
    val day: DayKey,
    val puzzleNumber: Int,
    /** The puzzle's place in the website's list; -1 for the tutorial puzzle. */
    val puzzleIndex: Int,
    val mode: Mode,
    val puzzle: Puzzle,
    /** The 8 words in the order they're dealt (the website's shuffle: seed = the day as YYYYMMDD + the puzzle's place). */
    val dealt: List<Int> = Schedule.shuffle(puzzle.items, day.seed + puzzleIndex).map { it.id },
) {
    @Serializable enum class Mode { daily, practice, tutorial }

    /** What a climb found, rung by rung (bottom first). */
    @Serializable
    data class Climb(
        /** Which puzzle pair each rung holds, null when its two words aren't a pair. */
        val pairOnRung: List<Int?>,
        val inPlace: Int,
        val won: Boolean,
    ) {
        val allPairs get() = pairOnRung.all { it != null }
    }

    /** The four rungs, bottom first. A rung holds two word ids, or nothing. */
    var rungs: MutableList<List<Int>?> = MutableList(Rungs.RUNG_COUNT) { null }; private set
    var attemptsUsed = 0; private set
    /** All four pairs were right once: the key words light up. */
    var pairsFound = false; private set
    /** The player named the hidden ladder (free, once the pairs are right). */
    var ladderFound = false; private set
    /** The player used the Hint (how today's ladder hides). */
    var hintUsed = false; private set
    var over = false; private set
    var won = false; private set
    /** Ladder choices already guessed wrong (index into [choiceNames]). */
    var wrongChoices: MutableList<Int> = mutableListOf(); private set
    /** What the latest climb said about each pair, by its two words: right or wrong. Shown until the next climb. */
    var checked: MutableMap<String, Boolean> = mutableMapOf(); private set
    var lastClimb: Climb? = null; private set

    val practice get() = mode == Mode.practice
    val tutorial get() = mode == Mode.tutorial
    val counts get() = mode == Mode.daily

    companion object {
        fun daily(day: DayKey, practice: Boolean = false, book: PuzzleBook = PuzzleBook.shared, zone: ZoneId = ZoneId.systemDefault()): Game {
            val i = Schedule.index(day, book, zone)
            return Game(day, Schedule.number(day, book, zone), i, if (practice) Mode.practice else Mode.daily, book.puzzles[i])
        }

        /** The first-launch practice ladder ("Sizes"). The website seeds it with index -1 (PUZZLES.indexOf finds nothing). */
        fun tutorial(day: DayKey, book: PuzzleBook = PuzzleBook.shared) = Game(day, 0, -1, Mode.tutorial, book.tutorial)

        fun pairKey(pair: List<Int>) = pair.sorted().joinToString("-")
    }

    // What's where

    val stacked: Set<Int> get() = rungs.filterNotNull().flatten().toSet()
    /** Words still in the pool, in dealt order. */
    val free: List<Int> get() = stacked.let { s -> dealt.filter { it !in s } }
    val filledCount get() = rungs.count { it != null }
    val full get() = filledCount == Rungs.RUNG_COUNT
    val canClimb get() = full && !over
    val hasStarted get() = filledCount > 0 || attemptsUsed > 0 || hintUsed
    val triesLeft get() = Rungs.MAX_ATTEMPTS - attemptsUsed

    /** Whether the latest climb found this rung's pair right (true), wrong (false) or hasn't checked it (null). */
    fun mark(rung: Int): Boolean? = rungs[rung]?.let { checked[pairKey(it)] }

    // Moves (each returns false or null and changes nothing when it isn't allowed)

    /** Pairs two words from the pool onto the lowest open rung. Returns that rung. */
    fun pair(a: Int, b: Int): Int? {
        val f = free
        if (over || a == b || a !in f || b !in f) return null
        val slot = rungs.indexOfFirst { it == null }
        if (slot < 0) return null
        rungs[slot] = listOf(a, b)
        return slot
    }

    /** With two words left, the website stacks them by itself (stackSelected). Returns the rung they went to. */
    fun stackLastPair(): Int? {
        val left = free
        if (left.size != 2) return null
        return pair(left[0], left[1])
    }

    /** Takes a rung apart: its words go back to the pool and the rungs above drop down. */
    fun unstack(rung: Int): Boolean {
        if (over || rung !in rungs.indices || rungs[rung] == null) return false
        rungs.removeAt(rung)
        rungs.add(null)
        return true
    }

    /** Moves a filled rung to another filled position; the rungs between shift by one. */
    fun move(from: Int, to: Int): Boolean {
        if (over || from == to || from !in rungs.indices || to !in rungs.indices || rungs[from] == null || rungs[to] == null) return false
        val r = rungs.removeAt(from)
        rungs.add(to, r)
        return true
    }

    /** Flips the two words on a rung (COAT ⇄ PEA). Never affects the answer; it's so the rung reads as the phrase. */
    fun flip(rung: Int): Boolean {
        if (over || rung !in rungs.indices) return false
        val p = rungs[rung] ?: return false
        rungs[rung] = listOf(p[1], p[0])
        return true
    }

    /** Every word back to the pool. */
    fun reset(): Boolean {
        if (over || filledCount == 0) return false
        rungs = MutableList(Rungs.RUNG_COUNT) { null }
        return true
    }

    // Climbing (the website's validateStack)

    fun climb(): Climb? {
        if (!canClimb) return null
        val found = rungs.map { puzzle.pairIndex(it!!) }
        val allPairs = found.all { it != null }
        if (allPairs) pairsFound = true
        val inPlace = if (allPairs) found.withIndex().count { (i, p) -> p == puzzle.order[i] } else 0
        val success = allPairs && inPlace == Rungs.RUNG_COUNT
        checked = mutableMapOf()
        rungs.forEachIndexed { i, r -> checked[pairKey(r!!)] = found[i] != null }
        if (success) {
            won = true
            over = true
        } else {
            attemptsUsed += 1
            if (attemptsUsed >= Rungs.MAX_ATTEMPTS) over = true
        }
        val c = Climb(found, inPlace, success)
        lastClimb = c
        return c
    }

    // The hidden ladder

    /** The ladder's name and its three decoys as the website lists them; [choiceOrder] is the order they're shown. */
    val choiceNames: List<String> get() = listOf(puzzle.stackName) + puzzle.decoys
    /** The website's ladderQuestionHTML: shuffled with the day's seed + 3. */
    val choiceOrder: List<Int> get() = Schedule.shuffle(choiceNames.indices.toList(), day.seed + 3)
    /** The question is open once the pairs are right, until it's answered or the game ends. */
    val canGuessLadder get() = pairsFound && !ladderFound && !over

    /** A guess at the ladder. Free: it never uses a try. Returns whether it was right. */
    fun guessLadder(choice: Int): Boolean {
        if (!canGuessLadder || choice !in choiceNames.indices || choice in wrongChoices) return false
        if (choice == 0) { ladderFound = true; return true }
        wrongChoices.add(choice)
        return false
    }

    /** The Hint: says how today's ladder hides. Marks the result "with a hint". */
    fun useHint(): Boolean {
        if (over || hintUsed) return false
        hintUsed = true
        return true
    }

    // The result (the website's generateShareText and reportToGameShelf)

    /** Tries used, as the result counts them: a win on the 2nd try is 2; a loss is 4. */
    val tries get() = if (won) attemptsUsed + 1 else Rungs.MAX_ATTEMPTS
    val usedHelp get() = ladderFound || hintUsed
    val perfect get() = won && tries == 1 && !usedHelp

    val grid: String get() = if (won) "🟩".repeat(tries) + "⬛".repeat(Rungs.MAX_ATTEMPTS - tries) else "🟥🟥🟥🟥"

    fun scoreLine(streak: Int): String {
        var s = if (won) "$tries/${Rungs.MAX_ATTEMPTS}" else "X/${Rungs.MAX_ATTEMPTS}"
        if (usedHelp) s += " · 💡"
        if (streak > 1) s += " · 🔥$streak"
        return s
    }

    fun shareText(streak: Int) =
        "🪜 Rungs #$puzzleNumber ${if (won) "✅" else "❌"}\n$grid ${scoreLine(streak)}\nPair the words, find the hidden ladder.\nTry it: ${Rungs.GAME_URL}"
}
