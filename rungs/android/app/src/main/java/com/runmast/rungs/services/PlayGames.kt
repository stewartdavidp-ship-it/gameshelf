package com.runmast.rungs.services

import android.app.Activity
import android.content.Intent
import android.net.Uri
import com.google.android.gms.games.PlayGames
import com.google.android.gms.games.PlayGamesSdk
import com.google.android.gms.games.leaderboard.LeaderboardVariant
import com.runmast.rungs.R
import com.runmast.rungs.engine.Earned
import com.runmast.rungs.engine.Game
import com.runmast.rungs.engine.Kind
import com.runmast.rungs.engine.Stats
import kotlinx.coroutines.tasks.await

/**
 * Google Play Games: leaderboards and achievements, the same set as the iPhone app's Game Center (rungs.json
 * ios.game_center), following Slate's model (servicehouse ios-apps.md section 11): never at launch. Play Games signs a
 * player in and shows its own welcome message as soon as the SDK starts, so Rungs starts it only after the first finished
 * game, or when the trophy is tapped. Google's automatic "make a profile" screen is off in the manifest
 * (SUPPRESS_GAME_PROFILE_CREATION): a player with no profile is asked only when they tap the trophy.
 *
 * Everything here fails quietly: Rungs plays the same with Play Games off, signed out, or not yet set up in Play Console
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

    /** Signs in with Google's own screens (including making a profile) if need be. */
    private suspend fun signIn(): Boolean {
        if (!start()) return false
        if (quietSignIn()) return true
        signedIn = runCatching { PlayGames.getGamesSignInClient(activity).signIn().await().isAuthenticated }.getOrDefault(false)
        if (signedIn) playerName = runCatching { PlayGames.getPlayersClient(activity).currentPlayer.await().displayName }.getOrNull()
        return signedIn
    }

    /** The trophy: signs in, then opens the leaderboards. */
    suspend fun showLeaderboards(): Boolean {
        if (!signIn()) return false
        val intent = runCatching { PlayGames.getLeaderboardsClient(activity).allLeaderboardsIntent.await() }.getOrNull() ?: return false
        activity.startActivityForResult(intent, 9001)
        return true
    }

    /** Signs in, then opens the achievements. */
    suspend fun showAchievements(): Boolean {
        if (!signIn()) return false
        val intent = runCatching { PlayGames.getAchievementsClient(activity).achievementsIntent.await() }.getOrNull() ?: return false
        activity.startActivityForResult(intent, 9002)
        return true
    }

    /** Play Games' own app, where the player changes their name. */
    fun openProfile() {
        val launch = activity.packageManager.getLaunchIntentForPackage("com.google.android.play.games")
            ?: Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=com.google.android.play.games"))
        runCatching { activity.startActivity(launch) }
    }

    private fun achievement(a: Earned.Achievement) = id(when (a) {
        Earned.Achievement.first_climb -> R.string.achievement_first_climb
        Earned.Achievement.first_try -> R.string.achievement_first_try
        Earned.Achievement.named_ladder -> R.string.achievement_named_ladder
        Earned.Achievement.hard_climb -> R.string.achievement_hard_climb
        Earned.Achievement.all_kinds -> R.string.achievement_all_kinds
        Earned.Achievement.last_try -> R.string.achievement_last_try
        Earned.Achievement.streak_7 -> R.string.achievement_streak_7
        Earned.Achievement.streak_30 -> R.string.achievement_streak_30
    })

    /**
     * Sends a finished daily game: today's board (fewest tries), the best streak, ladders climbed, and the achievements it
     * earned. "All six kinds" and the streaks are incremental achievements in Play Games (6, 7 and 30 steps).
     */
    fun report(game: Game, stats: Stats) {
        if (!signedIn || !game.counts) return
        runCatching {
            val lb = PlayGames.getLeaderboardsClient(activity)
            fun submit(res: Int, value: Long) = id(res).takeIf { it.isNotEmpty() }?.let { lb.submitScore(it, value) }
            if (game.won) submit(R.string.leaderboard_daily, game.tries.toLong())
            submit(R.string.leaderboard_streak, stats.maxStreak.toLong())
            submit(R.string.leaderboard_climbs, stats.gamesWon.toLong())
            val ach = PlayGames.getAchievementsClient(activity)
            for ((a, _) in Earned.of(game, stats)) {
                val aid = achievement(a).takeIf { it.isNotEmpty() } ?: continue
                when (a) {
                    Earned.Achievement.all_kinds -> ach.setSteps(aid, minOf(Kind.entries.size, stats.kindsClimbed.size))
                    Earned.Achievement.streak_7 -> ach.setSteps(aid, minOf(7, stats.currentStreak))
                    Earned.Achievement.streak_30 -> ach.setSteps(aid, minOf(30, stats.currentStreak))
                    else -> ach.unlock(aid)
                }
            }
        }
    }

    data class Standing(val rank: Long, val players: Long) {
        val topPercent get() = maxOf(1, Math.ceil(rank.toDouble() / maxOf(players, 1) * 100).toInt())
    }

    /** The player's place on today's leaderboard, if Play Games knows it. */
    suspend fun todayStanding(): Standing? {
        val board = id(R.string.leaderboard_daily)
        if (!signedIn || board.isEmpty()) return null
        return runCatching {
            val lb = PlayGames.getLeaderboardsClient(activity)
            val me = lb.loadCurrentPlayerLeaderboardScore(board, LeaderboardVariant.TIME_SPAN_DAILY,
                LeaderboardVariant.COLLECTION_PUBLIC).await().get() ?: return null
            val meta = lb.loadLeaderboardMetadata(board, false).await().get() ?: return null
            val variant = meta.variants.firstOrNull { it.timeSpan == LeaderboardVariant.TIME_SPAN_DAILY &&
                it.collection == LeaderboardVariant.COLLECTION_PUBLIC }
            val players = variant?.numScores ?: return null
            Standing(me.rank, players)
        }.getOrNull()
    }
}
