package com.runmast.parity

import android.Manifest
import android.app.Application
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.DashPathEffect
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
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
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import androidx.lifecycle.lifecycleScope
import com.runmast.parity.data.Store
import com.runmast.parity.engine.DayKey
import com.runmast.parity.engine.Game
import com.runmast.parity.services.Haptics
import com.runmast.parity.services.PlayGames
import com.runmast.parity.services.Reminders
import com.runmast.parity.ui.*
import kotlinx.coroutines.launch
import java.io.File

class ParityApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        Reminders.createChannel(this)
    }
}

class MainActivity : ComponentActivity() {
    private lateinit var model: GameModel

    /**
     * Debug builds only (release builds ignore them), for the tap test, like the iPhone app's launch switches:
     * parityDay=2026-12-09 (a fixed day), parityReset (start from nothing), parityNoGames (no Play Games), paritySkipLessons,
     * parityLevel=easy (start at a level), parityBreak=menu (the menu button does nothing, so the tap test can prove it catches
     * a broken control), parityNarrow=507 (draws the game that many dp wide, as split screen at half a tablet does: the
     * emulator can't split its screen from a test).
     */
    private fun flag(name: String) = BuildConfig.DEBUG && intent.getBooleanExtra(name, false)
    private fun fixedDay(): DayKey? = if (BuildConfig.DEBUG) intent.getStringExtra("parityDay")?.let(DayKey::parse) else null

    /**
     * Phones stay upright; tablets (smallest width 600dp and up) turn every way and fill the screen. Decided at runtime,
     * not in the manifest, so a foldable switches as it opens and closes. As in Slate.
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
        if (flag("parityReset") && savedInstanceState == null) { store.reset(); File(filesDir, "GameShelf").deleteRecursively() }
        if (BuildConfig.DEBUG) {
            DebugSwitches.broken = intent.getStringExtra("parityBreak")
            intent.getStringExtra("parityLevel")?.let { l -> runCatching { store.level = com.runmast.parity.engine.Level.valueOf(l) } }
        }
        val day = fixedDay()
        val version = packageManager.getPackageInfo(packageName, 0)
        model = GameModel(this, store, Haptics(this) { store.hapticsOn }, PlayGames(this, flag("parityNoGames")), lifecycleScope,
            startDay = { day ?: DayKey.today() }, version = version.versionName ?: "?", skipLessonsAtStart = flag("paritySkipLessons"))
        model.boot()
        handleLink(intent)
        Reminders.reschedule(this, store)
        val narrow = if (BuildConfig.DEBUG) intent.getStringExtra("parityNarrow")?.toIntOrNull() ?: 0 else 0
        setContent { ParityTheme {
            if (narrow > 0) Box(Modifier.fillMaxSize().background(Color.Black), contentAlignment = Alignment.Center) {
                Box(Modifier.width(narrow.dp).fillMaxHeight()) { WideAware { App(model, version.versionName ?: "?", version.longVersionCode.toString()) } }
            } else WideAware { App(model, version.versionName ?: "?", version.longVersionCode.toString()) }
        } }
        holdKeyFocus()
    }

    /**
     * After a touch, Android uses up the next arrow, Enter or Space press just to leave "touch mode", unless some view
     * already has the focus: the game would seem to miss the first key after every touch. So the window's content frame
     * holds the focus, unseen and unread. Tab still moves on from it to the buttons.
     */
    private fun holdKeyFocus() = contentFrame.run {
        isFocusableInTouchMode = true
        defaultFocusHighlightEnabled = false
        importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        requestFocus()
    }

    private val contentFrame get() = findViewById<View>(android.R.id.content)

    /** Tells the screens whether the window is a tablet's width (LocalWide), from the space the app actually has. */
    @Composable
    private fun WideAware(content: @Composable () -> Unit) {
        BoxWithConstraints(Modifier.fillMaxSize()) {
            CompositionLocalProvider(LocalWide provides (maxWidth >= GameLayout.WIDE_FROM)) { content() }
        }
    }

    /** True while the board is in front with nothing over it: then a hardware keyboard plays it. */
    private var keysLive = false
    /** True after Tab, until an arrow or a touch: Tab moves Android's own focus to a button, so Enter and Space belong to that button. */
    private var onAButton = false

