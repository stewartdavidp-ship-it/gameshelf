package com.runmast.rungs

import android.Manifest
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
import android.os.Build
import android.os.Bundle
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.width
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import androidx.lifecycle.lifecycleScope
import com.runmast.rungs.data.Store
import com.runmast.rungs.engine.DayKey
import com.runmast.rungs.engine.Game
import com.runmast.rungs.engine.PuzzleBook
import com.runmast.rungs.engine.Rungs
import com.runmast.rungs.services.Haptics
import com.runmast.rungs.services.PlayGames
import com.runmast.rungs.services.PuzzleUpdates
import com.runmast.rungs.services.Reminders
import com.runmast.rungs.ui.*
import kotlinx.coroutines.launch
import java.io.File

class MainActivity : ComponentActivity() {
    private lateinit var model: GameModel

    companion object {
        /** gameshelf-rungs://today (or just gameshelf-rungs://), as the Game Shelf app opens it. */
        fun isTodayLink(link: String): Boolean {
            val m = Regex("^([A-Za-z][A-Za-z0-9+.-]*)://([^/?#]*)").find(link) ?: return false
            val (scheme, host) = m.destructured
            return scheme.equals("gameshelf-rungs", ignoreCase = true) && (host.isEmpty() || host.equals("today", ignoreCase = true))
        }
    }

