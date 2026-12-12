package com.runmast.gameshelf.data

import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.doubleOrNull
import java.io.File
import java.time.LocalDate

/** A day, as the games write it: "yyyy-MM-dd" in the phone's own time zone. */
@Serializable(with = DayKey.Serializer::class)
data class DayKey(val date: LocalDate) : Comparable<DayKey> {
    val year get() = date.year
    val month get() = date.monthValue
    val day get() = date.dayOfMonth

    fun adding(days: Int) = DayKey(date.plusDays(days.toLong()))
    override fun compareTo(other: DayKey) = date.compareTo(other.date)
    override fun toString() = date.toString()

    companion object {
        /** Set by debug builds (gsDay) for the tap test's fixed day. */
        var fixedToday: DayKey? = null
        fun today() = fixedToday ?: DayKey(LocalDate.now())
        fun of(year: Int, month: Int, day: Int) = DayKey(LocalDate.of(year, month, day))
        fun parse(text: String?): DayKey? = text?.take(10)?.let { runCatching { DayKey(LocalDate.parse(it)) }.getOrNull() }
    }

    object Serializer : KSerializer<DayKey> {
        override val descriptor = PrimitiveSerialDescriptor("DayKey", PrimitiveKind.STRING)
        override fun serialize(encoder: Encoder, value: DayKey) = encoder.encodeString(value.toString())
        override fun deserialize(decoder: Decoder) = parse(decoder.decodeString()) ?: DayKey(LocalDate.of(2000, 1, 1))
    }
}

/**
 * One finished game on one day. From a game app's results (source "android-app" or "ios-app"), or pasted into Game Shelf
 * (source "paste"). The games' results are the website's Game Shelf payload: see slate/android's ShelfPayload.kt and its
 * siblings in the other games, and the iPhone app's Results.swift, which this mirrors.
 */
@Serializable
data class ShelfResult(
    val gameId: String,
    val gameName: String? = null,
    val gameIcon: String? = null,
    val day: DayKey,
    val puzzleId: String? = null,
    val puzzleNumber: Int? = null,
    val won: Boolean,
    val score: Int? = null,
    val attempts: Int? = null,
    val maxAttempts: Int? = null,
    val hintsUsed: Int? = null,
    val gaveUp: Boolean = false,
    val perfect: Boolean = false,
    /** Parity writes one result per level a day ("easy daily", "hard daily"); the others write one. */
    val mode: String? = null,
    val difficulty: String? = null,
    val grid: String? = null,
    /** A short line for the result ("3/6", "2 consonants"). The games' `scoreLine`, or the website parser's `score`. */
    val scoreLine: String? = null,
    val shareText: String? = null,
    val source: String,
    val timestamp: String? = null,
    /** The streak the game itself reported, if any. Game Shelf works out its own from the history. */
    val reportedStreak: Int? = null,
) {
    val id get() = "$gameId|$day|${mode ?: ""}"
    val fromApp get() = source == "android-app" || source == "ios-app"

    /** The line shown under the game's name. */
    val summary: String get() {
        scoreLine?.let { if (it.isNotEmpty() && it.length <= 40 && '\n' !in it) return it }
        if (gaveUp) return "Gave up"
        if (attempts != null && maxAttempts != null) return if (won) "$attempts/$maxAttempts" else "X/$maxAttempts"
        if (score != null) return "Score $score"
        return if (won) "Solved" else "Not solved"
    }

    /** A grid short enough to show. */
    val shortGrid get() = grid?.takeIf { it.length <= 80 }
}

/**
 * Reads the results every runMast game app keeps: { "latest": payload, "history": [payload, …] }. The games differ in small
 * ways (streak as a number or {current, max}, difficulty as text or a number, missing grid or puzzle number), so this reads
 * plain JSON and takes what's there rather than one strict shape. The same rules as the iPhone app's ResultsReader.
 */
object ResultsReader {
    private val json = Json { ignoreUnknownKeys = true; isLenient = true }