    /**
     * A hardware keyboard (a tablet's, mostly), as on the iPad: the arrows move around the board, Enter or Space picks the
     * tile there up or swaps it (the same as tapping it), Z takes a move back and Shift and Z plays it again (with Control
     * too). Taken here, before Compose, so the arrows don't move Compose's focus around the screen instead.
     */
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (!::model.isInitialized || !keysLive || event.action != KeyEvent.ACTION_DOWN || event.isAltPressed) return super.dispatchKeyEvent(event)
        if (event.keyCode == KeyEvent.KEYCODE_Z) { if (event.isShiftPressed) model.keyRedo() else model.keyUndo(); return true }
        if (event.isCtrlPressed || event.isMetaPressed) return super.dispatchKeyEvent(event)
        when (event.keyCode) {
            KeyEvent.KEYCODE_DPAD_LEFT -> model.keyMove(0, -1)
            KeyEvent.KEYCODE_DPAD_RIGHT -> model.keyMove(0, 1)
            KeyEvent.KEYCODE_DPAD_UP -> model.keyMove(-1, 0)
            KeyEvent.KEYCODE_DPAD_DOWN -> model.keyMove(1, 0)
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER, KeyEvent.KEYCODE_SPACE -> {
                if (onAButton) return super.dispatchKeyEvent(event)
                if (event.repeatCount == 0) model.keyAct()   // held down, it would pick the tile up and put it down over and over
                return true
            }
            else -> {
                if (event.keyCode == KeyEvent.KEYCODE_TAB) onAButton = true
                return super.dispatchKeyEvent(event)
            }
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

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleLink(intent)
    }

    /** gameshelf-parity://today, the Game Shelf app's link: today's puzzle. */
    private fun handleLink(i: Intent?) {
        val u = i?.data ?: return
        if (u.scheme == "gameshelf-parity" && u.host == "today") model.openToday()
    }

    override fun onResume() {
        super.onResume()
        if (::model.isInitialized) { model.refreshDay(); Reminders.reschedule(this, model.store) }
    }

    private enum class Page { Game, Menu, HowTo, Stats, About }

    @OptIn(ExperimentalMaterial3Api::class)
    @Composable
    private fun App(model: GameModel, version: String, build: String) {
        val store = model.store
        val scope = rememberCoroutineScope()
        var stack by remember { mutableStateOf(listOf(Page.Game)) }
        var hapticsOn by remember { mutableStateOf(store.hapticsOn) }
        var reminderOn by remember { mutableStateOf(store.reminderOn) }
        var reminderTime by remember { mutableStateOf(store.reminderHour to store.reminderMinute) }
        var pickTime by remember { mutableStateOf(false) }
        var notice by remember { mutableStateOf("") }  // the menu's own line, for a tap whose answer would otherwise land on the board
        fun push(p: Page) { stack = stack + p }
        fun pop() { if (stack.size > 1) stack = stack.dropLast(1) }
        fun home() { stack = listOf(Page.Game); notice = "" }
        val timeText = "%d:%02d %s".format(if (reminderTime.first % 12 == 0) 12 else reminderTime.first % 12, reminderTime.second,
            if (reminderTime.first < 12) "AM" else "PM")

        val askPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
            store.reminderOn = granted; reminderOn = granted
            Reminders.reschedule(this, store)
            if (!granted) model.say("Turn on notifications for Parity in Settings to get the reminder.", GameModel.Message.Tone.warn)
        }
        fun setReminder(on: Boolean) {
            store.reminderAsked = true; model.askReminder = false
            if (on && !Reminders.canNotify(this) && Build.VERSION.SDK_INT >= 33) { askPermission.launch(Manifest.permission.POST_NOTIFICATIONS); return }
            store.reminderOn = on; reminderOn = on
            Reminders.reschedule(this, store)
        }
        fun couldnt(what: String) {
            val text = if (model.playGames.configured) "Couldn't open Google Play Games." else "$what are coming soon on Android."
            notice = text; model.say(text, GameModel.Message.Tone.info)
        }
        fun leaderboards() = scope.launch { if (!model.playGames.showLeaderboards()) couldnt("Leaderboards") }
        fun achievements() = scope.launch { if (!model.playGames.showAchievements()) couldnt("Achievements") }

        SideEffect {
            keysLive = stack.last() == Page.Game && !pickTime && !model.showFinish && !model.askReminder && model.nameCard == null
        }

