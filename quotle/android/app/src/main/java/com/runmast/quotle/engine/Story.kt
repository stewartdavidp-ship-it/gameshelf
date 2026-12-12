package com.runmast.quotle.engine

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import java.net.URI

/**
 * quotle.info's research record for one quote (https://quotle.info/data/quotes/<slug>.json): where the words come from, the
 * fact-check (who it gets wrongly credited to), the story behind it and the author. Every field is optional and read
 * leniently, so a record the site later extends still reads. As Story.swift.
 */
data class Story(
    val dayNumber: Int? = null,
    val confidence: String? = null,
    val creditedTo: String? = null,
    val answer: Answer? = null,
    val misattribution: Check? = null,
    val context: Context? = null,
    val author: Author? = null,
) {
    data class Answer(val label: String?, val authorName: String?, val sourceLine: String?)
    data class Item(val scope: String?, val who: String?, val tag: String?, val why: String?)
    data class Check(val heading: String?, val intro: String?, val items: List<Item>)
    data class Context(val heading: String?, val lead: List<String>)
    data class Author(val name: String?, val slug: String?, val bio: String?)

    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        private fun JsonElement?.obj() = this as? JsonObject
        private fun JsonObject?.str(k: String) = (this?.get(k) as? JsonPrimitive)?.takeIf { it.isString }?.contentOrNull

        /** Reads a record, or null when it isn't one. */
        fun parse(text: String): Story? = runCatching {
            val o = json.parseToJsonElement(text).obj() ?: return null
            val a = o["answer"].obj()
            val m = o["misattribution"].obj()
            val c = o["context"].obj()
            val au = o["author"].obj()
            Story(
                dayNumber = (o["dayNumber"] as? JsonPrimitive)?.intOrNull,
                confidence = o.str("confidence"),
                creditedTo = o.str("creditedTo"),
                answer = a?.let { Answer(it.str("label"), it.str("authorName"), it.str("sourceLine")) },
                misattribution = m?.let {
                    Check(it.str("heading"), it.str("intro"), (it["items"] as? JsonArray)?.mapNotNull { e ->
                        e.obj()?.let { i -> Item(i.str("scope"), i.str("who"), i.str("tag"), i.str("why")) }
                    } ?: emptyList())
                },
                context = c?.let {
                    val lead = when (val l = it["lead"]) {
                        is JsonArray -> l.mapNotNull { e -> (e as? JsonPrimitive)?.contentOrNull }
                        is JsonPrimitive -> listOfNotNull(l.contentOrNull)
                        else -> emptyList()
                    }
                    Context(it.str("heading"), lead)
                },
                author = au?.let { Author(it.str("name"), it.str("slug"), it.str("bio")) },
            )
        }.getOrNull()

        /** Lowercase letters only, as the website compares names. */
        fun nameKey(s: String) = s.lowercase().filter { it in 'a'..'z' }

        /** The website splits "who" on "/", ";", "," and " and ". */
        fun splitNames(who: String) = who.replace(" and ", "\u0001").split('/', ';', ',', '\u0001').filter { it.isNotEmpty() }

        private val skip = Regex("related|precursor|kindred|the idea|concept|different quote|variant", RegexOption.IGNORE_CASE)
    }

    /**
     * The game's other people that the fact-check says this quote gets wrongly credited to. Only names in the game's own list
     * can be guessed, so only those count; items about a related idea or an older precursor aren't a mix-up of these words.
     * The website's quoteMixupNames, rule for rule.
     */
    fun mixupNames(quote: Quote, authors: List<String>): List<String> {
        val byKey = HashMap<String, String>()
        for (a in authors) byKey.putIfAbsent(nameKey(a), a)
        val names = ArrayList<String>()
        for (item in misattribution?.items ?: emptyList()) {
            val about = Rich.text(item.tag ?: "") + " " + Rich.text(item.scope ?: "")
            if (skip.containsMatchIn(about)) continue
            for (part in splitNames(item.who ?: "")) {
                val name = byKey[nameKey(Rich.text(part))] ?: continue
                if (name != quote.name && name !in names) names.add(name)
            }
        }
        return names
    }

    /** The research says these aren't quite the words, or the attribution is disputed: the after-game story says so. */
    val isVerified get() = confidence == "verified"

    /** "Right person, but not quite these words" when the research names the same person. */
    fun rightPerson(quote: Quote) =
        nameKey(Rich.text(answer?.authorName ?: "")) == nameKey(quote.name) || nameKey(creditedTo ?: "") == nameKey(quote.name)
}

