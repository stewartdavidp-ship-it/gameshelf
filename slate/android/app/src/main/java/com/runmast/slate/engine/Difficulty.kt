package com.runmast.slate.engine

import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min

/**
 * The puzzle's own difficulty (1 to 5 stars), the website's analyzePuzzleDifficulty step for step (as Difficulty.swift).
 * The order of every sum matters: the parity test compares the score with the website's for every day.
 */
data class Difficulty(val stars: Int, val label: String, val score: Int) {
    companion object {
        fun analyze(words: List<String>, mode: Mode, lexicon: Lexicon = Lexicon.shared): Difficulty {
            // Consonants of each word, in first-seen order (the greedy step below breaks ties by this order).
            fun cons(w: String): List<Char> {
                val seen = mutableListOf<Char>()
                for (c in w) if (!Slate.isVowel(c) && c !in seen) seen += c
                return seen
            }
            val wordCons = words.map(::cons)
            val allCons = mutableListOf<Char>()
            for (list in wordCons) for (c in list) if (c !in allCons) allCons += c

            val ambiguities = words.map { lexicon.patternCounts[Lexicon.pattern(it)] ?: 1 }
            val avgAmbiguity = ambiguities.sum().toDouble() / 8

            var totalOverlap = 0
            for (i in 0 until 8) for (j in i + 1 until 8) totalOverlap += wordCons[i].count { it in wordCons[j] }
            val avgOverlap = totalOverlap.toDouble() / 28

            // Largest chain of free solves that one solved word sets off (Easy mode).
            var maxCascade = 0
            for (s in 0 until 8) {
                val rev = wordCons[s].toMutableSet()
                val done = mutableSetOf(s)
                var changed = true
                while (changed) {
                    changed = false
                    for (i in 0 until 8) {
                        if (i !in done && wordCons[i].all { it in rev }) { done += i; rev += wordCons[i]; changed = true }
                    }
                }
                maxCascade = max(maxCascade, done.size)
            }

            // Fewest keyboard reveals, greedily.
            val simRev = mutableSetOf<Char>()
            val simDone = mutableSetOf<Int>()
            var kbUsed = 0
            while (simDone.size < 8) {
                var changed = true
                while (changed) {
                    changed = false
                    for (i in 0 until 8) {
                        if (i !in simDone && wordCons[i].all { it in simRev }) { simDone += i; simRev += wordCons[i]; changed = true }
                    }
                }
                if (simDone.size >= 8) break
                var best: Char? = null
                var bestN = 0
                for (c in allCons) {
                    if (c in simRev) continue
                    var n = 0
                    for (i in 0 until 8) if (i !in simDone && c in wordCons[i]) n++
                    if (n > bestN) { bestN = n; best = c }
                }
                if (best == null) break
                simRev += best; kbUsed++
            }

            val uniqueCons = allCons.size.toDouble()
            val cs = min(1.0, (uniqueCons - 8) / 8) * 20
            val ascore = min(1.0, avgAmbiguity / 30) * 20
            val os = max(0.0, 1 - avgOverlap / 2) * 20
            val cas = max(0.0, 1 - (maxCascade - 1).toDouble() / 4) * 20
            val ks = min(1.0, kbUsed.toDouble() / 12) * 20
            // Hard mode has no cascades, so overlap and cascade don't count there: the rest is scaled to 100.
            val raw = if (mode == Mode.hard) (cs + ascore + ks) * (100.0 / 60.0) else cs + ascore + os + cas + ks

            val (stars, label) = when {
                raw <= 40 -> 1 to "Easy"
                raw <= 55 -> 2 to "Moderate"
                raw <= 68 -> 3 to "Tricky"
                raw <= 80 -> 4 to "Hard"
                else -> 5 to "Brutal"
            }
            // JavaScript's Math.round rounds halves up.
            return Difficulty(stars, label, floor(raw + 0.5).toInt())
        }
    }
}

/** The finish rating, per mode (Easy's free letters make low scores routine, so its bands are tighter). */
data class Rating(val max: Int, val key: String, val name: String, val emoji: String) {
    companion object {
        val easy = listOf(
            Rating(0, "Perfect", "PERFECT!", "🏆"),
            Rating(2, "Master", "MASTER", "⭐⭐⭐"),
            Rating(5, "Expert", "EXPERT", "⭐⭐"),
            Rating(9, "Skilled", "SKILLED", "⭐"),
            Rating(14, "Proficient", "PROFICIENT", "✨"),
            Rating(20, "Competent", "COMPETENT", "👍"),
            Rating(30, "Developing", "DEVELOPING", "📚"),
            Rating(Int.MAX_VALUE, "Completed", "COMPLETED", "✓"),
        )
        val hard = listOf(
            Rating(0, "Perfect", "PERFECT!", "🏆"),
            Rating(8, "Master", "MASTER", "⭐⭐⭐"),
            Rating(16, "Expert", "EXPERT", "⭐⭐"),
            Rating(24, "Skilled", "SKILLED", "⭐"),
            Rating(32, "Proficient", "PROFICIENT", "✨"),
            Rating(40, "Competent", "COMPETENT", "👍"),
            Rating(48, "Developing", "DEVELOPING", "📚"),
            Rating(Int.MAX_VALUE, "Completed", "COMPLETED", "✓"),
        )
        val keys = easy.map { it.key }

        fun scale(mode: Mode) = if (mode == Mode.easy) easy else hard
        fun of(score: Int, mode: Mode) = scale(mode).first { score <= it.max }

        val messages = mapOf(
            "Perfect" to "Impossible! You guessed every word from vowels alone!",
            "Master" to "Outstanding performance! You're a word wizard!",
            "Expert" to "Excellent work! Very impressive solving!",
            "Skilled" to "Great job! You have strong word skills!",
            "Proficient" to "Well done! Solid performance!",
            "Competent" to "Good effort! You completed all the words!",
            "Developing" to "Nice work! Keep practicing!",
            "Completed" to "You finished the puzzle just under the limit!",
        )
    }
}
