package com.runmast.quotle.data

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.runmast.quotle.engine.DataFile
import com.runmast.quotle.engine.DayKey
import com.runmast.quotle.engine.Feed
import com.runmast.quotle.engine.Library
import com.runmast.quotle.engine.Quote
import com.runmast.quotle.engine.Quotle
import com.runmast.quotle.engine.Story
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

/**
 * Where the quotes come from, so new ones arrive without an app update (as QuoteSource.swift).
 *
 * 1. The app carries the website's own quote list and a copy of quotle.info's schedule feed (quotle-data.json, the same file
 *    the iPhone app carries), so it plays with no connection from the first launch.
 * 2. When online it fetches the feed fresh, as the website does, and keeps it for next time. quotle.info locks past days and
 *    the next 60, so today's quote is the same from either copy.
 * 3. The story after the game, and the "Popular mix-up!" names, come from quotle.info's record for each quote. The next
 *    week's are saved ahead of time, so they work offline too.
 *
 * Nothing about the player is sent: these are plain downloads of public files.
 */
class QuoteSource(context: Context, private val offline: Boolean, storyFixture: String? = null) {
    private val app = context.applicationContext
    private val file: DataFile = app.assets.open("quotle-data.json").use(DataFile::load)
    private val builtIn = file.builtIn
    private val contexts = file.contexts ?: emptyMap()
    private val feedFile = File(app.filesDir, "Quotle/feed.json")
    private val storyFolder = File(app.cacheDir, "Quotle/stories")
    private val loading = HashMap<Int, Deferred<Story?>>()

    var library by mutableStateOf(run {
        // The newer of the copy in the app and the last one fetched (an app update can bring a newer one).
        val feed = listOfNotNull(file.feed, savedFeed()).filter { it.isUsable }.maxByOrNull { it.lockedThrough ?: "" }
        Library(builtIn, feed, contexts)
    }); private set
    val stories = mutableStateMapOf<Int, Story>()

    init {
        // Debug builds only: the tap test hands in a made-up quotle.info record, so "Popular mix-up!" can be tried offline.
        storyFixture?.let(Story::parse)?.let { s -> s.dayNumber?.let { stories[it] = s } }
    }

    private fun savedFeed(): Feed? = runCatching { DataFile.json.decodeFromString(Feed.serializer(), feedFile.readText()) }.getOrNull()

    private fun get(url: String): String? {
        val c = URL(url).openConnection() as HttpURLConnection
        return try {
            c.connectTimeout = 10_000; c.readTimeout = 10_000; c.useCaches = false
            c.setRequestProperty("Accept", "application/json")
            if (c.responseCode == 200) c.inputStream.bufferedReader().readText() else null
        } catch (_: Exception) { null } finally { c.disconnect() }
    }

    /** Fetches the schedule fresh. A refused or broken answer changes nothing. */
    suspend fun refresh() {
        if (offline) return
        val (text, feed) = withContext(Dispatchers.IO) {
            val t = get(Quotle.FEED_URL) ?: return@withContext null to null
            t to runCatching { DataFile.json.decodeFromString(Feed.serializer(), t) }.getOrNull()
        }
        if (text == null || feed == null || !feed.isUsable) return
        withContext(Dispatchers.IO) { runCatching { feedFile.parentFile!!.mkdirs(); feedFile.writeText(text) } }
        if (feed != library.feed) library = Library(builtIn, feed, contexts)
    }

    /** The record for a quote: from memory, then the phone, then quotle.info. Null when it can't be had. */
    suspend fun story(quote: Quote): Story? = coroutineScope {
        stories[quote.number]?.let { return@coroutineScope it }
        loading[quote.number]?.let { return@coroutineScope it.await() }
        val task = async(Dispatchers.IO) {
            val cached = File(storyFolder, "${quote.number}.json")
            runCatching { decode(cached.readText(), quote) }.getOrNull()?.let { return@async it }
            if (offline) return@async null
            val slug = library.quote(quote.number)?.slug ?: quote.slug ?: return@async null
            val text = get(Quotle.recordUrl(slug)) ?: return@async null
            val s = decode(text, quote) ?: return@async null
            runCatching { storyFolder.mkdirs(); cached.writeText(text) }
            s
        }
        loading[quote.number] = task
        val s = task.await()
        loading.remove(quote.number)
        if (s != null) stories[quote.number] = s
        s
    }

    /** Guards against a slug that no longer points at this quote, as the website does. */
    private fun decode(text: String, quote: Quote): Story? {
        val s = Story.parse(text) ?: return null
        if (s.dayNumber != null && s.dayNumber != quote.number) return null
        return s
    }

    /** Saves the stories for today and the next six days, so they're there with no connection. */
    suspend fun prefetch(from: DayKey, days: Int = 7) {
        for (offset in 0 until days) story(library.quoteFor(from.adding(offset)))
    }

    /** The people this quote is famously, wrongly credited to (a guess at one is a "Popular mix-up!"). */
    fun mixups(quote: Quote): List<String> = stories[quote.number]?.mixupNames(quote, library.authors) ?: emptyList()

    /** The website's own short history of the author, for when quotle.info's story can't be had. */
    fun fallbackContext(quote: Quote): String? = library.contexts[quote.author] ?: library.contexts[quote.name]
}
