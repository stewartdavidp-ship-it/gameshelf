package com.runmast.slate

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
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.Modifier
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.ui.Alignment
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import androidx.lifecycle.lifecycleScope
import com.runmast.slate.data.Store
import com.runmast.slate.engine.DayKey
import com.runmast.slate.engine.Game
import com.runmast.slate.engine.Puzzle
import com.runmast.slate.engine.Slate
import com.runmast.slate.services.Haptics
import com.runmast.slate.services.PlayGames
import com.runmast.slate.services.Reminders
import com.runmast.slate.ui.*
import kotlinx.coroutines.launch
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset

class MainActivity : ComponentActivity() {
    private lateinit var model: GameModel

    /**
     * Debug builds only (release builds ignore them), for the tap test, like the iPhone app's launch switches:
     * slateDay=2026-03-01 (a fixed puzzle), slateReset (start from nothing), slateNoGames (no Play Games), slateSkipTutorial,
     * slateBreak=menu (the menu button does nothing, so the tap test can prove it catches a broken control).
     */
    private fun flag(name: String) = BuildConfig.DEBUG && intent.getBooleanExtra(name, false)
    private fun fixedDay(): DayKey? = if (BuildConfig.DEBUG) intent.getStringExtra("slateDay")?.let(DayKey::parse) else null

    /**
     * Phones stay upright; tablets (smallest width 600dp and up) turn every way and fill the screen. Decided at runtime,
     * not in the manifest, so a foldable switches as it opens and closes. Android 16 honours this for a game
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
        if (flag("slateReset") && savedInstanceState == null) { store.reset(); File(filesDir, "GameShelf").deleteRecursively() }
        if (flag("slateSkipTutorial")) store.tutorialDone = true
        if (BuildConfig.DEBUG) DebugSwitches.broken = intent.getStringExtra("slateBreak")
        val day = fixedDay()
        val version = packageManager.getPackageInfo(packageName, 0)
        model = GameModel(this, store, Haptics(this) { store.hapticsOn }, PlayGames(this, flag("slateNoGames")), lifecycleScope,
            startDay = { day ?: DayKey.today() }, version = version.versionName ?: "?")
        Reminders.reschedule(this, store)
        // Debug builds only: slateNarrow=507 shows the game in a column that many dp wide, as split screen at half a
        // tablet does (the emulator can't split its screen from a test). Release builds ignore it.
        val narrow = if (BuildConfig.DEBUG) intent.getStringExtra("slateNarrow")?.toIntOrNull() ?: 0 else 0
        setContent { SlateTheme {
            if (narrow > 0) Box(Modifier.fillMaxSize().background(Color.Black), contentAlignment = Alignment.Center) {
                Box(Modifier.width(narrow.dp).fillMaxHeight()) { WideAware { App(model, version.versionName ?: "?", version.longVersionCode.toString()) } }
            } else WideAware { App(model, version.versionName ?: "?", version.longVersionCode.toString()) }
        } }
        holdKeyFocus()
    }

    /**
     * After a touch, Android uses up the next Enter or arrow press just to leave "touch mode", unless some view already has
     * the focus: the game would seem to miss the first key after every touch. So the window's content frame holds the
     * focus, unseen and unread. Tab still moves on from it to the buttons. The same as Parity's.
     */
    private fun holdKeyFocus() = contentFrame.run {
        isFocusableInTouchMode = true
        defaultFocusHighlightEnabled = false
        importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        requestFocus()
    }

    private val contentFrame get() = findViewById<View>(android.R.id.content)

