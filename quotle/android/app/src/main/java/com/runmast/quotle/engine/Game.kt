package com.runmast.quotle.engine

import kotlinx.serialization.Serializable
import kotlin.random.Random

@Serializable
enum class Mode { easy, hard;
    val label get() = if (this == easy) "Easy" else "Hard"
}

/** One guess and what it told you, the website's showFeedback. */
@Serializable
data class Guess(
    val author: String,
    val correct: Boolean,
    val gender: String,
    /** The category shown: the answer's when this person has any quote in it, else their own. */
    val category: String,
    val period: String,
    val genderMatch: Boolean,
    val categoryMatch: Boolean,
    val periodMatch: Boolean,
)

/**
 * A game of Quotle: the rules only, no screen. The same as gameshelf.co/quotle (submitGuess, filterAuthorDropdown,
 * filterByPeriod, the quills, give up) and Game.swift, so it can be tested on any quote.
 */
@Serializable
data class Game(
    val day: DayKey,
    val quote: Quote,
    val mode: Mode,
    val practice: Boolean = false,
    val guesses: List<Guess> = emptyList(),
    /** Who's still in the list. Null means everyone. Easy mode trims it after each miss; the "five" quill sets it. */
    val eligible: List<String>? = null,
    val firstLetterUsed: Boolean = false,
    val narrowUsed: Boolean = false,
    val narrowList: List<String>? = null,
    val gaveUp: Boolean = false,
    /** Famous mix-ups guessed (they don't use a try). */
    val mixupsSpotted: List<String> = emptyList(),
) {
    companion object {
        fun daily(day: DayKey, library: Library, mode: Mode, practice: Boolean = false) =
            Game(day, library.quoteFor(day), mode, practice)
        const val FIRST_LETTER_COST = 1
        const val NARROW_COST = 2
    }

    val misses get() = guesses.count { !it.correct }
    val triesLeft get() = if (gaveUp) 0 else Quotle.TRIES - guesses.size
    val won get() = guesses.lastOrNull()?.correct == true
    val over get() = won || gaveUp || guesses.size >= Quotle.TRIES
    val hasStarted get() = guesses.isNotEmpty() || firstLetterUsed || narrowUsed || mixupsSpotted.isNotEmpty()
    /** Tries used, as the website counts them: a give-up counts all four. */
    val attempts get() = if (gaveUp) Quotle.TRIES else guesses.size

    // Free clues (Easy mode only)

    /** After the second miss: the quote's fun fact. */
    val showsFact get() = mode == Mode.easy && misses >= 2 && quote.hint != null
    /** After the third miss: where and when they lived. */
    val showsPlace get() = mode == Mode.easy && misses >= 3 && quote.location != null
    val placeLine get() = quote.location?.let { "This person lived in $it in the ${quote.year ?: quote.period}" }
    val firstLetter get() = if (firstLetterUsed) quote.name.firstOrNull()?.uppercase() else null

    // Guessing

    sealed interface Outcome {
        data object Over : Outcome
        data class AlreadyGuessed(val author: String) : Outcome
        /** A documented mix-up: no try used, and a clue. */
        data class Mixup(val author: String) : Outcome
        data class Wrong(val guess: Guess) : Outcome
        data class Right(val guess: Guess) : Outcome
    }

    fun candidates(library: Library) = eligible ?: library.authors

    fun alreadyGuessed(author: String) = guesses.any { it.author == author }

    /** [mixups] are the people quotle.info's fact-check says this quote gets wrongly credited to (Story.mixupNames). */
    fun guess(author: String, library: Library, mixups: List<String> = emptyList()): Pair<Game, Outcome> {
        if (over) return this to Outcome.Over
        if (alreadyGuessed(author)) return this to Outcome.AlreadyGuessed(author)
        if (author != quote.name && author in mixups) {
            val spotted = if (author in mixupsSpotted) mixupsSpotted else mixupsSpotted + author
            return copy(mixupsSpotted = spotted) to Outcome.Mixup(author)
        }
        val them = library.profile(author) ?: return this to Outcome.Over
        val correct = author == quote.name
        val categoryMatch = library.hasCategory(author, quote.category)
        val g = Guess(author, correct, them.gender, if (categoryMatch) quote.category else them.category, them.period,
            genderMatch = them.gender == quote.gender, categoryMatch = categoryMatch, periodMatch = them.period == quote.period)
        var next = copy(guesses = guesses + g)
        if (correct) return next to Outcome.Right(g)
        if (mode == Mode.easy && next.triesLeft > 0) {
            // The website's order: after the third miss the list keeps only the answer's era, then the clues trim it.
            if (next.triesLeft == 1 && quote.location != null) next = next.keepOnly(library) { library.profile(it)?.period == quote.period }
            next = next.trim(them, library)
        }
        return next to Outcome.Wrong(g)
    }

    /** filterAuthorDropdown: keep only people who match on everything this guess matched. */
    private fun trim(them: Quote, library: Library): Game {
        val genderMatch = them.gender == quote.gender
        val categoryMatch = library.hasCategory(them.name, quote.category)
        val periodMatch = them.period == quote.period
        return keepOnly(library) { a ->
            val p = library.profile(a) ?: return@keepOnly false
            if (genderMatch && p.gender != quote.gender) return@keepOnly false
            if (categoryMatch && !library.hasCategory(a, quote.category)) return@keepOnly false
            if (periodMatch && p.period != quote.period) return@keepOnly false
            true
        }
    }

    private fun keepOnly(library: Library, keep: (String) -> Boolean) = copy(eligible = (eligible ?: library.authors).filter(keep))

    // Quills (the website's tokens)

    fun useFirstLetter(): Game? = if (over || firstLetterUsed) null else copy(firstLetterUsed = true)

    /** "It's one of these five": four other people, picked at random, and the answer. */
    fun useNarrow(library: Library, random: Random = Random.Default): Game? {
        if (over || narrowUsed) return null
        val others = library.authors.filter { it != quote.name }.shuffled(random).take(4)
        val five = (others + quote.name).shuffled(random)
        return copy(narrowUsed = true, narrowList = five, eligible = five)
    }

    fun giveUp(): Game = if (over) this else copy(gaveUp = true)

    // Results, in the website's Game Shelf shapes (reportToGameShelf)

    /** 🟥 per wrong try, 🟩 for the right one, ⬜ unused. A give-up is four 🟥. */
    val grid get() = (0 until Quotle.TRIES).joinToString("") { i ->
        when {
            i < attempts - 1 -> "🟥"
            i == attempts - 1 -> if (won) "🟩" else "🟥"
            else -> "⬜"
        }
    }

    val scoreLine get() = when {
        won -> "$attempts/${Quotle.TRIES}"
        gaveUp -> "🏳️ ${guesses.size}/${Quotle.TRIES}"
        else -> "X/${Quotle.TRIES}"
    }

    val resultEmoji get() = if (won) (if (attempts == 1) "🎯" else "✅") else if (gaveUp) "🏳️" else "❌"

    fun shareText(streak: Int): String {
        var s = "💬 Quotle #${quote.number} $resultEmoji\n$scoreLine $grid"
        s += "\nDifficulty: ${quote.difficulty}/10"
        s += "\n${if (mode == Mode.hard) "💪" else "📖"} ${mode.label} Mode"
        if (streak > 1) s += " · 🔥$streak"
        s += "\n\nTry it: ${Quotle.GAME_URL}"
        return s
    }

    val hintsUsed get() = (if (firstLetterUsed) 1 else 0) + (if (narrowUsed) 1 else 0)
}
