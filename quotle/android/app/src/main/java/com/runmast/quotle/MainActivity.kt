package com.runmast.quotle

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
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.view.KeyEvent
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
import androidx.compose.foundation.layout.padding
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
import com.runmast.quotle.data.QuoteSource
import com.runmast.quotle.data.Store
import com.runmast.quotle.engine.DayKey
import com.runmast.quotle.engine.Game
import com.runmast.quotle.engine.Mode
import com.runmast.quotle.engine.Quotle
import com.runmast.quotle.services.Haptics
import com.runmast.quotle.services.PlayGames
import com.runmast.quotle.services.Reminders
import com.runmast.quotle.services.Voice
import com.runmast.quotle.ui.*
import kotlinx.coroutines.launch
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset

class MainActivity : ComponentActivity() {
    private lateinit var model: GameModel
    private lateinit var source: QuoteSource
    private lateinit var voice: Voice

    /**
     * Debug builds only (release builds ignore them), for the tap test, like the iPhone app's launch switches:
     * quotleDay=2026-03-01 (a fixed quote), quotleReset (start from nothing), quotleNoGames (no Play Games),
     * quotleSkipTutorial, quotleOffline (never fetch), quotleSilent (never read aloud: the build Macs stay quiet),
     * quotleStoryFixture=<a quotle.info record as JSON>, quotleBreak=menu (the menu button does nothing, so the tap test can
     * prove it catches a broken control), quotleNarrow=507 (the app in a column that many dp wide, as split screen at half a
     * tablet makes it: the emulator can't split its screen from a test).
     */
    private fun flag(name: String) = BuildConfig.DEBUG && intent.getBooleanExtra(name, false)
    private fun fixedDay(): DayKey? = if (BuildConfig.DEBUG) intent.getStringExtra("quotleDay")?.let(DayKey::parse) else null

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

    /** Tells the screens whether the window is a tablet's width (LocalWide), from the space the app actually has. */
    @Composable
    private fun WideAware(content: @Composable () -> Unit) {
        BoxWithConstraints(Modifier.fillMaxSize()) {
            CompositionLocalProvider(LocalWide provides (maxWidth >= GameLayout.WIDE_FROM)) { WideText(content) }
        }
    }

    /** True while the game is in front: then Return on a hardware keyboard opens the list, or the story once it's over. */
    private var gameInFront = false

