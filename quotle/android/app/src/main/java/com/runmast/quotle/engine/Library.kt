package com.runmast.quotle.engine

import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import java.io.InputStream
import java.net.URLEncoder
import java.text.Collator
import java.text.Normalizer
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import java.util.Locale

/** Quotle's fixed rules and addresses, the same as gameshelf.co/quotle (quotle/index.html) and the iPhone app (quotle/ios). */
object Quotle {
    const val TRIES = 4
    val launch = DayKey(2026, 1, 26)
    const val GAME_URL = "https://gameshelf.co/quotle/"
    /** The Game Shelf app opens the game at gameshelf-quotle://today, as on the iPhone. */
    const val SCHEME = "gameshelf-quotle"
    const val FEED_URL = "https://quotle.info/data/game/feed.json"

    private fun path(slug: String) = URLEncoder.encode(slug, "UTF-8").replace("+", "%20")
    fun recordUrl(slug: String) = "https://quotle.info/data/quotes/${path(slug)}.json"
    fun pageUrl(slug: String) = "https://quotle.info/who-said/${path(slug)}/?from=game"
}

/** A calendar day on the phone's own clock. The quote changes at local midnight, as on the website. */
@Serializable(with = DayKeySerializer::class)
data class DayKey(val year: Int, val month: Int, val day: Int) : Comparable<DayKey> {
    val date: LocalDate get() = LocalDate.of(year, month, day)

    fun adding(days: Int): DayKey = of(date.plusDays(days.toLong()))

    /** Calendar days from this to [other] (positive when [other] is later), by date parts: the website's calendarDaysBetween. */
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

object DayKeySerializer : KSerializer<DayKey> {
    override val descriptor = PrimitiveSerialDescriptor("DayKey", PrimitiveKind.STRING)
    override fun serialize(encoder: Encoder, value: DayKey) = encoder.encodeString(value.toString())
    override fun deserialize(decoder: Decoder) = DayKey.parse(decoder.decodeString()) ?: error("bad day")
}

/** One quote, as the website's `quotes` holds it. `number` is the quote's own index ("Quote #625"). */
@Serializable
data class Quote(
    @SerialName("index") val number: Int,
    val text: String,
    val author: String,
    val gender: String,
    val category: String,
    val period: String,
    val difficulty: Int = 5,
    val hint: String? = null,
    val location: String? = null,
    val year: String? = null,
    val slug: String? = null,
    val authorSlug: String? = null,
    /** The person's name as the game lists it, when the data spells them another way too ("C. S. Lewis" and "C.S. Lewis").
     *  Library sets it. The daily order still reads [author], as the website does. */
    val person: String? = null,
) {
    /** Who said it, as you guess and see it. */
    val name: String get() = person ?: author
    /** The text as shown: the website drops a final period. */
    val shownText: String get() = if (text.endsWith(".")) text.dropLast(1) else text
}

/**
 * quotle.info's published schedule (https://quotle.info/data/game/feed.json): from [from], day k plays the quote numbered
 * `days[k]`. Past days and the next 60 are locked there, so a saved copy gives the same answer as a fresh one.
 */
@Serializable
data class Feed(val version: Int, val from: String, val lockedThrough: String? = null, val days: List<Int>, val quotes: List<Quote>) {
    val isUsable get() = version == 1 && DayKey.parse(from) != null && days.isNotEmpty() && quotes.isNotEmpty()
}

/** quotle-data.json, made by quotle/ios/tools/gen-quotes.mjs: the site's quotes, a copy of the feed, the author histories. */
@Serializable
data class DataFile(val builtIn: List<Quote>, val feed: Feed? = null, val contexts: Map<String, String>? = null) {
    companion object {
        val json = Json { ignoreUnknownKeys = true; explicitNulls = false }
        fun load(input: InputStream): DataFile = json.decodeFromString(serializer(), input.bufferedReader().readText())
    }
}

/**
 * Every quote the game can play and every person you can guess, with the website's daily order. Built from the site's own
 * quote list plus quotle.info's feed, exactly as the site's applyGameFeed does it. Step for step Library.swift.
 */
class Library(builtIn: List<Quote>, feed: Feed?, val contexts: Map<String, String> = emptyMap()) {
    companion object {
        /** Before this day the website used its first rule (file order), kept so old days don't change. */
        val spreadFrom = DayKey(2026, 10, 12)
        const val SPREAD_FROM_POSITION = 258
        const val AUTHOR_GAP = 14
        val feedFrom = DayKey(2026, 10, 15)

        /** Letters and digits only, accents folded, lower case: "C. S. Lewis" and "C.S. Lewis" give the same key. */
        fun personKey(name: String): String {
            val folded = Normalizer.normalize(name, Normalizer.Form.NFD).replace(Regex("\\p{M}+"), "").lowercase(Locale.US)
            val key = folded.filter { it.isLetterOrDigit() }
            return key.ifEmpty { name }
        }

        fun of(file: DataFile) = Library(file.builtIn, file.feed, file.contexts ?: emptyMap())
    }

