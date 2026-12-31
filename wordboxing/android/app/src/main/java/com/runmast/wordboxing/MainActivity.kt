package com.runmast.wordboxing

import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.net.Uri
import android.os.Bundle
import android.view.KeyEvent
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.Crossfade
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import androidx.lifecycle.lifecycleScope
import com.runmast.wordboxing.data.Store
import com.runmast.wordboxing.engine.MatchKind
import com.runmast.wordboxing.engine.MatchResult
import com.runmast.wordboxing.services.Haptics
import com.runmast.wordboxing.services.PlayGames
import com.runmast.wordboxing.ui.*
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.io.File
import kotlin.random.Random

class MainActivity : ComponentActivity() {
    private lateinit var store: Store
    private lateinit var haptics: Haptics
    private lateinit var playGames: PlayGames
    private lateinit var services: MatchServices

    private sealed interface Route {
        data object Home : Route
        data class Setup(val passPlay: Boolean) : Route
        data class Match(val match: LocalMatch) : Route
        data object Menu : Route
        data object HowTo : Route
        data object About : Route
    }

    private var route by mutableStateOf<Route>(Route.Home)
    private var toast by mutableStateOf<String?>(null)
    private var nameCard by mutableStateOf<String?>(null)
    private var statsVersion by mutableIntStateOf(0)

    /**
     * Debug builds only (release builds ignore them), for the tap test, like the iPhone app's launch switches:
     * wbReset (start from nothing), wbNoGames (no Play Games), wbFast (the computer answers at once), wbSeed=42 (the
     * computer's choices), wbBreak=menu (the menu button does nothing, so the tap test can prove it catches a broken control).
     */
    private fun flag(name: String) = BuildConfig.DEBUG && intent.getBooleanExtra(name, false)
    private val seed: Long? get() = if (BuildConfig.DEBUG) intent.getStringExtra("wbSeed")?.toLongOrNull() else null

    /**
     * Phones stay upright; tablets (smallest width 600dp and up) turn every way and fill the screen. Decided at runtime,
     * not in the manifest, so a foldable switches as it opens and closes. Android 16 honors this for a game
     * (appCategory="game"); without that it would ignore the phone lock on tablets anyway.
     */
    private fun pickOrientation(config: Configuration = resources.configuration) {
        val want = if (config.smallestScreenWidthDp >= 600) ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
                   else ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
        if (requestedOrientation != want) requestedOrientation = want
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        pickOrientation(newConfig)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        pickOrientation()
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        store = Store(this)
        if (flag("wbReset") && savedInstanceState == null) { store.reset(); File(filesDir, "GameShelf").deleteRecursively() }
        if (BuildConfig.DEBUG) DebugSwitches.broken = intent.getStringExtra("wbBreak")
        haptics = Haptics(this) { store.hapticsOn }
        playGames = PlayGames(this, flag("wbNoGames"))
        val info = packageManager.getPackageInfo(packageName, 0)
        val version = info.versionName ?: "?"
        services = MatchServices(this, store, haptics, lifecycleScope, version, fast = flag("wbFast"), onFinished = ::finished)
        // Debug builds only: wbNarrow=507 shows the app in a column that many dp wide, as split screen at half a tablet does
        // (the emulator can't split its screen from a test). Release builds ignore it.
        val narrow = if (BuildConfig.DEBUG) intent.getStringExtra("wbNarrow")?.toIntOrNull() ?: 0 else 0
        val app = @Composable { WithGameLayout { Arena { App(version, info.longVersionCode.toString()) } } }
        setContent {
            WordBoxingTheme {
                if (narrow > 0) Box(Modifier.fillMaxSize().background(Color.Black), contentAlignment = Alignment.Center) {
                    Box(Modifier.width(narrow.dp).fillMaxHeight()) { app() }
                } else app()
            }
        }
    }

