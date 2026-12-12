package com.runmast.gameshelf.services

import android.app.Activity
import android.content.Intent
import android.net.Uri
import com.google.android.gms.games.PlayGames
import com.google.android.gms.games.PlayGamesSdk
import com.runmast.gameshelf.R
import com.runmast.gameshelf.data.DayKey
import com.runmast.gameshelf.data.ShelfHistory
import kotlinx.coroutines.tasks.await

/**
 * Google Play Games for the shelf as a whole, not any one game: the best shelf streak and the same six achievements as the
 * iPhone app's Game Center (GameCenter.swift). It follows the Game Center rule (servicehouse ios-apps.md section 11): never at
 * launch. It starts when a new result arrives, or on a tap of Leaderboards in More; Google's automatic "make a profile"
 * screen is off in the manifest.
 *
 * Everything fails quietly: Game Shelf works the same with Play Games off, signed out, or not yet set up in Play Console (until
 * then the project id and the ids in games-ids.xml are empty, and nothing starts).
 */
class PlayGames(private val activity: Activity, private val disabled: Boolean) {
    private var started = false
    var signedIn = false; private set
    var playerName: String? = null; private set

    private fun id(res: Int) = activity.getString(res)
    val configured get() = !disabled && id(R.string.game_services_project_id).isNotEmpty()

    private fun start(): Boolean {
        if (!configured) return false
        if (!started) { PlayGamesSdk.initialize(activity.applicationContext); started = true }
        return true
    }

    /** After a new result: starts Play Games without asking anything, and reports whether the player is signed in. */
    suspend fun quietSignIn(): Boolean {
        if (!start()) return false
        signedIn = runCatching { PlayGames.getGamesSignInClient(activity).isAuthenticated.await().isAuthenticated }.getOrDefault(false)
        if (signedIn) playerName = runCatching { PlayGames.getPlayersClient(activity).currentPlayer.await().displayName }.getOrNull()
        return signedIn
    }

    /** Leaderboards in More: signs in (Google's own screens), then opens the leaderboards. */
    suspend fun showLeaderboards(): Boolean {
        if (!start()) return false
        if (!quietSignIn()) {
            signedIn = runCatching { PlayGames.getGamesSignInClient(activity).signIn().await().isAuthenticated }.getOrDefault(false)
            if (!signedIn) return false
            playerName = runCatching { PlayGames.getPlayersClient(activity).currentPlayer.await().displayName }.getOrNull()
        }
        val intent = runCatching { PlayGames.getLeaderboardsClient(activity).allLeaderboardsIntent.await() }.getOrNull() ?: return false
        activity.startActivityForResult(intent, 9001)
        return true
    }

    /** Play Games' own app, where the player changes their name. */
    fun openProfile() {
        val launch = activity.packageManager.getLaunchIntentForPackage("com.google.android.play.games")
            ?: Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=com.google.android.play.games"))
        runCatching { activity.startActivity(launch) }
    }

    /** Sends what the history shows: the best shelf streak, and the achievements it has earned. */
    fun report(history: ShelfHistory, today: DayKey) {
        if (!signedIn) return
        runCatching {
            val best = history.bestShelfStreak()
            id(R.string.leaderboard_shelf_streak).takeIf { it.isNotEmpty() && best > 0 }
                ?.let { PlayGames.getLeaderboardsClient(activity).submitScore(it, best.toLong()) }
            val ach = PlayGames.getAchievementsClient(activity)
            fun unlock(res: Int) = id(res).takeIf { it.isNotEmpty() }?.let { ach.unlock(it) }
            fun steps(res: Int, n: Int) = id(res).takeIf { it.isNotEmpty() && n > 0 }?.let { ach.setSteps(it, n) }
            if (history.results.any { it.fromApp }) unlock(R.string.achievement_first_result)
            val four = setOf("slate", "parity", "rungs", "quotle")
            if (history.byDay.values.any { day -> four.all { g -> day.any { it.gameId == g } } }) unlock(R.string.achievement_all_four)
            val streak = maxOf(history.shelfStreak(today), best)
            steps(R.string.achievement_streak_7, minOf(7, streak))
            steps(R.string.achievement_streak_30, minOf(30, streak))
            steps(R.string.achievement_games_100, minOf(100, history.results.size))
        }
    }

    fun discovered() {
        if (!signedIn) return
        runCatching { id(R.string.achievement_discovered).takeIf { it.isNotEmpty() }?.let { PlayGames.getAchievementsClient(activity).unlock(it) } }
    }

}