    val quotes: List<Quote>
    /** How many quotes are the site's own (the rest came from the feed). Days before the feed are counted over these only. */
    val baseCount: Int = builtIn.size
    val feed: Feed? = feed?.takeIf { it.isUsable }
    /** Everyone you can guess, A to Z. */
    val authors: List<String>
    private val position = HashMap<Int, Int>()
    private val firstQuote = HashMap<String, Int>()
    private val categories = HashMap<String, MutableSet<String>>()

    init {
        val list = builtIn.toMutableList()
        list.forEachIndexed { i, q -> position[q.number] = i }
        this.feed?.let { usable ->
            for (fq in usable.quotes) {
                val at = position[fq.number]
                if (at != null) {
                    list[at] = list[at].copy(slug = fq.slug, authorSlug = fq.authorSlug)
                } else {
                    list.add(fq)
                    position[fq.number] = list.size - 1
                }
            }
        }
        // One name per person: spellings that differ only in spaces, dots or accents become the first one in the list, so the
        // person is listed once and either spelling is the right answer.
        val spelling = HashMap<String, String>()
        for (i in list.indices) {
            val key = personKey(list[i].author)
            val first = spelling[key]
            if (first != null) {
                if (first != list[i].author) list[i] = list[i].copy(person = first)
            } else {
                spelling[key] = list[i].author
            }
        }
        quotes = list
        for ((i, q) in quotes.withIndex()) {
            if (q.name !in firstQuote) firstQuote[q.name] = i
            categories.getOrPut(q.name) { mutableSetOf() }.add(q.category)
        }
        val collator = Collator.getInstance(Locale.US).apply { strength = Collator.SECONDARY }
        authors = firstQuote.keys.sortedWith { a, b -> collator.compare(a, b).takeIf { it != 0 } ?: a.compareTo(b) }
    }

    fun quote(number: Int): Quote? = position[number]?.let { quotes[it] }

    /** What the game knows about a person: the website reads their FIRST quote in the list for gender and era. */
    fun profile(author: String): Quote? = firstQuote[author]?.let { quotes[it] }

    /** Whether any of this person's quotes is in [category] (the website's rule for people like Einstein or MLK). */
    fun hasCategory(author: String, category: String) = categories[author]?.contains(category) ?: false

    // The daily order (the website's quoteIndexForDate)

    /** The day's quote. [zone] is the phone's: the first rule's day count depends on its time zone, as on the website. */
    fun quoteFor(day: DayKey, zone: ZoneId = ZoneId.systemDefault()): Quote = quotes[positionFor(day, zone)]

    fun positionFor(day: DayKey, zone: ZoneId = ZoneId.systemDefault()): Int {
        if (day < spreadFrom) return legacyPosition(day, zone)
        feedPosition(day)?.let { return it }
        return spreadPosition(day)
    }

