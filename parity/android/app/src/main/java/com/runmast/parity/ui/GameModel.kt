package com.runmast.parity.ui

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.runmast.parity.data.ShelfPayload
import com.runmast.parity.data.ShelfResults
import com.runmast.parity.data.Store
import com.runmast.parity.engine.*
import com.runmast.parity.services.Haptics
import com.runmast.parity.services.PlayGames
import com.runmast.parity.services.Reminders
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.math.pow
import kotlin.random.Random

/**
 * Runs a board on screen (as GameModel.swift): picking up and dropping tiles, the path, hints, playing the answer, the lessons,
 * and what happens when a board is finished (stats, Game Shelf, Play Games, the reminder, the nudge to the next level).
 */
class GameModel(
    private val context: Context,
    val store: Store,
    val haptics: Haptics,
    val playGames: PlayGames,
    private val scope: CoroutineScope,
    private val startDay: () -> DayKey,
    private val version: String,
    private val skipLessonsAtStart: Boolean = false,
) {
    data class Message(val text: String, val tone: Tone) { enum class Tone { info, good, warn } }

    var game by mutableStateOf<Game?>(null); private set
    /** A tile picked by tapping (tap-then-tap), by square. */
    var selected by mutableStateOf<Int?>(null); private set
    /** Where a hardware keyboard's arrow keys are on the board, by square. Null until an arrow is pressed, and again after a touch. */
    var cursor by mutableStateOf<Int?>(null); private set
    /** The tile being dragged, by square, and the square under the finger. */
    var dragging by mutableStateOf<Int?>(null); private set
    var hover by mutableStateOf<Int?>(null); private set
    var hintSquares by mutableStateOf(listOf<Int>()); private set
    var message by mutableStateOf(Message("Setting up every board…", Message.Tone.info)); private set
    var playing by mutableStateOf(false); private set
    var showFinish by mutableStateOf(false)
    /** During the solve cascade, how many tiles (1 to 9) have clicked home. */
    var cascade by mutableIntStateOf(0); private set
    var standing by mutableStateOf<PlayGames.Standing?>(null); private set
    var savedForShelf by mutableStateOf(false); private set
    var suggestion by mutableStateOf<Suggestion?>(null); private set
    /** Which lesson step is showing, while the lessons run. */
    var lessonStep by mutableIntStateOf(0); private set
    /** Bumps when a move lands, so the hero number can animate. */
    var moveTick by mutableIntStateOf(0); private set
    /** The Play Games name card: shown once, after a finished board, if Play Games signed in. */
    var nameCard by mutableStateOf<String?>(null)
    /** Asks for the reminder after the first daily solve, never at launch. */
    var askReminder by mutableStateOf(false)
    /** Bumps when stats change, so the screens that show them redraw. */
    var statsVersion by mutableIntStateOf(0); private set
    var level by mutableStateOf(store.level); private set
    var booted by mutableStateOf(false); private set

    private var playJob: Job? = null
    private var openTodayWhenReady = false

    val table get() = Tables.get(game?.rules ?: store.level.rules)
    val inLesson get() = game?.kind?.isLesson ?: false
    val lesson: Lessons.Lesson? get() = (game?.kind as? Kind.Lesson)?.let { Lessons.all[it.n] }
    val today get() = startDay()

    // Starting

    /** Builds the move tables (well under a second), then resumes or deals. */
    fun boot() {
        scope.launch {
            withContext(Dispatchers.Default) { Rules.entries.forEach { Tables.get(it) } }
            booted = true
            if (openTodayWhenReady) { openTodayWhenReady = false; newDaily(); return@launch }
            val day = today
            if (!store.lessonsDone && !skipLessonsAtStart) { startLessons(); return@launch }
            val g = store.gameInProgress(day)
            if (g != null && (g.rules == store.level.rules || g.kind.isDaily)) {
                load(g)
                say(if (g.kind.isStarter && g.moves == 0) starterIntro(g) else "Picked up where you left off.")
                return@launch
            }
            playDefault()
        }
    }

    /** What a fresh open shows: Starter's next board, or today's board for the level. */
    fun playDefault() = if (store.level == Level.starter) newStarter() else newDaily()

    /** A new day began while the app was open: move to it unless a board is under way. */
    fun refreshDay() {
        val g = game ?: return
        val d = g.kind.day ?: return
        if (d != today && (g.over || g.moves == 0)) newDaily()
    }

    private fun load(g: Game) {
        stopPlayback(quiet = true)
        game = g; selected = null; cursor = null; dragging = null; hover = null; hintSquares = emptyList(); showFinish = false
        standing = null; suggestion = null; cascade = if (g.over) 9 else 0
        savedForShelf = g.kind.day?.let { ShelfResults.has(context, it, g.rules) } ?: false
    }

    private fun begin(g: Game, intro: String) {
        load(g)
        if (!g.kind.isLesson) { store.stats = store.stats.copy(played = store.stats.played + 1); statsVersion++ }
        persist()
        say(intro)
    }

    fun newDaily() {
        val day = today; val rules = store.level.rules
        store.finishedDaily(day, rules)?.let { done ->
            load(done)
            say("You’ve played today’s ${rules.label} board. A new one comes at midnight.", Message.Tone.good)
            return
        }
        store.gameInProgress(day)?.takeIf { it.kind.day == day && it.rules == rules }?.let { load(it); say("Picked up where you left off."); return }
        val deal = Daily.deal(day, rules, Tables.get(rules))
        begin(Game(Kind.Daily(day), rules, deal), "Today’s board: ${deal.par} moves at best.")
    }

    fun newFree() {
        val rules = store.level.rules; val t = Tables.get(rules)
        val deal = t.pick(minOf(store.freeTarget, t.maxDist)) { Random.nextDouble() }
        begin(Game(Kind.Free, rules, deal), "Dealt at ${deal.par} moves. Drag a tile, or tap one.")
    }

    fun newStarter() {
        val step = minOf(store.stats.starterStep, Level.starterLadder.size - 1)
        val deal = Tables.get(Rules.easy).pick(Level.starterLadder[step]) { Random.nextDouble() }
        val g = Game(Kind.Starter(store.stats.starterStep), Rules.easy, deal)
        begin(g, starterIntro(g))
    }

    private fun starterIntro(g: Game): String {
        val s = store.stats.starterStep
        if (s == 0) return "Practice board 1: only ${g.par} moves from home. Drag a tile to see where it can go."
        if (s >= Level.starterLadder.size) return "Practice board: ${g.par} moves from home."
        return "Practice board ${s + 1} of ${Level.starterLadder.size}: ${g.par} moves from home."
    }

    /** Changes level, as the website does: a daily or Starter board moves to the new level's daily. */
    fun switchLevel(l: Level) {
        if (l == store.level) return
        val wasFree = game?.kind == Kind.Free
        store.level = l; level = l
        when { l == Level.starter -> newStarter(); wasFree -> newFree(); else -> newDaily() }
    }

    // Lessons

    fun startLessons() { lessonStep = 0; startLesson(0) }

    private fun startLesson(n: Int) {
        val l = Lessons.all[n]
        lessonStep = 0
        begin(Game(Kind.Lesson(n), Rules.easy, Deal(l.board, Tables.get(Rules.easy).distance(l.board))), l.steps[0].tell)
    }

    fun skipLessons() {
        store.lessonsDone = true
        playDefault()
    }

    private val lessonMove: Pair<Int, Int>? get() {
        val l = lesson ?: return null
        return if (lessonStep < l.steps.size) l.steps[lessonStep].move else null
    }

    // Moving tiles

    /** Squares the tile on square [i] may trade with (in a lesson, only the move being taught). */
    fun targets(i: Int): List<Int> {
        val g = game ?: return emptyList()
        if (g.over || playing) return emptyList()
        val all = g.partners(i).map { it.other(i) }
        val m = lessonMove ?: return all
        return all.filter { setOf(i, it) == setOf(m.first, m.second) }
    }

    fun tap(i: Int, byKey: Boolean = false) {
        val g = game ?: return
        if (!byKey) cursor = null
        if (g.over) { showFinishIfDone(); return }
        if (playing) return
        selected?.let { s ->
            if (s == i) { selected = null; say(""); haptics.nudge(); return }
            if (i in targets(s)) { move(s, i); return }
        }
        if (targets(i).isEmpty()) {
            if (inLesson) say(lesson?.let { it.steps[minOf(lessonStep, it.steps.size - 1)].tell } ?: "", Message.Tone.warn)
            else say("${g.board[i]} has nowhere to go right now.", Message.Tone.warn)
            selected = null
            haptics.nudge(); return
        }
        selected = i
        haptics.lift()
        say("Tile ${g.board[i]}: the lit squares are where it can go.")
    }

    fun dragChanged(i: Int, over: Int?) {
        val g = game ?: return
        if (g.over || playing) return
        if (dragging != i) {
            dragging = i; selected = null; cursor = null
            haptics.lift()
            val t = targets(i)
            if (t.isEmpty()) say("${g.board[i]} has nowhere to go right now.", Message.Tone.warn)
            else say("Dragging the ${g.board[i]}: it can go to " + t.joinToString(" or ") { "${g.board[it]}" } + ".")
        }
        val h = if (over != null && over != i && over in targets(i)) over else null
        if (h != hover) { hover = h; if (h != null) haptics.detent() }
    }

    fun dragEnded(i: Int, at: Int?) {
        try {
            if (game == null || dragging != i) return
            if (at != null && at != i && at in targets(i)) { move(i, at); return }
            if (at != i) haptics.bump()
        } finally { dragging = null; hover = null }
    }

    /** The screen turned: puts a tile being dragged back, and stops a held "Show me", since the finger's view is gone. */
    fun letGo() {
        dragging = null; hover = null
        stopPlayback()
    }

    // A hardware keyboard (only what a finger can already do)

    /** Arrows: the first shows where you are (the picked tile, or the center); the next ones move it, stopping at the edges. */
    fun keyMove(rows: Int, cols: Int) {
        val g = game ?: return
        if (g.over || playing) return
        val c = cursor ?: run { cursor = selected ?: 4; return }
        val r = c / 3 + rows; val k = c % 3 + cols
        if (r in 0..2 && k in 0..2) cursor = r * 3 + k
    }

    /** Enter or Space: the same as tapping the tile the arrows are on. On a finished board, the result. */
    fun keyAct() {
        val g = game ?: return
        if (playing) return
        if (g.over) { showFinishIfDone(); return }
        val c = cursor ?: run { cursor = selected ?: 4; return }
        tap(c, byKey = true)
    }

    /** Z, and Shift and Z. Not in a lesson, which has no undo. */
    fun keyUndo() { if (canStep) undo() }
    fun keyRedo() { if (canStep) redo() }
    private val canStep get() = game?.over == false && !playing && !inLesson

    private fun move(a: Int, b: Int) {
        val g = game ?: return
        val swap = g.partners(a).firstOrNull { it.involves(b) } ?: return
        val (next, delta) = g.play(swap, table) ?: return
        selected = null; hintSquares = emptyList()
        game = next
        moveTick++
        if (next.over) { finish(); return }
        if (delta < 0) haptics.closer() else haptics.further()
        if (inLesson) { advanceLesson(); return }
        say(swap.reason.text.replaceFirstChar { it.uppercase() } + ".")
        persist()
    }

    private fun advanceLesson() {
        lessonStep++
        lesson?.let { if (lessonStep < it.steps.size) say(it.steps[lessonStep].tell, Message.Tone.good) }
    }

    // The path (undo and redo)

    fun stepTo(i: Int) {
        val g = game ?: return
        if (playing || g.over) return
        val next = g.stepTo(i) ?: return
        game = next; selected = null; hintSquares = emptyList()
        haptics.scrub()
        say(if (next.moves == 0) "Back at the start." else "Move ${next.moves} of ${next.lineLength}.")
        persist()
    }

    fun undo() {
        val g = game ?: return
        if (g.moves == 0) { say("You’re at the start.", Message.Tone.warn); haptics.nudge(); return }
        stepTo(g.moves - 1)
    }

    fun redo() {
        val g = game ?: return
        if (g.redoable == 0) { say("Nothing to redo. Drag back along your path first.", Message.Tone.warn); haptics.nudge(); return }
        stepTo(g.moves + 1)
    }

    /** Jumps to the point on your path nearest home. */
    fun backToBest() {
        val g = game ?: return
        if (g.bestIndex == g.moves) { say("You’re at your best: ${g.best} from home.", Message.Tone.good); haptics.nudge(); return }
        stepTo(g.bestIndex)
        say("Back to your best: ${g.best} from home.", Message.Tone.good)
    }

    // Help

    fun hint() {
        val g = game ?: return
        if (g.over || playing) return
        if (inLesson) { lessonMove?.let { showHint(listOf(it.first, it.second), "Drag one of the glowing tiles onto the other.") }; return }
        val best = table.bestMove(g.board) ?: return
        game = g.noteHint()
        showHint(listOf(best.a, best.b), "Try this: ${best.reason.text}.")
        persist()
    }

    private fun showHint(squares: List<Int>, text: String) {
        selected = null
        hintSquares = squares
        haptics.hint()
        say(text)
    }

    /** Hold "Show me": plays the shortest line, faster the longer you hold. Letting go stops it. */
    fun startPlayback() {
        val g = game ?: return
        if (g.over || playing || inLesson) return
        playing = true; selected = null; hintSquares = emptyList()
        if (!g.shown) game = g.markShown()
        say("Playing the shortest line: ${g.distance} moves. Let go to stop.")
        playJob = scope.launch {
            var n = 0
            while (true) {
                val cur = game ?: break
                if (cur.over) break
                val m = table.bestMove(cur.board) ?: break
                val next = cur.play(m, table, byAnswer = true)?.first ?: break
                game = next; moveTick++
                haptics.closer()
                if (next.over) { playing = false; finish(); return@launch }
                say(m.reason.text.replaceFirstChar { it.uppercase() } + ".")
                n++
                delay(maxOf(110L, (650 * 0.8.pow(n)).toLong()))
            }
        }
    }

    fun stopPlayback(quiet: Boolean = false) {
        if (!playing) return
        playJob?.cancel(); playJob = null
        playing = false
        if (!quiet) say("Stopped. This board won’t count as solved now; carry on if you like.", Message.Tone.warn)
        persist()
    }

    fun tapShowMe() {
        val g = game ?: return
        if (g.over) return
        say("Hold to play the answer. It ends the board as shown, not solved.", Message.Tone.warn)
        haptics.nudge()
    }

    // The end

    private fun finish() {
        val g = game ?: return
        selected = null; dragging = null; hover = null; hintSquares = emptyList()
        playing = false
        if (g.kind.isLesson) { finishLesson(); return }
        store.stats = store.stats.record(g, store.level)
        store.saveInProgress(null)
        statsVersion++
        val day = g.kind.day
        if (day != null) {
            store.saveFinishedDaily(g)
            ShelfPayload.of(g, store.stats.streak, version)?.let { savedForShelf = ShelfResults.save(context, it) && ShelfResults.has(context, day, g.rules) }
            Reminders.reschedule(context, store)
        }
        // Play Games starts here, after a finished board, never at launch (Slate's decision 3).
        val stats = store.stats
        val ladder = g.kind.isStarter && stats.starterDone
        if (day != null || ladder) scope.launch {
            if (playGames.quietSignIn()) {
                if (day != null) {
                    playGames.report(g, stats)
                    val s = playGames.todayStanding(g.rules)
                    if (game?.kind == g.kind) standing = s
                } else playGames.reportLadder()
                if (!store.nameAsked) playGames.playerName?.let { nameCard = it }
            }
        }
        suggestion = if (g.won) store.stats.suggestion(g, store.level) else null
        if (g.won) {
            say(if (g.overPar == 0) "Perfect: solved in par, ${g.par} moves." else "Solved in ${g.moves}, par was ${g.par}. ${g.overPar} over.", Message.Tone.good)
            scope.launch {
                playCascade(); haptics.win(); delay(700); showFinish = true
                if (day != null && !store.reminderAsked && !store.reminderOn) askReminder = true
            }
        } else {
            cascade = 9
            haptics.shown()
            say("The answer, played for you.", Message.Tone.warn)
            scope.launch { delay(600); showFinish = true }
        }
    }

    /** The tiles click home 1 to 9, each with a rising tap. */
    private suspend fun playCascade() {
        cascade = 0
        for (i in 1..9) { delay(70); cascade = i; haptics.homeTick(i) }
    }

    private fun finishLesson() {
        val n = (game?.kind as? Kind.Lesson)?.n ?: return
        scope.launch {
            playCascade()
            if (n + 1 < Lessons.all.size) {
                say("That’s it.", Message.Tone.good)
                delay(700)
                startLesson(n + 1)
            } else {
                haptics.win()
                store.lessonsDone = true
                say("You know all the rules. Warm up on a short practice board, or play today’s puzzle.", Message.Tone.good)
                delay(900)
                playDefault()
            }
        }
    }

    // Today's puzzle

    /** Today's puzzle, for the button on practice and free boards. */
    data class Today(val number: Int, val rules: Rules, val par: Int, val done: Boolean)

    val todayInfo: Today get() {
        val day = today; val rules = store.level.rules
        return Today(Daily.number(day), rules, Daily.par(day, rules), store.finishedDaily(day, rules) != null)
    }

    fun playToday() { showFinish = false; newDaily() }

    /** Handles gameshelf-parity://today (the Game Shelf app's link): today's puzzle, kept until the board can be dealt. */
    fun openToday() { if (booted) playToday() else openTodayWhenReady = true }

    fun showFinishIfDone() { if (game?.over == true && !inLesson) showFinish = true }

    /** After a finished board: the next one for where you are. */
    fun nextBoard() {
        showFinish = false
        when (game?.kind ?: return) {
            is Kind.Starter -> newStarter()
            Kind.Free -> newFree()
            is Kind.Daily -> if (store.level == Level.starter) newStarter() else newFree()
            is Kind.Lesson -> playDefault()
        }
    }

    val nextBoardLabel: String get() {
        val g = game ?: return "New board"
        if (g.kind.isStarter) return if (store.stats.starterDone) "Another practice board"
            else "Next board: ${Level.starterLadder[minOf(store.stats.starterStep, Level.starterLadder.size - 1)]} moves"
        return if (store.level == Level.starter) "Next Starter board" else "New free board"
    }

    fun acceptSuggestion() {
        val s = suggestion ?: return
        suggestion = null; showFinish = false
        store.level = s.to; level = s.to
        newDaily()
    }

    fun declineSuggestion() {
        val s = suggestion ?: return
        store.stats = store.stats.snooze(s)
        suggestion = null
        if (s.to == Level.easy) { showFinish = false; newStarter() }
    }

    val shareText get() = game?.shareText ?: ""

    private fun persist() { game?.let { if (!it.kind.isLesson) store.saveInProgress(it) } }

    fun say(text: String, tone: Message.Tone = Message.Tone.info) { message = Message(text, tone) }
}
