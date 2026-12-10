package com.runmast.gameshelf.services

import android.content.Context
import androidx.concurrent.futures.await
import androidx.javascriptengine.JavaScriptIsolate
import androidx.javascriptengine.JavaScriptSandbox
import com.runmast.gameshelf.data.DayKey
import com.runmast.gameshelf.data.ResultsReader
import com.runmast.gameshelf.data.ShelfResult
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import java.time.Instant

/**
 * Reads pasted or shared text ("Wordle 1,234 3/6 …") with the website's own parsers: assets/parsers.js is the PARSERS array
 * copied out of app/index.html by app/ios/tools/gen-data.mjs, run in Android's sandboxed JavaScript engine (the one inside
 * WebView). So a result reads the same on the phone as on gameshelf.co, for all 40-odd games, as on the iPhone.
 */
class Parser(private val context: Context) {
    private var sandbox: JavaScriptSandbox? = null
    private var isolate: JavaScriptIsolate? = null
    private val lock = Mutex()

    val supported get() = JavaScriptSandbox.isSupported()

    private suspend fun ready(): JavaScriptIsolate? {
        isolate?.let { return it }
        if (!supported) return null
        val sb = JavaScriptSandbox.createConnectedInstanceAsync(context.applicationContext).await()
        val iso = sb.createIsolate()
        iso.evaluateJavaScriptAsync(context.assets.open("parsers.js").bufferedReader().use { it.readText() } + "\n;'ok'").await()
        sandbox = sb; isolate = iso
        return iso
    }

    /** Every result found in the text, dated `day`. Empty when nothing matched. */
    suspend fun parse(text: String, day: DayKey = DayKey.today()): List<ShelfResult> = lock.withLock {
        val out = runCatching {
            val iso = ready() ?: return@withLock emptyList()
            iso.evaluateJavaScriptAsync("gameShelfParse(" + JsonPrimitive(text).toString() + ")").await()
        }.getOrElse { isolate = null; runCatching { sandbox?.close() }; sandbox = null; return@withLock emptyList() }
        decode(out, text, day)
    }

    fun close() { runCatching { isolate?.close(); sandbox?.close() }; isolate = null; sandbox = null }

    companion object {
        /** The parsers' JSON list ({gameId, puzzleNumber, score, won, grid, meta}) as results. */
        fun decode(out: String, text: String, day: DayKey, now: Instant = Instant.now()): List<ShelfResult> {
            val list = runCatching { Json.parseToJsonElement(out) as? JsonArray }.getOrNull() ?: return emptyList()
            return list.mapNotNull { (it as? JsonObject)?.let { r -> result(r, text, day, now) } }
        }

        fun result(r: JsonObject, text: String, day: DayKey, now: Instant): ShelfResult? {
            val id = ResultsReader.string(r["gameId"])?.takeIf { it.isNotEmpty() } ?: return null
            val meta = r["meta"] as? JsonObject ?: JsonObject(emptyMap())
            val score = ResultsReader.string(r["score"])
            // "3/6" style scores give tries, so the per-game chart can count them.
            var attempts: Int? = null; var maxAttempts: Int? = null
            Regex("""^([1-9X])/(\d+)$""").find(score ?: "")?.let { m -> attempts = m.groupValues[1].toIntOrNull(); maxAttempts = m.groupValues[2].toIntOrNull() }
            val won = ResultsReader.bool(r["won"]) ?: true
            return ShelfResult(
                gameId = id, day = day, puzzleNumber = ResultsReader.int(r["puzzleNumber"]),
                won = won, attempts = if (won) attempts else null, maxAttempts = maxAttempts, hintsUsed = ResultsReader.int(meta["hints"]),
                perfect = ResultsReader.bool(meta["perfect"]) ?: false,
                grid = ResultsReader.string(r["grid"])?.ifEmpty { null },
                scoreLine = score, shareText = text.trim(), source = "paste", timestamp = now.toString())
        }
    }
}
