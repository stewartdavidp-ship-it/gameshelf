package com.runmast.rungs.services

import android.content.Context
import com.runmast.rungs.engine.PuzzleBook
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

/**
 * Keeps the puzzles current (as PuzzleUpdates.swift). They live in one file on the website, gameshelf.co/rungs/puzzles.json,
 * so adding puzzles is a website publish, not a Play update. The app downloads the file when it opens or comes back to the
 * front, keeps the last good copy for when it's offline, and uses the copy built into the app until it has one.
 */
object PuzzleUpdates {
    const val URL_STRING = "https://gameshelf.co/rungs/puzzles.json"

    /** Off for automatic tests that pin a day (rungsDay), so a download can't change the board under them. */
    @Volatile var enabled = true

    /** A test copy to download instead (debug builds only: the rungsPuzzlesUrl extra). */
    @Volatile var testUrl: String? = null

    private fun savedFile(context: Context) = File(context.filesDir, "rungs-puzzles.json")

    fun builtIn(context: Context): PuzzleBook = context.assets.open("rungs-puzzles.json").use(PuzzleBook::load)

    /**
     * The book to start with: the last download, unless the built-in copy is further along (an app update can bring a newer
     * one), or there is no good download yet.
     */
    fun startingBook(context: Context): PuzzleBook {
        val built = builtIn(context)
        val saved = runCatching { savedFile(context).readText() }.getOrNull()?.let(PuzzleBook::decode) ?: return built
        return if (supersedes(saved, built)) saved else built
    }

    /**
     * Whether [new] may replace [old]: it has at least as many puzzles and schedule parts. A shorter list is an old copy (a
     * cache, or a download from before an app update), never what the website has now.
     */
    fun supersedes(new: PuzzleBook, old: PuzzleBook) =
        new.puzzles.size >= old.puzzles.size && new.schedule.size >= old.schedule.size

    @Volatile private var lastCheck = 0L

    /**
     * Downloads the file (at most every 15 minutes) and, when it's good and differs from the book in use, saves it and makes it
     * the book in use. Returns true then, so the caller can tell the game (GameModel.puzzlesChanged). Fails quietly.
     */
    suspend fun refresh(context: Context, now: Long = System.currentTimeMillis()): Boolean {
        if (!enabled || now - lastCheck < 15 * 60_000L) return false
        lastCheck = now
        val text = withContext(Dispatchers.IO) {
            runCatching {
                val connection = URL(testUrl ?: URL_STRING).openConnection() as HttpURLConnection
                connection.connectTimeout = 15_000
                connection.readTimeout = 20_000
                connection.setRequestProperty("Cache-Control", "no-cache")
                try {
                    if (connection.responseCode == 200) connection.inputStream.bufferedReader().readText() else null
                } finally {
                    connection.disconnect()
                }
            }.getOrNull()
        } ?: return false
        val book = PuzzleBook.decode(text) ?: return false
        return adopt(context, book, text)
    }

    /** Takes a downloaded book when it may replace the one in use. Returns whether it did. */
    fun adopt(context: Context, book: PuzzleBook, text: String): Boolean {
        val current = PuzzleBook.shared
        if (book == current || !supersedes(book, current)) return false
        runCatching {
            val file = savedFile(context)
            val tmp = File(file.parentFile, "${file.name}.tmp")
            tmp.writeText(text)
            tmp.renameTo(file)
        }
        PuzzleBook.shared = book
        return true
    }
}
