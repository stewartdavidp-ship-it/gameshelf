package com.runmast.gameshelf.ui

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.glance.appwidget.updateAll
import com.runmast.gameshelf.BuildConfig
import com.runmast.gameshelf.data.*
import com.runmast.gameshelf.services.Haptics
import com.runmast.gameshelf.services.Parser
import com.runmast.gameshelf.services.PlayGames
import com.runmast.gameshelf.services.Reminders
import com.runmast.gameshelf.widget.ShelfWidget
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.format.DateTimeFormatter
import java.util.Locale

/** Debug-only switches (gsNoOpen, gsOffline, gsBreak), set from the launch intent; release builds never set them. */
object DebugSwitches {
    var noOpen = false
    var offline = false
    var broken: String? = null
}

/** Everything the screens show: the history from the games' results and pastes, the shelf, the catalog. */
class HubModel(
    private val activity: Activity,
    val settings: ShelfSettings,
    val haptics: Haptics,
    val playGames: PlayGames,
    private val scope: CoroutineScope,
) {
    private val context: Context get() = activity
    private val parser = Parser(activity.applicationContext)

    var history by mutableStateOf(ShelfHistory(emptyList())); private set
    var catalog by mutableStateOf(listOf<CatalogGame>()); private set
    var shelf by mutableStateOf(settings.shelf); private set
    var today by mutableStateOf(DayKey.today()); private set
    /** Games new since the visit before this one (fixed for the whole visit). */
    var newGames by mutableStateOf(setOf<String>()); private set
    val previousVisit = settings.lastVisit
    /** Results that arrived since the shelf was last looked at: their spines light up with a tick. */
    var justArrived by mutableStateOf(setOf<String>()); private set
    var goal by mutableIntStateOf(settings.goal); private set
    var toast by mutableStateOf<String?>(null)
    var refreshing by mutableStateOf(false); private set
    /** Ask about the evening reminder: once, after the first result arrives from a game. */
    var askReminder by mutableStateOf(false)
    /** The one-time Play Games name card, with the player's name. */
    var nameCard by mutableStateOf<String?>(null)

    init {
        useCatalog(CatalogSource.offline(context))
        history = ShelfHistory.load(context)
    }

    // Loading

    /** Asks the games for their results again. Called on launch, on every return to the front, and on pull to refresh. */
    fun refresh(animate: Boolean = true) = scope.launch {
        refreshing = true
        val loaded = withContext(Dispatchers.IO) { GameApps.refresh(context); ShelfHistory.load(context) }
        refreshing = false
        today = DayKey.today()
        history = loaded
        val todayIds = loaded.on(today).map { it.id }.toSet()
        val fresh = todayIds - settings.seen(today)
        settings.setSeen(today, todayIds)
        val freshGames = loaded.on(today).filter { it.id in fresh }.map { it.gameId }.toSet()
        if (animate && freshGames.isNotEmpty()) arrived(freshGames)
        if (!settings.reminderAsked && !settings.reminderOn && loaded.results.any { it.fromApp }) askReminder = true
        afterChange()
    }

    private fun arrived(games: Set<String>) {
        justArrived = games
        scope.launch {
            games.forEachIndexed { i, _ -> delay(if (i == 0) 350 else 180); haptics.arrived(i) }
            // The arrival that finishes the day's goal, or lands on a streak milestone (the website's 7, 14, 30 …).
            if (shelfDone || shelfStreak in setOf(7, 14, 30, 50, 100, 200, 365)) { delay(200); haptics.milestone() }
            delay(2500); justArrived = emptySet()
        }
        // A new result is when Play Games starts, never at launch.
        scope.launch {
            if (playGames.quietSignIn()) {
                playGames.report(history, today)
                if (!settings.nameAsked) playGames.playerName?.let { nameCard = it }
            }
        }
    }

    fun loadCatalog() = scope.launch {
        if (BuildConfig.DEBUG && DebugSwitches.offline) return@launch
        withContext(Dispatchers.IO) { CatalogSource.download(context) }?.let(::useCatalog)
    }

    private fun useCatalog(games: List<CatalogGame>) {
        catalog = games
        newGames = Visits.newGames(games, previousVisit).map { it.id }.toSet()
    }

    /** The visit ends when the app leaves the front: games seen now stop being "new" next time. */
    fun endVisit() { settings.lastVisit = System.currentTimeMillis() }

    // The shelf

    fun game(id: String): ShelfGame {
        Original.find(id)?.let { return ShelfGame(id, it.name, it.icon, it.color, it.web) }
        catalog.firstOrNull { it.id == id }?.let { return it.shelfGame }
        val r = history.forGame(id).firstOrNull()
        return ShelfGame(id, r?.gameName ?: id.replaceFirstChar(Char::uppercase), r?.gameIcon ?: "🎲", ShelfGame.color(id), null)
    }

    val shelfGames get() = shelf.map(::game)
    fun onShelf(id: String) = id in shelf

    fun add(id: String, fromDiscover: Boolean = false) {
        if (id in shelf) return
        shelf = shelf + id; saveShelf()
        if (fromDiscover) playGames.discovered()
    }

    fun remove(id: String) { shelf = shelf - id; saveShelf() }

    fun move(id: String, by: Int) {
        val i = shelf.indexOf(id); val j = i + by
        if (i < 0 || j !in shelf.indices) return
        shelf = shelf.toMutableList().apply { add(j, removeAt(i)) }; saveShelf()
    }

    fun changeGoal(n: Int) { goal = n; settings.goal = n; afterChange() }

    private fun saveShelf() { settings.shelf = shelf; afterChange() }

    // Today

    val playedToday get() = history.gamesPlayed(today)
    val shelfPlayedToday get() = shelf.filter { it in playedToday }
    val leftToday get() = shelf.filter { it !in playedToday }
    val goalCount get() = if (goal > 0) goal else maxOf(1, shelf.size)
    val shelfDone get() = shelf.isNotEmpty() && shelfPlayedToday.size >= goalCount
    val shelfStreak get() = history.shelfStreak(today)

    /** Today's results for one game (Parity can have two: Easy and Hard). */
    fun todayResults(id: String) = history.on(today).filter { it.gameId == id }

    // Pasting

    /** Logs every result found in pasted or shared text. Says what happened either way. */
    fun paste(text: String?) = scope.launch {
        if (text.isNullOrBlank()) { haptics.nothing(); toast = "Nothing to paste. Copy the share text from the game first."; return@launch }
        if (!parser.supported) { toast = "Pasting needs Android System WebView. Update it from the Play Store."; return@launch }
        val found = parser.parse(text, today)
        if (found.isEmpty()) {
            haptics.nothing()
            toast = "No game result in what you pasted. Copy the share text from the game, then paste it here."
            return@launch
        }
        withContext(Dispatchers.IO) { PastedStore.add(context, found) }
        val missing = found.map { it.gameId }.filter { it !in shelf }.distinct()
        if (missing.isNotEmpty()) { shelf = shelf + missing; settings.shelf = shelf }
        refresh(animate = true)
        haptics.logged()
        val names = found.map { game(it.gameId).name }
        toast = "Logged " + listText(names) + "."
    }

    fun deletePasted(r: ShelfResult) = scope.launch {
        withContext(Dispatchers.IO) { PastedStore.remove(context, r) }
        refresh(animate = false)
    }

    // Opening a game

    /** Opens the first of the game's Play targets that opens (GameApps.playTargets): one of our games' own app when it's
     *  installed, otherwise its Play Store page, or its website when it has no listing. Other games open their link, which
     *  Android hands to their app when it has one (the NYT and LinkedIn links do). */
    fun open(id: String) {
        val g = game(id)
        if (BuildConfig.DEBUG && DebugSwitches.noOpen) { toast = "Would open ${g.name}"; return }
        val targets = GameApps.playTargets(id, g.url)
        if (targets.isEmpty()) { toast = "No link for ${g.name} yet."; return }
        val opened = targets.any { t ->
            val intent = when (t) {
                is GameApps.Target.App -> context.packageManager.getLaunchIntentForPackage(t.pkg)
                is GameApps.Target.Link -> Intent(Intent.ACTION_VIEW, Uri.parse(t.url))
            } ?: return@any false  // not installed
            runCatching { activity.startActivity(intent) }.isSuccess  // market:// fails on a phone with no Play Store
        }
        if (!opened) toast = "Couldn't open ${g.name}."
    }

    fun openLink(url: String) { runCatching { activity.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) } }

    // Sharing

    /** The day as text, in the website's shape (generateTodayRecapMessage): date, each game with its result, the streak. */
    fun shareText(day: DayKey): String {
        val lines = mutableListOf("📚 My Game Shelf · " + day.date.format(DateTimeFormatter.ofPattern("EEE MMM d", Locale.US)), "")
        for ((g, r) in dayRows(day)) {
            val mode = r.mode?.let { " (${it.replace(" daily", "")})" } ?: ""
            lines += "${g.icon} ${g.name}$mode: ${if (r.won) "" else "✗ "}${r.summary}"
            r.shortGrid?.let { lines += it }
        }
        val streak = history.shelfStreak(day)
        lines += ""
        if (streak > 1) lines += "🔥 $streak days in a row"
        lines += "Try it: https://gameshelf.co/"
        return lines.joinToString("\n")
    }

    /** A day's results in shelf order, then anything not on the shelf. */
    fun dayRows(day: DayKey): List<Pair<ShelfGame, ShelfResult>> {
        val results = history.on(day)
        val order = shelf + results.map { it.gameId }.filter { it !in shelf }.distinct()
        return order.flatMap { id -> results.filter { it.gameId == id }.map { game(id) to it } }
    }

    // After any change

    private fun afterChange() {
        Reminders.reschedule(context, settings, shelfDone)
        playGames.report(history, today)
        scope.launch { runCatching { ShelfWidget().updateAll(context.applicationContext) } }
    }

    /** Clears what Game Shelf itself keeps: pasted results and settings. The games keep their own results. */
    fun reset() = scope.launch {
        withContext(Dispatchers.IO) { PastedStore.save(context, emptyList()) }
        settings.reset()
        shelf = settings.shelf; goal = 0
        refresh(animate = false)
        toast = "Game Shelf's own data is cleared. The games keep their results."
    }

    fun close() = parser.close()

    companion object {
        fun listText(names: List<String>) = when (names.size) {
            0 -> ""; 1 -> names[0]; 2 -> "${names[0]} and ${names[1]}"
            else -> names.dropLast(1).joinToString(", ") + " and " + names.last()
        }
    }
}
