package com.runmast.parity.engine

import kotlinx.serialization.Serializable
import kotlin.math.abs

/**
 * Parity's rules, ported line for line from parity/index.html (legalSwaps, predSwaps, rank, unrank), the same as the iPhone
 * app's Rules.swift. No UI here, so tests can run it on made-up boards. A board is the nine tiles read row by row; home is
 * 1 2 3 / 4 5 6 / 7 8 9.
 */
object Parity {
    val goal = listOf(1, 2, 3, 4, 5, 6, 7, 8, 9)
    val launch = DayKey(2026, 9, 22)
    const val GAME_URL = "https://gameshelf.co/parity/"
    /** Neighbors of each square (the website's NB). */
    val neighbors: Array<IntArray> = arrayOf(intArrayOf(1, 3), intArrayOf(0, 2, 4), intArrayOf(1, 5), intArrayOf(0, 4, 6),
        intArrayOf(1, 3, 5, 7), intArrayOf(2, 4, 8), intArrayOf(3, 7), intArrayOf(4, 6, 8), intArrayOf(5, 7))
    const val BOARD_COUNT = 362_880

    fun sameRow(i: Int, j: Int) = i / 3 == j / 3
    fun isHome(s: List<Int>) = s == goal

    /** Every legal swap on board [s], in the website's order (its Hint and Solve take the first that helps). */
    fun legalSwaps(s: List<Int>, rules: Rules): List<Swap> {
        val out = ArrayList<Swap>()
        val seen = HashSet<Int>()
        fun add(i: Int, j: Int, why: Reason) {
            val k = if (i < j) i * 9 + j else j * 9 + i
            if (seen.add(k)) out += Swap(i, j, why)
        }
        for (i in 0 until 9) {
            for (j in neighbors[i]) {
                val a = s[i]; val b = s[j]
                if (abs(a - b) != 1) continue
                if (sameRow(i, j)) {
                    if (a % 2 == 1 || b % 2 == 1) add(i, j, Reason.Sideways(if (a % 2 == 1) a else b))
                } else {
                    if (a % 2 == 0 || b % 2 == 0) add(i, j, Reason.Vertical(if (a % 2 == 1) b else a))
                }
            }
        }
        for (i in 0 until 9) for (j in i + 1 until 9) if (s[i] + s[j] == 10) add(i, j, Reason.Trade(s[i], s[j]))
        if (rules.fiveJumps) {
            val f = s.indexOf(5)
            if (f >= 0 && f != 4) add(f, 4, Reason.Jump)
        }
        return out
    }

    /** Where the tile at square [i] may go. */
    fun partners(i: Int, s: List<Int>, rules: Rules) = legalSwaps(s, rules).filter { it.involves(i) }

    // Board numbers (a board's place among all 362,880)

    private val fact = intArrayOf(1, 1, 2, 6, 24, 120, 720, 5040, 40320)

    fun rank(s: List<Int>): Int {
        var r = 0; var mask = 0
        for (i in 0 until 9) {
            val v = s[i] - 1
            r = r * (9 - i) + (v - Integer.bitCount(mask and ((1 shl v) - 1)))
            mask = mask or (1 shl v)
        }
        return r
    }

    fun unrank(rank: Int): List<Int> {
        var r = rank
        val avail = mutableListOf(1, 2, 3, 4, 5, 6, 7, 8, 9)
        val out = ArrayList<Int>(9)
        for (i in 0 until 9) {
            val f = fact[8 - i]; val k = r / f
            r -= k * f
            out += avail.removeAt(k)
        }
        return out
    }

    /** The same rank on a raw array, for the table build (it runs 362,880 times per rule set). */
    fun rank(s: ByteArray): Int {
        var r = 0; var mask = 0
        for (i in 0 until 9) {
            val v = s[i] - 1
            r = r * (9 - i) + (v - Integer.bitCount(mask and ((1 shl v) - 1)))
            mask = mask or (1 shl v)
        }
        return r
    }

    fun unrank(rank: Int, out: ByteArray) {
        var r = rank; var avail = 0x1FF   // bit k = tile k+1 still free
        for (i in 0 until 9) {
            val f = fact[8 - i]
            var k = r / f
            r -= k * f
            var v = 0
            while (true) { if (avail and (1 shl v) != 0) { if (k == 0) break; k-- }; v++ }
            avail = avail and (1 shl v).inv()
            out[i] = (v + 1).toByte()
        }
    }
}

/** Easy lets the 5 jump to the center from anywhere; Hard doesn't. Starter plays by the Easy rules. */
@Serializable
enum class Rules {
    easy, hard;
    val label get() = if (this == easy) "Easy" else "Hard"
    val fiveJumps get() = this == easy
}

/** Why a swap is allowed, in the website's words. */
@Serializable
sealed interface Reason {
    @Serializable data class Sideways(val n: Int) : Reason
    @Serializable data class Vertical(val n: Int) : Reason
    @Serializable data class Trade(val a: Int, val b: Int) : Reason
    @Serializable data object Jump : Reason

    val text: String get() = when (this) {
        is Sideways -> "$n steps sideways"
        is Vertical -> "$n steps up or down"
        is Trade -> "$a and $b trade places"
        Jump -> "5 jumps to the center"
    }
}

/** Two squares that may trade tiles. */
@Serializable
data class Swap(val a: Int, val b: Int, val reason: Reason) {
    fun involves(i: Int) = a == i || b == i
    fun other(i: Int) = if (a == i) b else a
    fun applied(s: List<Int>): List<Int> = s.toMutableList().also { val x = it[a]; it[a] = it[b]; it[b] = x }
}