    /** A hardware keyboard: the match screen in front gets its letters, Delete, Enter, Escape and up/down. */
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        val target = HardwareKeys.target
        if (target != null && event.action == KeyEvent.ACTION_DOWN && !event.isCtrlPressed && !event.isAltPressed && !event.isMetaPressed) {
            val key = HardwareKeys.key(event.keyCode)
            if (key != null && target(key)) return true
        }
        return super.dispatchKeyEvent(event)
    }

    /** The Game Shelf hub opens gameshelf-wordboxing://today. Word Boxing has no daily game, so it opens the home screen,
     *  unless a match is under way: that is never thrown away by a link. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.data?.scheme == "gameshelf-wordboxing" && route !is Route.Match) route = Route.Home
    }

    /** After a match is recorded: Play Games starts here, never at launch. */
    private fun finished(r: MatchResult) {
        statsVersion++
        lifecycleScope.launch {
            delay(600)
            if (playGames.quietSignIn()) {
                playGames.report(r, store.stats)
                if (!store.nameAsked) playGames.playerName?.let { nameCard = it }
            }
        }
    }

    private fun say(text: String) {
        toast = text
        lifecycleScope.launch { delay(2600); if (toast == text) toast = null }
    }

    private fun trophy() = lifecycleScope.launch {
        if (!playGames.showLeaderboards()) say(if (playGames.configured) "Couldn't open Google Play Games." else "Leaderboards are coming soon on Android.")
    }

    private fun newMatch(passPlay: Boolean) = LocalMatch(if (passPlay) MatchKind.passPlay else MatchKind.computer(store.level), store.mode, services,
        seed ?: Random.nextLong())

    @Composable
    private fun App(version: String, build: String) {
        var hapticsOn by remember { mutableStateOf(store.hapticsOn) }
        val back: () -> Unit = {
            route = when (route) {
                Route.HowTo, Route.About -> Route.Menu
                else -> Route.Home
            }
        }
        BackHandler(enabled = route != Route.Home && route !is Route.Match) { back() }
        val saved = rememberSaveableStateHolder()
        Box(Modifier.fillMaxSize()) {
            Crossfade(route, label = "route") { r ->
                saved.SaveableStateProvider(r.toString()) {
                    when (r) {
                        Route.Home -> key(statsVersion) {
                            HomeScreen(store.stats, store.level, onComputer = { route = Route.Setup(false) }, onPassPlay = { route = Route.Setup(true) },
                                onTrophy = { trophy() }, onMenu = { if (DebugSwitches.broken != "menu") route = Route.Menu })
                        }
                        is Route.Setup -> SetupScreen(store, r.passPlay, onStart = { route = Route.Match(newMatch(r.passPlay)) }, onBack = back)
                        is Route.Match -> key(r.match) {
                            LocalMatchScreen(r.match, haptics, onRematch = { route = Route.Match(it) }, onShare = ::share,
                                onHome = { r.match.stop(); route = Route.Home })
                        }
                        Route.Menu -> MenuScreen(hapticsOn, onHowTo = { route = Route.HowTo }, onTrophy = { trophy() },
                            onHaptics = { hapticsOn = it; store.hapticsOn = it; if (it) haptics.tick() }, onAbout = { route = Route.About }, onBack = back)
                        Route.HowTo -> HowToScreen(back)
                        Route.About -> AboutScreen(version, build, onLink = { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(it))) }, onBack = back)
                    }
                }
            }
            toast?.let { Toast(it, Modifier.align(Alignment.BottomCenter).navigationBarsPadding()) }
            nameCard?.let { name ->
                NameCard(name, onChange = { store.nameAsked = true; nameCard = null; playGames.openProfile() },
                    onKeep = { store.nameAsked = true; nameCard = null })
            }
        }
    }

    /** Android's share sheet, with the same text as the website and a picture of the result (rounds, never words). */
    private fun share(text: String) {
        val uri = runCatching {
            val dir = File(cacheDir, "share").apply { mkdirs() }
            val f = File(dir, "wordboxing.png")
            f.outputStream().use { shareCard(text).compress(Bitmap.CompressFormat.PNG, 100, it) }
            FileProvider.getUriForFile(this, "$packageName.share", f)
        }.getOrNull()
        val send = Intent(Intent.ACTION_SEND).apply {
            putExtra(Intent.EXTRA_TEXT, text)
            if (uri != null) { type = "image/png"; putExtra(Intent.EXTRA_STREAM, uri); addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION) }
            else type = "text/plain"
        }
        startActivity(Intent.createChooser(send, "Share your match"))
    }

    /** The result as a picture: the rounds as squares, the score line and the mode. */
    private fun shareCard(text: String): Bitmap {
        val lines = text.lines()
        val w = 1080; val h = 1080
        val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        c.drawPaint(Paint().apply { shader = LinearGradient(0f, 0f, 0f, h.toFloat(), 0xFF1D1F26.toInt(), 0xFF0F1014.toInt(), Shader.TileMode.CLAMP) })
        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { textAlign = Paint.Align.CENTER; typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD_ITALIC) }
        p.color = 0xFFF3EFE6.toInt(); p.textSize = 96f; p.letterSpacing = 0.08f
        c.drawText("WORD BOXING", w / 2f, 230f, p)
        val ropes = listOf(0xFFE5484D, 0xFFECECEC, 0xFF3E8BFF)
        ropes.forEachIndexed { i, col -> c.drawRect(120f, 290f + i * 14f, w - 120f, 298f + i * 14f, Paint().apply { color = col.toInt(); alpha = 150 }) }
        val grid = lines.getOrNull(1).orEmpty()
        val cells = grid.codePoints().toArray().map { String(Character.toChars(it)) }
        val size = 170f; val gap = 34f; val left = (w - (3 * size + 2 * gap)) / 2
        cells.take(3).forEachIndexed { i, cell ->
            val col = when (cell) { "🟩" -> 0xFF5FD38D; "🟥" -> 0xFFE5484D; else -> 0xFF3A3E48 }
            c.drawRoundRect(RectF(left + i * (size + gap), 420f, left + i * (size + gap) + size, 420f + size), 34f, 34f,
                Paint(Paint.ANTI_ALIAS_FLAG).apply { color = col.toInt() })
        }
        p.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD); p.letterSpacing = 0f
        p.textSize = 80f; p.color = 0xFFF5C451.toInt()
        c.drawText(lines.getOrNull(2).orEmpty(), w / 2f, 760f, p)
        p.textSize = 42f; p.color = 0xFF98A0AB.toInt()
        c.drawText(lines.getOrNull(3).orEmpty(), w / 2f, 850f, p)
        c.drawText("gameshelf.co/wordboxing", w / 2f, 960f, p)
        return b
    }
}

/** Debug builds only: a control broken on purpose, to prove the tap test catches it. */
object DebugSwitches { var broken: String? = null }
