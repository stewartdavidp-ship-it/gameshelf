package com.runmast.wordboxing.engine

import kotlin.random.Random

/**
 * The computer opponent (the iPhone app's Bot.swift). It picks everyday words and guesses the way a person would, by what it
 * can see: the letters uncovered so far, the letters that missed, and the fact that a hidden letter can't be one of its own
 * word's letters (those would have shown for free). No peeking at your word.
 */
class Bot(val level: Level) {
    enum class Level(val label: String, val blurb: String) {
        rookie("Rookie", "Guesses common letters and rarely takes a chance."),
        contender("Contender", "Thinks about which letter tells it most."),
        champ("Champ", "Narrows your word down with every letter, and knows when to go for it."),
    }

    sealed interface Move {
        data class Guess(val letter: Char) : Move
        data class Solve(val word: String) : Move
    }

    private val words get() = Words.shared

    // Picking words

    fun pickWord(rng: Random): String {
        val pool = words.everyday
        if (pool.isEmpty()) return "BOXER"
        return when (level) {
            Level.rookie, Level.contender -> pool.random(rng)
            // Harder words: rarer letters and no repeats, from the hardest third.
            Level.champ -> pool.sortedByDescending(::hardness).take(maxOf(1, pool.size / 3)).random(rng)
        }
    }

    /** Advanced mode: three everyday words that share no letter (the website's rule). */
    fun pickPlan(rng: Random): List<String> {
        repeat(400) {
            val picked = mutableListOf<String>()
            val used = mutableSetOf<Char>()
            for (w in words.everyday.shuffled(rng)) {
                if (w.any { it in used }) continue
                picked += w; used += w.toSet()
                if (picked.size == 3) break
            }
            if (picked.size == 3 && Rules.checkPlan(picked).ok) return picked
        }
        return listOf("JUMPS", "CRATE", "FLING") // only if the word file is missing
    }

    private fun hardness(w: String): Double {
        val letters = w.toSet()
        val rarity = letters.sumOf { c -> common.indexOf(c).let { if (it < 0) 26 else it }.toDouble() }
        return rarity + letters.size * 2
    }

    // Fighting

    /** The computer's move. [danger] is how many letters of its own word you've uncovered (0 to 5). */
    fun move(view: List<Char?>, guessed: List<Char>, mine: String, danger: Int, rng: Random): Move {
        val cands = candidates(view, guessed, mine)
        val mineSet = mine.toSet()
        val open = common.filter { it !in guessed && it !in mineSet && it !in view }
        // Everything uncovered: take the knockout.
        if (null !in view) return Move.Solve(view.joinToString("") { it.toString() })
        if (cands.isEmpty() || open.isEmpty()) return Move.Solve(cands.firstOrNull() ?: view.joinToString("") { (it ?: 'E').toString() })
        val best = cands.firstOrNull { it in words.everydaySet } ?: cands[0]

        return when (level) {
            Level.rookie -> {
                if (cands.size == 1 && view.count { it != null } >= 3) return Move.Solve(best)
                // Common letters in order, now and then skipping one.
                val skip = if (rng.nextInt(0, 3) == 0) 1 else 0
                Move.Guess(open[minOf(skip, open.size - 1)])
            }
            Level.contender -> {
                if (cands.size == 1) return Move.Solve(best)
                if (cands.size <= 3 && danger >= 4) return Move.Solve(cands.random(rng))
                Move.Guess(mostTelling(cands, open, view))
            }
            Level.champ -> {
                if (cands.size == 1) return Move.Solve(best)
                val everyday = cands.filter { it in words.everydaySet }
                if (everyday.size == 1 && (danger >= 3 || cands.size <= 4)) return Move.Solve(everyday[0])
                if (cands.size == 2 && danger >= 4) return Move.Solve(best)
                Move.Guess(splitter(cands, open, view))
            }
        }
    }

    /** The letter found in the most candidate words' hidden places. */
    private fun mostTelling(cands: List<String>, open: List<Char>, view: List<Char?>): Char {
        val count = mutableMapOf<Char, Int>()
        for (w in cands) {
            val hidden = w.filterIndexed { i, _ -> view[i] == null }.toSet()
            for (c in hidden) count[c] = (count[c] ?: 0) + 1
        }
        // Swift's max(by:) keeps the first of equal elements (most common letter wins a tie); so does this.
        var best = open[0]
        for (c in open) if ((count[c] ?: 0) > (count[best] ?: 0)) best = c
        return best
    }

    /**
     * The letter whose answer splits the candidates most evenly (fewest words left on average), counting everyday words three
     * times, since people pick them more.
     */
    private fun splitter(cands: List<String>, open: List<Char>, view: List<Char?>): Char {
        var best = open[0]
        var bestScore = Double.POSITIVE_INFINITY
        fun weight(w: String) = if (w in words.everydaySet) 3.0 else 1.0
        val total = cands.sumOf(::weight)
        for (letter in open) {
            val groups = mutableMapOf<String, Double>()
            for (w in cands) {
                val pattern = String(CharArray(w.length) { i -> if (view[i] == null && w[i] == letter) '1' else '0' })
                groups[pattern] = (groups[pattern] ?: 0.0) + weight(w)
            }
            val expected = groups.values.sumOf { it * it } / total
            if (expected < bestScore - 0.0001) { bestScore = expected; best = letter }
        }
        return best
    }

    companion object {
        /** Letters by how often they appear in English five-letter words, most common first. */
        val common = "EASRIOTLNUDCYPMHGBKFWVZJXQ".toList()

        /** The words their secret word could still be. */
        fun candidates(view: List<Char?>, guessed: List<Char>, mine: String): List<String> {
            val ruledOut = guessed.toSet() + mine.toSet() + view.filterNotNull()
            return Words.shared.list.filter { w ->
                w.indices.all { i -> val v = view[i]; if (v != null) w[i] == v else w[i] !in ruledOut }
            }
        }
    }
}
