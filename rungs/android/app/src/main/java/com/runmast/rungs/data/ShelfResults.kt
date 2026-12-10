package com.runmast.rungs.data

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Binder
import com.runmast.rungs.R
import kotlinx.serialization.Serializable
import java.io.File

/**
 * Results for Game Shelf, kept by Rungs itself (the same model as Slate, David 2026-12-09: "Yes, game keeps results"). Android has no
 * shared folder between apps, and Play signs every app with its own key, so the iPhone's App Group can't be copied. Instead
 * Rungs keeps every finished daily game here, in the same file the iPhone app writes to its App Group
 * (GameShelf/results/rungs.json = { "latest": payload, "history": [payload, …] }, newest first), and [ResultsProvider]
 * hands it to the Game Shelf app when Game Shelf asks.
 */
object ShelfResults {
    @Serializable data class FileBody(val latest: ShelfPayload? = null, val history: List<ShelfPayload> = emptyList())

    private val json = kotlinx.serialization.json.Json { ignoreUnknownKeys = true; explicitNulls = false; prettyPrint = true }

    fun file(context: Context) = File(context.filesDir, "GameShelf/results/rungs.json")

    fun read(context: Context): FileBody? =
        file(context).takeIf { it.exists() }?.let { runCatching { json.decodeFromString<FileBody>(it.readText()) }.getOrNull() }

    fun text(context: Context): String? = file(context).takeIf { it.exists() }?.readText()

    /** Saves one finished daily game. Returns false if the write failed. */
    @Synchronized
    fun save(context: Context, payload: ShelfPayload): Boolean = runCatching {
        val f = file(context)
        f.parentFile!!.mkdirs()
        val old = read(context) ?: FileBody()
        val history = (listOf(payload) + old.history.filter { it.date != payload.date }).take(400)
        val tmp = File(f.parentFile, f.name + ".tmp")
        tmp.writeText(json.encodeToString(FileBody(payload, history)) + "\n")
        tmp.renameTo(f)
    }.getOrDefault(false)

    /** Whether this day's result is really saved (what "Saved for Game Shelf" promises). */
    fun has(context: Context, day: String) = read(context)?.history?.any { it.date == day } ?: false
}

/**
 * content://com.runmast.rungs.results/results → one row, one column "json": the whole results file.
 *
 * Read-only, and only for apps allowed to read it: the Game Shelf app, checked by the SHA-256 of its signing certificate
 * (R.array.shelf_readers: its Play App Signing key, and its upload key for test builds on the emulator), or an app signed
 * like Rungs itself. Every other caller gets a SecurityException. Game Shelf finds every game's provider by the shared action
 * "com.runmast.gameshelf.RESULTS" (PackageManager.queryIntentContentProviders), so a new game needs no Game Shelf update.
 */
class ResultsProvider : ContentProvider() {
    override fun onCreate() = true

    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, args: Array<out String>?, sort: String?): Cursor {
        val ctx = context!!
        val uid = Binder.getCallingUid()
        if (!allowed(ctx, uid)) throw SecurityException("Rungs' results are only for the Game Shelf app")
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
