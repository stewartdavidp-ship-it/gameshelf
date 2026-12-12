package com.runmast.quotle.data

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Binder
import com.runmast.quotle.R
import com.runmast.quotle.engine.Game
import com.runmast.quotle.engine.Quotle
import com.runmast.quotle.engine.Stats
import kotlinx.serialization.EncodeDefault
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.Serializable
import java.io.File
import java.time.Instant

/**
 * One finished daily game, in the website's Game Shelf payload shape (quotle/index.html: _buildPayload) plus `source`, so one
 * reader handles the website, the iPhone app and this app alike. The iPhone app's is ShelfStore.swift.
 */
@OptIn(ExperimentalSerializationApi::class)
@Serializable
data class ShelfPayload(
    @EncodeDefault val gameId: String = "quotle",
    @EncodeDefault val gameName: String = "Quotle",
    @EncodeDefault val gameIcon: String = "💬",
    @EncodeDefault val gameUrl: String = Quotle.GAME_URL,
    val gameVersion: String,
    @EncodeDefault val source: String = "android-app",
    val timestamp: String,
    val date: String,
    val puzzleId: String,
    val puzzleNumber: Int,
    val result: Result,
    val streak: Streak,
    val meta: Meta,
    val grid: String,
    val scoreLine: String,
    val shareText: String,
) {
    @Serializable
    data class Result(val won: Boolean, val score: Int?, val attempts: Int?, val maxAttempts: Int?, val hintsUsed: Int,
                      val gaveUp: Boolean, val perfect: Boolean)
    @Serializable data class Streak(val current: Int, val max: Int)
    @Serializable
    data class Meta(val difficulty: Int?, val mode: String, val category: String?, val period: String?, val quoteDifficulty: Int?)

    companion object {
        fun of(game: Game, stats: Stats, version: String, now: Instant = Instant.now()) = ShelfPayload(
            gameVersion = version,
            timestamp = now.toString(),
            date = game.day.toString(),
            puzzleId = game.day.toString(),
            puzzleNumber = game.quote.number,
            result = Result(won = game.won, score = game.attempts, attempts = game.attempts, maxAttempts = Quotle.TRIES,
                hintsUsed = game.hintsUsed, gaveUp = game.gaveUp, perfect = game.won && game.attempts == 1),
            streak = Streak(stats.currentStreak, stats.maxStreak),
            meta = Meta(difficulty = game.quote.difficulty, mode = game.mode.name, category = game.quote.category,
                period = game.quote.period, quoteDifficulty = game.quote.difficulty),
            grid = game.grid,
            scoreLine = game.scoreLine,
            shareText = game.shareText(stats.currentStreak),
        )
    }
}

/**
 * Results for Game Shelf, kept by Quotle itself (Slate decision 2, David 2026-12-09: "Yes, game keeps results"). Android has
 * no shared folder between apps, so Quotle keeps every finished daily game in the same file the iPhone app writes to its App
 * Group (GameShelf/results/quotle.json = { "latest": payload, "history": [payload, …] }, newest first), and [ResultsProvider]
 * hands it to the Game Shelf app when Game Shelf asks.
 */
object ShelfResults {
    @Serializable data class FileBody(val latest: ShelfPayload? = null, val history: List<ShelfPayload> = emptyList())

    private val json = kotlinx.serialization.json.Json { ignoreUnknownKeys = true; explicitNulls = false; prettyPrint = true }

    fun file(context: Context) = File(context.filesDir, "GameShelf/results/quotle.json")

    fun read(context: Context): FileBody? =
        file(context).takeIf { it.exists() }?.let { runCatching { json.decodeFromString<FileBody>(it.readText()) }.getOrNull() }

    fun text(context: Context): String? = file(context).takeIf { it.exists() }?.readText()

    /** Saves one finished daily game. Returns false if the write failed. */
    @Synchronized
    fun save(context: Context, payload: ShelfPayload): Boolean = runCatching {
        val f = file(context)
        f.parentFile!!.mkdirs()
        val old = read(context) ?: FileBody()
        val history = (listOf(payload) + old.history.filter { it.puzzleId != payload.puzzleId }).take(400)
        val tmp = File(f.parentFile, f.name + ".tmp")
        tmp.writeText(json.encodeToString(FileBody(payload, history)) + "\n")
        tmp.renameTo(f)
    }.getOrDefault(false)

    /** Whether this day's result is really saved (what "Saved for Game Shelf" promises). */
    fun has(context: Context, day: String) = read(context)?.history?.any { it.puzzleId == day } ?: false
}

/**
 * content://com.runmast.quotle.results/results → one row, one column "json": the whole results file.
 *
 * Read-only, and only for apps allowed to read it: the Game Shelf app, checked by the SHA-256 of its signing certificate
 * (R.array.shelf_readers), or an app signed like Quotle itself. Every other caller gets a SecurityException. Game Shelf finds
 * every game's provider by the shared action "com.runmast.gameshelf.RESULTS", so a new game needs no Game Shelf update.
 */
class ResultsProvider : ContentProvider() {
    override fun onCreate() = true

    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, args: Array<out String>?, sort: String?): Cursor {
        val ctx = context!!
        val uid = Binder.getCallingUid()
        if (!allowed(ctx, uid)) throw SecurityException("Quotle's results are only for the Game Shelf app")
        return MatrixCursor(arrayOf("json")).apply { addRow(arrayOf(ShelfResults.text(ctx) ?: "{\"history\":[]}")) }
    }

    override fun getType(uri: Uri) = "application/json"
    override fun insert(uri: Uri, values: ContentValues?) = throw UnsupportedOperationException("read-only")
    override fun delete(uri: Uri, selection: String?, args: Array<out String>?) = throw UnsupportedOperationException("read-only")
    override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<out String>?) =
        throw UnsupportedOperationException("read-only")

    companion object {
        fun allowed(ctx: Context, uid: Int): Boolean {
            if (uid == android.os.Process.myUid()) return true
            val pm = ctx.packageManager
            if (pm.checkSignatures(android.os.Process.myUid(), uid) == PackageManager.SIGNATURE_MATCH) return true
            return ctx.resources.getStringArray(R.array.shelf_readers).any { hex ->
                val cert = hex.replace(":", "").chunked(2).map { it.toInt(16).toByte() }.toByteArray()
                cert.size == 32 && pm.hasSigningCertificate(uid, cert, PackageManager.CERT_INPUT_SHA256)
            }
        }
    }
}
