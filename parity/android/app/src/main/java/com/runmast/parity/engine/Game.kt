package com.runmast.parity.engine

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** The levels, as on the website: Starter is the Easy rules on short boards, one rung per win. */
@Serializable
enum class Level {
    starter, easy, hard;
    val label get() = name.replaceFirstChar { it.uppercase() }
    val rules get() = if (this == hard) Rules.hard else Rules.easy
    val blurb get() = when (this) { starter -> "short boards"; easy -> "5 jumps home"; hard -> "no 5 power" }

    companion object {
        /** Starter's ladder of board lengths (the website's STARTER). 10 is Monday's daily, so the ladder hands straight on. */
        val starterLadder = listOf(3, 4, 5, 6, 8)
    }
}

/** Which kind of board this is. */
@Serializable
sealed interface Kind {
    @Serializable @SerialName("daily") data class Daily(override val day: DayKey) : Kind
    @Serializable @SerialName("free") data object Free : Kind
    /** A Starter board at rung [step] of the ladder (past the top: practice). */
    @Serializable @SerialName("starter") data class Starter(val step: Int) : Kind
    /** One of the first-launch lessons. */
    @Serializable @SerialName("lesson") data class Lesson(val n: Int) : Kind

    val isDaily get() = this is Daily
    val day: DayKey? get() = null
    val isStarter get() = this is Starter
    val isLesson get() = this is Lesson
}

/**
 * One board being played. Pure rules and bookkeeping; the screen lives in GameModel. Immutable: every change is a new Game,
 * so Compose sees it. The iPhone app's Game.swift.
 *
 * The moves you've made are a line of boards. Going back along it (undo) and forward again (redo) is free, as Undo is on the
 * website: your move count is where you stand on the line. A new move from an earlier point drops the moves after it.
 */
@Serializable
data class Game(
    val kind: Kind,
    val rules: Rules,
    val par: Int,
    val line: List<List<Int>>,
    /** Distance to home of each board on the line. */
    val dists: List<Int>,
    val cursor: Int = 0,
    val hintsUsed: Int = 0,
    val backSteps: Int = 0,
    /** The answer was played for you (any of it): the board can't count as solved. */
    val shown: Boolean = false,
) {
    constructor(kind: Kind, rules: Rules, deal: Deal) : this(kind, rules, deal.par, listOf(deal.board), listOf(deal.par))

    val board get() = line[cursor]
    val moves get() = cursor
    val distance get() = dists[cursor]
    val start get() = line[0]
    val over get() = Parity.isHome(board)
    val won get() = over && !shown
    val overPar get() = moves - par
    val perfect get() = won && moves == par
    /** The distances up to where you stand (what the path strip draws solid). */
    val path get() = dists.subList(0, cursor + 1)
    /** Moves you can step forward again. */
    val redoable get() = line.size - 1 - cursor
    val lineLength get() = line.size - 1
    /** The nearest to home anywhere on the line, and where. */
    val best get() = dists.minOrNull() ?: par
    val bestIndex get() = dists.indexOf(best).coerceAtLeast(0)
    /** How far you've wandered from your best (the website's "Adrift"). */
    val adrift get() = distance - best
    val puzzleNumber: Int? get() = kind.day?.let(Daily::number)

    fun legalSwaps() = Parity.legalSwaps(board, rules)
    fun partners(i: Int) = Parity.partners(i, board, rules)

    /** Makes a move. Returns the new game and the change in distance (-1 closer, +1 further), or null if the swap isn't legal now. */
    fun play(swap: Swap, table: Table, byAnswer: Boolean = false): Pair<Game, Int>? {
        if (over || legalSwaps().none { (it.a == swap.a && it.b == swap.b) || (it.a == swap.b && it.b == swap.a) }) return null
        val next = swap.applied(board)
        val d = table.distance(next)
        val g = copy(line = line.subList(0, cursor + 1) + listOf(next), dists = dists.subList(0, cursor + 1) + d,
            cursor = cursor + 1, shown = shown || byAnswer)
        return g to (d - dists[cursor])
    }

    /** Steps to a point on the line (0 = the starting board). Null if nothing changed. */
    fun stepTo(i: Int): Game? {
        val target = i.coerceIn(0, line.size - 1)
        if (target == cursor || over) return null
        return copy(cursor = target, backSteps = backSteps + if (target < cursor) cursor - target else 0)
    }

    fun undo() = stepTo(cursor - 1)
    fun redo() = stepTo(cursor + 1)
    fun noteHint() = copy(hintsUsed = hintsUsed + 1)
    fun markShown() = copy(shown = true)

    /** The website's share text, for a daily board. */
    val shareText: String get() {
        val o = overPar
        return "🔢 Parity #${puzzleNumber ?: 0} · ${rules.label}\n" +
            "$moves moves · par $par${if (o == 0) " 🌟 perfect" else " (+$o)"}\n" +
            "Nine tiles, three rules, a new board every day.\n" +
            "Try it: ${Parity.GAME_URL}"
    }

    /** The headline when the board is finished (the website's wording). */
    val headline: String get() = when {
        shown -> "Shown, not solved"
        overPar == 0 -> "Perfect"
        overPar <= 2 -> "Solved"
        else -> "Home at last"
    }

    /** The results-chart row this board adds to. */
    val distRow: String get() = when {
        shown -> "shown"
        overPar == 0 -> "par"
        overPar <= 2 -> "1-2"
        overPar <= 5 -> "3-5"
        else -> "6+"
    }
}

/** The first-launch lessons: one finger, one rule at a time. Each is a short scripted board. */
object Lessons {
    data class Step(val move: Pair<Int, Int>, val tell: String)
    data class Lesson(val title: String, val text: String, val board: List<Int>, val steps: List<Step>)

    val all = listOf(
        Lesson("Odd tiles slide sideways",
            "Drag the 3 onto the 2 beside it. Side by side, tiles that differ by 1 can swap.",
            listOf(1, 3, 2, 4, 5, 6, 7, 8, 9),
            listOf(Step(1 to 2, "Drag the 3 onto the 2."))),
        Lesson("Even tiles move up and down",
            "Drag the 4 down onto the 3. One above the other, tiles that differ by 1 can swap.",
            listOf(1, 2, 4, 6, 5, 3, 7, 8, 9),
            listOf(Step(2 to 5, "Drag the 4 down onto the 3."),
                Step(3 to 5, "6 and 4 add up to 10, so they trade from anywhere. Drag one onto the other."))),
        Lesson("Easy mode: the 5 jumps home",
            "The 5 can jump to the center from anywhere, trading with whatever is there. Drag it.",
            listOf(5, 2, 3, 4, 1, 6, 7, 8, 9),
            listOf(Step(0 to 4, "Drag the 5 to the center."))),
    )
}
