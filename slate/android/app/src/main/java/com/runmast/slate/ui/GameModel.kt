package com.runmast.slate.ui

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.neverEqualPolicy
import androidx.compose.runtime.setValue
import com.runmast.slate.data.ShelfPayload
import com.runmast.slate.data.ShelfResults
import com.runmast.slate.data.Store
import com.runmast.slate.engine.DayKey
import com.runmast.slate.engine.Game
import com.runmast.slate.engine.Mode
import com.runmast.slate.engine.Slate
import com.runmast.slate.engine.Spot
import com.runmast.slate.services.Haptics
import com.runmast.slate.services.PlayGames
import com.runmast.slate.services.Reminders
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * Runs a game on screen (as GameModel.swift): turns the rules' instant steps into the paced, animated sequence the player
 * sees, with the matching vibrations, and handles what happens when a game ends (stats, Game Shelf, Play Games, the reminder).
 */
class GameModel(
    private val context: Context,
    val store: Store,
    val haptics: Haptics,
    val playGames: PlayGames,
    private val scope: CoroutineScope,
    private val startDay: () -> DayKey,
    private val version: String,
) {
    enum class Flash { right, wrong, notAWord }
    /** A message. With [detail] it is a big card in the middle of the screen (a checked word that was wrong), so a
     *  made-up word (free) and a wrong real word (+1) can't be confused. */
    data class Toast(val text: String, val tone: Tone, val detail: String? = null, val id: Long = System.nanoTime()) { enum class Tone { info, good, bad } }

    /** The game itself is mutable; reassigning the same object (never-equal) tells the screen it changed. */
    var game by mutableStateOf(initialGame(), neverEqualPolicy()); private set
    var selected by mutableStateOf<Spot?>(null)
    val flash = mutableStateMapOf<Int, Flash>()
    /** When each newly shown letter should chalk in, so a cascade ripples instead of appearing at once. */
    val appearDelay = mutableStateMapOf<Spot, Long>()
    var toast by mutableStateOf<Toast?>(null); private set
    var busy by mutableStateOf(false); private set
    var showFinish by mutableStateOf(false)
    var celebrate by mutableIntStateOf(0); private set
    var standing by mutableStateOf<PlayGames.Standing?>(null); private set
    var savedForShelf by mutableStateOf(false); private set
    /** The Play Games name card (decision 3): shown once, after a finished game, if Play Games signed in. */
    var nameCard by mutableStateOf<String?>(null)
    /** Asks for the reminder after the first win (decision 4). */
    var askReminder by mutableStateOf(false)
    var statsVersion by mutableIntStateOf(0); private set

    private var toastJob: Job? = null
    private var depth = 0

    private fun initialGame(): Game {
        val today = startDay()
        return store.finishedGame(today) ?: store.gameInProgress(today) ?: Game.daily(today, store.mode)
    }

    init { savedForShelf = ShelfResults.has(context, game.day.toString()) }

    val isPractice get() = game.practice
    val hasStarted get() = game.consonantCount > 0 || game.wordsCompleted > 0 || game.cells.flatten().any { it.kind == com.runmast.slate.engine.Cell.Kind.guess }
    val streak get() = store.stats.liveStreak(startDay())

    /** A new day began while the app was open: move to it unless a game is under way. */
    fun refreshDay() {
        val today = startDay()
        if (isPractice || game.day == today || !(game.over || !hasStarted)) return
        load(Game.daily(today, store.mode))
    }

    fun load(g: Game) {
        game = g; selected = null; flash.clear(); appearDelay.clear(); showFinish = false; standing = null
        savedForShelf = ShelfResults.has(context, g.day.toString())
    }

    fun startPractice(day: DayKey) = load(Game.daily(day, store.mode, practice = true))

    fun backToToday() {
        val today = startDay()
        load(store.finishedGame(today) ?: store.gameInProgress(today) ?: Game.daily(today, store.mode))
    }

    /** Changes Easy/Hard for a game nobody has touched yet. */
    fun setMode(m: Mode) {
        store.mode = m
        if (!hasStarted && !game.over) load(Game.daily(game.day, m, game.practice))
    }

    private fun changed() { game = game }

    // Input

    fun tap(s: Spot) {
        if (busy) return
        val cell = game.cells[s.row][s.col]
        if (game.canSelect(s) && cell.kind == com.runmast.slate.engine.Cell.Kind.guess) {
            // Tapping a letter you placed takes it back out, and picks that square for the next letter.
            game.erase(s); changed()
            selected = if (game.canSelect(s)) s else null
            haptics.select()
            persist()
        } else if (game.canSelect(s)) {
            selected = if (selected == s) null else s
            haptics.select()
        } else if (game.over) {
            showFinish = true
        } else {
            say(if (cell.kind == com.runmast.slate.engine.Cell.Kind.vowel) "Vowels are given." else "This letter is set.", Toast.Tone.info)
            haptics.nudge()
        }
    }

    fun tapKey(letter: Char) {
        if (busy || game.over) return
        if (!game.canPlace(letter)) { say("$letter is already showing.", Toast.Tone.info); haptics.nudge(); return }
        val s = selected ?: run { say("Pick a square first, or hold $letter to show it everywhere.", Toast.Tone.info); haptics.nudge(); return }
        val full = game.place(letter, s); changed()
        lastTyped = s
        appearDelay[s] = 0
        haptics.place()
        selected = nextSquare(s)
        if (full) { selected = null; scope.launch { settle(s.row) } } else persist()
    }

    fun holdKey(letter: Char) {
        if (busy || game.over) return
        val filled = game.reveal(letter) ?: run { say("$letter is already showing.", Toast.Tone.info); return }
        changed()
        haptics.reveal()
        if (selected != null && selected in filled) selected = null
        ripple(filled, 50)
        say(if (filled.isEmpty()) "Word Cost +1 · no $letter left to show" else "Word Cost +1 · showed ${filled.size} × $letter", Toast.Tone.bad)
        if (game.over) { finish(); return }
        persist()
        scope.launch {
            delay(300L + 60 * filled.size)
            for (r in game.fullRows) settle(r)
        }
    }

    // A hardware keyboard (MainActivity.dispatchKeyEvent), as GameModel.swift

    /** The last square a letter went into, for Delete when nothing is picked. */
    private var lastTyped: Spot? = null

    /** A typed letter fills the gold square, picking the first open square when none is picked. With [clue] (Shift),
     *  it shows in every word, as holding its key does. */
    fun keyLetter(letter: Char, clue: Boolean) {
        if (busy || game.over) return
        if (Slate.isVowel(letter)) { say("The vowels are already on the board.", Toast.Tone.info); return }
        if (clue) { holdKey(letter); return }
        if (selected == null) selected = firstOpen(0)
        tapKey(letter)
    }

    /** Delete: takes the last letter typed in this word back out, and picks its square. */
    fun keyErase() {
        if (busy || game.over) return
        val row = selected?.row ?: lastTyped?.row ?: return
        val before = (if (selected?.row == row) selected!!.col else Slate.WORD_LENGTH) - 1
        val cols = (before downTo 0) + ((Slate.WORD_LENGTH - 1) downTo (before + 1))
        val c = cols.firstOrNull { game.cells[row][it].kind == com.runmast.slate.engine.Cell.Kind.guess } ?: return
        val s = Spot(row, c)
        game.erase(s); changed()
        selected = s
        haptics.select()
        persist()
    }

    /** Return: the first open square of the next word that isn't solved. Once the game is over, the results. */
    fun keyReturn() {
        if (busy) return
        if (game.over) { showFinish = true; return }
        selected = firstOpen((selected?.row ?: -1) + 1) ?: selected
    }

    /** The arrow keys: move the gold square to the next square that can take a letter, that way. */
    fun keyMove(rows: Int, cols: Int) {
        if (busy || game.over) return
        var s = selected ?: run { selected = firstOpen(0); return }
        repeat(Slate.WORD_COUNT * Slate.WORD_LENGTH) {
            s = Spot((s.row + rows + Slate.WORD_COUNT) % Slate.WORD_COUNT, (s.col + cols + Slate.WORD_LENGTH) % Slate.WORD_LENGTH)
            if (game.canSelect(s)) { selected = s; haptics.select(); return }
        }
    }

    /** The first empty square of the first unsolved word from [row] on, wrapping round. */
    private fun firstOpen(row: Int): Spot? {
        for (i in 0 until Slate.WORD_COUNT) {
            val r = (row + i) % Slate.WORD_COUNT
            for (c in 0 until Slate.WORD_LENGTH) {
                val s = Spot(r, c)
                if (game.canSelect(s) && game.cells[r][c].kind == com.runmast.slate.engine.Cell.Kind.empty) return s
            }
        }
        return null
    }

    /** The next square to fill in the same word, so letters can be typed one after another. */
    private fun nextSquare(s: Spot): Spot? {
        val order = ((s.col + 1) until Slate.WORD_LENGTH) + (0 until s.col)
        return order.map { Spot(s.row, it) }.firstOrNull { game.canSelect(it) && game.cells[s.row][it.col].kind == com.runmast.slate.engine.Cell.Kind.empty }
    }

    // Checking words, paced for the eye

    private suspend fun settle(row: Int) {
        if (game.over || game.isSolved(row) || !game.isFull(row)) return
        depth++; busy = true
        try {
            when (game.check(row)) {
                Game.Verdict.right -> {
                    changed()
                    flash[row] = Flash.right
                    haptics.solved()
                    delay(380)
                    val wordScore = game.consonantCount
                    val freed = game.complete(row); changed()
                    flash.remove(row)
                    ripple(freed, 150)
                    say("${game.words[row]} solved · +$wordScore", Toast.Tone.good)
                    if (game.over) { finish(); return }
                    persist()
                    if (freed.isNotEmpty()) delay(450L + 60 * freed.size)
                    for (r in game.fullRows) settle(r)
                }
                Game.Verdict.wrong -> {
                    game.penalize(row); changed()
                    flash[row] = Flash.wrong
                    haptics.wrong()
                    say("Real word, wrong answer", Toast.Tone.bad, "Word Cost +1")
                    delay(800)
                    flash.remove(row)
                    if (game.over) { finish(); return }
                    game.clearGuesses(row); changed()
                    persist()
                    for (r in game.fullRows) settle(r)
                }
                Game.Verdict.notAWord -> {
                    flash[row] = Flash.notAWord
                    haptics.notAWord()
                    say("Not a real word", Toast.Tone.info, "No cost. Try another word.")
                    delay(800)
                    flash.remove(row)
                    game.clearGuesses(row); changed()
                    persist()
                    for (r in game.fullRows) settle(r)
                }
            }
        } finally {
            depth--; busy = depth > 0
        }
    }

    private fun ripple(spots: List<Spot>, startMs: Long) {
        spots.sortedWith(compareBy({ it.row }, { it.col })).forEachIndexed { i, s ->
            val d = startMs + i * 60L
            appearDelay[s] = d
            scope.launch { delay(d); haptics.tick(i) }
        }
    }

    // The end

    private fun finish() {
        selected = null
        val g = game
        if (g.practice) {
            store.practiceStats = store.practiceStats.also { it.record(g) }
        } else {
            store.stats = store.stats.also { it.record(g) }
            store.saveFinished(g)
            savedForShelf = ShelfResults.save(context, ShelfPayload.of(g, store.stats, version))
            Reminders.reschedule(context, store)
            scope.launch {
                // Play Games starts here, after the first finished game, never at launch (decision 3).
                if (playGames.quietSignIn()) {
                    playGames.report(g, store.stats)
                    standing = playGames.todayStanding(g.mode)
                    if (!store.nameAsked) playGames.playerName?.let { nameCard = it }
                }
            }
        }
        statsVersion++
        if (g.won) {
            haptics.win()
            celebrate++
            scope.launch {
                delay(900); showFinish = true
                if (!g.practice && !store.reminderAsked && !store.reminderOn) askReminder = true
            }
        } else {
            haptics.lose()
            say(g.lossReason ?: "Game over", Toast.Tone.bad)
            scope.launch { delay(2500); showFinish = true }
        }
    }

    val shareText get() = game.shareText(if (game.practice) 0 else store.stats.currentStreak)

    private fun persist() { if (!game.practice) store.saveInProgress(game) }

    fun say(text: String, tone: Toast.Tone, detail: String? = null) {
        toast = Toast(text, tone, detail)
        toastJob?.cancel()
        toastJob = scope.launch { delay(2400); toast = null }
    }
}
