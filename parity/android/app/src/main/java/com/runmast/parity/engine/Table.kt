package com.runmast.parity.engine

import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import java.time.LocalDate
import java.time.temporal.ChronoUnit
import kotlin.math.abs

/**
 * How far every board is from home under one rule set: the website's buildTable, BFS out from home over reverse moves. The
 * order boards are reached in is part of the daily puzzle (pickAt indexes into it), so it must match the website exactly; the
 * parity test checks it every day to 2029. Ported from the iPhone app's Table.swift.
 *
 * Easy has one one-way move (the 5's jump home can't be undone), so the search walks explicit reverse moves (the website's
 * predSwaps), never forward ones: the forward version silently gave distances for the reversed puzzle.
 */
class Table(val rules: Rules) {
    /** Distance to home by board rank; -1 = can't get home from there. */
    val dist: ByteArray
    /** Every reachable board, nearest first (the website's BY_DIST). */
    val byDist: IntArray
    /** byDist[off[d] until off[d+1]] are the boards exactly d moves from home. */
    val off: IntArray
    val maxDist: Int

    init {
        val n = Parity.BOARD_COUNT
        val d = ByteArray(n) { -1 }
        val q = IntArray(n)
        var tail: Int
        val s = ByteArray(9); val t = ByteArray(9)
        val jumps = rules.fiveJumps
        val nb = Parity.neighbors
        val g = Parity.rank(Parity.goal)
        d[g] = 0; q[0] = g; tail = 1
        var head = 0
        while (head < tail) {
            val cur = q[head]; head++
            val next = (d[cur] + 1).toByte()
            Parity.unrank(cur, s)
            fun visit(a: Int, b: Int) {
                for (p in 0 until 9) t[p] = s[p]
                val x = t[a]; t[a] = t[b]; t[b] = x
                val r2 = Parity.rank(t)
                if (d[r2] < 0) { d[r2] = next; q[tail] = r2; tail++ }
            }
            // predSwaps: legalSwaps(s, false), in its order (repeats are harmless here), …
            for (i in 0 until 9) {
                for (j in nb[i]) {
                    val a = s[i].toInt(); val b = s[j].toInt()
                    if (abs(a - b) != 1) continue
                    if (if (Parity.sameRow(i, j)) (a % 2 == 1 || b % 2 == 1) else (a % 2 == 0 || b % 2 == 0)) visit(i, j)
                }
            }
            for (i in 0 until 9) for (j in i + 1 until 9) if (s[i] + s[j] == 10) visit(i, j)
            // … then the reverse of "5 jumps to the center": a 5 at home may have come from any square.
            if (jumps && s[4].toInt() == 5) for (f in 0 until 9) if (f != 4) visit(f, 4)
        }
        val by = q.copyOf(tail)
        val maxd = d[by[tail - 1]].toInt()
        val o = IntArray(maxd + 2)
        var dd = 0
        for (i in 0 until tail) while (d[by[i]] > dd) { dd++; o[dd] = i }
        o[maxd + 1] = tail
        dist = d; byDist = by; off = o; maxDist = maxd
    }

    fun distance(s: List<Int>) = dist[Parity.rank(s)].toInt()

    fun count(at: Int) = off[at + 1] - off[at]

    /** The website's pickAt: a board exactly [n] moves from home (or the nearest length that has one). */
    fun pick(at: Int, random: () -> Double): Deal {
        var n = at.coerceIn(1, maxDist)
        while (off[n + 1] - off[n] == 0 && n > 1) n--
        val lo = off[n]; val hi = off[n + 1]
        val i = lo + Math.floor(random() * (hi - lo)).toInt()
        return Deal(Parity.unrank(byDist[i]), n)
    }

    /** The website's Hint (and each step of Solve): the first legal swap, in its order, that gets one move closer. */
    fun bestMove(s: List<Int>): Swap? {
        val here = distance(s)
        if (here <= 0) return null
        return Parity.legalSwaps(s, rules).firstOrNull { distance(it.applied(s)) == here - 1 }
    }
}

