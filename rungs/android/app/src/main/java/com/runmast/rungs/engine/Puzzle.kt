package com.runmast.rungs.engine

import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import java.io.InputStream
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.temporal.ChronoUnit

/** Rungs' fixed rules, the same as gameshelf.co/rungs (rungs/index.html) and the iPhone app (rungs/ios). */
object Rungs {
    const val MAX_ATTEMPTS = 4
    const val RUNG_COUNT = 4
    const val GAME_URL = "https://gameshelf.co/rungs/"
    const val DEFAULT_HINT = "One word in each phrase is a step on the ladder. It can be either word."
}

/** A calendar day on the phone's own clock. The puzzle changes at local midnight, as on the website. */
@Serializable(with = DayKeySerializer::class)
data class DayKey(val year: Int, val month: Int, val day: Int) : Comparable<DayKey> {
    val date: LocalDate get() = LocalDate.of(year, month, day)

    fun adding(days: Int): DayKey = of(date.plusDays(days.toLong()))

    /** Whole calendar days from this to [other] (positive when [other] is later). */
    fun daysTo(other: DayKey): Int = ChronoUnit.DAYS.between(date, other.date).toInt()

    /** The website's getDailySeed: the date as the number YYYYMMDD. */
    val seed: Int get() = year * 10000 + month * 100 + day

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

@Serializable
data class Item(val id: Int, val display: String, val type: String = "text")

/** How a puzzle hides its ladder (the website's `kind`). Nothing on the board says which; Hint says how. */
enum class Kind(val label: String) {
    word("A word in each phrase"),
    phrase("The whole phrase"),
    anagram("A scrambled word"),
    letters("Letters or initials"),
    hidden("A word hidden inside"),
    straddle("Across the gap"),
}

/** One puzzle, exactly as the website stores it. */
@Serializable
data class Puzzle(
    val items: List<Item>,
    val pairs: List<List<Int>>,
    /** order[rung] is the pair that belongs on that rung, bottom first. */
    val order: List<Int>,
    /** The key word of each pair (null when the step isn't one word). */
    val keys: List<Int?>,
    val stackName: String,
    val ladder: String? = null,
    val decoys: List<String>,
    val difficulty: String,
    val kind: String? = null,
    val hint: String? = null,
    val marks: List<String>? = null,
    val codes: List<String>? = null,
) {
    val kindValue: Kind get() = runCatching { Kind.valueOf(kind ?: "word") }.getOrDefault(Kind.word)
    val hintText: String get() = hint ?: Rungs.DEFAULT_HINT

    fun word(id: Int): String = items.firstOrNull { it.id == id }?.display ?: "?"

    /** A picture (an emoji) rather than a word: drawn bigger on its tile, and held to see it bigger still. */
    fun isPicture(id: Int): Boolean = items.firstOrNull { it.id == id }?.type == "emoji"
    val hasPictures: Boolean get() = items.any { it.type == "emoji" }

    /** Which of the puzzle's pairs these two words are, in either order; null when they aren't a pair. */
    fun pairIndex(pair: List<Int>): Int? {
        if (pair.size != 2) return null
        val i = pairs.indexOfFirst { (it[0] == pair[0] && it[1] == pair[1]) || (it[0] == pair[1] && it[1] == pair[0]) }
        return if (i >= 0) i else null
    }

    data class Run(val text: String, val lit: Boolean)

    /** A pair's phrase as runs of text per word, with the part that is the ladder's step lit (the website's phraseHTML). */
    fun phrase(pairIndex: Int, lit: Boolean): List<List<Run>> {
        val ids = pairs[pairIndex]
        val key = keys[pairIndex]
        val code = codes?.getOrNull(pairIndex)
        val kind = kindValue
        if (lit && kind == Kind.straddle && code != null) {
            val w1 = word(ids[0]); val w2 = word(ids[1])
            for (j in 1 until code.length) {
                val head = code.take(j); val tail = code.drop(j)
                if (w1.endsWith(head) && w2.startsWith(tail)) {
                    return listOf(listOf(Run(w1.dropLast(j), false), Run(w1.takeLast(j), true)),
                        listOf(Run(tail, true), Run(w2.drop(code.length - j), false))).map { r -> r.filter { it.text.isNotEmpty() } }
                }
            }
        }
        return ids.map { id ->
            val w = word(id)
            if (!lit) return@map listOf(Run(w, false))
            when {
                kind == Kind.phrase -> listOf(Run(w, true))
                kind == Kind.letters -> {
                    val n = if (key == null) 1 else if (id == key) (code?.length ?: 0) else 0
                    if (n > 0) listOf(Run(w.take(n), true), Run(w.drop(n), false)) else listOf(Run(w, false))
                }
                kind == Kind.hidden && id == key -> {
                    val at = if (code != null) w.indexOf(code) else -1
                    if (code != null && at >= 0) listOf(Run(w.substring(0, at), false), Run(code, true), Run(w.substring(at + code.length), false))
                    else listOf(Run(w, true))
                }
                else -> listOf(Run(w, id == key))
            }
        }.map { r -> r.filter { it.text.isNotEmpty() } }
    }
}

/**
 * The puzzles and the schedule: gameshelf.co/rungs/puzzles.json, the same file the website reads. A copy is built into the
 * app (the build packs rungs/puzzles.json); PuzzleUpdates downloads the current one and keeps the last good copy.
 */
@Serializable
data class PuzzleBook(
    val launch: String,
    val practiceStart: String,
    val schedule: List<Part>,
    val tutorial: Puzzle,
    val puzzles: List<Puzzle>,
) {
    /** From Rungs #[from] on: puzzles[start], then the next, going round the first [count] puzzles. */
    @Serializable
    data class Part(val from: Int, val start: Int, val count: Int)

    /** The first day the Past climbs calendar offers (the website's PRACTICE_START). */
    val firstPracticeDay: DayKey get() = DayKey.parse(practiceStart)!!

    /** Every puzzle and the schedule are whole, so no day can land on a missing or broken puzzle (as gen-puzzles.mjs checks). */
    val isUsable: Boolean get() {
        fun whole(p: Puzzle): Boolean {
            val ids = p.items.map { it.id }.toSet()
            return p.items.size == 8 && ids.size == 8 && p.pairs.size == 4 && p.pairs.all { it.size == 2 } &&
                p.pairs.flatten().toSet() == ids && p.order.size == 4 && p.order.toSet() == setOf(0, 1, 2, 3) &&
                p.keys.size == 4 && p.decoys.size == 3
        }
        if (DayKey.parse(launch) == null || DayKey.parse(practiceStart) == null || puzzles.isEmpty() || schedule.isEmpty()) return false
        if (!whole(tutorial) || !puzzles.all(::whole)) return false
        return schedule.withIndex().all { (i, part) ->
            part.count in 1..puzzles.size && part.start in 0 until part.count && part.from >= 1 &&
                (i == 0 || part.from > schedule[i - 1].from)
        }
    }

    companion object {
        val json = Json { ignoreUnknownKeys = true }
        /** The book in use: the newer of the built-in copy and the last download (PuzzleUpdates). */
        @Volatile lateinit var shared: PuzzleBook
        fun load(input: InputStream): PuzzleBook = json.decodeFromString(serializer(), input.bufferedReader().readText())

        /** A file's book, or null when it can't be read or fails the checks. */
        fun decode(text: String): PuzzleBook? =
            runCatching { json.decodeFromString(serializer(), text) }.getOrNull()?.takeIf { it.isUsable }
    }
}

/** Which puzzle plays on a day, the website's way, step for step (the iPhone app's Schedule). */
object Schedule {
    /** The website's `new Date('2026-01-15')`: midnight UTC on the launch day. */
    fun launchInstant(book: PuzzleBook): Instant = DayKey.parse(book.launch)!!.date.atStartOfDay(ZoneOffset.UTC).toInstant()

