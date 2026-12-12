package com.runmast.parity.services

import android.app.Activity
import android.content.Intent
import android.net.Uri
import com.google.android.gms.games.PlayGames
import com.google.android.gms.games.PlayGamesSdk
import com.google.android.gms.games.leaderboard.LeaderboardVariant
import com.runmast.parity.R
import com.runmast.parity.engine.Game
import com.runmast.parity.engine.Rules
import com.runmast.parity.engine.Stats
import kotlinx.coroutines.tasks.await

/**
 * Google Play Games: leaderboards and achievements (Slate's decision 3, David 2026-12-09: "Yes, Play Games"), the same ones as
 * Parity's Game Center set (GameCenter.swift), following the Game Center rule (servicehouse ios-apps.md section 11): never at
 * launch. Play Games signs a player in and shows its own welcome message as soon as the SDK starts, so Parity starts it only
 * after a finished board, or when the leaderboards are opened. Google's automatic "make a profile" screen is turned off in the
 * manifest (SUPPRESS_GAME_PROFILE_CREATION).
 *
 * Everything here fails quietly: Parity plays the same with Play Games off, signed out, or not yet set up in Play Console (until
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

    /** After a finished board: starts Play Games without asking anything, and reports if the player is already signed in. */
    suspend fun quietSignIn(): Boolean {
        if (!start()) return false
        signedIn = runCatching { PlayGames.getGamesSignInClient(activity).isAuthenticated.await().isAuthenticated }.getOrDefault(false)
        if (signedIn) playerName = runCatching { PlayGames.getPlayersClient(activity).currentPlayer.await().displayName }.getOrNull()
        return signedIn
    }

    /** Leaderboards: signs in (Google's own screens, including making a profile), then opens them. */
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

    /** Achievements, the same way. */
    suspend fun showAchievements(): Boolean {
        if (!start()) return false
        if (!quietSignIn()) {
            signedIn = runCatching { PlayGames.getGamesSignInClient(activity).signIn().await().isAuthenticated }.getOrDefault(false)
            if (!signedIn) return false
        }
        val intent = runCatching { PlayGames.getAchievementsClient(activity).achievementsIntent.await() }.getOrNull() ?: return false
        activity.startActivityForResult(intent, 9002)
        return true
    }

    /** Play Games' own app, where the player changes their name. */
    fun openProfile() {
        val pm = activity.packageManager
        val launch = pm.getLaunchIntentForPackage("com.google.android.play.games")
            ?: Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=com.google.android.play.games"))
        runCatching { activity.startActivity(launch) }
    }

    private fun board(rules: Rules) = id(if (rules == Rules.easy) R.string.leaderboard_daily_easy else R.string.leaderboard_daily_hard)

    /** Sends a finished daily board: its leaderboard, the streak, and any achievements it earned (GameCenter.swift's report). */
    fun report(game: Game, stats: Stats) {
        val day = game.kind.day
        if (!signedIn || day == null) return
        runCatching {
            val lb = PlayGames.getLeaderboardsClient(activity)
            if (game.won && board(game.rules).isNotEmpty()) lb.submitScore(board(game.rules), game.moves.toLong())
            id(R.string.leaderboard_streak).takeIf { it.isNotEmpty() }?.let { lb.submitScore(it, stats.maxStreak.toLong()) }
            val ach = PlayGames.getAchievementsClient(activity)
            fun unlock(res: Int) = id(res).takeIf { it.isNotEmpty() }?.let { ach.unlock(it) }
            if (game.won) {
                unlock(R.string.achievement_first_home)
                if (game.perfect) unlock(R.string.achievement_on_par)
                if (game.rules == Rules.hard) unlock(R.string.achievement_hard_home)
                if (game.rules == Rules.hard && game.perfect) unlock(R.string.achievement_hard_par)
                if (game.rules == Rules.hard && day.weekday == 0) unlock(R.string.achievement_sunday_hard)
                if (game.perfect && game.hintsUsed == 0 && game.backSteps == 0) unlock(R.string.achievement_unaided)
            }
            if (stats.starterDone) unlock(R.string.achievement_ladder)
            val a = id(R.string.achievement_streak_7)
            if (a.isNotEmpty() && stats.streak > 0) ach.setSteps(a, minOf(7, stats.streak))
        }
    }

    /** The Starter ladder finished (not a daily board, so it's sent on its own). */
    fun reportLadder() {
        if (!signedIn) return
        runCatching { id(R.string.achievement_ladder).takeIf { it.isNotEmpty() }?.let { PlayGames.getAchievementsClient(activity).unlock(it) } }
    }

    data class Standing(val rank: Long, val players: Long)

    /** The player's place on today's leaderboard, if Play Games knows it. */
    suspend fun todayStanding(rules: Rules): Standing? {
        if (!signedIn || board(rules).isEmpty()) return null
        return runCatching {
            val lb = PlayGames.getLeaderboardsClient(activity)
            val me = lb.loadCurrentPlayerLeaderboardScore(board(rules), LeaderboardVariant.TIME_SPAN_DAILY,
                LeaderboardVariant.COLLECTION_PUBLIC).await().get() ?: return null
            val meta = lb.loadLeaderboardMetadata(board(rules), false).await().get() ?: return null
            val variant = meta.variants.firstOrNull { it.timeSpan == LeaderboardVariant.TIME_SPAN_DAILY &&
                it.collection == LeaderboardVariant.COLLECTION_PUBLIC }
            Standing(me.rank, variant?.numScores ?: return null)
        }.getOrNull()
    }
}