    /** Every result in every .json file in a folder: newest first, one per game, day and mode. */
    fun results(folder: File): List<ShelfResult> {
        val out = LinkedHashMap<String, ShelfResult>()
        for (f in folder.listFiles { f -> f.extension == "json" }.orEmpty().sortedBy { it.name }) {
            for (r in results(runCatching { f.readText() }.getOrDefault(""), f.nameWithoutExtension)) out.putIfAbsent(r.id, r)
        }
        return out.values.sortedWith(compareByDescending<ShelfResult> { it.day }.thenByDescending { it.gameId })
    }

    /** Every result in one file, newest first, one per game, day and mode. A broken file gives none. */
    fun results(text: String, fallbackGameId: String): List<ShelfResult> {
        val root = runCatching { json.parseToJsonElement(text) as? JsonObject }.getOrNull() ?: return emptyList()
        val payloads = mutableListOf<JsonObject>()
        (root["latest"] as? JsonObject)?.let(payloads::add)
        (root["history"] as? JsonArray)?.forEach { (it as? JsonObject)?.let(payloads::add) }
        val seen = HashSet<String>()
        return payloads.mapNotNull { result(it, fallbackGameId) }.filter { seen.add(it.id) }
    }

    /** One payload. Null if it has no usable day. */
    fun result(p: JsonObject, fallbackGameId: String): ShelfResult? {
        val res = p["result"] as? JsonObject ?: JsonObject(emptyMap())
        val meta = p["meta"] as? JsonObject ?: JsonObject(emptyMap())
        // `date` is the local day in every game. Rungs' puzzleId is the UTC date (tomorrow, some evenings), so the day comes
        // from `date` first.
        val day = DayKey.parse(string(p["date"])) ?: DayKey.parse(string(p["puzzleId"])) ?: return null
        val streak = (p["streak"] as? JsonObject)?.let { int(it["current"]) } ?: int(p["streak"])
        return ShelfResult(
            gameId = string(p["gameId"]) ?: fallbackGameId,
            gameName = string(p["gameName"]),
            gameIcon = string(p["gameIcon"]),
            day = day,
            puzzleId = string(p["puzzleId"]),
            puzzleNumber = int(p["puzzleNumber"]),
            won = bool(res["won"]) ?: true,
            score = int(res["score"]),
            attempts = int(res["attempts"]),
            maxAttempts = int(res["maxAttempts"]),
            hintsUsed = int(res["hintsUsed"]),
            gaveUp = bool(res["gaveUp"]) ?: false,
            perfect = bool(res["perfect"]) ?: false,
            mode = string(meta["mode"]),
            difficulty = string(meta["difficulty"]),
            grid = string(p["grid"])?.ifEmpty { null },
            scoreLine = string(p["scoreLine"])?.ifEmpty { null },
            shareText = string(p["shareText"])?.ifEmpty { null },
            source = string(p["source"]) ?: "web",
            timestamp = string(p["timestamp"]),
            reportedStreak = streak,
        )
    }

    fun string(v: JsonElement?): String? {
        val p = v as? JsonPrimitive ?: return null
        if (p is JsonNull) return null
        if (p.isString) return p.content
        if (p.booleanOrNull != null) return null
        val d = p.doubleOrNull ?: return null
        return if (d == Math.floor(d) && !d.isInfinite()) d.toLong().toString() else d.toString()
    }

    fun int(v: JsonElement?): Int? {
        val p = v as? JsonPrimitive ?: return null
        if (p is JsonNull) return null
        if (p.isString) return p.content.toIntOrNull()
        if (p.booleanOrNull != null) return null
        return p.doubleOrNull?.toInt()
    }

    fun bool(v: JsonElement?): Boolean? {
        val p = v as? JsonPrimitive ?: return null
        if (p is JsonNull) return null
        if (p.isString) return when (p.content) { "true" -> true; "false" -> false; else -> null }
        return p.booleanOrNull ?: p.doubleOrNull?.let { it != 0.0 }
    }
}
