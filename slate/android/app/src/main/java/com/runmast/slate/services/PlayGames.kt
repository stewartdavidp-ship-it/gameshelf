package com.runmast.slate.services

import android.app.Activity
import android.content.Intent
import android.net.Uri
import com.google.android.gms.games.PlayGames
import com.google.android.gms.games.PlayGamesSdk
import com.google.android.gms.games.leaderboard.LeaderboardVariant
import com.runmast.slate.R
import com.runmast.slate.engine.Game
import com.runmast.slate.engine.Mode
import com.runmast.slate.engine.Stats
import kotlinx.coroutines.tasks.await

/**
 * Google Play Games: leaderboards and achievements (decision 3, David 2026-12-09: "Yes, Play Games"), following the Game
 * Center rule (servicehouse ios-apps.md section 11): never at launch. Play Games signs a player in and shows its own welcome
 * message as soon as the SDK starts, so Slate starts it only after the first finished game, or when the trophy is tapped.
 * Google's automatic "make a profile" screen is turned off in the manifest (SUPPRESS_GAME_PROFILE_CREATION): a player with
 * no profile is asked only when they tap the trophy.
 *
 * Everything here fails quietly: Slate plays the same with Play Games off, signed out, or not yet set up in Play Console
 * (until then the project id and the leaderboard ids in games-ids.xml are empty, and nothing starts).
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
        activity.startActivityForResult(intent, 9001)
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

    /** Sends a finished daily game: its leaderboard, the streak, and any achievements it earned. */
    fun report(game: Game, stats: Stats) {
        if (!signedIn || game.practice) return
        runCatching {
            val lb = PlayGames.getLeaderboardsClient(activity)
            if (game.won && board(game.mode).isNotEmpty()) lb.submitScore(board(game.mode), game.score.toLong())
            id(R.string.leaderboard_streak).takeIf { it.isNotEmpty() }?.let { lb.submitScore(it, stats.maxStreak.toLong()) }
            val ach = PlayGames.getAchievementsClient(activity)
            fun unlock(res: Int) = id(res).takeIf { it.isNotEmpty() }?.let { ach.unlock(it) }
            if (game.won) {
                unlock(R.string.achievement_first_win)
                if (game.score == 0) unlock(R.string.achievement_perfect)
                if (game.rating?.key in listOf("Perfect", "Master")) unlock(R.string.achievement_master)
                if (game.revealCount == 0) unlock(R.string.achievement_no_reveals)
                if (game.mode == Mode.hard) unlock(R.string.achievement_hard_win)
            }
            for ((res, n) in listOf(R.string.achievement_streak_3 to 3, R.string.achievement_streak_7 to 7, R.string.achievement_streak_30 to 30)) {
                val a = id(res)
                if (a.isNotEmpty() && stats.currentStreak > 0) ach.setSteps(a, minOf(n, stats.currentStreak))
            }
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
}