/**
 * The light HTML in quotle.info's records (em, strong, links, named entities) as runs of styled text, and as plain text. The
 * screen turns the runs into Compose text; the engine needs only the plain text.
 */
object Rich {
    data class Run(val text: String, val bold: Boolean, val italic: Boolean, val link: String?)

    fun text(html: String) = runs(html).joinToString("") { it.text }.trim()

    /** Keeps bold, italics and https links (relative ones resolved against quotle.info); drops every other tag. */
    fun runs(html: String): List<Run> {
        val out = ArrayList<Run>()
        var bold = 0; var italic = 0
        val links = ArrayList<String?>()
        val buffer = StringBuilder()
        fun flush() {
            if (buffer.isEmpty()) return
            out.add(Run(decode(buffer.toString()), bold > 0, italic > 0, links.lastOrNull()))
            buffer.clear()
        }
        var i = 0
        while (i < html.length) {
            val close = if (html[i] == '<') html.indexOf('>', i) else -1
            if (close > 0) {
                flush()
                val tag = html.substring(i + 1, close).trim()
                val closing = tag.startsWith("/")
                val name = tag.trimStart('/').takeWhile { it.isLetter() }.lowercase()
                when (name) {
                    "strong", "b" -> bold += if (closing) -1 else 1
                    "em", "i" -> italic += if (closing) -1 else 1
                    "a" -> if (closing) { if (links.isNotEmpty()) links.removeAt(links.size - 1) } else links.add(href(tag))
                    "br" -> buffer.append('\n')
                    "p" -> if (closing) buffer.append('\n')
                }
                bold = maxOf(0, bold); italic = maxOf(0, italic)
                i = close + 1
            } else {
                buffer.append(html[i]); i++
            }
        }
        flush()
        return out
    }

    private fun href(tag: String): String? {
        val raw = Regex("""href\s*=\s*"([^"]*)"""").find(tag)?.groupValues?.get(1) ?: return null
        return runCatching { URI("https://quotle.info/").resolve(decode(raw).trim()).toString() }.getOrNull()
            ?.takeIf { it.startsWith("https://") }
    }

    private val named = mapOf(
        "amp" to "&", "lt" to "<", "gt" to ">", "quot" to "\"", "apos" to "'", "nbsp" to " ",
        "rsquo" to "’", "lsquo" to "‘", "rdquo" to "”", "ldquo" to "“",
        "mdash" to "—", "ndash" to "–", "hellip" to "…", "middot" to "·", "eacute" to "é",
        "egrave" to "è", "aacute" to "á", "agrave" to "à", "oacute" to "ó", "uuml" to "ü", "ouml" to "ö", "auml" to "ä",
        "ccedil" to "ç", "iacute" to "í", "ntilde" to "ñ", "times" to "×", "deg" to "°", "frac12" to "½", "prime" to "′", "Prime" to "″",
    )

    fun decode(s: String): String {
        if ('&' !in s) return s
        val out = StringBuilder()
        var i = 0
        while (i < s.length) {
            if (s[i] == '&') {
                val semi = s.indexOf(';', i)
                if (semi in (i + 1)..(i + 11)) {
                    val name = s.substring(i + 1, semi)
                    val value = when {
                        name.startsWith("#x") || name.startsWith("#X") -> name.drop(2).toIntOrNull(16)?.let { String(Character.toChars(it)) }
                        name.startsWith("#") -> name.drop(1).toIntOrNull()?.let { String(Character.toChars(it)) }
                        else -> named[name]
                    }
                    if (value != null) { out.append(value); i = semi + 1; continue }
                }
            }
            out.append(s[i]); i++
        }
        return out.toString()
    }
}