    /**
     * Typing goes to the search box, which is the system's own and takes Return and the arrows itself (Picker.kt). This is
     * only for Return when nothing else on the screen wants it.
     */
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (super.dispatchKeyEvent(event)) return true
        if (!gameInFront || event.action != KeyEvent.ACTION_DOWN || event.repeatCount > 0) return false
        if (event.keyCode != KeyEvent.KEYCODE_ENTER && event.keyCode != KeyEvent.KEYCODE_NUMPAD_ENTER) return false
        if (model.listBeside && !model.game.over) model.keyReturn() else model.openPicker()
        return true
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        pickOrientation()
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val store = Store(this)
        if (flag("quotleReset") && savedInstanceState == null) {
            store.reset(); File(filesDir, "GameShelf").deleteRecursively(); File(filesDir, "Quotle").deleteRecursively()
            File(cacheDir, "Quotle").deleteRecursively()
        }
        if (flag("quotleSkipTutorial")) store.tutorialDone = true
        if (BuildConfig.DEBUG) DebugSwitches.broken = intent.getStringExtra("quotleBreak")
        val day = fixedDay()
        val version = packageManager.getPackageInfo(packageName, 0)
        val haptics = Haptics(this) { store.hapticsOn }
        source = QuoteSource(this, offline = flag("quotleOffline"),
            storyFixture = if (BuildConfig.DEBUG) intent.getStringExtra("quotleStoryFixture") else null)
        voice = Voice(this, silent = flag("quotleSilent")) { haptics.pick() }
        model = GameModel(this, store, source, haptics, PlayGames(this, flag("quotleNoGames")), lifecycleScope,
            startDay = { day ?: DayKey.today() }, version = version.versionName ?: "?")
        Reminders.reschedule(this, store)
        handle(intent)
        val narrow = if (BuildConfig.DEBUG) intent.getStringExtra("quotleNarrow")?.toIntOrNull() ?: 0 else 0
        setContent { QuotleTheme {
            if (narrow > 0) Box(Modifier.fillMaxSize().background(Color.Black), contentAlignment = Alignment.Center) {
                Box(Modifier.width(narrow.dp).fillMaxHeight()) { WideAware { App(model, version.versionName ?: "?", version.longVersionCode.toString()) } }
            } else WideAware { App(model, version.versionName ?: "?", version.longVersionCode.toString()) }
        } }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handle(intent)
    }

    /** gameshelf-quotle://today, from the Game Shelf app. */
    private fun handle(intent: Intent?) {
        val uri = intent?.data ?: return
        if (uri.scheme.equals(Quotle.SCHEME, true) && (uri.host ?: "today").equals("today", true)) model.openToday()
    }

    override fun onResume() {
        super.onResume()
        if (!::model.isInitialized) return
        model.refreshDay()
        lifecycleScope.launch {
            source.refresh()
            source.prefetch(fixedDay() ?: DayKey.today())
        }
    }

    override fun onStop() {
        super.onStop()
        if (::voice.isInitialized) voice.stop()
    }

    override fun onDestroy() {
        super.onDestroy()
        if (::voice.isInitialized) voice.shutdown()
    }

    private sealed interface Page {
        data object Game : Page
        data object Stats : Page
        data object About : Page
        data object HowTo : Page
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
        fun open(url: String) { runCatching { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) } }

        val askPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
            store.reminderOn = granted; reminderOn = granted
            Reminders.reschedule(this, store)
            if (!granted) model.say("Turn on notifications for Quotle in Settings to get the reminder.", GameModel.Toast.Tone.info)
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
        fun achievements() = scope.launch {
            if (!model.playGames.showAchievements()) model.say(
                if (model.playGames.configured) "Couldn't open Google Play Games." else "Achievements are coming soon on Android.", GameModel.Toast.Tone.info)
        }

        SideEffect { gameInFront = !tutorial && stack.last() == Page.Game }

        if (tutorial) {
            TutorialScreen(onDone = { store.tutorialDone = true; tutorial = false }, onPage = { model.haptics.select() })
            return
        }

        BackHandler(enabled = stack.size > 1) { pop() }
        // Each screen keeps its place (a scroll position) while another is on top of it.
        val saved = rememberSaveableStateHolder()
        saved.SaveableStateProvider(stack.last().toString()) { when (stack.last()) {
            Page.Game -> GameScreen(model, voice, onStats = { push(Page.Stats) }, onTrophy = { trophy() }, onMenu = { item ->
                when (item) {
                    MenuItem.HowTo -> push(Page.HowTo)
                    MenuItem.About -> push(Page.About)
                    MenuItem.Achievements -> achievements()
                    MenuItem.Haptics -> { hapticsOn = !hapticsOn; store.hapticsOn = hapticsOn
                        model.say("Vibration ${if (hapticsOn) "on" else "off"}", GameModel.Toast.Tone.info); if (hapticsOn) model.haptics.select() }
                    else -> dialog = item
                }
            }, onLink = ::open)
            Page.Stats -> key(model.statsVersion) { StatsScreen(store.stats, model.quills, store.practiceStats, ::pop) }
            Page.About -> AboutScreen(version, build, model.finishedQuotePage, onLink = ::open, onBack = ::pop)
            Page.HowTo -> HowToScreen(::pop)
        } }

        if (model.showFinish && stack.last() == Page.Game) {
            FinishSheet(model, reminderOn, onReminder = ::setReminder, onShare = { share(model.game, model.shareText) },
                onTrophy = { trophy() }, onLink = ::open, onClose = { model.showFinish = false })
        }
        // Asked once the results sheet is put away, so the two never stack.
        if (model.askReminder && !model.showFinish && stack.last() == Page.Game) {
            AskReminderDialog(onYes = { model.askReminder = false; setReminder(true) }, onNo = { model.askReminder = false; store.reminderAsked = true })
        }
        model.nameCard?.let { name ->
            if (!model.showFinish) NameCard(name, onChange = { store.nameAsked = true; model.nameCard = null; model.playGames.openProfile() },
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

    /** Past quotes, as practice: any day from #1 to yesterday. */
    @OptIn(ExperimentalMaterial3Api::class)
    @Composable
    private fun PracticePicker(onPick: (DayKey) -> Unit, onClose: () -> Unit) {
        val today = fixedDay() ?: DayKey.today()
        fun millis(d: LocalDate) = d.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli()
        val yesterday = today.adding(-1).date
        val state = rememberDatePickerState(initialSelectedDateMillis = millis(yesterday),
            yearRange = Quotle.launch.year..yesterday.year,
            selectableDates = object : SelectableDates {
                override fun isSelectableDate(utcTimeMillis: Long): Boolean {
                    val d = Instant.ofEpochMilli(utcTimeMillis).atZone(ZoneOffset.UTC).toLocalDate()
                    return !d.isBefore(Quotle.launch.date) && !d.isAfter(yesterday)
                }
            })
        val picked = state.selectedDateMillis?.let { DayKey.of(Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()) }
        DatePickerDialog(onDismissRequest = onClose, modifier = Modifier.testTag("practice-picker"),
            confirmButton = { TextButton(onClick = { picked?.let(onPick) }, enabled = picked != null, modifier = Modifier.testTag("start-practice")) {
                Text(picked?.let { "Play #${model.library.quoteFor(it).number} as practice" } ?: "Pick a day")
            } },
            dismissButton = { TextButton(onClick = onClose) { Text("Cancel") } }) {
            DatePicker(state, title = { Text("Play an earlier quote", modifier = Modifier.padding(start = 24.dp, top = 16.dp)) })
        }
    }

    /** Android's share sheet, with the same text as the website and a picture of the result. */
    private fun share(game: Game, text: String) {
        val uri = runCatching {
            val dir = File(cacheDir, "share").apply { mkdirs() }
            val f = File(dir, "quotle-${game.quote.number}.png")
            f.outputStream().use { shareCard(game).compress(Bitmap.CompressFormat.PNG, 100, it) }
            FileProvider.getUriForFile(this, "$packageName.share", f)
        }.getOrNull()
        val send = Intent(Intent.ACTION_SEND).apply {
            putExtra(Intent.EXTRA_TEXT, text)
            if (uri != null) { type = "image/png"; putExtra(Intent.EXTRA_STREAM, uri); addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION) }
            else type = "text/plain"
        }
        startActivity(Intent.createChooser(send, "Share your Quotle"))
    }

    /** The picture that goes with a shared result: the quote on paper (never the author), the tries and the number. */
    private fun shareCard(game: Game): Bitmap {
        val w = 1200; val h = 1200
        val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        c.drawPaint(Paint().apply { shader = LinearGradient(0f, 0f, 0f, h.toFloat(), 0xFF211A17.toInt(), 0xFF0E0C0B.toInt(), Shader.TileMode.CLAMP) })
        val serif = Typeface.create(Typeface.SERIF, Typeface.BOLD)
        val t = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = serif; color = 0xFFD4AF37.toInt(); textSize = 72f }
        c.drawText("Quotle", 70f, 140f, t)
        t.color = 0xFFA89C8A.toInt(); t.textSize = 50f; t.textAlign = Paint.Align.RIGHT
        c.drawText("#${game.quote.number}", w - 70f, 140f, t)
        val paper = RectF(70f, 200f, w - 70f, 860f)
        c.drawRoundRect(paper, 32f, 32f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFEFE6D2.toInt() })
        val tp = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = Typeface.create(Typeface.SERIF, Typeface.ITALIC); color = 0xFF2A1D14.toInt()
            textSize = if (game.quote.shownText.length > 160) 44f else 56f
        }
        val layout = StaticLayout.Builder.obtain("“${game.quote.shownText}”", 0, game.quote.shownText.length + 2, tp, (paper.width() - 100).toInt())
            .setAlignment(Layout.Alignment.ALIGN_NORMAL).setLineSpacing(8f, 1f).setMaxLines(9).setEllipsize(android.text.TextUtils.TruncateAt.END).build()
        c.save(); c.translate(paper.left + 50, paper.top + maxOf(40f, (paper.height() - layout.height) / 2)); layout.draw(c); c.restore()
        val e = Paint(Paint.ANTI_ALIAS_FLAG).apply { textSize = 80f }
        c.drawText(game.grid, 70f, 1010f, e)
        t.textAlign = Paint.Align.RIGHT; t.textSize = 56f; t.color = if (game.won) 0xFFEFE6D2.toInt() else 0xFFE3B3B3.toInt()
        c.drawText(if (game.won) "Got it in ${game.attempts}" else "Not this time", w - 70f, 1000f, t)
        val f = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFA89C8A.toInt(); textSize = 38f; typeface = Typeface.DEFAULT_BOLD }
        c.drawText("${if (game.mode == Mode.hard) "💪" else "📖"} ${game.mode.label} · Who said it?", 70f, 1120f, f)
        f.textAlign = Paint.Align.RIGHT
        c.drawText("gameshelf.co/quotle", w - 70f, 1120f, f)
        return b
    }
}
