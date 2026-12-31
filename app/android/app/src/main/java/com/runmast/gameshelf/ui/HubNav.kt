package com.runmast.gameshelf.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.runmast.gameshelf.data.DayKey

enum class Tab(val label: String, val icon: String) { Today("Today", "☀"), History("History", "▦"), Discover("Discover", "✦"), More("More", "⋯") }

/** Something a list can show: beside the list on a wide screen, over it on a phone. */
sealed interface HubPage {
    data class Game(val id: String) : HubPage
    data class Day(val day: DayKey) : HubPage
    data class Catalog(val id: String) : HubPage
    data object EditShelf : HubPage
    data object About : HubPage

    /** The game Enter opens, for the pages that are about one. */
    val gameId get() = when (this) { is Game -> id; is Catalog -> id; else -> null }
    /** On a phone a day and a catalog game are sheets; the rest cover the list. */
    val isSheet get() = this is Day || this is Catalog
}

/** A key the lists answer to. */
enum class HubKey { Up, Down, Left, Right, Next, Previous, Enter, Escape }

/**
 * Which tab is showing and what's chosen in each (the iPhone app's HubNav.swift). It outlives a turn of the tablet and a
 * change of window width, so the chosen game stays chosen whether it's beside the list or over it.
 */
class HubNav {
    var tab by mutableStateOf(Tab.Today)
    /** What the player chose in each tab. On one pane, that's the page over the list. */
    var picks by mutableStateOf(mapOf<Tab, HubPage>()); private set
    /** Where the arrow keys are on a one-pane list; nothing until a key is pressed. */
    var cursor by mutableStateOf(mapOf<Tab, HubPage>()); private set
    /** Goes up when a key moved the choice, so the list scrolls to it (a tap needs no scrolling). */
    var keyMoves by mutableIntStateOf(0); private set

    /** The search box has the keyboard, so keys are typing. */
    var typing by mutableStateOf(false)
    /** Goes up to take the keyboard back from the search box. */
    var stopTyping by mutableIntStateOf(0)
    /** Tab moved the system's own focus last: Enter belongs to the control it's on, until an arrow is pressed. */
    var tabbing = false

    fun choose(page: HubPage?, tab: Tab = this.tab) { picks = if (page == null) picks - tab else picks + (tab to page) }
    fun clear() { picks = emptyMap() }

    /** The marked row: the choice (or the first thing in the list) with two panes, the keyboard's place with one. */
    fun marked(fallback: HubPage?, twoPanes: Boolean) = if (twoPanes) picks[tab] ?: fallback else cursor[tab]

    /** One key, for the tab in front. Returns the game to open, when that's what the key means. [items] is the list, top to bottom. */
    fun press(key: HubKey, items: List<HubPage>, fallback: HubPage?, twoPanes: Boolean, today: DayKey): String? {
        val over = if (twoPanes) null else picks[tab]
        if (over != null) {
            if (key == HubKey.Escape) choose(null)
            return if (key == HubKey.Enter) over.gameId else null
        }
        val now = marked(fallback, twoPanes)
        when (key) {
            HubKey.Enter -> { if (twoPanes) return now?.gameId; choose(now) }
            HubKey.Escape -> cursor = cursor - tab
            else -> {
                val to = step(now, key, items, days = tab == Tab.History, today)
                if (to != null && to != now) {
                    if (twoPanes) choose(to) else cursor = cursor + (tab to to)
                    keyMoves += 1
                }
            }
        }
        return null
    }

    companion object {
        /**
         * Where a key goes from here. Up and down follow the list and stop at its ends. In History the calendar sits above
         * the games: on a day, left and right are a day, up and down a week, and going down past today reaches the games.
         */
        fun step(now: HubPage?, key: HubKey, items: List<HubPage>, days: Boolean, today: DayKey): HubPage? {
            if (days && now is HubPage.Day) return when (key) {
                HubKey.Left -> HubPage.Day(now.day.adding(-1))
                HubKey.Right -> HubPage.Day(minOf(today, now.day.adding(1)))
                HubKey.Up -> HubPage.Day(now.day.adding(-7))
                HubKey.Down -> if (now.day.adding(7) <= today) HubPage.Day(now.day.adding(7)) else items.firstOrNull() ?: now
                HubKey.Next -> items.firstOrNull() ?: now
                else -> now
            }
            val i = items.indexOf(now)
            return when (key) {
                HubKey.Down, HubKey.Next -> if (i < 0) items.firstOrNull() else items[minOf(items.size - 1, i + 1)]
                HubKey.Up, HubKey.Previous -> when {
                    i > 0 -> items[i - 1]
                    days -> HubPage.Day(today)
                    i == 0 -> now
                    else -> items.lastOrNull()
                }
                else -> now
            }
        }
    }
}
