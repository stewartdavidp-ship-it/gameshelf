package com.runmast.gameshelf.data

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.util.Log
import java.io.File

/**
 * Reads the results each Game Shelf game keeps for Game Shelf, with no taps. Android has no shared folder between apps (the
 * iPhone's App Group), so each game answers through a read-only content provider that checks Game Shelf's signing
 * certificate (slate/android's ResultsProvider, and its twin in every game). Games are found by one shared action, so a new
 * game needs no Game Shelf update. Each answer is kept here too, so a game's history stays if its app is removed.
 */
object GameApps {
    const val ACTION = "com.runmast.gameshelf.RESULTS"
    private const val TAG = "GameShelf"

    data class Answer(val pkg: String, val gameId: String, val ok: Boolean, val why: String? = null)

    /** Asks every installed game for its results and keeps a copy. Blocking: call off the main thread. */
    fun refresh(context: Context): List<Answer> {
        val pm = context.packageManager
        val providers = runCatching { pm.queryIntentContentProviders(Intent(ACTION), 0) }.getOrDefault(emptyList())
        val folder = Folders.results(context).apply { mkdirs() }
        return providers.mapNotNull { it.providerInfo }.filter { it.packageName != context.packageName }.map { info ->
            val gameId = Original.byPackage(info.packageName)?.id ?: info.packageName.substringAfterLast('.')
            try {
                val text = context.contentResolver.query(Uri.parse("content://${info.authority}/results"), arrayOf("json"), null, null, null)
                    ?.use { c -> if (c.moveToFirst()) c.getString(0) else null }
                if (text == null) return@map Answer(info.packageName, gameId, false, "no answer")
                // Keep it only if it reads; a game mid-write never wipes what we had.
                val read = ResultsReader.results(text, gameId)
                val f = File(folder, "$gameId.json")
                if (read.isNotEmpty() || !f.exists()) {
                    if (!f.exists() || f.readText() != text) {
                        val tmp = File(folder, "$gameId.json.tmp"); tmp.writeText(text); tmp.renameTo(f)
                    }
                }
                Answer(info.packageName, gameId, true)
            } catch (e: SecurityException) {
                // The game doesn't know Game Shelf's key yet (its shelf_readers list). Its copy here, if any, stays.
                Log.i(TAG, "${info.packageName} declined: ${e.message}")
                Answer(info.packageName, gameId, false, "not allowed")
            } catch (e: Exception) {
                Log.w(TAG, "${info.packageName} failed", e)
                Answer(info.packageName, gameId, false, e.javaClass.simpleName)
            }
        }
    }

    /** One place Play can go: a game's own app (by package), or a link. */
    sealed interface Target {
        data class App(val pkg: String) : Target
        data class Link(val url: String) : Target
    }

    /**
     * Where Play goes, tried in order until one opens: one of our games opens its own app when it's installed, otherwise its
     * Play Store page (the Play Store app, then the page in the browser on a phone with no Play Store), or its website when
     * it has no public listing yet. Other games open their link, which Android hands to their app when it has one.
     */
    fun playTargets(id: String, web: String?, originals: List<Original> = Original.all): List<Target> {
        val o = originals.firstOrNull { it.id == id } ?: return listOfNotNull(web?.let { Target.Link(it) })
        val elsewhere = if (o.onPlay) listOf(Target.Link("market://details?id=${o.packageName}"),
                                             Target.Link("https://play.google.com/store/apps/details?id=${o.packageName}"))
                        else listOf(Target.Link(o.web))
        return listOf(Target.App(o.packageName)) + elsewhere
    }

    /** The game's own app, when it's installed. */
    fun launchIntent(context: Context, id: String): Intent? =
        Original.find(id)?.let { context.packageManager.getLaunchIntentForPackage(it.packageName) }

    fun installed(context: Context, id: String) = launchIntent(context, id) != null
}