/** A board and its par (shortest solution). */
@Serializable
data class Deal(val board: List<Int>, val par: Int)

/** Both tables, built once off the main thread (well under a second on a phone). */
object Tables {
    private val cache = HashMap<Rules, Table>()

    @Synchronized
    fun get(rules: Rules): Table = cache.getOrPut(rules) { Table(rules) }

    val ready: Boolean @Synchronized get() = cache.size == Rules.entries.size
}

// The daily board: the same for everyone, longer through the week

object Daily {
    /** Par by weekday, Sunday first (the website's DAY_PAR). */
    val dayPar = mapOf(Rules.hard to intArrayOf(52, 24, 28, 32, 36, 42, 47), Rules.easy to intArrayOf(26, 10, 13, 16, 19, 22, 24))
    val dayNames = listOf("Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday")

    /**
     * The website's dailyBoard: an FNV hash of "Y-M-D|e" (no zero padding) seeds mulberry32, which picks among the boards at
     * that weekday's par.
     */
    fun deal(day: DayKey, rules: Rules, table: Table): Deal {
        val key = "${day.year}-${day.month}-${day.day}" + (if (rules == Rules.easy) "|e" else "|h")
        var h = 0x811C9DC5.toInt()
        for (c in key) { h = h xor c.code; h *= 16_777_619 }
        val rng = Mulberry32(h)
        return table.pick(par(day, rules)) { rng.next() }
    }

    fun par(day: DayKey, rules: Rules) = dayPar.getValue(rules)[day.weekday]

    /** Puzzle number, counted from launch (2026-09-22 is #1). */
    fun number(day: DayKey) = Parity.launch.daysTo(day) + 1
}

/** The website's mulberry32, bit for bit (Kotlin's Int multiply wraps like Math.imul). */
class Mulberry32(seed: Int) {
    private var a = seed
    fun next(): Double {
        a += 0x6D2B79F5
        var t = (a xor (a ushr 15)) * (1 or a)
        t = (t + ((t xor (t ushr 7)) * (61 or t))) xor t
        return ((t xor (t ushr 14)).toLong() and 0xFFFFFFFFL).toDouble() / 4_294_967_296.0
    }
}

/** A calendar day on the phone's own clock. The puzzle changes at local midnight, as on the website. */
@Serializable(with = DayKeySerializer::class)
data class DayKey(val year: Int, val month: Int, val day: Int) : Comparable<DayKey> {
    val date: LocalDate get() = LocalDate.of(year, month, day)

    fun adding(days: Int): DayKey = of(date.plusDays(days.toLong()))

    /** Whole days from this to [other] (positive when [other] is later). */
    fun daysTo(other: DayKey): Int = ChronoUnit.DAYS.between(date, other.date).toInt()

    /** 0 = Sunday, as JavaScript's getDay(). */
    val weekday: Int get() = date.dayOfWeek.value % 7

    override fun compareTo(other: DayKey) = date.compareTo(other.date)
    override fun toString() = "%04d-%02d-%02d".format(year, month, day)

    companion object {
        fun of(d: LocalDate) = DayKey(d.year, d.monthValue, d.dayOfMonth)
        fun today() = of(LocalDate.now())
        fun parse(s: String): DayKey? {
            val p = s.split("-").mapNotNull { it.toIntOrNull() }
            if (p.size != 3) return null
            return runCatching { of(LocalDate.of(p[0], p[1], p[2])) }.getOrNull()
        }
    }
}

object DayKeySerializer : KSerializer<DayKey> {
    override val descriptor = PrimitiveSerialDescriptor("DayKey", PrimitiveKind.STRING)
    override fun serialize(encoder: Encoder, value: DayKey) = encoder.encodeString(value.toString())
    override fun deserialize(decoder: Decoder) = DayKey.parse(decoder.decodeString()) ?: error("bad day")
}
