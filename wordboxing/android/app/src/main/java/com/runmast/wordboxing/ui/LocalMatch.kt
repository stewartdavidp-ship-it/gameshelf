package com.runmast.wordboxing.ui

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.runmast.wordboxing.data.ShelfPayload
import com.runmast.wordboxing.data.ShelfResults
import com.runmast.wordboxing.data.Store
import com.runmast.wordboxing.engine.Bot
import com.runmast.wordboxing.engine.Corner
import com.runmast.wordboxing.engine.Duel
import com.runmast.wordboxing.engine.MatchKind
import com.runmast.wordboxing.engine.MatchResult
import com.runmast.wordboxing.engine.Mode
import com.runmast.wordboxing.engine.Phase
import com.runmast.wordboxing.services.Haptics
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.random.Random

/** What the app hands every match: where to save, how to buzz, and what to do when it's over. */
class MatchServices(
    val context: Context,
    val store: Store,
    val haptics: Haptics,
    val scope: CoroutineScope,
    val version: String,
    /** Debug builds' wbFast switch: the computer answers at once (the tap test). */
    val fast: Boolean,
    /** After a match is recorded: Play Games (never before the first finished match). */
    val onFinished: (MatchResult) -> Unit,
)

/**
 * A match played on this phone: against the computer (you're Red, it's Blue) or Pass & Play (two people, one phone). Drives
 * the Duel engine, the computer's moves, the hand-offs, and the record when it ends. The iPhone app's is LocalMatch.swift.
 */
class LocalMatch(val kind: MatchKind, mode: Mode, private val s: MatchServices, seed: Long = Random.nextLong()) {
    sealed interface Stage {
        /** A corner picks its word (or plans three). */
        data class Pick(val corner: Corner) : Stage
        /** "Pass to Blue. Eyes away." Then the stage to show once the next player holds to reveal. */
        data class Handoff(val to: Corner, val thenFight: Boolean) : Stage
        data object Fight : Stage
        data object RoundOver : Stage
        data object MatchOver : Stage
    }

    /** What the last move did, for the screen to animate and announce. */
    data class Beat(val by: Corner, val letter: Char?, val hit: List<Int>, val id: Long = System.nanoTime())

    val duel: Duel
    private val bot: Bot?
    private val rng = Random(seed)

    /** Bumped on every change to [duel] (a plain object), so the screen redraws. */
    var version by mutableIntStateOf(0); private set
    var stage by mutableStateOf<Stage>(Stage.Pick(Corner.red)); private set
    var beat by mutableStateOf<Beat?>(null); private set
    /** Pass & Play: after a move, the board waits for "Pass to …" so the next player doesn't see this one's word. */
    var waitingToPass by mutableStateOf(false); private set
    var result by mutableStateOf<MatchResult?>(null); private set
    var savedToShelf by mutableStateOf(false); private set
    /** Someone quit (in Pass & Play, either player). */
    var forfeited by mutableStateOf(false); private set
    var thinking by mutableStateOf(false); private set

    private var oneLetterKO = false
    private var botJob: Job? = null

    init {
        if (kind.type == MatchKind.Type.computer) {
            val level = kind.level ?: Bot.Level.rookie
            duel = Duel(mode, "You", level.label)
            bot = Bot(level)
            botPicks(bot)
        } else {
            duel = Duel(mode, s.store.redName, s.store.blueName)
            bot = null
        }
    }

    val isPassPlay get() = kind.isPassPlay

    /** Whose eyes the screen is for: always Red against the computer; the player whose turn it is in Pass & Play. */
    val viewer: Corner get() = when (val st = stage) {
        is Stage.Pick -> st.corner
        is Stage.Handoff -> st.to
        else -> if (isPassPlay) duel.turn else Corner.red
    }

    private fun changed() { version++ }

    // Picking

    fun submitWord(word: String, c: Corner): Boolean {
        if (!duel.pick(c, word)) return false
        afterPick(c); changed()
        return true
    }

    fun submitPlan(plan: List<String>, c: Corner): Boolean {
        if (!duel.plan(c, plan)) return false
        afterPick(c); changed()
        return true
    }

    private fun afterPick(c: Corner) {
        if (duel.phase == Phase.Fight) { startFight(); return }
        // Pass & Play: Blue's turn to pick, after a hand-off.
        if (isPassPlay) stage = Stage.Handoff(c.other, thenFight = false)
    }

    private fun botPicks(bot: Bot) {
        if (duel.mode == Mode.advanced && duel.round == 1) duel.plan(Corner.blue, bot.pickPlan(rng))
        else if (duel.blue.word.isEmpty()) duel.pick(Corner.blue, bot.pickWord(rng))
    }