        BackHandler(enabled = stack.size > 1) { pop() }
        val saved = rememberSaveableStateHolder()
        saved.SaveableStateProvider(stack.last().name) {
            when (stack.last()) {
                Page.Game -> GameScreen(model, onMenu = { push(Page.Menu) })
                Page.Menu -> MenuPage(model, hapticsOn, reminderOn, timeText, notice,
                    onHaptics = { hapticsOn = it; store.hapticsOn = it; if (it) model.haptics.lift() },
                    onReminder = ::setReminder, onReminderTime = { pickTime = true },
                    onHowTo = { push(Page.HowTo) }, onStats = { push(Page.Stats) }, onAbout = { push(Page.About) },
                    onLeaderboards = { leaderboards() }, onAchievements = { achievements() }, onBack = { home() })
                Page.HowTo -> HowToPage(onLessons = { home(); model.startLessons() }, onBack = ::pop)
                Page.Stats -> key(model.statsVersion) { StatsPage(store.stats, model.today, ::pop) }
                Page.About -> AboutPage(version, build, onLink = { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(it))) }, onBack = ::pop)
            }
        }

        if (model.showFinish && stack.last() == Page.Game) {
            FinishSheet(model, reminderOn, timeText, onReminder = ::setReminder, onShare = { model.game?.let { share(it, model.shareText) } },
                onLeaderboards = { leaderboards() }, onClose = { model.showFinish = false })
        }
        // Asked once the result sheet is put away, so the two never stack.
        if (model.askReminder && !model.showFinish && stack.last() == Page.Game) {
            AskReminderDialog(onYes = { model.askReminder = false; setReminder(true) }, onNo = { model.askReminder = false; store.reminderAsked = true })
        }
        model.nameCard?.let { name ->
            if (!model.showFinish) NameCard(name, onChange = { store.nameAsked = true; model.nameCard = null; model.playGames.openProfile() },
                onKeep = { store.nameAsked = true; model.nameCard = null })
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

    /** Android's share sheet, with the website's text and a picture of your path (never the board, so it spoils nothing). */
    private fun share(game: Game, text: String) {
        val uri = runCatching {
            val dir = File(cacheDir, "share").apply { mkdirs() }
            val f = File(dir, "parity-${game.puzzleNumber ?: 0}.png")
            f.outputStream().use { shareCard(game, model.store.stats.streak).compress(Bitmap.CompressFormat.PNG, 100, it) }
            FileProvider.getUriForFile(this, "$packageName.share", f)
        }.getOrNull()
        val send = Intent(Intent.ACTION_SEND).apply {
            putExtra(Intent.EXTRA_TEXT, text)
            if (uri != null) { type = "image/png"; putExtra(Intent.EXTRA_STREAM, uri); addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION) }
            else type = "text/plain"
        }
        startActivity(Intent.createChooser(send, "Share your Parity"))
    }

    /** The share picture (ShareCard.swift): your path home against par, the score line, the nine pair colors. */
    private fun shareCard(game: Game, streak: Int): Bitmap {
        val w = 1200; val h = 760
        val b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        c.drawPaint(Paint().apply { shader = LinearGradient(0f, 0f, 0f, h.toFloat(), PColors.bg.toArgb(), PColors.bgDeep.toArgb(), Shader.TileMode.CLAMP) })
        val serif = Typeface.create(Typeface.SERIF, Typeface.BOLD)
        val t = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = serif; color = PColors.ink.toArgb(); textSize = 80f }
        c.drawText("Parity", 68f, 140f, t)
        val wParity = t.measureText("Parity ")
        t.color = PColors.muted.toArgb(); t.textSize = 60f
        c.drawText("#${game.puzzleNumber ?: 0}", 68f + wParity, 140f, t)
        if (streak > 1) {
            t.typeface = Typeface.DEFAULT_BOLD; t.textSize = 40f; t.color = 0xFFFFA040.toInt(); t.textAlign = Paint.Align.RIGHT
            c.drawText("🔥 $streak days", w - 68f, 130f, t); t.textAlign = Paint.Align.LEFT
        }
        val perfect = game.overPar == 0
        val line = if (perfect) PColors.ok.toArgb() else PColors.pair(3).toArgb()
        t.typeface = Typeface.DEFAULT_BOLD; t.textSize = 44f; t.color = line
        c.drawText("${game.rules.label} · ${game.moves} moves · par ${game.par}" + (if (perfect) " · perfect 🌟" else " (+${game.overPar})"), 68f, 215f, t)
        // The chart.
        val dists = game.path; val span = pathSpan(dists, game.par).toFloat()
        val top = maxOf(dists.maxOrNull() ?: game.par, game.par, 1).toFloat()
        val box = RectF(76f, 260f, w - 76f, 640f)
        fun x(i: Int) = box.left + i / span * box.width()
        fun y(d: Int) = box.top + (1 - d / top) * box.height()
        c.drawLine(x(0), y(game.par), x(game.par), y(0), Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = PColors.parLine.toArgb(); strokeWidth = 4f; pathEffect = DashPathEffect(floatArrayOf(10f, 10f), 0f) })
        val p = Path(); dists.forEachIndexed { i, d -> if (i == 0) p.moveTo(x(i), y(d)) else p.lineTo(x(i), y(d)) }
        c.drawPath(p, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = line; style = Paint.Style.STROKE; strokeWidth = 8f; strokeJoin = Paint.Join.ROUND; strokeCap = Paint.Cap.ROUND })
        // The nine colors, and where to play.
        val sq = Paint(Paint.ANTI_ALIAS_FLAG)
        for (v in 1..9) { sq.color = PColors.pair(v).toArgb(); c.drawRoundRect(RectF(68f + (v - 1) * 36f, 676f, 96f + (v - 1) * 36f, 704f), 6f, 6f, sq) }
        t.textSize = 36f; t.color = PColors.muted.toArgb(); t.textAlign = Paint.Align.RIGHT
        c.drawText("gameshelf.co/parity", w - 68f, 702f, t)
        return b
    }
}
