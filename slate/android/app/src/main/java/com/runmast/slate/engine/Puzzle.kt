package com.runmast.slate.engine

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.io.InputStream
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/** Slate's fixed rules, the same as gameshelf.co/slate (slate/index.html) and the iPhone app (slate/ios). */
object Slate {
    val vowels = setOf('A', 'E', 'I', 'O', 'U')
    const val POINT_LIMIT = 50
    const val WORD_COUNT = 8
    const val WORD_LENGTH = 5
    val launch = DayKey(2026, 1, 9)
    const val GAME_URL = "https://gameshelf.co/slate/"

    fun isVowel(c: Char) = c in vowels
}

/** A calendar day on the phone's own clock. The puzzle changes at local midnight, as on the website. */
@Serializable(with = DayKeySerializer::class)
data class DayKey(val year: Int, val month: Int, val day: Int) : Comparable<DayKey> {
    val date: LocalDate get() = LocalDate.of(year, month, day)

    fun adding(days: Int): DayKey = of(date.plusDays(days.toLong()))

    /** Whole days from this to [other] (positive when [other] is later). Calendar days, so daylight saving can't shift it. */
    fun daysTo(other: DayKey): Int = ChronoUnit.DAYS.between(date, other.date).toInt()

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

object DayKeySerializer : kotlinx.serialization.KSerializer<DayKey> {
    override val descriptor = kotlinx.serialization.descriptors.PrimitiveSerialDescriptor(
        "DayKey", kotlinx.serialization.descriptors.PrimitiveKind.STRING)
    override fun serialize(encoder: kotlinx.serialization.encoding.Encoder, value: DayKey) = encoder.encodeString(value.toString())
    override fun deserialize(decoder: kotlinx.serialization.encoding.Decoder) =
        DayKey.parse(decoder.decodeString()) ?: error("bad day")
}

/** The word lists, generated from the website's file by slate/ios/tools/gen-words.mjs (one file for both phone apps). */
class Lexicon(val daily: List<String>, val valid: Set<String>) {
    /** How many daily words share each vowel pattern ("A__E_"), for the difficulty rating. */
    val patternCounts: Map<String, Int> = daily.groupingBy { pattern(it) }.eachCount()

    companion object {
        fun pattern(w: String) = w.map { if (Slate.isVowel(it)) it else '_' }.joinToString("")

        @Serializable private class File(val daily: List<String>, val valid: List<String>)

        fun load(stream: InputStream): Lexicon {
            val file = Json { ignoreUnknownKeys = true }.decodeFromString<File>(stream.bufferedReader().readText())
            return Lexicon(file.daily, file.valid.toSet())
        }

        /** Set once at startup (the app reads its asset; tests read the generated file). */
        lateinit var shared: Lexicon
    }
}

object Puzzle {
    /** Same formula as the website's getSeedForDate: YYYYMMDD × 377 + 12345. */
    fun seed(day: DayKey): Long = (day.year * 10000L + day.month * 100L + day.day) * 377L + 12345L

    /** The day's 8 words: the website's seeded shuffle (an LCG and Fisher–Yates), step for step. */
    fun words(day: DayKey, lexicon: Lexicon = Lexicon.shared): List<String> {
        val m = 4_294_967_296L
        var state = seed(day) % m
        fun random(): Double {
            state = (state * 1_664_525L + 1_013_904_223L) % m   // state < 2^32, so the product fits in a Long
            return state.toDouble() / m.toDouble()
        }
        val a = lexicon.daily.toMutableList()
        var i = a.size - 1
        while (i > 0) {
            val j = Math.floor(random() * (i + 1)).toInt()
            val t = a[i]; a[i] = a[j]; a[j] = t
            i--
        }
        return a.take(Slate.WORD_COUNT)
    }

    /** Puzzle #1 was 2026-01-09. */
    fun number(day: DayKey) = Slate.launch.daysTo(day) + 1
}