    /** A touch takes the focus back from the button Tab gave it to: see holdKeyFocus. */
    override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
        if (ev.actionMasked == MotionEvent.ACTION_DOWN && !contentFrame.isFocused) contentFrame.requestFocus()
        return super.dispatchTouchEvent(ev)
    }

    override fun onResume() {
        super.onResume()
        if (::model.isInitialized) model.refreshDay()
    }

    /** Tells the screens whether the window is a tablet's width (LocalWide), from the space the app actually has. */
    @Composable
    private fun WideAware(content: @Composable () -> Unit) {
        BoxWithConstraints(Modifier.fillMaxSize()) {
            CompositionLocalProvider(LocalWide provides (maxWidth >= GameLayout.WIDE_FROM)) { content() }
        }
    }

    /** True while the board is in front with nothing over it: then a hardware keyboard types guesses. */
    private var keysLive = false

    /**
     * A hardware keyboard (a tablet's, mostly), as on the iPad: a letter fills the gold square (Shift and a letter shows
     * it in every word, +1), Delete takes the last letter back out, Enter moves to the next word (or opens the results
     * once the game is over), and the arrow keys move the gold square. Taken here, before Compose, so the arrow keys
     * don't move Compose's focus around the board instead.
     */
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (!::model.isInitialized || !keysLive || event.action != KeyEvent.ACTION_DOWN ||
            event.isCtrlPressed || event.isAltPressed || event.isMetaPressed) return super.dispatchKeyEvent(event)
        when (event.keyCode) {
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> model.keyReturn()
            KeyEvent.KEYCODE_DEL, KeyEvent.KEYCODE_FORWARD_DEL -> model.keyErase()
            KeyEvent.KEYCODE_DPAD_LEFT -> model.keyMove(0, -1)
            KeyEvent.KEYCODE_DPAD_RIGHT -> model.keyMove(0, 1)
            KeyEvent.KEYCODE_DPAD_UP -> model.keyMove(-1, 0)
            KeyEvent.KEYCODE_DPAD_DOWN -> model.keyMove(1, 0)
            in KeyEvent.KEYCODE_A..KeyEvent.KEYCODE_Z -> model.keyLetter('A' + (event.keyCode - KeyEvent.KEYCODE_A), clue = event.isShiftPressed)
            else -> return super.dispatchKeyEvent(event)
        }
        return true
    }

    private sealed interface Page {
        data object Game : Page
        data object Stats : Page
        data object About : Page
        data object HowTo : Page
        data object Rules : Page
    }

    @OptIn(ExperimentalMaterial3Api::class)
    @Composable
    private fun App(model: GameModel, version: String, build: String) {
        val store = model.store
        val scope = rememberCoroutineScope()
        var tutorial by remember { mutableStateOf(!store.tutorialDone) }
        var stack by remember { mutableStateOf(listOf<Page>(Page.Game)) }
        var dialog by remember { mutableStateOf<MenuItem?>(null) }
        var mode by remember { mutableStateOf(store.mode) }
        var hapticsOn by remember { mutableStateOf(store.hapticsOn) }
        var reminderOn by remember { mutableStateOf(store.reminderOn) }
        var reminderTime by remember { mutableStateOf(store.reminderHour to store.reminderMinute) }
        var pickTime by remember { mutableStateOf(false) }
        fun push(p: Page) { stack = stack + p }
        fun pop() { if (stack.size > 1) stack = stack.dropLast(1) }

        val askPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
            store.reminderOn = granted; reminderOn = granted
            Reminders.reschedule(this, store)
            if (!granted) model.say("Turn on notifications for Slate in Settings to get the reminder.", GameModel.Toast.Tone.info)
        }
        fun setReminder(on: Boolean) {
            store.reminderAsked = true; model.askReminder = false
            if (on && !Reminders.canNotify(this) && Build.VERSION.SDK_INT >= 33) { askPermission.launch(Manifest.permission.POST_NOTIFICATIONS); return }
            store.reminderOn = on; reminderOn = on
            Reminders.reschedule(this, store)
        }
        fun trophy() = scope.launch {
            if (!model.playGames.showLeaderboards()) model.say(
                if (model.playGames.configured) "Couldn't open Google Play Games." else "Leaderboards are coming soon on Android.", GameModel.Toast.Tone.info)
        }

        SideEffect {
            keysLive = !tutorial && stack.last() == Page.Game && dialog == null && !pickTime && !model.showFinish &&
                !model.askReminder && model.nameCard == null
        }

        if (tutorial) {
            TutorialScreen(replay = false, onRules = {}, onDone = { store.tutorialDone = true; tutorial = false })
            return
        }

        BackHandler(enabled = stack.size > 1) { pop() }
        // Each screen keeps its place (a tutorial card, a scroll position) while another is on top of it.
        val saved = rememberSaveableStateHolder()
        saved.SaveableStateProvider(stack.last().toString()) { when (stack.last()) {
            Page.Game -> GameScreen(model, onStats = { push(Page.Stats) }, onTrophy = { trophy() }, onMenu = { item ->
                when (item) {
                    MenuItem.HowTo -> push(Page.HowTo)
                    MenuItem.About -> push(Page.About)
                    MenuItem.Haptics -> { hapticsOn = !hapticsOn; store.hapticsOn = hapticsOn
                        model.say("Vibration ${if (hapticsOn) "on" else "off"}", GameModel.Toast.Tone.info); if (hapticsOn) model.haptics.select() }
                    else -> dialog = item
                }
            })
            Page.Stats -> key(model.statsVersion) { StatsScreen(store.stats, ::pop) }
            Page.About -> AboutScreen(version, build, onLink = { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(it))) }, onBack = ::pop)
            Page.HowTo -> TutorialScreen(replay = true, onRules = { push(Page.Rules) }, onDone = ::pop)
            Page.Rules -> RulesScreen(::pop)
        } }

        if (model.showFinish && stack.last() == Page.Game) {
            FinishSheet(model, reminderOn, onReminder = ::setReminder, onShare = { share(model.game, model.shareText) },
                onStats = { model.showFinish = false; push(Page.Stats) }, onTrophy = { trophy() }, onClose = { model.showFinish = false })
        }
        // Asked once the results sheet is put away, so the two never stack.
        if (model.askReminder && !model.showFinish && stack.last() == Page.Game) {
            AskReminderDialog(onYes = { model.askReminder = false; setReminder(true) }, onNo = { model.askReminder = false; store.reminderAsked = true })
        }
        model.nameCard?.let { name ->
            NameCard(name, onChange = { store.nameAsked = true; model.nameCard = null; model.playGames.openProfile() },
                onKeep = { store.nameAsked = true; model.nameCard = null })
        }
        when (dialog) {
            MenuItem.Mode -> ModeDialog(mode, model.hasStarted && !model.game.over, model.game.mode,
                onPick = { mode = it; model.setMode(it) }, onClose = { dialog = null })
            MenuItem.Reminder -> ReminderDialog(reminderOn, reminderTime.first, reminderTime.second, onToggle = ::setReminder,
                onTime = { pickTime = true }, onClose = { dialog = null })
            MenuItem.Practice -> PracticePicker(onPick = { model.startPractice(it); dialog = null }, onClose = { dialog = null })
            else -> {}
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

    /** Past puzzles, as practice: any day from #1 to yesterday. */
    @OptIn(ExperimentalMaterial3Api::class)
    @Composable
    private fun PracticePicker(onPick: (DayKey) -> Unit, onClose: () -> Unit) {
        val today = model.game.day.let { if (model.isPractice) DayKey.today() else it }
        fun millis(d: LocalDate) = d.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
        val yesterday = today.adding(-1).date
        val state = rememberDatePickerState(initialSelectedDateMillis = millis(yesterday),
            yearRange = Slate.launch.year..yesterday.year,
            selectableDates = object : SelectableDates {
                override fun isSelectableDate(utcTimeMillis: Long): Boolean {
                    val d = Instant.ofEpochMilli(utcTimeMillis).atZone(ZoneOffset.UTC).toLocalDate()
                    return !d.isBefore(Slate.launch.date) && !d.isAfter(yesterday)
                }
            })
        val picked = state.selectedDateMillis?.let { DayKey.of(Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()) }
        DatePickerDialog(onDismissRequest = onClose, modifier = Modifier.testTag("practice-picker"),
            confirmButton = { TextButton(onClick = { picked?.let(onPick) }, enabled = picked != null, modifier = Modifier.testTag("start-practice")) {
                Text(picked?.let { "Play #${Puzzle.number(it)} as practice" } ?: "Pick a day")
            } },
            dismissButton = { TextButton(onClick = onClose) { Text("Cancel") } }) {
            DatePicker(state, title = { Text("Practice an earlier day", modifier = Modifier.padding(start = 24.dp, top = 16.dp)) })
        }
    }

    /** Android's share sheet, with the same text as the website and a picture of the result. */
    private fun share(game: Game, text: String) {
        val uri = runCatching {
            val dir = File(cacheDir, "share").apply { mkdirs() }
            val f = File(dir, "slate-${game.puzzleNumber}.png")
            f.outputStream().use { shareCard(game).compress(Bitmap.CompressFormat.PNG, 100, it) }
            FileProvider.getUriForFile(this, "$packageName.share", f)
        }.getOrNull()
        val send = Intent(Intent.ACTION_SEND).apply {
            putExtra(Intent.EXTRA_TEXT, text)
            if (uri != null) { type = "image/png"; putExtra(Intent.EXTRA_STREAM, uri); addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION) }
            else type = "text/plain"
        }
        startActivity(Intent.createChooser(send, "Share your Slate"))
    }

    /** The result as a picture: the grid without letters (nothing to spoil), the score and the rating. */
    private fun shareCard(game: Game): Bitmap {
        val w = 1080; val h = 1350
        val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        c.drawPaint(Paint().apply { shader = LinearGradient(0f, 0f, w.toFloat(), h.toFloat(), 0xFF1F262E.toInt(), 0xFF121619.toInt(), Shader.TileMode.CLAMP) })
        val text = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFF4ECDC.toInt(); textAlign = Paint.Align.CENTER; typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD) }
        text.textSize = 84f; text.letterSpacing = 0.15f; c.drawText("SLATE", w / 2f, 170f, text)
        text.textSize = 40f; text.letterSpacing = 0.05f; text.color = 0xFF8F99A6.toInt()
        c.drawText("#${game.puzzleNumber} · ${game.mode.label}", w / 2f, 235f, text)
        val cell = 92f; val gap = 16f; val left = (w - (5 * cell + 4 * gap)) / 2; val top = 300f
        val p = Paint(Paint.ANTI_ALIAS_FLAG)
        for (r in 0 until 8) for (col in 0 until 5) {
            p.color = when { !game.isSolved(r) && game.over -> 0xB3D6615C.toInt(); Slate.isVowel(game.answer(r)[col]) -> 0xFF4A704F.toInt(); else -> 0xFF3B424D.toInt() }
            val x = left + col * (cell + gap); val y = top + r * (cell + gap)
            c.drawRoundRect(RectF(x, y, x + cell, y + cell), 20f, 20f, p)
        }
        text.color = 0xFFF4ECDC.toInt(); text.textSize = 76f
        c.drawText(if (game.won) "Score ${game.score}" else "DNF (${game.wordsCompleted}/8)", w / 2f, 1215f, text)
        text.textSize = 40f; text.color = 0xFFF2D48A.toInt()
        c.drawText(game.rating?.let { "${it.emoji} ${it.name}" } ?: "gameshelf.co/slate", w / 2f, 1285f, text)
        return b
    }
}