    /**
     * Days from launch, as the website counts them: both dates moved to local midnight (setHours(0,0,0,0)), the difference in
     * milliseconds divided by a day and rounded down. In a zone with daylight saving that repeats a count the day after the
     * clocks spring forward and skips one the day after they fall back. Copied on purpose.
     */
    fun daysSinceLaunch(day: DayKey, book: PuzzleBook = PuzzleBook.shared, zone: ZoneId = ZoneId.systemDefault()): Int {
        val launch = launchInstant(book).atZone(zone).toLocalDate().atStartOfDay(zone).toInstant().toEpochMilli()
        val today = day.date.atStartOfDay(zone).toInstant().toEpochMilli()
        return Math.floorDiv(today - launch, 86_400_000L).toInt()
    }

    /** The website's getPuzzleNumber: Rungs #1 on launch day. */
    fun number(day: DayKey, book: PuzzleBook = PuzzleBook.shared, zone: ZoneId = ZoneId.systemDefault()): Int =
        maxOf(1, daysSinceLaunch(day, book, zone) + 1)

    /**
     * The website's puzzleIndexForDay(getPuzzleNumber() - 1): the latest schedule part that has started (the first part,
     * counted backwards, before any has), and how far into its round this day is.
     */
    fun index(day: DayKey, book: PuzzleBook = PuzzleBook.shared, zone: ZoneId = ZoneId.systemDefault()): Int =
        index(number(day, book, zone), book)

    fun index(number: Int, book: PuzzleBook): Int {
        val part = book.schedule.lastOrNull { number >= it.from } ?: book.schedule[0]
        val n = part.count
        return (((part.start + number - part.from) % n) + n) % n
    }

    /**
     * The website's shuffleWithSeed: an LCG and a Fisher–Yates shuffle, in JavaScript's double arithmetic. The product can
     * pass 2^53, so it's rounded as a double before `& 0x7fffffff`, exactly as the browser does.
     */
    fun <T> shuffle(array: List<T>, seed: Int): List<T> {
        val a = array.toMutableList()
        var state = seed.toDouble()
        fun random(): Double {
            val product = state * 1_103_515_245.0
            val sum = product + 12_345.0
            state = (sum.toLong() and 0x7fff_ffffL).toDouble()
            return state / 0x7fff_ffff.toDouble()
        }
        var i = a.size - 1
        while (i > 0) {
            val j = Math.floor(random() * (i + 1)).toInt()
            val t = a[i]; a[i] = a[j]; a[j] = t
            i -= 1
        }
        return a
    }
}
