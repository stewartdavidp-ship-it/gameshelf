package com.runmast.quotle.services

import android.app.Activity
import android.content.Intent
import android.net.Uri
import com.google.android.gms.games.PlayGames
import com.google.android.gms.games.PlayGamesSdk
import com.google.android.gms.games.leaderboard.LeaderboardVariant
import com.runmast.quotle.R
import com.runmast.quotle.engine.Eras
import com.runmast.quotle.engine.Game
import com.runmast.quotle.engine.Mode
import com.runmast.quotle.engine.Stats
import kotlinx.coroutines.tasks.await

/**
 * Google Play Games: leaderboards and achievements, the same ones as Quotle's Game Center (GameCenter.swift), following the
 * Game Center rule (servicehouse ios-apps.md section 11) as Slate does: never at launch. Play Games signs a player in and
 * shows its own welcome message as soon as the SDK starts, so Quotle starts it only after the first finished game, or when
 * the trophy is tapped. Google's automatic "make a profile" screen is off in the manifest (SUPPRESS_GAME_PROFILE_CREATION).
 *
 * Leaderboards: today's Easy and today's Hard (tries used, fewer is better) and the longest streak. Achievements: First
 * Quote, Bullseye, Mix-up spotted (one step each) and Week of Quotes (7), Month of Quotes (30), Hard Mode Hero (10),
 * Scholar (50) and Every Era (6), which count up.
 *
 * Everything here fails quietly: Quotle plays the same with Play Games off, signed out, or not yet set up in Play Console
 * (until then the project id and the ids in games-ids.xml are empty, and nothing starts).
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

    /** After a finished game: starts Play Games without asking anything, and reports if the player is already signed in. */
    suspend fun quietSignIn(): Boolean {
        if (!start()) return false
        signedIn = runCatching { PlayGames.getGamesSignInClient(activity).isAuthenticated.await().isAuthenticated }.getOrDefault(false)
        if (signedIn) playerName = runCatching { PlayGames.getPlayersClient(activity).currentPlayer.await().displayName }.getOrNull()
        return signedIn
    }

    /** The trophy: signs in (Google's own screens, including making a profile), then opens the leaderboards. */
    suspend fun showLeaderboards(): Boolean {
        if (!start()) return false
        if (!quietSignIn()) {
            signedIn = runCatching { PlayGames.getGamesSignInClient(activity).signIn().await().isAuthenticated }.getOrDefault(false)
            if (!signedIn) return false
            playerName = runCatching { PlayGames.getPlayersClient(activity).currentPlayer.await().displayName }.getOrNull()
        }
        val intent = runCatching { PlayGames.getLeaderboardsClient(activity).allLeaderboardsIntent.await() }.getOrNull() ?: return false
        @Suppress("DEPRECATION") activity.startActivityForResult(intent, 9001)
        return true
    }

    /** Play Games' achievements screen. */
    suspend fun showAchievements(): Boolean {
        if (!start()) return false
        if (!quietSignIn()) {
            signedIn = runCatching { PlayGames.getGamesSignInClient(activity).signIn().await().isAuthenticated }.getOrDefault(false)
            if (!signedIn) return false
        }
        val intent = runCatching { PlayGames.getAchievementsClient(activity).achievementsIntent.await() }.getOrNull() ?: return false
        @Suppress("DEPRECATION") activity.startActivityForResult(intent, 9002)
        return true
    }

    /** Play Games' own app, where the player changes their name. */
    fun openProfile() {
        val pm = activity.packageManager
        val launch = pm.getLaunchIntentForPackage("com.google.android.play.games")
            ?: Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=com.google.android.play.games"))
        runCatching { activity.startActivity(launch) }
    }

    private fun board(mode: Mode) = id(if (mode == Mode.easy) R.string.leaderboard_daily_easy else R.string.leaderboard_daily_hard)

    /** Sends a finished daily game: its leaderboard (tries used), the streak, and achievement progress from the lifetime stats. */
    fun report(game: Game, stats: Stats) {
        if (!signedIn || game.practice) return
        runCatching {
            val lb = PlayGames.getLeaderboardsClient(activity)
            if (game.won && board(game.mode).isNotEmpty()) lb.submitScore(board(game.mode), game.attempts.toLong())
            id(R.string.leaderboard_streak).takeIf { it.isNotEmpty() }?.let { lb.submitScore(it, stats.maxStreak.toLong()) }
            val ach = PlayGames.getAchievementsClient(activity)
            for ((res, have) in unlocks(stats)) if (have) id(res).takeIf { it.isNotEmpty() }?.let { ach.unlock(it) }
            for ((res, steps) in steps(stats)) if (steps > 0) id(res).takeIf { it.isNotEmpty() }?.let { ach.setSteps(it, steps) }
        }
    }

    data class Standing(val rank: Long, val players: Long) {
        val topPercent get() = maxOf(1, Math.ceil(rank.toDouble() / maxOf(players, 1) * 100).toInt())
    }

    /** The player's place on today's leaderboard, if Play Games knows it. */
    suspend fun todayStanding(mode: Mode): Standing? {
        if (!signedIn || board(mode).isEmpty()) return null
        return runCatching {
            val lb = PlayGames.getLeaderboardsClient(activity)
            val me = lb.loadCurrentPlayerLeaderboardScore(board(mode), LeaderboardVariant.TIME_SPAN_DAILY,
                LeaderboardVariant.COLLECTION_PUBLIC).await().get() ?: return null
            val meta = lb.loadLeaderboardMetadata(board(mode), false).await().get() ?: return null
            val variant = meta.variants.firstOrNull { it.timeSpan == LeaderboardVariant.TIME_SPAN_DAILY &&
                it.collection == LeaderboardVariant.COLLECTION_PUBLIC }
            val players = variant?.numScores ?: return null
            Standing(me.rank, players)
        }.getOrNull()
    }

    companion object {
        /** One-step achievements: whether the lifetime stats have earned each (so a reinstall can't lose or fake one). */
        fun unlocks(stats: Stats) = listOf(
            R.string.achievement_first_win to (stats.gamesWon >= 1),
            R.string.achievement_bullseye to (stats.firstTryWins >= 1),
            R.string.achievement_mixup to (stats.mixupsSpotted >= 1),
        )

        /** Achievements that count up (Play Console: incremental, with these totals): how far along each is. */
        fun steps(stats: Stats) = listOf(
            R.string.achievement_streak_7 to minOf(7, stats.maxStreak),
            R.string.achievement_streak_30 to minOf(30, stats.maxStreak),
            R.string.achievement_hard_10 to minOf(10, stats.hardModeWins),
            R.string.achievement_wins_50 to minOf(50, stats.gamesWon),
            R.string.achievement_every_era to minOf(Eras.GOAL, stats.periodWins.count { it.value > 0 }),
        )
    }
}