    /**
     * The first rule, file order from launch. It counts milliseconds between local midnights and rounds down, so it runs a
     * day behind during daylight saving. The website does that too, and old days must not move.
     */
    private fun legacyPosition(day: DayKey, zone: ZoneId): Int {
        fun midnight(d: DayKey) = d.date.atStartOfDay(zone).toInstant().toEpochMilli()
        val days = Math.floorDiv(midnight(day) - midnight(Quotle.launch), 86_400_000L).toInt()
        return ((days % baseCount) + baseCount) % baseCount
    }

    private fun feedPosition(day: DayKey): Int? {
        val f = feed ?: return null
        if (day < feedFrom) return null
        val from = DayKey.parse(f.from) ?: return null
        val k = from.daysTo(day)
        if (k < 0 || k >= f.days.size) return null
        return position[f.days[k]]
    }

    // The spread order (from 2026-10-12, when there's no feed day)

    private class Plan(val first: List<Int>, val cycles: MutableList<List<Int>>, var lastPlayed: List<Int>)
    private var plan: Plan? = null

    @Synchronized
    private fun spreadPosition(day: DayKey): Int {
        val p = plan ?: run {
            val all = (0 until baseCount).toList()
            val recent = all.subList(SPREAD_FROM_POSITION - AUTHOR_GAP, SPREAD_FROM_POSITION)
            val first = spreadOrder(all.subList(SPREAD_FROM_POSITION, all.size), recent, stopWhenStuck = true)
            Plan(first, mutableListOf(), recent + first).also { plan = it }
        }
        val k = spreadFrom.daysTo(day)
        if (k < p.first.size) return p.first[k]
        val n = baseCount
        val pass = (k - p.first.size) / n
        while (p.cycles.size <= pass) {
            val next = spreadOrder((0 until n).toList(), p.lastPlayed.takeLast(AUTHOR_GAP), stopWhenStuck = false)
            p.cycles.add(next)
            p.lastPlayed = next
        }
        return p.cycles[pass][(k - p.first.size) % n]
    }

    /**
     * Categories get days in proportion to their size, evenly spaced; an author never repeats within [AUTHOR_GAP] days unless
     * nothing else is left (with [stopWhenStuck], stop there instead). Step for step the website's spreadOrder.
     */
    private fun spreadOrder(pool: List<Int>, recent: List<Int>, stopWhenStuck: Boolean): List<Int> {
        val left = pool.toMutableList()
        val played = recent.toMutableList()
        val total = HashMap<String, Double>()
        val placed = HashMap<String, Double>()
        for (i in left) for (key in listOf("c:" + quotes[i].category, "a:" + quotes[i].author)) {
            total[key] = (total[key] ?: 0.0) + 1
            placed[key] = 0.0
        }
        fun pace(key: String) = (placed[key]!! + 0.5) / total[key]!!
        fun before(i: Int, j: Int): Boolean {
            val c = pace("c:" + quotes[i].category) - pace("c:" + quotes[j].category)
            return if (c != 0.0) c < 0 else pace("a:" + quotes[i].author) < pace("a:" + quotes[j].author)
        }
        val out = ArrayList<Int>()
        while (left.isNotEmpty()) {
            val recentAuthors = played.takeLast(AUTHOR_GAP).map { quotes[it].author }.toSet()
            var pick = -1
            for (strict in listOf(true, false)) {
                for ((pos, i) in left.withIndex()) {
                    if (strict && quotes[i].author in recentAuthors) continue
                    if (pick < 0 || before(i, left[pick])) pick = pos
                }
                if (pick >= 0) break
                if (stopWhenStuck) return out
            }
            val chosen = left.removeAt(pick)
            placed["c:" + quotes[chosen].category] = placed["c:" + quotes[chosen].category]!! + 1
            placed["a:" + quotes[chosen].author] = placed["a:" + quotes[chosen].author]!! + 1
            out.add(chosen)
            played.add(chosen)
        }
        return out
    }
}
