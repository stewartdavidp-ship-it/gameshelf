package com.runmast.parity.data

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Binder
import com.runmast.parity.R
import com.runmast.parity.engine.DayKey
import com.runmast.parity.engine.Game
import com.runmast.parity.engine.Rules
import kotlinx.serialization.EncodeDefault
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.io.File
import java.time.Instant

/**
 * One solved daily board, in the website's Game Shelf payload shape (parity/index.html: finish() calls reportComplete, which
 * _buildPayload shapes) plus `source`, so one reader handles the website, the iPhone app (ShelfStore.swift) and this app alike.
 */
@OptIn(ExperimentalSerializationApi::class)
@Serializable
data class ShelfPayload(
    @EncodeDefault val gameId: String = "parity",
    @EncodeDefault val gameName: String = "Parity",
    @EncodeDefault val gameIcon: String = "🔢",
    @EncodeDefault val gameUrl: String = "gameshelf.co/parity",
    val gameVersion: String,
    @EncodeDefault val source: String = "android-app",
    val timestamp: String,
    val date: String,
    val puzzleId: String,
    val puzzleNumber: Int? = null,
    val result: Result,
    /** The website sends the streak as a plain number. */
    val streak: Int? = null,
    val meta: Meta,
    val grid: String? = null,
    val scoreLine: String? = null,
    val shareText: String,
) {
    @Serializable
    data class Result(val won: Boolean, val score: Int?, val attempts: Int? = null, val maxAttempts: Int? = null,
                      val hintsUsed: Int, val gaveUp: Boolean, val perfect: Boolean)
    @Serializable data class Meta(val difficulty: Int? = null, val mode: String, val category: String? = null)

    companion object {
        /** The payload for a solved daily board, as the website's reportComplete would build it. */
        fun of(game: Game, streak: Int, version: String, now: Instant = Instant.now()): ShelfPayload? {
            val day = game.kind.day ?: return null
            if (!game.won) return null
            return ShelfPayload(
                gameVersion = version, timestamp = now.toString(), date = day.toString(), puzzleId = day.toString(),
                puzzleNumber = game.puzzleNumber,
                result = Result(won = true, score = game.moves, attempts = game.moves, hintsUsed = game.hintsUsed, gaveUp = false, perfect = game.perfect),
                streak = streak.takeIf { it > 0 },
                meta = Meta(difficulty = game.par, mode = "${game.rules.name} daily"),
                shareText = game.shareText,
            )
        }
    }
}

/**
 * Results for Game Shelf, kept by Parity itself (Slate's decision 2, David 2026-12-09: "Yes, game keeps results"). Android has
 * no shared folder between apps, and Play signs every app with its own key, so Parity keeps every solved daily board here, in
 * the same file the iPhone app writes to its App Group (GameShelf/results/parity.json = { "latest": payload, "history": [...] },
 * newest first), and [ResultsProvider] hands it to the Game Shelf app when Game Shelf asks.
 */
object ShelfResults {
    @Serializable data class FileBody(val latest: ShelfPayload? = null, val history: List<ShelfPayload> = emptyList())

    private val json = Json { ignoreUnknownKeys = true; explicitNulls = false; prettyPrint = true }

    fun file(context: Context) = File(context.filesDir, "GameShelf/results/parity.json")

    fun read(context: Context): FileBody? =
        file(context).takeIf { it.exists() }?.let { runCatching { json.decodeFromString<FileBody>(it.readText()) }.getOrNull() }

    fun text(context: Context): String? = file(context).takeIf { it.exists() }?.readText()

    /** Saves one solved daily board. Returns false if the write failed. */
    @Synchronized
    fun save(context: Context, payload: ShelfPayload): Boolean = runCatching {
        val f = file(context)
        f.parentFile!!.mkdirs()
        val old = read(context) ?: FileBody()
        val history = (listOf(payload) + old.history.filter { !(it.puzzleId == payload.puzzleId && it.meta.mode == payload.meta.mode) }).take(400)
        val tmp = File(f.parentFile, f.name + ".tmp")
        tmp.writeText(json.encodeToString(FileBody(payload, history)) + "\n")
        tmp.renameTo(f)
    }.getOrDefault(false)

    /** Whether this day's result for these rules is really saved (what "Saved for Game Shelf" promises). */
    fun has(context: Context, day: DayKey, rules: Rules) =
        read(context)?.history?.any { it.puzzleId == day.toString() && it.meta.mode == "${rules.name} daily" } ?: false
}

/**
 * content://com.runmast.parity.results/results → one row, one column "json": the whole results file.
 *
 * Read-only, and only for apps allowed to read it: the Game Shelf app, checked by the SHA-256 of its signing certificate
 * (R.array.shelf_readers: its Play App Signing key, and its upload key for test builds on the emulator), or an app signed like
 * Parity itself. Every other caller gets a SecurityException. Game Shelf finds every game's provider by the shared action
 * "com.runmast.gameshelf.RESULTS" (PackageManager.queryIntentContentProviders), so a new game needs no Game Shelf update.
 */
class ResultsProvider : ContentProvider() {
    override fun onCreate() = true

    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, args: Array<out String>?, sort: String?): Cursor {
        val ctx = context!!
        if (!allowed(ctx, Binder.getCallingUid())) throw SecurityException("Parity's results are only for the Game Shelf app")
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
