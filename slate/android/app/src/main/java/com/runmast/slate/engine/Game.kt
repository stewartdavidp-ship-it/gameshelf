package com.runmast.slate.engine

import kotlinx.serialization.Serializable

/** One square on the board. */
@Serializable
data class Cell(val kind: Kind, val letter: String) {
    @Serializable
    enum class Kind {
        vowel,   // given at the start
        empty,   // waiting for a consonant
        guess,   // the player's own letter: free, and can be changed until the word is checked
        fixed,   // shown by the game: a keyboard reveal (+1) or, in Easy, a solved word's letter
        solved,  // part of a solved word
        failed,  // the answer, shown after the game is lost
    }
}

@Serializable
data class Spot(val row: Int, val col: Int)

@Serializable
enum class Mode(val label: String) { easy("Easy"), hard("Hard") }

/**
 * The state of one game of Slate, and its rules: the website's (slate/index.html: fillSquareWithConsonant,
 * revealConsonantGlobally, checkWord, completeWord, updateDisplay), ported from the iPhone app's Game.swift line for line.
 * Timing and animation are the screen's job: each step here is instant and says what changed.
 */
@Serializable
class Game private constructor(
    val day: DayKey,
    val mode: Mode,
    val practice: Boolean,
    private var _words: MutableList<String>,
    private var _cells: MutableList<MutableList<Cell>>,
    private var _solvedRows: MutableList<Int> = mutableListOf(),
    private var _rowScores: MutableMap<Int, Int> = mutableMapOf(),
    private var _consonantCount: Int = 0,
    private var _revealCount: Int = 0,
    private var _penaltyCount: Int = 0,
    private var _score: Int = 0,
    private var _revealed: MutableSet<String> = mutableSetOf(),
    private var _over: Boolean = false,
    private var _won: Boolean = false,
    private var _lossReason: String? = null,
) {
    /** Word Cost: keyboard reveals plus wrong valid-word guesses. */
    var consonantCount: Int
        get() = _consonantCount
        private set(v) { _consonantCount = v }
    var revealCount: Int
        get() = _revealCount
        private set(v) { _revealCount = v }
    var penaltyCount: Int
        get() = _penaltyCount
        private set(v) { _penaltyCount = v }
    var score: Int
        get() = _score
        private set(v) { _score = v }
    var over: Boolean
        get() = _over
        private set(v) { _over = v }
    var won: Boolean
        get() = _won
        private set(v) { _won = v }
    var lossReason: String?
        get() = _lossReason
        private set(v) { _lossReason = v }

    constructor(day: DayKey, mode: Mode, practice: Boolean = false, words: List<String>) : this(
        day, mode, practice, words.toMutableList(),
        words.map { w -> w.map { c -> if (Slate.isVowel(c)) Cell(Cell.Kind.vowel, c.toString()) else Cell(Cell.Kind.empty, "") }.toMutableList() }
            .toMutableList(),
    ) {
        require(words.size == Slate.WORD_COUNT && words.all { it.length == Slate.WORD_LENGTH })
    }

    val words: List<String> get() = _words
    val cells: List<List<Cell>> get() = _cells
    /** Each solved row, in the order they were solved. */
    val solvedRows: List<Int> get() = _solvedRows
    val rowScores: Map<Int, Int> get() = _rowScores
    /** Letters the keyboard can no longer place: revealed with the keyboard, or (Easy) freed by a solved word. */
    val revealed: Set<String> get() = _revealed

    val wordsCompleted get() = _solvedRows.size
    val puzzleNumber get() = Puzzle.number(day)
    fun answer(row: Int): String = _words[row]
    fun isSolved(row: Int) = _rowScores.containsKey(row)

    // Moves

    /** A square the player may fill: empty, or holding their own letter, in an unsolved word. */
    fun canSelect(s: Spot): Boolean {
        if (over || isSolved(s.row)) return false
        val k = _cells[s.row][s.col].kind
        return k == Cell.Kind.empty || k == Cell.Kind.guess
    }

    /** Whether the keyboard may place this letter (the website grays out revealed letters). */
    fun canPlace(letter: Char) = !over && letter.toString() !in _revealed

    /** Puts the player's letter in a square. Free. Returns true when that word is now full and should be checked. */
    fun place(letter: Char, at: Spot): Boolean {
        if (!canSelect(at) || !canPlace(letter) || Slate.isVowel(letter)) return false
        _cells[at.row][at.col] = Cell(Cell.Kind.guess, letter.toString())
        return isFull(at.row)
    }

    /** Shows a consonant in every unsolved word for +1 Word Cost. Returns the squares it filled, or null if it can't. */
    fun reveal(letter: Char): List<Spot>? {
        val l = letter.toString()
        if (over || Slate.isVowel(letter) || l in _revealed) return null
        consonantCount += 1
        revealCount += 1
        _revealed += l
        val filled = mutableListOf<Spot>()
        for (r in 0 until Slate.WORD_COUNT) {
            if (isSolved(r)) continue
            for (c in 0 until Slate.WORD_LENGTH) {
                if (answer(r)[c] != letter) continue
                val k = _cells[r][c].kind
                if (k == Cell.Kind.empty || k == Cell.Kind.guess) {   // overwrites a wrong guess too, as the website does
                    _cells[r][c] = Cell(Cell.Kind.fixed, l)
                    filled += Spot(r, c)
                }
            }
        }
        checkLimit()
        return filled
    }

    fun isFull(row: Int) = _cells[row].all { it.letter.isNotEmpty() }

    /** Unsolved rows that are full and waiting to be checked. */
    val fullRows: List<Int> get() = (0 until Slate.WORD_COUNT).filter { !isSolved(it) && isFull(it) }

    enum class Verdict { right, notAWord, wrong }

    /**
     * Checks a full word. If the guess is another unsolved row's answer with the same vowels, the player couldn't know
     * which row it belonged to: the two answers swap, as on the website, when that keeps every shown letter true.
     */
    fun check(row: Int, lexicon: Lexicon = Lexicon.shared): Verdict {
        if (over || isSolved(row) || !isFull(row)) return Verdict.notAWord
        val guess = _cells[row].joinToString("") { it.letter }
        var word = _words[row]
        if (guess != word) {
            for (other in 0 until Slate.WORD_COUNT) {
                if (other == row || isSolved(other) || _words[other] != guess) continue
                val safe = (0 until Slate.WORD_LENGTH).all { i ->
                    val cell = _cells[other][i]
                    cell.kind != Cell.Kind.fixed || cell.letter == answer(row)[i].toString()
                }
                if (!safe) continue
                _words[other] = word
                _words[row] = guess
                word = guess
                break
            }
        }
        if (guess == word) return Verdict.right
        return if (guess in lexicon.valid) Verdict.wrong else Verdict.notAWord
    }

    /** A wrong real word: +1 Word Cost. The screen shows the letters in red, then calls [clearGuesses]. */
    fun penalize(@Suppress("UNUSED_PARAMETER") row: Int) {
        if (over) return
        consonantCount += 1
        penaltyCount += 1
        checkLimit()
    }

    /** Takes one of the player's own letters back out (tapping a square that holds it). Free. */
    fun erase(at: Spot): Boolean {
        if (!canSelect(at) || _cells[at.row][at.col].kind != Cell.Kind.guess) return false
        _cells[at.row][at.col] = Cell(Cell.Kind.empty, "")
        refillRevealed()
        return true
    }

    /** Takes the player's own letters back out of a word (after a wrong or made-up word). */
    fun clearGuesses(row: Int) {
        if (over || isSolved(row)) return
        for (c in 0 until Slate.WORD_LENGTH) if (_cells[row][c].kind == Cell.Kind.guess) _cells[row][c] = Cell(Cell.Kind.empty, "")
        refillRevealed()
    }

    /** Solves a row. Its score is the Word Cost right now. In Easy, its consonants appear free in the other words. */
    fun complete(row: Int): List<Spot> {
        if (over || isSolved(row)) return emptyList()
        val wordScore = consonantCount
        _rowScores[row] = wordScore
        _solvedRows += row
        score += wordScore
        for (c in 0 until Slate.WORD_LENGTH) _cells[row][c] = Cell(Cell.Kind.solved, answer(row)[c].toString())

        var freed = emptyList<Spot>()
        if (mode == Mode.easy) {
            _revealed += answer(row).filter { !Slate.isVowel(it) }.map { it.toString() }
            freed = refillRevealed()
        }
        if (wordsCompleted == Slate.WORD_COUNT) {
            over = true
            won = true
        } else {
            checkLimit()
        }
        return freed
    }

    /**
     * Every empty square whose letter is already shown elsewhere fills in. The website does this when a word is solved
     * (Easy) and on a keyboard reveal. Running it again after a wrong word's letters come out also fixes a square the
     * website can leave stuck: emptied, needing a letter its keyboard has grayed out.
     */
    private fun refillRevealed(): List<Spot> {
        val filled = mutableListOf<Spot>()
        for (r in 0 until Slate.WORD_COUNT) {
            if (isSolved(r)) continue
            for (c in 0 until Slate.WORD_LENGTH) {
                if (_cells[r][c].kind != Cell.Kind.empty) continue
                val l = answer(r)[c].toString()
                if (l in _revealed) {
                    _cells[r][c] = Cell(Cell.Kind.fixed, l)
                    filled += Spot(r, c)
                }
            }
        }
        return filled
    }

    /** The 50-point limit: over it, or unable to stay under it, ends the game (website: updateDisplay). */
    private fun checkLimit() {
        if (over || wordsCompleted >= Slate.WORD_COUNT) return
        val remaining = Slate.WORD_COUNT - wordsCompleted
        if (score >= Slate.POINT_LIMIT) {
            lose("You reached the ${Slate.POINT_LIMIT}-point limit.")
        } else if (consonantCount > 0 && score + remaining * consonantCount > Slate.POINT_LIMIT) {
            lose("$remaining words × $consonantCount points would pass ${Slate.POINT_LIMIT}.")
        }
    }

    private fun lose(reason: String) {
        over = true
        won = false
        lossReason = reason
        for (r in 0 until Slate.WORD_COUNT) {
            if (isSolved(r)) continue
            for (c in 0 until Slate.WORD_LENGTH) _cells[r][c] = Cell(Cell.Kind.failed, answer(r)[c].toString())
        }
    }

    // Results

    val rating: Rating? get() = if (won) Rating.of(score, mode) else null
    val difficulty: Difficulty get() = Difficulty.analyze(_words, mode)

    /** The website's emoji grid: 🟨 vowels, 🟩 consonants, 🟥 unsolved rows after a loss. */
    val emojiGrid: String
        get() = (0 until Slate.WORD_COUNT).joinToString("\n") { r ->
            answer(r).map { ch -> if (!won && !isSolved(r)) "🟥" else if (Slate.isVowel(ch)) "🟨" else "🟩" }.joinToString("")
        }

    val scoreLine: String get() = if (won) "Score: $score ${rating!!.emoji}" else "DNF ($wordsCompleted/8) 💀"

    /** The share text, the same as the website's, so Game Shelf reads it the same way. */
    fun shareText(streak: Int): String {
        val result = if (won) (if (score == 0) "🎯" else "✅") else "❌"
        var modeLine = if (mode == Mode.easy) "🟢 Easy" else "🔴 Hard"
        if (streak > 1) modeLine += " · 🔥$streak"
        val d = difficulty
        return "🪨 Slate #$puzzleNumber $result\n$emojiGrid\n$scoreLine\n$modeLine\n🧩 ${"⭐".repeat(d.stars)} ${d.label}\nTry it: ${Slate.GAME_URL}"
    }

    companion object {
        fun daily(day: DayKey, mode: Mode, practice: Boolean = false, lexicon: Lexicon = Lexicon.shared) =
            Game(day, mode, practice, Puzzle.words(day, lexicon))
    }
}
