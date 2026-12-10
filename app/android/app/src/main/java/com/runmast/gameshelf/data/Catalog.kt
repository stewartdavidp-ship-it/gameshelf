package com.runmast.gameshelf.data

import android.content.Context
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset

/** One game in catalog.json, the same file gameshelf.co/app reads. Data, not code: new games arrive with the file. */
@Serializable
data class CatalogGame(
    val id: String,
    val name: String,
    val icon: String? = null,
    val url: String,
    val publisher: String? = null,
    val hasApp: Boolean? = null,
    val category: String? = null,
    val description: String? = null,
    val cadence: String? = null,
    val minutes: Int? = null,
    val platform: String? = null,
    val addedAt: String? = null,
) {
    /** When the game was added, as epoch milliseconds. */
    val addedMillis: Long? get() = addedAt?.let { a ->
        runCatching { Instant.parse(a).toEpochMilli() }.getOrNull()
            ?: runCatching { LocalDate.parse(a.take(10)).atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli() }.getOrNull()
    }

    val shelfGame: ShelfGame get() {
        val o = Original.find(id)
        return ShelfGame(id, o?.name ?: name, o?.icon ?: icon ?: "🎲", o?.color ?: ShelfGame.color(id), url)
    }

    /** "The New York Times · NYT Games · about 5 min". */
    val facts: String get() = listOfNotNull(
        publisher?.let { if (it.equals("nyt", true)) "The New York Times" else it.replaceFirstChar(Char::uppercase) },
        category, minutes?.let { "about $it min" }).joinToString(" · ")
}

@Serializable
data class CatalogFile(val schemaVersion: Int? = null, val generatedAt: String? = null, val games: List<CatalogGame> = emptyList())

/**
 * The game catalog: the copy built into the app (assets/catalog.json, made from app/catalog.json by
 * app/ios/tools/gen-data.mjs), replaced by the live https://gameshelf.co/app/catalog.json when the phone is online. New games
 * reach the app with the file, never with a new build.
 */
object CatalogSource {
    const val LIVE = "https://gameshelf.co/app/catalog.json"
    private val json = Json { ignoreUnknownKeys = true; isLenient = true; coerceInputValues = true }

    private fun cacheFile(context: Context) = File(context.cacheDir, "catalog.json")

    /** What the app has without the network: the last download, else the built-in copy. */
    fun offline(context: Context): List<CatalogGame> =
        runCatching { decode(cacheFile(context).readText()) }.getOrNull()?.takeIf { it.isNotEmpty() } ?: bundled(context)

    fun bundled(context: Context): List<CatalogGame> =
        runCatching { decode(context.assets.open("catalog.json").bufferedReader().use { it.readText() }) }.getOrNull().orEmpty()

    /** The live file, saved for next time. Null when offline or the file is broken (then the old copy stays). Blocking. */
    fun download(context: Context): List<CatalogGame>? = runCatching {
        val c = URL(LIVE).openConnection() as HttpURLConnection
        c.connectTimeout = 10_000; c.readTimeout = 10_000; c.useCaches = false
        c.setRequestProperty("Accept", "application/json")
        try {
            if (c.responseCode != 200) return null
            val text = c.inputStream.bufferedReader().use { it.readText() }
            val games = decode(text)?.takeIf { it.isNotEmpty() } ?: return null
            cacheFile(context).writeText(text)
            games
        } finally { c.disconnect() }
    }.getOrNull()

    /** Entries without an id, name or link are skipped, as the website does. */
    fun decode(text: String): List<CatalogGame>? {
        val file = runCatching { json.decodeFromString<CatalogFile>(text) }.getOrNull() ?: return null
        val seen = HashSet<String>()
        return file.games.filter { it.id.isNotEmpty() && it.name.isNotEmpty() && it.url.isNotEmpty() && seen.add(it.id) }
    }
}

/**
 * "New since your last visit": the website's catalogStats/markVisited. The visit is marked when the app goes to the
 * background, so games stay "new" for the whole visit that first shows them. On the very first visit nothing is new.
 */
object Visits {
    fun newGames(games: List<CatalogGame>, since: Long): List<CatalogGame> =
        if (since <= 0) emptyList() else games.filter { (it.addedMillis ?: 0) > since }
}
