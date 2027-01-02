package com.runmast.quotle.ui

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.runmast.quotle.data.QuoteSource
import com.runmast.quotle.data.ShelfPayload
import com.runmast.quotle.data.ShelfResults
import com.runmast.quotle.data.Store
import com.runmast.quotle.engine.DayKey
import com.runmast.quotle.engine.Game
import com.runmast.quotle.engine.Guess
import com.runmast.quotle.engine.Library
import com.runmast.quotle.engine.Mode
import com.runmast.quotle.engine.Quills
import com.runmast.quotle.engine.Quotle
import com.runmast.quotle.engine.Story
import com.runmast.quotle.services.Haptics
import com.runmast.quotle.services.PlayGames
import com.runmast.quotle.services.Reminders
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * Runs a game on screen (as GameModel.swift): turns the rules' instant steps into the paced sequence the player sees, with
 * the matching vibrations, and handles what happens when a game ends (stats, quills, Game Shelf, Play Games, the reminder).
 */
class GameModel(
    private val context: Context,
    val store: Store,
    val source: QuoteSource,
    val haptics: Haptics,
    val playGames: PlayGames,
    private val scope: CoroutineScope,
    private val startDay: () -> DayKey,
    private val version: String,
) {
    data class Toast(val text: String, val tone: Tone, val id: Long = System.nanoTime()) { enum class Tone { info, good, bad } }
    /** The newest guess whose clue tiles are turning over, and how many have turned. */
    data class Flipping(val guess: Guess, val shown: Int)

    var game by mutableStateOf(initialGame()); private set
    var toast by mutableStateOf<Toast?>(null); private set
    var showFinish by mutableStateOf(false)
    var showPicker by mutableStateOf(false)
    var mixup by mutableStateOf<String?>(null)
    var flipping by mutableStateOf<Flipping?>(null); private set
    var celebrate by mutableIntStateOf(0); private set
    var standing by mutableStateOf<PlayGames.Standing?>(null); private set
    var savedForShelf by mutableStateOf(false); private set
    var quillsEarned by mutableIntStateOf(0); private set
    var quills by mutableIntStateOf(store.quills); private set
    var story by mutableStateOf<Story?>(null); private set
    var storyLoading by mutableStateOf(false); private set
    /** Bumped when a new quote should ink in word by word. */
    var inkKey by mutableIntStateOf(0); private set
    /** The quote that has already been written in, so turning a tablet doesn't write it in again. */
    var inkedKey = -1
    /** The Play Games name card: shown once, after a finished game, if Play Games signed in. */
    var nameCard by mutableStateOf<String?>(null)
    /** Asks for the reminder after the first win. */
    var askReminder by mutableStateOf(false)
    var statsVersion by mutableIntStateOf(0); private set

    private var toastJob: Job? = null
    /** The finished daily game already sent to Play Games (the results sheet can be opened again). */
    private var reported: DayKey? = null

    private fun initialGame(): Game {
        val today = startDay()
        return store.finishedGame(today) ?: store.gameInProgress(today) ?: Game.daily(today, source.library, store.mode)
    }

    init {
        savedForShelf = ShelfResults.has(context, game.day.toString())
        scope.launch { loadStory() }
    }

    val library: Library get() = source.library
    /** What's typed and who's picked, kept here so a turn doesn't lose it. */
    val picking = Picking({ game }, { source.library })
    /** The list is open beside the quote (a tablet held sideways), so there's nothing to open. */
    var listBeside = false
    /** The search box has the focus (Picker.kt): a touch elsewhere leaves it there. */
    var typing = false
    val isPractice get() = game.practice
    val hasStarted get() = game.hasStarted
    val streak get() = store.stats.liveStreak(startDay())
    val shareText get() = game.shareText(if (game.practice) 0 else store.stats.currentStreak)
    /** The quote's own page on quotle.info, once the game is over (it names the answer). */
    val finishedQuotePage: String? get() =
        if (!game.over) null else (game.quote.slug ?: library.quote(game.quote.number)?.slug)?.let(Quotle::pageUrl)

    /** gameshelf-quotle://today, from the Game Shelf app: today's quote, wherever you were. */
    fun openToday() {
        val today = startDay()
        showPicker = false
        if (!isPractice && game.day == today) return
        load(store.finishedGame(today) ?: store.gameInProgress(today) ?: Game.daily(today, library, store.mode))
    }

    /** A new day began while the app was open: move to it unless a game is under way. */
    fun refreshDay() {
        val today = startDay()
        if (isPractice || game.day == today || !(game.over || !game.hasStarted)) return
        load(Game.daily(today, library, store.mode))
    }

    fun load(g: Game) {
        game = g; showFinish = false; standing = null; mixup = null; flipping = null; quillsEarned = 0; story = null
        savedForShelf = ShelfResults.has(context, g.day.toString())
        picking.clear()
        inkKey++
        scope.launch { loadStory() }
    }

    fun startPractice(day: DayKey) = load(Game.daily(day, library, store.mode, practice = true))

    fun backToToday() {
        val today = startDay()
        load(store.finishedGame(today) ?: store.gameInProgress(today) ?: Game.daily(today, library, store.mode))
    }

    /** Changes Easy/Hard for a game nobody has touched yet. */
    fun setMode(m: Mode) {
        store.mode = m
        if (!game.hasStarted && !game.over) game = Game.daily(game.day, library, m, game.practice)
    }

    private suspend fun loadStory() {
        val q = game.quote
        storyLoading = true
        val s = source.story(q)
        if (game.quote.number == q.number) { story = s; storyLoading = false }
    }

    // Guessing

    fun openPicker() {
        if (game.over) { showFinish = true; return }
        haptics.select()
        picking.clear()
        showPicker = true
    }

    /** Tapping someone in the list. False if they were already guessed. */
    fun pick(name: String): Boolean {
        if (game.alreadyGuessed(name)) { say("You already guessed $name.", Toast.Tone.info); haptics.nudge(); return false }
        picking.toggle(name)
        haptics.select()
        return true
    }

    // A hardware keyboard. The search box is the system's own, so letters and Delete need nothing from us.

    /** Return anywhere else on the game screen: opens the list, or the story once it's over. */
    fun returnPressed() { if (listBeside && !game.over) keyReturn() else openPicker() }

    /** Return in the search box: picks the first match, then guesses. */
    fun keyReturn() {
        if (game.over || flipping != null) return
        when (val r = picking.keyReturn()) {
            is Picking.Return.Guess -> guess(r.name)
            Picking.Return.Picked -> haptics.select()
            Picking.Return.Nothing -> haptics.nudge()
        }
    }

    fun keyMove(step: Int) { if (picking.keyMove(step)) haptics.select() }

    fun guess(author: String) {
        if (flipping != null) return
        showPicker = false
        picking.clear()
        val (next, outcome) = game.guess(author, library, source.mixups(game.quote))
        game = next
        when (outcome) {
            Game.Outcome.Over -> showFinish = true
            is Game.Outcome.AlreadyGuessed -> { haptics.nudge(); say("You already guessed ${outcome.author}.", Toast.Tone.info) }
            is Game.Outcome.Mixup -> {
                haptics.mixup(); persist()
                scope.launch { delay(350); mixup = outcome.author }
            }
            is Game.Outcome.Wrong -> { haptics.pick(); persist(); scope.launch { turnTiles(outcome.guess) } }
            is Game.Outcome.Right -> { haptics.pick(); scope.launch { turnTiles(outcome.guess); finish() } }
        }
    }

    /** The three clue tiles turn over one by one, each with its own feel. */
    private suspend fun turnTiles(g: Guess) {
        flipping = Flipping(g, 0)
        listOf(g.genderMatch, g.categoryMatch, g.periodMatch).forEachIndexed { i, match ->
            delay(if (i == 0) 250 else 330)
            flipping = Flipping(g, i + 1)
            haptics.clue(g.correct || match)
        }
        delay(300)
        flipping = null
        if (!g.correct) {
            haptics.wrong()
            if (game.over) { finish(); return }
            when {
                game.showsPlace && game.misses == 3 -> say("New clue: where they lived", Toast.Tone.info)
                game.showsFact && game.misses == 2 -> say("New clue: a fact about them", Toast.Tone.info)
                else -> say("${game.triesLeft} ${if (game.triesLeft == 1) "try" else "tries"} left", Toast.Tone.bad)
            }
        }
    }

    // Quills

    fun spendFirstLetter() {
        if (store.quills < Game.FIRST_LETTER_COST) { haptics.nudge(); say("Not enough quills. Win a day to earn more.", Toast.Tone.info); return }
        game = game.useFirstLetter() ?: return
        store.quills -= Game.FIRST_LETTER_COST; quills = store.quills
        haptics.spend()
        persist()
    }

    fun spendNarrow() {
        if (store.quills < Game.NARROW_COST) { haptics.nudge(); say("Not enough quills. Win a day to earn more.", Toast.Tone.info); return }
        game = game.useNarrow(library) ?: return
        picking.refresh()
        store.quills -= Game.NARROW_COST; quills = store.quills
        haptics.spend()
        persist()
    }

    fun giveUp() {
        game = game.giveUp()
        finish()
    }

    // The end

    private fun finish() {
        showPicker = false
        val g = game
        if (g.practice) {
            store.practiceStats = store.practiceStats.also { it.record(g) }
        } else {
            store.stats = store.stats.also { it.record(g) }
            store.saveFinished(g)
            quillsEarned = Quills.reward(g, store.stats.currentStreak)
            store.quills += quillsEarned; quills = store.quills
            savedForShelf = ShelfResults.save(context, ShelfPayload.of(g, store.stats, version))
            Reminders.reschedule(context, store)
        }
        statsVersion++
        if (g.won) {
            haptics.win(firstTry = g.attempts == 1)
            celebrate++
            scope.launch {
                delay(1400); showFinish = true
                if (!g.practice && !store.reminderAsked && !store.reminderOn) askReminder = true
            }
        } else {
            haptics.lose()
            scope.launch { delay(1200); showFinish = true }
        }
    }

    /**
     * The results sheet is up: now Play Games may start (after the first finished game, never at launch), send the scores
     * and read back today's place.
     */
    fun resultsShown() {
        val g = game
        if (g.practice || !g.over || reported == g.day) return
        reported = g.day
        scope.launch {
            delay(600)
            if (playGames.quietSignIn()) {
                playGames.report(g, store.stats)
                standing = playGames.todayStanding(g.mode)
                if (!store.nameAsked) playGames.playerName?.let { nameCard = it }
            }
        }
    }

    private fun persist() { if (!game.practice) store.saveInProgress(game) }

    fun say(text: String, tone: Toast.Tone) {
        toast = Toast(text, tone)
        toastJob?.cancel()
        toastJob = scope.launch { delay(2400); toast = null }
    }
}
