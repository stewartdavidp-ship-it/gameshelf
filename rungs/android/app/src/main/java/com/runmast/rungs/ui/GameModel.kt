package com.runmast.rungs.ui

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.neverEqualPolicy
import androidx.compose.runtime.setValue
import com.runmast.rungs.data.ShelfPayload
import com.runmast.rungs.data.ShelfResults
import com.runmast.rungs.data.Store
import com.runmast.rungs.engine.DayKey
import com.runmast.rungs.engine.Game
import com.runmast.rungs.engine.Rungs
import com.runmast.rungs.services.Haptics
import com.runmast.rungs.services.PlayGames
import com.runmast.rungs.services.Reminders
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
    enum class Flash { right, wrong }
    data class Toast(val text: String, val tone: Tone, val id: Long = System.nanoTime()) { enum class Tone { info, good, bad } }

    /** The game itself is mutable; reassigning the same object (never-equal) tells the screen it changed. */
    var game by mutableStateOf(todaysGame(startDay()), neverEqualPolicy()); private set
    /** The word picked in the pool, waiting for its partner. */
    var selected by mutableStateOf<Int?>(null)
    /** The rung the climb's light is on right now. */
    var light by mutableStateOf<Int?>(null); private set
    val flash = mutableStateMapOf<Int, Flash>()
    /** Bumped for each cracked rung, so its shake plays. */
    val cracks = mutableStateMapOf<Int, Int>()
    /** What the last climb said, under the ladder until the next move. */
    var note by mutableStateOf<String?>(null); private set
    var toast by mutableStateOf<Toast?>(null); private set
    var busy by mutableStateOf(false); private set
    var showFinish by mutableStateOf(false)
    /** The picture being held up big, while a finger rests on its tile. */
    var peek by mutableStateOf<String?>(null)
    var showLadderQuestion by mutableStateOf(false)
    var celebrate by mutableIntStateOf(0); private set
    var standing by mutableStateOf<PlayGames.Standing?>(null); private set
    var savedForShelf by mutableStateOf(false); private set
    /** The Play Games name card: shown once, after a finished game, if Play Games signed in. */
    var nameCard by mutableStateOf<String?>(null)
    /** Asks for the reminder after the first win. */
    var askReminder by mutableStateOf(false)
    var statsVersion by mutableIntStateOf(0); private set

    private var toastJob: Job? = null

    private fun todaysGame(today: DayKey): Game {
        store.finishedGame(today)?.let { return it }
        val fresh = Game.daily(today)
        return store.gameInProgress(today, fresh.puzzle) ?: fresh
    }

    init { savedForShelf = game.counts && ShelfResults.has(context, game.day.toString()) }

    val isPractice get() = game.practice
    val isTutorial get() = game.tutorial
    val streak get() = store.stats.liveStreak(startDay())
    val today get() = startDay()

    /** A new day began while the app was open: move to it unless a game is under way. */
    fun refreshDay() {
        val today = startDay()
        if (!game.counts || game.day == today || !(game.over || !game.hasStarted)) return
        load(todaysGame(today))
    }

    /**
     * New puzzles arrived from the website (PuzzleUpdates). The board changes only when it's today's daily puzzle, no move
     * has been made, and the new file gives today a different puzzle (for example a word fixed in place).
     */
    fun puzzlesChanged() {
        if (!game.counts || game.over || game.hasStarted || game.day != startDay()) return
        val fresh = todaysGame(game.day)
        if (fresh.puzzle == game.puzzle && fresh.puzzleIndex == game.puzzleIndex) return
        load(fresh)
    }

    fun load(g: Game) {
        game = g; selected = null; flash.clear(); cracks.clear(); light = null; note = null
        showFinish = false; showLadderQuestion = false; standing = null
        savedForShelf = g.counts && ShelfResults.has(context, g.day.toString())
    }

    fun startPractice(day: DayKey) = load(Game.daily(day, practice = true))
    fun startTutorial() = load(Game.tutorial(startDay()))
    fun backToToday() = load(todaysGame(startDay()))

    /** gameshelf-rungs://today from the Game Shelf app: today's puzzle, with any sheet put away. */
    fun openToday() {
        if (game.day != startDay() || !game.counts) backToToday()
        showFinish = false; showLadderQuestion = false
    }

    private fun changed() { game = game }

    // Pairing words

    fun tapWord(id: Int) {
        if (busy) return
        if (game.over) { showFinish = true; return }
        if (id !in game.free) return
        val s = selected
        if (s == null || s == id) {
            selected = if (s == id) null else id
            haptics.select()
        } else {
            pair(s, id)
        }
    }

    /** A word dragged onto another. */
    fun drop(id: Int, onto: Int) {
        if (busy || game.over || id !in game.free || onto !in game.free || id == onto) return
        pair(id, onto)
    }

    fun pickedUp(id: Int) { if (!game.over && id in game.free) haptics.select() }

    private fun pair(a: Int, b: Int) {
        if (game.filledCount >= Rungs.RUNG_COUNT) { say("All four rungs are full. Take one apart first.", Toast.Tone.info); haptics.nudge(); return }
        game.pair(a, b); changed()
        selected = null; note = null
        haptics.land()
        persist()
        if (game.free.size == 2) {
            // The website stacks the last two words by itself (but doesn't climb).
            scope.launch {
                delay(320)
                if (game.free.size != 2) return@launch
                game.stackLastPair(); changed()
                haptics.land()
                persist()
            }
        }
    }

    // Rungs

    fun flip(rung: Int) {
        if (busy) return
        if (game.over) { showFinish = true; return }
        if (game.flip(rung)) { changed(); haptics.soft(); persist() }
    }

    fun takeApart(rung: Int) {
        if (busy || game.over) return
        if (game.unstack(rung)) { changed(); note = null; haptics.soft(); persist() }
    }

    fun move(from: Int, to: Int) {
        if (busy || game.over) return
        if (game.move(from, to)) { changed(); note = null; persist() }
    }

    /** A lifted rung crossed another: a detent click. */
    fun passed() = haptics.detent()

    fun resetBoard() {
        if (busy || game.over) return
        if (game.reset()) { changed(); note = null; selected = null; haptics.soft(); persist() }
    }

    // Hint and the hidden ladder

    fun useHint() {
        if (busy || game.over) return
        if (!game.useHint()) { say("You've already got today's hint.", Toast.Tone.info); haptics.nudge(); return }
        changed()
        haptics.reveal()
        persist()
    }

    fun guessLadder(choice: Int) {
        if (!game.canGuessLadder) return
        if (game.guessLadder(choice)) {
            changed()
            haptics.named()
            say("The ladder is ${game.puzzle.stackName}.", Toast.Tone.good)
            scope.launch { delay(900); showLadderQuestion = false }
        } else {
            changed()
            haptics.wrong()
        }
        persist()
    }

    // Climbing, paced for the eye and the hand

    fun climb() {
        if (busy || !game.canClimb) return
        busy = true; selected = null; note = null
        val result = game.climb() ?: run { busy = false; return }
        changed()
        scope.launch {
            try {
                for (rung in 0 until Rungs.RUNG_COUNT) {
                    light = rung
                    delay(190)
                    val right = result.pairOnRung[rung] != null
                    flash[rung] = if (right) Flash.right else Flash.wrong
                    if (right) haptics.rungRight(rung) else { haptics.rungWrong(); cracks[rung] = (cracks[rung] ?: 0) + 1 }
                    delay(170)
                }
                light = null
                delay(350)
                flash.clear()
            } finally {
                busy = false
            }
            if (result.won || game.over) { finish(); return@launch }
            val n = result.pairOnRung.count { it != null }
            if (result.allPairs) {
                haptics.notYet()
                note = "All four pairs hold. ${result.inPlace} of 4 ${if (result.inPlace == 1) "is" else "are"} on the right rung."
                if (game.canGuessLadder) showLadderQuestion = true
            } else {
                note = if (n == 0) "No pair holds yet. Try new partners." else "$n of 4 pairs hold. The words on cracked rungs belong with each other."
            }
            persist()
        }
    }

    // The end

    private fun finish() {
        selected = null
        showLadderQuestion = false
        val g = game
        when (g.mode) {
            Game.Mode.practice -> store.practiceStats = store.practiceStats.also { it.record(g) }
            Game.Mode.tutorial -> store.tutorialDone = true
            Game.Mode.daily -> {
                store.stats = store.stats.also { it.record(g) }
                store.saveFinished(g)
                savedForShelf = ShelfResults.save(context, ShelfPayload.of(g, store.stats, version))
                Reminders.reschedule(context, store)
                scope.launch {
                    // Play Games starts here, after the first finished game, never at launch.
                    if (playGames.quietSignIn()) {
                        playGames.report(g, store.stats)
                        standing = playGames.todayStanding()
                        if (!store.nameAsked) playGames.playerName?.let { nameCard = it }
                    }
                }
            }
        }
        statsVersion++
        if (g.won) {
            haptics.win()
            celebrate++
            scope.launch {
                delay(1300); showFinish = true
                if (g.counts && !store.reminderAsked && !store.reminderOn) askReminder = true
            }
        } else {
            haptics.lose()
            say("Out of tries.", Toast.Tone.bad)
            scope.launch { delay(1600); showFinish = true }
        }
    }

    val shareStreak get() = if (game.counts) store.stats.currentStreak else 0
    val shareText get() = game.shareText(shareStreak)

    private fun persist() { if (game.counts) store.saveInProgress(game) }

    fun say(text: String, tone: Toast.Tone) {
        toast = Toast(text, tone)
        toastJob?.cancel()
        toastJob = scope.launch { delay(2400); toast = null }
    }
}
