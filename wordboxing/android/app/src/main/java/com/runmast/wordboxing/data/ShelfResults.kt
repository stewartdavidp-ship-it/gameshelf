package com.runmast.wordboxing.data

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Binder
import com.runmast.wordboxing.R
import com.runmast.wordboxing.engine.MatchResult
import com.runmast.wordboxing.engine.Mode
import com.runmast.wordboxing.engine.Stats
import kotlinx.serialization.EncodeDefault
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.Serializable
import java.io.File
import java.time.Instant
import java.time.ZoneId

/**
 * One finished match, in the website's Game Shelf payload shape (wordboxing/index.html: reportToGameShelf → _buildPayload)
 * plus `source`, so one reader handles the website, the iPhone app and this app alike. The iPhone app's is ShelfStore.swift.
 */
@OptIn(ExperimentalSerializationApi::class)
@Serializable
data class ShelfPayload(
    @EncodeDefault val gameId: String = "wordboxing",
    @EncodeDefault val gameName: String = "Word Boxing",
    @EncodeDefault val gameIcon: String = "🥊",
    @EncodeDefault val gameUrl: String = "gameshelf.co/wordboxing",
    val gameVersion: String,
    @EncodeDefault val source: String = "android-app",
    val timestamp: String,
    val date: String,
    val puzzleId: String,
    val puzzleNumber: Int? = null,
    val result: Result,
    val streak: Streak,
    val meta: Meta,
    val grid: String,
    val scoreLine: String,
    val shareText: String,
) {
    @Serializable
    data class Result(
        val won: Boolean, val score: Int?, val attempts: Int? = null, val maxAttempts: Int? = null,
        @EncodeDefault val hintsUsed: Int = 0, val gaveUp: Boolean, val perfect: Boolean,
    )
    /** The website sends the win streak as an object. */
    @Serializable data class Streak(val current: Int, val max: Int)
    @Serializable
    data class Meta(
        val difficulty: String? = null, val mode: String, val category: String? = null,
        val opponent: String, val matchType: String, val isRated: Boolean,
    )

    companion object {
        /** The website's grid: a green square per round won, red per round lost, white for a round not needed. */
        fun grid(mine: Int, theirs: Int) = "🟩".repeat(mine) + "🟥".repeat(theirs) + "⬜".repeat(maxOf(0, 3 - mine - theirs))

        fun shareText(r: MatchResult, streak: Int): String {
            val line = if (r.kind.isPassPlay) "${if (r.won) "Red" else "Blue"} wins ${maxOf(r.myWins, r.theirWins)}-${minOf(r.myWins, r.theirWins)}"
            else if (r.won) "Victory ${r.myWins}-${r.theirWins}" else "Defeat ${r.myWins}-${r.theirWins}"
            var modeLine = (if (r.mode == Mode.advanced) "🎯 Advanced" else "👶 Beginner") + " · ${r.kind.label}"
            if (streak > 1) modeLine += " · 🔥$streak"
            return "🥊 Word Boxing ${if (r.won) "🏆" else "😤"}\n${grid(r.myWins, r.theirWins)}\n$line\n$modeLine\nTry it: https://gameshelf.co/wordboxing/"
        }

        fun of(r: MatchResult, stats: Stats, version: String, now: Instant = Instant.now()) = ShelfPayload(
            gameVersion = version,
            timestamp = now.toString(),
            date = now.atZone(ZoneId.systemDefault()).toLocalDate().toString(),
            puzzleId = r.code ?: now.toEpochMilli().toString(),
            result = Result(won = r.won, score = r.myWins, gaveUp = r.forfeit, perfect = r.flawless),
            streak = Streak(stats.streak, stats.bestStreak),
            meta = Meta(difficulty = r.kind.level?.name, mode = r.mode.name, opponent = r.opponent,
                matchType = r.kind.matchType, isRated = r.kind.rated),
            grid = grid(r.myWins, r.theirWins),
            scoreLine = if (r.kind.isPassPlay) "Red ${r.myWins}-${r.theirWins} Blue"
                else (if (r.won) "Victory" else "Defeat") + " ${r.myWins}-${r.theirWins}",
            shareText = shareText(r, stats.streak),
        )
    }
}

/**
 * Results for Game Shelf, kept by Word Boxing itself (as Slate does, decision 2 of 2026-12-09). Android has no shared folder
 * between apps, and Play signs every app with its own key, so the iPhone's App Group can't be copied. Instead Word Boxing
 * keeps every finished match here, in the same file the iPhone app writes to its App Group
 * (GameShelf/results/wordboxing.json = { "latest": payload, "history": [payload, …] }, newest first), and [ResultsProvider]
 * hands it to the Game Shelf app when Game Shelf asks.
 */
object ShelfResults {
    @Serializable data class FileBody(val latest: ShelfPayload? = null, val history: List<ShelfPayload> = emptyList())

    private val json = kotlinx.serialization.json.Json { ignoreUnknownKeys = true; explicitNulls = false; prettyPrint = true }

    fun file(context: Context) = File(context.filesDir, "GameShelf/results/wordboxing.json")

    fun read(context: Context): FileBody? =
        file(context).takeIf { it.exists() }?.let { runCatching { json.decodeFromString<FileBody>(it.readText()) }.getOrNull() }

    fun text(context: Context): String? = file(context).takeIf { it.exists() }?.readText()

    /** Saves one finished match. Returns false if the write failed. */
    @Synchronized
    fun save(context: Context, payload: ShelfPayload): Boolean = runCatching {
        val f = file(context)
        f.parentFile!!.mkdirs()
        val old = read(context) ?: FileBody()
        val history = (listOf(payload) + old.history.filter { !(it.puzzleId == payload.puzzleId && it.timestamp == payload.timestamp) }).take(400)
        val tmp = File(f.parentFile, f.name + ".tmp")
        tmp.writeText(json.encodeToString(FileBody(payload, history)) + "\n")
        tmp.renameTo(f)
    }.getOrDefault(false)

    /** Whether this match is really saved (what "Saved ✓" promises). */
    fun has(context: Context, payload: ShelfPayload) =
        read(context)?.history?.any { it.puzzleId == payload.puzzleId && it.timestamp == payload.timestamp } ?: false
}

/**
 * content://com.runmast.wordboxing.results/results → one row, one column "json": the whole results file.
 *
 * Read-only, and only for apps allowed to read it: the Game Shelf app, checked by the SHA-256 of its signing certificate
 * (R.array.shelf_readers), or an app signed like Word Boxing itself. Every other caller gets a SecurityException. Game Shelf
 * finds every game's provider by the shared action "com.runmast.gameshelf.RESULTS".
 */
class ResultsProvider : ContentProvider() {
    override fun onCreate() = true

    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, args: Array<out String>?, sort: String?): Cursor {
        val ctx = context!!
        val uid = Binder.getCallingUid()
        if (!allowed(ctx, uid)) throw SecurityException("Word Boxing's results are only for the Game Shelf app")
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
