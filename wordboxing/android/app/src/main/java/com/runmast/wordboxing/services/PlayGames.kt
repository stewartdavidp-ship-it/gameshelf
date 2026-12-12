package com.runmast.wordboxing.services

import android.app.Activity
import android.content.Intent
import android.net.Uri
import com.google.android.gms.games.PlayGames
import com.google.android.gms.games.PlayGamesSdk
import com.runmast.wordboxing.R
import com.runmast.wordboxing.engine.Bot
import com.runmast.wordboxing.engine.MatchKind
import com.runmast.wordboxing.engine.MatchResult
import com.runmast.wordboxing.engine.Mode
import com.runmast.wordboxing.engine.Stats
import kotlinx.coroutines.tasks.await

/**
 * Google Play Games: leaderboards and achievements, the same set as the iPhone app's Game Center (GameCenter.swift), following
 * the Game Center rule (servicehouse ios-apps.md section 11) the way Slate does: never at launch. Play Games signs a player in
 * and shows its own welcome message as soon as the SDK starts, so Word Boxing starts it only after the first finished match,
 * or when the trophy is tapped. Google's automatic "make a profile" screen is off in the manifest (SUPPRESS_GAME_PROFILE_CREATION).
 *
 * Everything here fails quietly: Word Boxing plays the same with Play Games off, signed out, or not yet set up in Play Console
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

    /** After a finished match: starts Play Games without asking anything, and reports if the player is already signed in. */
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

    /** Sends a finished match: the leaderboards and any achievements it earned (the same rules as GameCenter.swift). */
    fun report(r: MatchResult, stats: Stats) {
        if (!signedIn) return
        runCatching {
            val lb = PlayGames.getLeaderboardsClient(activity)
            id(R.string.leaderboard_match_wins).takeIf { it.isNotEmpty() }?.let { lb.submitScore(it, stats.wins.toLong()) }
            id(R.string.leaderboard_best_streak).takeIf { it.isNotEmpty() }?.let { lb.submitScore(it, stats.bestStreak.toLong()) }
            val ach = PlayGames.getAchievementsClient(activity)
            fun unlock(res: Int) = id(res).takeIf { it.isNotEmpty() }?.let { ach.unlock(it) }
            val passPlay = r.kind.isPassPlay
            if (passPlay) unlock(R.string.achievement_pass_play)
            if (r.won && !passPlay) {
                unlock(R.string.achievement_first_ko)
                if (r.flawless) unlock(R.string.achievement_flawless)
                if (r.mode == Mode.advanced) unlock(R.string.achievement_advanced_win)
                if (r.kind == MatchKind.computer(Bot.Level.champ)) unlock(R.string.achievement_beat_champ)
            }
            if (r.oneLetterKO && !passPlay) unlock(R.string.achievement_one_letter)
            id(R.string.achievement_streak_5).takeIf { it.isNotEmpty() && stats.bestStreak > 0 }
                ?.let { ach.setSteps(it, minOf(5, stats.bestStreak)) }
        }
    }
}