    private fun startFight() {
        beat = null
        waitingToPass = false
        if (isPassPlay) {
            stage = Stage.Handoff(duel.turn, thenFight = true)
        } else {
            stage = Stage.Fight
            s.haptics.bell()
            scheduleBot()
        }
    }

    fun revealed() {
        val st = stage as? Stage.Handoff ?: return
        if (!st.thenFight) { stage = Stage.Pick(st.to); return }
        stage = Stage.Fight
        if (duel.guessCount == 0) s.haptics.bell() else s.haptics.yourTurn()
    }

    // Fighting

    /** The viewer jabs with a letter. */
    fun guess(letter: Char) {
        val c = duel.turn
        if (stage != Stage.Fight || waitingToPass || !(isPassPlay || c == Corner.red)) { s.haptics.nope(); return }
        val hit = duel.guess(c, letter) ?: run { s.haptics.nope(); return }
        beat = Beat(c, letter, hit)
        if (hit.isEmpty()) s.haptics.whiff() else s.haptics.landed(hit.size)
        changed()
        if (isPassPlay) waitingToPass = true else scheduleBot()
    }

    /** The viewer throws the knockout. */
    fun solve(word: String) {
        val c = duel.turn
        if (stage != Stage.Fight || waitingToPass || !(isPassPlay || c == Corner.red)) return
        val shown = duel[c].revealed.count { it }
        val right = duel.solve(c, word) ?: return
        if (right && shown <= 1 && c == Corner.red) oneLetterKO = true
        roundEnded(if (right) c else c.other)
    }

    /** Pass & Play: hand the phone to the other corner. */
    fun pass() {
        if (!waitingToPass) return
        waitingToPass = false
        stage = Stage.Handoff(duel.turn, thenFight = true)
    }

    private fun scheduleBot() {
        val bot = bot ?: return
        if (stage != Stage.Fight || duel.turn != Corner.blue) return
        thinking = true
        botJob?.cancel()
        val wait = if (s.fast) 150L else (900 + rng.nextInt(700)).toLong()
        botJob = s.scope.launch { delay(wait); botMove(bot) }
    }

    private fun botMove(bot: Bot) {
        thinking = false
        if (stage != Stage.Fight || duel.turn != Corner.blue) return
        when (val m = bot.move(duel.view(Corner.blue), duel.blue.guessed, duel.blue.word, duel.damage(Corner.blue), rng)) {
            is Bot.Move.Guess -> {
                val hit = duel.guess(Corner.blue, m.letter) ?: return
                beat = Beat(Corner.blue, m.letter, hit)
                if (hit.isNotEmpty()) s.haptics.hitTaken() else s.haptics.yourTurn()
                changed()
            }
            is Bot.Move.Solve -> {
                val right = duel.solve(Corner.blue, m.word) ?: return
                beat = Beat(Corner.blue, null, emptyList())
                roundEnded(if (right) Corner.blue else Corner.red)
            }
        }
    }

    private fun roundEnded(winner: Corner) {
        botJob?.cancel()
        thinking = false
        if (isPassPlay || winner == Corner.red) s.haptics.knockout() else s.haptics.lowTap()
        if (duel.over) finish() else stage = Stage.RoundOver
        changed()
    }

    fun nextRound() {
        if (stage != Stage.RoundOver) return
        duel.nextRound()
        changed()
        if (duel.phase == Phase.Fight) { startFight(); return }
        bot?.let(::botPicks)
        changed()
        stage = if (isPassPlay) Stage.Handoff(Corner.red, thenFight = false) else Stage.Pick(Corner.red)
    }

    fun forfeit() {
        botJob?.cancel()
        thinking = false
        forfeited = true
        duel.forfeit(if (isPassPlay) duel.turn else Corner.red)
        finish(forfeit = true)
        changed()
    }

    /** Leaving the screen: the computer stops thinking. */
    fun stop() { botJob?.cancel() }

    // The end

    private fun finish(forfeit: Boolean = false) {
        stage = Stage.MatchOver
        if (result != null) return
        val won = duel.winner == Corner.red
        val r = MatchResult(kind, duel.mode, won, duel.red.wins, duel.blue.wins, duel.blue.name,
            forfeit = forfeit && !won, oneLetterKO = oneLetterKO)
        result = r
        s.store.stats = s.store.stats.recording(r)
        val payload = ShelfPayload.of(r, s.store.stats, s.version)
        savedToShelf = ShelfResults.save(s.context, payload) && ShelfResults.has(s.context, payload)
        s.onFinished(r)
    }

    /** A rematch with the same corners and mode. */
    fun rematch() = LocalMatch(kind, duel.mode, s)
}