    /**
     * Debug builds only (release builds ignore them), for the tap test, like the iPhone app's launch switches:
     * rungsDay=2026-03-01 (a fixed puzzle), rungsReset (start from nothing), rungsNoGames (no Play Games), rungsSkipTutorial,
     * rungsBreak=menu (the menu button does nothing, so the tap test can prove it catches a broken control).
     */
    private fun flag(name: String) = BuildConfig.DEBUG && intent.getBooleanExtra(name, false)
    private fun fixedDay(): DayKey? = if (BuildConfig.DEBUG) intent.getStringExtra("rungsDay")?.let(DayKey::parse) else null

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
        val store = Store(this)
        if (flag("rungsReset") && savedInstanceState == null) { store.reset(); File(filesDir, "GameShelf").deleteRecursively() }
        if (flag("rungsSkipTutorial")) store.tutorialDone = true
        if (BuildConfig.DEBUG) DebugSwitches.broken = intent.getStringExtra("rungsBreak")
        val day = fixedDay()
        // A test that pins a day pins the built-in puzzles too, so a download can't change the board under it.
        if (BuildConfig.DEBUG && (day != null || flag("rungsOffline"))) {
            PuzzleUpdates.enabled = false
            PuzzleBook.shared = PuzzleUpdates.builtIn(this)
        }
        if (BuildConfig.DEBUG) intent.getStringExtra("rungsPuzzlesUrl")?.let { PuzzleUpdates.testUrl = it }
        val version = packageManager.getPackageInfo(packageName, 0)
        model = GameModel(this, store, Haptics(this) { store.hapticsOn }, PlayGames(this, flag("rungsNoGames")), lifecycleScope,
            startDay = { day ?: DayKey.today() }, version = version.versionName ?: "?")
        Reminders.reschedule(this, store)
        // Debug builds only: rungsNarrow=507 shows the game in a column that many dp wide, as split screen at half a
        // tablet does (the emulator can't split its screen from a test). Release builds ignore it.
        val narrow = if (BuildConfig.DEBUG) intent.getStringExtra("rungsNarrow")?.toIntOrNull() ?: 0 else 0
        setContent { RungsTheme {
            if (narrow > 0) Box(Modifier.fillMaxSize().background(Color.Black), contentAlignment = Alignment.Center) {
                Box(Modifier.width(narrow.dp).fillMaxHeight()) { WideAware { App(model, version.versionName ?: "?", version.longVersionCode.toString()) } }
            } else WideAware { App(model, version.versionName ?: "?", version.longVersionCode.toString()) }
        } }
        holdKeyFocus()
    }

    /**
     * After a touch, Android uses up the next arrow, Enter or Space press just to leave "touch mode", unless some view
     * already has the focus: the game would seem to miss the first key after every touch. So the window's content frame
     * holds the focus, unseen and unread. Tab still moves on from it to the buttons. (Parity's fix.)
     */
    private fun holdKeyFocus() = contentFrame.run {
        isFocusableInTouchMode = true
        defaultFocusHighlightEnabled = false
        importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        requestFocus()
    }

    private val contentFrame get() = findViewById<View>(android.R.id.content)

    public override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val link = intent.dataString ?: return
        if (::model.isInitialized && isTodayLink(link)) { openToday++; model.openToday() }
    }

    override fun onResume() {
        super.onResume()
        if (!::model.isInitialized) return
        model.refreshDay()
        // New puzzles from the website (at most every 15 minutes).
        lifecycleScope.launch { if (PuzzleUpdates.refresh(this@MainActivity)) model.puzzlesChanged() }
    }

    /** Tells the screens whether the window is a tablet's width (LocalWide), from the space the app actually has. */
    @Composable
    private fun WideAware(content: @Composable () -> Unit) {
        BoxWithConstraints(Modifier.fillMaxSize()) {
            CompositionLocalProvider(LocalWide provides (maxWidth >= GameLayout.WIDE_FROM)) { content() }
        }
    }

    /** True while the board is in front with nothing over it: then a hardware keyboard moves the outline. */
    private var keysLive = false
    /** True after Tab, until another key or a touch: Tab moves Android's own focus to a button, so Enter and Space are that button's. */
    private var onAButton = false

    /**
     * A hardware keyboard (a tablet's, mostly), as on the iPad: see GameModel's "A hardware keyboard". Taken here, before
     * Compose, so the arrow keys don't move Compose's focus around the board instead.
     */
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (!::model.isInitialized || !keysLive || event.action != KeyEvent.ACTION_DOWN ||
            event.isCtrlPressed || event.isAltPressed || event.isMetaPressed) return super.dispatchKeyEvent(event)
        if (event.keyCode == KeyEvent.KEYCODE_TAB) { onAButton = true; return super.dispatchKeyEvent(event) }
        if (onAButton && event.keyCode in listOf(KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER, KeyEvent.KEYCODE_SPACE))
            return super.dispatchKeyEvent(event)
        val shift = event.isShiftPressed
        // A key held down moves the outline on and on, but picks, flips and takes apart once: a held Enter must not climb.
        if (event.repeatCount > 0 && event.keyCode !in KeyEvent.KEYCODE_DPAD_UP..KeyEvent.KEYCODE_DPAD_RIGHT) return true
        when (event.keyCode) {
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> model.keyReturn()
            KeyEvent.KEYCODE_SPACE -> model.keySpace()
            KeyEvent.KEYCODE_DEL, KeyEvent.KEYCODE_FORWARD_DEL -> model.keyErase()
            KeyEvent.KEYCODE_DPAD_LEFT -> model.keyMove(0, -1)
            KeyEvent.KEYCODE_DPAD_RIGHT -> model.keyMove(0, 1)
            KeyEvent.KEYCODE_DPAD_UP -> if (shift) model.keyMoveRung(up = true) else model.keyMove(-1, 0)
            KeyEvent.KEYCODE_DPAD_DOWN -> if (shift) model.keyMoveRung(up = false) else model.keyMove(1, 0)
            in KeyEvent.KEYCODE_A..KeyEvent.KEYCODE_Z -> model.keyLetter('A' + (event.keyCode - KeyEvent.KEYCODE_A))
            in KeyEvent.KEYCODE_0..KeyEvent.KEYCODE_9 -> model.keyLetter('0' + (event.keyCode - KeyEvent.KEYCODE_0))
            else -> return super.dispatchKeyEvent(event)
        }
        onAButton = false
        return true
    }

    override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
        if (ev.actionMasked == MotionEvent.ACTION_DOWN) {
            onAButton = false
            if (!contentFrame.isFocused) contentFrame.requestFocus()   // back from the button Tab gave it to: see holdKeyFocus
        }
        return super.dispatchTouchEvent(ev)
    }

    /** Bumped by a gameshelf-rungs://today link, so the screen goes back to the board. */
    private var openToday by mutableIntStateOf(0)

    private sealed interface Page {
        data object Game : Page
        data object Stats : Page
        data object About : Page
        data object HowTo : Page
        data object Past : Page
    }

    @OptIn(ExperimentalMaterial3Api::class)
    @Composable
    private fun App(model: GameModel, version: String, build: String) {
        val store = model.store
        val scope = rememberCoroutineScope()
        var tutorial by remember { mutableStateOf(!store.tutorialDone) }
        var stack by remember { mutableStateOf(listOf<Page>(Page.Game)) }
        var dialog by remember { mutableStateOf<MenuItem?>(null) }
        var hapticsOn by remember { mutableStateOf(store.hapticsOn) }
        var reminderOn by remember { mutableStateOf(store.reminderOn) }
        var reminderTime by remember { mutableStateOf(store.reminderHour to store.reminderMinute) }
        var pickTime by remember { mutableStateOf(false) }
        fun push(p: Page) { stack = stack + p }
        fun pop() { if (stack.size > 1) stack = stack.dropLast(1) }
        LaunchedEffect(openToday) { if (openToday > 0) { stack = listOf(Page.Game); dialog = null; tutorial = false } }

        val askPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
            store.reminderOn = granted; reminderOn = granted
            Reminders.reschedule(this, store)
            if (!granted) model.say("Turn on notifications for Rungs in Settings to get the reminder.", GameModel.Toast.Tone.info)
        }
        fun setReminder(on: Boolean) {
            store.reminderAsked = true; model.askReminder = false
            if (on && !Reminders.canNotify(this) && Build.VERSION.SDK_INT >= 33) { askPermission.launch(Manifest.permission.POST_NOTIFICATIONS); return }
            store.reminderOn = on; reminderOn = on
            Reminders.reschedule(this, store)
        }
        fun unavailable() = model.say(
            if (model.playGames.configured) "Couldn't open Google Play Games." else "Leaderboards are coming soon on Android.", GameModel.Toast.Tone.info)
        fun trophy() = scope.launch { if (!model.playGames.showLeaderboards()) unavailable() }
        fun achievements() = scope.launch { if (!model.playGames.showAchievements()) unavailable() }

        SideEffect {
            keysLive = !tutorial && stack.last() == Page.Game && dialog == null && !pickTime && !model.showFinish &&
                !model.showLadderQuestion && !model.askReminder && model.nameCard == null
        }

        if (tutorial) {
            TutorialScreen(
                onStart = { store.tutorialDone = true; tutorial = false; model.startTutorial() },
                onSkip = { store.tutorialDone = true; tutorial = false; model.backToToday() })
            return
        }

        BackHandler(enabled = stack.size > 1) { pop() }
        // Each screen keeps its place (a calendar month, a scroll position) while another is on top of it.
        val saved = rememberSaveableStateHolder()
        saved.SaveableStateProvider(stack.last().toString()) { when (stack.last()) {
            Page.Game -> GameScreen(model, onTrophy = { trophy() }, onMenu = { item ->
                when (item) {
                    MenuItem.HowTo -> push(Page.HowTo)
                    MenuItem.Past -> push(Page.Past)
                    MenuItem.Stats -> push(Page.Stats)
                    MenuItem.About -> push(Page.About)
                    MenuItem.Leaderboards -> trophy()
                    MenuItem.Achievements -> achievements()
                    MenuItem.Tutorial -> model.startTutorial()
                    MenuItem.Haptics -> { hapticsOn = !hapticsOn; store.hapticsOn = hapticsOn
                        model.say("Vibration ${if (hapticsOn) "on" else "off"}", GameModel.Toast.Tone.info); if (hapticsOn) model.haptics.select() }
                    MenuItem.Reminder -> dialog = item
                }
            })
            Page.Stats -> key(model.statsVersion) { StatsScreen(store, model.today, ::pop) }
            Page.About -> AboutScreen(version, build, onLink = { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(it))) }, onBack = ::pop)
            Page.HowTo -> HowToScreen(::pop)
            Page.Past -> key(model.statsVersion) {
                PastClimbsScreen(store, model.today, onPlay = { model.startPractice(it); stack = listOf(Page.Game) },
                    onToday = { model.backToToday(); stack = listOf(Page.Game) }, onBack = ::pop)
            }
        } }

        val onBoard = stack.last() == Page.Game
        if (model.showLadderQuestion && onBoard && !model.showFinish) LadderQuestionSheet(model, onClose = { model.showLadderQuestion = false })
        if (model.showFinish && onBoard) {
            FinishSheet(model, reminderOn, onReminder = ::setReminder, onShare = { share(model.game, model.shareText) },
                onStats = { model.showFinish = false; push(Page.Stats) }, onTrophy = { trophy() }, onClose = { model.showFinish = false })
        }
        // Asked once the results sheet is put away, so the two never stack.
        if (model.askReminder && !model.showFinish && onBoard) {
            AskReminderDialog(onYes = { model.askReminder = false; setReminder(true) }, onNo = { model.askReminder = false; store.reminderAsked = true })
        }
        if (onBoard && !model.showFinish) model.nameCard?.let { name ->
            NameCard(name, onChange = { store.nameAsked = true; model.nameCard = null; model.playGames.openProfile() },
                onKeep = { store.nameAsked = true; model.nameCard = null })
        }
        if (dialog == MenuItem.Reminder) {
            ReminderDialog(reminderOn, reminderTime.first, reminderTime.second, onToggle = ::setReminder,
                onTime = { pickTime = true }, onClose = { dialog = null })
        }
        if (pickTime) {
            val state = rememberTimePickerState(reminderTime.first, reminderTime.second, is24Hour = false)
            AlertDialog(onDismissRequest = { pickTime = false }, modifier = Modifier.testTag("time-picker"),
                text = { TimePicker(state) },
                confirmButton = { TextButton(onClick = {
                    store.reminderHour = state.hour; store.reminderMinute = state.minute
                    reminderTime = state.hour to state.minute; pickTime = false
                    Reminders.reschedule(this, store)
                }, modifier = Modifier.testTag("time-ok")) { Text("OK") } },
                dismissButton = { TextButton(onClick = { pickTime = false }) { Text("Cancel") } })
        }
    }

    /** Android's share sheet, with the same text as the website and a picture of the result. */
    private fun share(game: Game, text: String) {
        val uri = runCatching {
            val dir = File(cacheDir, "share").apply { mkdirs() }
            val f = File(dir, "rungs-${game.puzzleNumber}.png")
            f.outputStream().use { shareCard(game).compress(Bitmap.CompressFormat.PNG, 100, it) }
            FileProvider.getUriForFile(this, "$packageName.share", f)
        }.getOrNull()
        val send = Intent(Intent.ACTION_SEND).apply {
            putExtra(Intent.EXTRA_TEXT, text)
            if (uri != null) { type = "image/png"; putExtra(Intent.EXTRA_STREAM, uri); addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION) }
            else type = "text/plain"
        }
        startActivity(Intent.createChooser(send, "Share your climb"))
    }

    /** The result as a picture: a ladder of four rungs lit for the tries it took (nothing to spoil), and the score. */
    private fun shareCard(game: Game): Bitmap {
        val w = 1080; val h = 1350
        val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        c.drawPaint(Paint().apply { shader = LinearGradient(0f, 0f, 0f, h.toFloat(), 0xFF1C2033.toInt(), 0xFF0E1018.toInt(), Shader.TileMode.CLAMP) })
        val text = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFF3E6CC.toInt(); textAlign = Paint.Align.CENTER; typeface = Typeface.create(Typeface.SERIF, Typeface.BOLD) }
        text.textSize = 96f; c.drawText("Rungs", w / 2f, 180f, text)
        text.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD); text.textSize = 40f; text.color = 0xFF9C9484.toInt()
        c.drawText(if (game.practice) "#${game.puzzleNumber} · practice" else "#${game.puzzleNumber}", w / 2f, 245f, text)
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        val left = 300f; val right = w - 300f; val top = 320f; val bottom = 1080f
        p.color = 0xFF8A6138.toInt()
        c.drawRoundRect(RectF(left - 34f, top, left - 6f, bottom), 14f, 14f, p)
        c.drawRoundRect(RectF(right + 6f, top, right + 34f, bottom), 14f, 14f, p)
        val step = (bottom - top) / Rungs.RUNG_COUNT
        for (i in 0 until Rungs.RUNG_COUNT) {
            // Bottom rung first: one rung per try, green for a win, red for a miss.
            val y = bottom - step * (i + 0.5f)
            p.color = when { !game.won -> 0xFF7A3B2E.toInt(); i < game.tries -> 0xFF407A5E.toInt(); else -> 0xFF2B2A2A.toInt() }
            c.drawRoundRect(RectF(left, y - 52f, right, y + 52f), 26f, 26f, p)
        }
        text.color = 0xFFF3E6CC.toInt(); text.textSize = 76f
        c.drawText(game.scoreLine(if (game.counts) model.store.stats.currentStreak else 0), w / 2f, 1205f, text)
        text.textSize = 40f; text.color = 0xFFF0B85A.toInt()
        c.drawText("gameshelf.co/rungs", w / 2f, 1280f, text)
        return b
    }
}
