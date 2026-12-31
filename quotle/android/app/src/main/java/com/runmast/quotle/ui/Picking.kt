package com.runmast.quotle.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.runmast.quotle.engine.Eras
import com.runmast.quotle.engine.Game
import com.runmast.quotle.engine.Library

/**
 * The guess being made: what's typed in the search box and who is picked in the list. It lives with the game, not on the
 * screen, so turning a tablet keeps it. The same rules as the iPhone and iPad app's (GameModel.swift).
 */
class Picking(private val game: () -> Game, private val library: () -> Library) {
    data class Era(val id: String, val names: List<String>)
    /** What Return did: nothing to pick, picked someone, or it's time to guess them. */
    sealed interface Return { data object Nothing : Return; data object Picked : Return; data class Guess(val name: String) : Return }

    var query by mutableStateOf("")
    var chosen by mutableStateOf<String?>(null); private set
    /** What was typed when [chosen] was picked: once it changes, Return picks again instead of guessing. */
    private var chosenFor = ""

    val started get() = chosen != null || query.isNotEmpty()

    /** Everyone the list shows for what's typed, in its order: by era, then by name. */
    fun listed(): List<Era> {
        val q = query.trim()
        val all = game().candidates(library())
        val groups = (if (q.isEmpty()) all else all.filter { it.contains(q, ignoreCase = true) }).groupBy { library().profile(it)?.period ?: "2000s" }
        return Eras.all.filter { it in groups }.map { Era(it, groups.getValue(it)) }
    }

    private fun open() = listed().flatMap { it.names }.filter { !game().alreadyGuessed(it) }

    fun clear() { query = ""; chosen = null; chosenFor = "" }

    /** Forgets the pick if a clue has just taken them out of the list. */
    fun refresh() { if (chosen != null && chosen !in game().candidates(library())) clear() }

    /** Tapping someone in the list picks them; tapping again unpicks. */
    fun toggle(name: String) { chosen = if (chosen == name) null else name; chosenFor = query }

    /** Return: picks the first match for what's typed, and guesses once someone is picked. */
    fun keyReturn(): Return {
        chosen?.let { if (chosenFor == query) return Return.Guess(it) }
        val first = if (query.isBlank()) null else open().firstOrNull()
        if (first == null) return Return.Nothing
        chosen = first; chosenFor = query
        return Return.Picked
    }

    /** Up and down arrows: move the pick through the list, past anyone already guessed. */
    fun keyMove(step: Int): Boolean {
        val names = open()
        if (names.isEmpty()) return false
        val i = names.indexOf(chosen)
        chosen = if (i >= 0) names[(i + step).coerceIn(names.indices)] else if (step > 0) names.first() else names.last()
        chosenFor = query
        return true
    }
}
